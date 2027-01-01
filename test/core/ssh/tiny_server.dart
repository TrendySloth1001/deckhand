// ignore_for_file: implementation_imports, invalid_use_of_visible_for_testing_member, close_sinks
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/hostkey/hostkey_ed25519.dart';
import 'package:dartssh2/src/kex/kex_x25519.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:dartssh2/src/message/msg_kex_ecdh.dart';
import 'package:dartssh2/src/message/msg_request.dart';
import 'package:dartssh2/src/message/msg_service.dart';
import 'package:dartssh2/src/message/msg_userauth.dart';
import 'package:dartssh2/src/ssh_kex_utils.dart';
import 'package:dartssh2/src/ssh_transport.dart';

/// Just enough of an SSH server, in this process and without a network, to check the real client against
/// real encryption. dartssh2 has the packet layer of a server; the key exchange and the rest are here.
class TinyServer {
  TinyServer({required this.hostKey, this.algorithms = defaultAlgorithms});

  static const defaultAlgorithms = SSHAlgorithms(kex: [SSHKexType.x25519], hostkey: [SSHHostkeyType.ed25519]);

  OpenSSHEd25519KeyPair hostKey;
  final SSHAlgorithms algorithms;

  /// The keys that may log in, in SSH's own form, base64.
  final allowed = <String>{};

  /// The password that may log in, when there is one.
  String? password;
  int exitCode = 4;

  /// What happened, for the tests to look at.
  final logins = <String>[];
  final commands = <String>[];
  final typed = StringBuffer();
  (int, int)? size;
  int dials = 0;
  _Side? _last;

  Future<SSHSocket> dial(String host, int port, {Duration? timeout}) async {
    dials++;
    final toServer = StreamController<Uint8List>(), toClient = StreamController<Uint8List>();
    _last = _Side(toServer.stream, toClient);
    _Handshake(this, _last!).start();
    return _Side(toClient.stream, toServer);
  }

  /// The network goes away.
  void drop() => _last!.destroy();

  bool onMessage(SSHTransport t, Uint8List m) {
    void send(dynamic message) => t.sendPacket(message.encode() as Uint8List);
    switch (m[0]) {
      case SSH_Message_Service_Request.messageId:
        send(SSH_Message_Service_Accept('ssh-userauth'));
      case SSH_Message_Userauth_Request.messageId:
        final r = SSH_Message_Userauth_Request.decode(m);
        logins.add('${r.user} ${r.methodName}');
        final ok = r.publicKey != null && r.signature != null && allowed.contains(base64.encode(r.publicKey!));
        final signed =
            ok &&
            SSHEd25519PublicKey.decode(r.publicKey!).verify(
              t.composeChallenge(
                username: r.user,
                service: r.serviceName,
                publicKeyAlgorithm: r.publicKeyAlgorithm!,
                publicKey: r.publicKey!,
              ),
              SSHEd25519Signature.decode(r.signature!),
            );
        send(
          signed || (password != null && r.password == password)
              ? SSH_Message_Userauth_Success()
              : SSH_Message_Userauth_Failure(methodsLeft: ['publickey', 'password'], partialSuccess: false),
        );
      case SSH_Message_Global_Request.messageId:
        send(SSH_Message_Request_Failure());
      case SSH_Message_Channel_Open.messageId:
        final id = SSH_Message_Channel_Open.decode(m).senderChannel;
        send(
          SSH_Message_Channel_Confirmation(
            recipientChannel: id,
            senderChannel: id,
            initialWindowSize: 1 << 20,
            maximumPacketSize: 32768,
            data: Uint8List(0),
          ),
        );
      case SSH_Message_Channel_Request.messageId:
        _request(send, SSH_Message_Channel_Request.decode(m));
      case SSH_Message_Channel_Data.messageId:
        final d = SSH_Message_Channel_Data.decode(m);
        final text = utf8.decode(d.data);
        typed.write(text);
        _say(send, d.recipientChannel, 'you typed $text');
        if (text == 'exit\r') _finish(send, d.recipientChannel, 3);
      default:
        break;
    }
    return true;
  }

  void _request(void Function(dynamic) send, SSH_Message_Channel_Request r) {
    final id = r.recipientChannel;
    if (r.wantReply) send(SSH_Message_Channel_Success(recipientChannel: id));
    switch (r.requestType) {
      case 'pty-req' || 'window-change':
        size = (r.termWidth!, r.termHeight!);
      case 'exec':
        commands.add(r.command!);
        if (size != null || r.command == 'hang') return;
        _say(send, id, 'out of ${r.command}');
        _finish(send, id, exitCode);
      case 'shell':
        _say(send, id, 'welcome\r\n');
    }
  }

  void _say(void Function(dynamic) send, int id, String text) =>
      send(SSH_Message_Channel_Data(recipientChannel: id, data: utf8.encode(text)));

