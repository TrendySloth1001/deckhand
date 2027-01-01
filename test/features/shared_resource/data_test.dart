import 'package:deckhand/features/shared_resource/data/dotenv.dart';
import 'package:deckhand/features/shared_resource/data/envs.dart';
import 'package:deckhand/features/shared_resource/data/runtime_logs.dart';
import 'package:flutter_test/flutter_test.dart';

EnvVar env(String key, [Object? value = 'x', Map<String, Object?> more = const {}]) =>
    EnvVar({'uuid': key, 'key': key, 'value': value, ...more});

void main() {
  test('.env text keeps every value as it was', () {
    final values = {
      'PLAIN': 'hello',
      'EMPTY': '',
      'URL': 'postgres://u:p@host:5432/db?a=b#c',
      'SPACES': '  two  words ',
      'LINES': 'one\ntwo # not a comment\nthree',
      'QUOTES': '''it's "quoted"''',
      'BACK': r'C:\new\table',
      'BACK_QUOTE': r"it's C:\new",
      'DOLLAR': r'$HOME and ${X}',
      'JSON': '{"a": [1, 2], "b": "c"}',
      'RETURN': "a\r\nb'",
    };
    final text = toDotenv([for (final e in values.entries) env(e.key, e.value)]);
    expect(parseDotenv(text), values);
  });

  test('reads what people paste', () {
    expect(parseDotenv('# note\n\nexport A=1\nB = two words # comment\r\nC="x\\ny" # c\nD=a#b\nE=\nF= # nothing'), {
      'A': '1',
      'B': 'two words',
      'C': 'x\ny',
      'D': 'a#b',
      'E': '',
      'F': '',
    });
  });

  test('says which line is wrong', () {
    String problem(String text) {
      try {
        parseDotenv(text);
        return 'none';
      } on FormatException catch (e) {
        return e.message;
      }
    }

    expect(problem('A=1\nwhat'), 'Line 2 has no = sign.');
    expect(problem('1A=1'), contains('Line 1'));
    expect(problem('A=1\nA=2'), 'Line 2: A is there twice.');
    expect(problem('A=1\n\nB="open\nC=2'), 'Line 3: the quote is not closed.');
  });

  test('works out what changes, and never removes what it could not show', () {
    final now = [
      env('SAME'),
      env('OTHER'),
      env('GONE'),
      EnvVar({'uuid': 'l', 'key': 'LOCKED', 'is_shown_once': true}),
      EnvVar({'uuid': 'h', 'key': 'HIDDEN'}),
      env('SERVICE_PASSWORD_DB'),
      env('SERVICE_FQDN_WEB'),
    ];
    final c = EnvChanges.between(now, {'SAME': 'x', 'OTHER': 'y', 'NEW': 'z', 'SERVICE_FQDN_WEB': 'changed'});
    expect(c.add, {'NEW': 'z'});
    expect(c.change, {'OTHER': 'y'});
    expect(c.remove.map((e) => e.key), ['GONE']);
  });

  test('new log lines go behind the ones already shown', () {
    final shown = ['a', 'b', 'same', 'c', 'same'];
    expect(identical(appendTail(shown, ['c', 'same']), shown), isTrue);
    expect(appendTail(shown, ['same', 'c', 'same', 'd']), [...shown, 'd']);
    expect(appendTail(shown, ['x', 'same', 'y']), ['x', 'same', 'y'], reason: 'not the same place in the log');
    expect(appendTail(shown, const []), shown);
  });
}
