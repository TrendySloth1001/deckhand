import 'package:deckhand/features/ask/data/redact.dart';
import 'package:flutter_test/flutter_test.dart';

/// Put together here, so that no scanner takes the source for a real key.
String fake(String start, [int n = 40]) => '$start${('aB3dE5gH7j' * 9).substring(0, n)}';

void main() {
  String clean(String s, {void Function(Redactor r)? first}) {
    final r = Redactor();
    first?.call(r);
    return r.lines(s.split('\n')).join('\n');
  }

  const secret = 'Hunter2-plum';
  for (final line in [
    'DB_PASSWORD=$secret',
    'password: $secret',
    '{"password":"$secret","a":1}',
    r'{\"api_key\":\"Hunter2-plum\"}',
    "secret => '$secret',",
    'JWT_SECRET = "$secret"',
    'Authorization: Basic $secret x',
    'cookie: a=$secret; b=$secret',
    'connect postgres://shop:$secret@db:5432/shop',
    'connect redis://:$secret@cache:6379',
    'postgres://shop:p/$secret@db/shop',
    'https://$secret@git.example.com/a.git',
    'GET /hook?token=$secret&x=1',
    'GET /hook?x=1&key=$secret',
    'run --password $secret --fast',
    'run --db-password="$secret"',
    '\x1B[31mpass\x1B[0mword=$secret',
    'PASSWORD=\x1B[1m$secret\x1B[0m',
    'otp=$secret',
    'X-Auth-Token: $secret',
  ]) {
    test('hides the secret in ${line.replaceAll('\x1B', '^')}', () => expect(clean(line), isNot(contains('Hunter2'))));
  }

  for (final s in [
    fake('sk-ant-api03-'),
    fake('ghp_'),
    fake('github_pat_'),
    fake('rzp_live_', 14),
    fake('AKIA', 16),
    fake('12|'),
    'eyJhbGciOi.eyJzdWIiOi.c2lnbmF0dXJl',
    fake('', 44),
    '0123456789abcdef' * 4,
    'someone.else+x@mail.example.co.in',
    '+91 98765 43210',
    '9876543210',
    '4111 1111 1111 1111',
    '203.0.113.77',
  ]) {
    test('hides ${s.substring(0, 6)}… anywhere', () {
      expect(clean('user $s did it'), isNot(contains(s)));
      expect(clean('user $s did it'), allOf(startsWith('user '), endsWith(' did it')));
    });
  }

  test('hides a private key on many lines and keeps the numbers of lines', () {
    const begin = '-----BEGIN RSA PRIVATE KEY-----', end = '-----END RSA PRIVATE KEY-----';
    final out = clean('before\n$begin\nabc\ndef\n$end\nafter').split('\n');
    expect(out, ['before', hiddenMark, hiddenMark, hiddenMark, hiddenMark, 'after']);
    expect(clean('x $begin abc $end'), hiddenMark);
  });

  test('keeps what explains a problem', () {
    for (final l in [
      'npm error Missing script: "build"',
      'password authentication failed for user "shop"',
      'Error: connect ECONNREFUSED 172.18.0.4:5432',
      'memory: 7.1 GB of 7.8 GB (91%)',
      '2027-01-02T03:04:05.123456789Z GET /health 200 12ms',
      'pulling sha256:${'0123456789abcdef' * 4}',
      'at Object.<anonymous> (/app/node_modules/express/lib/router/index.js:284:15)',
      'container api-abcdefgh0123456789abcdef exited with code 137',
      'author: the team',
    ]) {
      expect(clean(l), l);
    }
  });

  test('hides the values of variables wherever they show up', () {
    String with_(String line) => clean(
      line,
      first: (r) => r.learnVariables([
        ('STRIPE_KEY_SECRET', 'plainword'),
        ('DATABASE_URL', 'postgres://u:hard%20pass@db/x'),
        ('NODE_ENV', 'production'),
        ('INVITE', 'summer2027party'),
        ('CERT', null),
      ]),
    );
    expect(with_('got plainword here'), 'got $hiddenMark here');
    expect(with_('got hard%20pass here'), 'got $hiddenMark here');
    expect(with_('got summer2027party'), 'got $hiddenMark');
    expect(with_('mode production'), 'mode production');
  });

  test('a long line can not hang the phone', () {
    final w = Stopwatch()..start();
    for (final s in [
      'a' * 200000,
      'password' * 20000,
      '://' * 50000,
      'a.' * 100000 + '@',
      '1 ' * 100000,
      '"\\' * 100000,
    ]) {
      clean(s);
    }
    expect(w.elapsedMilliseconds, lessThan(4000));
  });
}
