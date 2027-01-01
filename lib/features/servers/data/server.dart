import '../../../core/api/json.dart';
import '../../../ui/ui.dart';

/// A server as Coolify describes it. The list has fewer fields than the single server.
class Server {
  Server.fromJson(this.json) : settings = json.object('settings') ?? const {};

  final Json json;
  final Json settings;

  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? 'Server';
  String? get description => json.str('description');
  String get ip => json.str('ip') ?? '';
  int get port => json.integer('port') ?? 22;
  String get user => json.str('user') ?? 'root';

  bool get reachable => (json.boolean('is_reachable') ?? settings.boolean('is_reachable')) == true;
  bool get usable => (json.boolean('is_usable') ?? settings.boolean('is_usable')) == true;
  bool get ready => reachable && usable && !disabled;
  bool get disabled => settings.boolean('force_disabled') == true;

  /// The server that Coolify itself runs on. It can't be deleted or moved.
  bool get isCoolifyHost => json.boolean('is_coolify_host') == true || ip == 'host.docker.internal';

  String? get role => settings.str('server_role');
  String? get validationLogs => json.str('validation_logs');
  Json get metadata => json.object('server_metadata') ?? const {};

  String? get proxyType => json.object('proxy')?.str('type')?.toUpperCase();
  String? get proxyStatus => json.object('proxy')?.str('status');

  /// The cloud provider and the state it reports, when the server was made through one.
  ({String name, String? status, bool deletable})? get cloud {
    for (final (label, id, status, deletable) in const [
      ('Hetzner', 'hetzner_server_id', 'hetzner_server_status', true),
      ('DigitalOcean', 'digitalocean_droplet_id', 'digitalocean_droplet_status', true),
      ('Vultr', 'vultr_instance_id', 'vultr_instance_status', true),
      ('Hostinger', 'hostinger_virtual_machine_id', 'hostinger_virtual_machine_status', false),
    ]) {
      if (json.str(id) != null) return (name: label, status: json.str(status), deletable: deletable);
    }
    return null;
  }

  ResourceStatus get status {
    if (disabled) return const ResourceStatus('Disabled', Tone.error);
    if (ready) return const ResourceStatus('Ready', Tone.success, running: true);
    if (reachable) return const ResourceStatus('Not usable', Tone.warning);
    return const ResourceStatus('Not reachable', Tone.error);
  }
}

const serverRoles = [
  Option<Object>('both', 'Deployments and builds'),
  Option<Object>('deployment', 'Deployments only'),
  Option<Object>('build', 'Builds only'),
];

const proxyTypes = [
  Option<Object>('TRAEFIK', 'Traefik'),
  Option<Object>('CADDY', 'Caddy'),
  Option<Object>('NONE', 'Custom', help: 'Coolify does not manage a proxy on this server.'),
];

String proxyLabel(String? type) => switch (type?.toUpperCase()) {
  null => 'None',
  final t => proxyTypes.where((o) => o.value == t).firstOrNull?.label ?? type!,
};