  void _finish(void Function(dynamic) send, int id, int code) {
    send(SSH_Message_Channel_Request.exitStatus(recipientChannel: id, exitStatus: code));
    send(SSH_Message_Channel_EOF(recipientChannel: id));
    send(SSH_Message_Channel_Close(recipientChannel: id));
  }
}

class _Side implements SSHSocket {
  _Side(this.stream, this._to);
  @override
  final Stream<Uint8List> stream;
  final StreamController<Uint8List> _to;
  late final StreamController<List<int>> _sink = StreamController(sync: true)
    ..stream.listen((d) {
      if (!_to.isClosed) _to.add(Uint8List.fromList(d));
    });
  @override
  StreamSink<List<int>> get sink => _sink.sink;
  @override
  Future<void> get done => _to.done;
  @override
  Future<void> close() async => destroy();
  @override
  void destroy() {
    if (!_to.isClosed) _to.close();
  }

  @override
  Future<void> flush() async {}
}

/// Stands between the client and the server's packet layer until encryption starts, and answers the key exchange.
class _Handshake {
  _Handshake(this.server, this.outside);
  final TinyServer server;
  final _Side outside;
  final _toTransport = StreamController<Uint8List>();
  final _in = BytesBuilder(), _out = BytesBuilder();
  String? _clientVersion, _serverVersion;
  late Uint8List _clientInit, _serverInit;
  bool _clear = true, _sawInit = false;
  late final SSHTransport transport;

  void start() {
    final wire = _Side(_toTransport.stream, StreamController());
    wire._to.stream.listen((d) {
      // Only the version and the list of algorithms are needed. What is encrypted later can look like anything.
      if (!_sawInit) {
        _out.add(d);
        _packets(_out, (v) => _serverVersion ??= v, _serverVersion, (p, _) {
          if (p[0] != 20) return true;
          _serverInit = p;
          _sawInit = true;
          return false;
        });
      }
      outside.sink.add(d);
    });
    transport = SSHTransport(
      wire,
      isServer: true,
      version: 'Tiny',
      algorithms: server.algorithms,
      onMessage: (m) => server.onMessage(transport, m),
    );
    transport.done.then((_) => outside.destroy(), onError: (_) => outside.destroy());
    outside.stream.listen((d) {
      if (!_clear) return _toTransport.add(d);
      _in.add(d);
      final version = _clientVersion;
      _packets(
        _in,
        (v) {
          _clientVersion = v;
          _toTransport.add(utf8.encode('$v\r\n'));
        },
        version,
        _fromClient,
      );
      if (!_clear && _in.length > 0) _toTransport.add(_in.takeBytes());
    }, onDone: _toTransport.close);
  }

  bool _fromClient(Uint8List payload, Uint8List raw) {
    if (payload[0] == 20) _clientInit = payload;
    if (payload[0] == 30) {
      // The packet layer first has to work through the client's list of algorithms.
      Timer(const Duration(milliseconds: 5), () => _answer(SSH_Message_KexECDH_Init.decode(payload).ecdhPublicKey));
      return true;
    }
    _toTransport.add(raw);
    return _clear = payload[0] != 21;
  }

  void _packets(
    BytesBuilder from,
    void Function(String) onVersion,
    String? version,
    bool Function(Uint8List, Uint8List) onPacket,
  ) {
    var data = from.takeBytes();
    if (version == null) {
      final end = data.indexOf(10);
      if (end < 0) return from.add(data);
      onVersion(utf8.decode(data.sublist(0, end)).trim());
      data = data.sublist(end + 1);
    }
    while (data.length >= 5) {
      final length = ByteData.sublistView(data).getUint32(0) + 4;
      if (data.length < length) break;
      final raw = data.sublist(0, length);
      data = data.sublist(length);
      if (!onPacket(raw.sublist(5, length - raw[4]), raw)) break;
    }
    from.add(data);
  }

  void _answer(Uint8List clientKey) {
    final kex = SSHKexX25519();
    final secret = kex.computeSecret(clientKey);
    final host = server.hostKey.toPublicKey().encode();
    final hash = SSHKexUtils.computeExchangeHash(
      digest: SSHKexType.x25519.createDigest(),
      clientVersion: _clientVersion!,
      serverVersion: _serverVersion!,
      clientKexInit: _clientInit,
      serverKexInit: _serverInit,
      hostKey: host,
      clientPublicKey: clientKey,
      serverPublicKey: kex.publicKey,
      encodedSecret: SSHKexUtils.encodeMpintSecret(secret),
    );
    final hooks = transportTestHooks(transport)
      ..exchangeHash = hash
      ..sessionId = hash
      ..sharedSecret = secret
      ..nextKexMessage = 21;
    transport.sendPacket(
      SSH_Message_KexECDH_Reply(
        hostPublicKey: host,
        ecdhPublicKey: kex.publicKey,
        signature: server.hostKey.sign(hash).encode(),
      ).encode(),
    );
    hooks
      ..sendNewKeys()
      ..applyLocalKeys();
  }
}
