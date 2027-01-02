import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/json.dart';
import 'checks.dart';

/// A line that was really read. The words come from what the phone sent, never from Claude.
@immutable
class Evidence {
  const Evidence(this.source, this.line, this.text, {this.route, this.around = const [], this.first = 1});
  Evidence.fromJson(Json j)
    : this(
        j.str('source') ?? '',
        j.integer('line') ?? 0,
        j.str('text') ?? '',
        route: j.str('route'),
        around: [for (final l in j['around'] is List ? j['around'] as List : const []) '$l'],
        first: j.integer('first') ?? 1,
      );
  final String source, text;
  final int line;
  final String? route;

  /// The lines before and after it, and the number of the first of them.
  final List<String> around;
  final int first;
  Json toJson() => {'source': source, 'line': line, 'text': text, 'route': ?route, 'around': around, 'first': first};
}

enum Sureness { sure, likely, unclear }

@immutable
class AskAnswer {
  const AskAnswer({
    required this.title,
    required this.cause,
    this.sureness = Sureness.likely,
    this.evidence = const [],
    this.steps = const [],
  });

  AskAnswer.fromJson(Json j)
    : this(
        title: j.str('title') ?? 'Answer',
        cause: j.str('cause') ?? '',
        sureness: Sureness.values.asNameMap()[j.str('sureness')] ?? Sureness.unclear,
        evidence: [for (final e in j.objects('evidence')) Evidence.fromJson(e)],
        steps: [for (final s in j['steps'] is List ? j['steps'] as List : const []) '$s'],
      );

  final String title, cause;
  final Sureness sureness;
  final List<Evidence> evidence;
  final List<String> steps;

  Json toJson() => {
    'title': title,
    'cause': cause,
    'sureness': sureness.name,
    'evidence': [for (final e in evidence) e.toJson()],
    'steps': steps,
  };
}

const Json answerFormat = {
  'type': 'json_schema',
  'schema': {
    'type': 'object',
    'properties': {
      'title': {'type': 'string', 'description': 'The answer in one short sentence.'},
      'cause': {'type': 'string', 'description': 'One to four plain sentences that explain it.'},
      'sureness': {
        'type': 'string',
        'enum': ['sure', 'likely', 'unclear'],
      },
      'evidence': {
        'type': 'array',
        'description': 'Up to five lines that prove it, the strongest first.',
        'items': {
          'type': 'object',
          'properties': {
            'source': {'type': 'string', 'description': 'Such as S2'},
            'line': {'type': 'integer', 'description': 'The number before the | sign'},
          },
          'required': ['source', 'line'],
          'additionalProperties': false,
        },
      },
      'steps': {
        'type': 'array',
        'description': 'Up to five things the person can do, in order. Empty if nothing is needed.',
        'items': {'type': 'string'},
      },
    },
    'required': ['title', 'cause', 'sureness', 'evidence', 'steps'],
    'additionalProperties': false,
  },
};

/// Null when it isn't an answer in the asked form. Evidence that points at nothing is dropped.
AskAnswer? readAnswer(String text, List<AskSource> sources) {
  final Object? j;
  try {
    j = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (j is! Map) return null;
  final a = Map<String, dynamic>.from(j);
  if (a.str('title') == null || a.str('cause') == null) return null;
  final seen = <(String, int)>{};
  return AskAnswer(
    title: a.str('title')!,
    cause: a.str('cause')!,
    sureness: Sureness.values.asNameMap()[a.str('sureness')] ?? Sureness.unclear,
    evidence: [
      for (final e in a.objects('evidence').take(8))
        if (sources.where((s) => s.id == e.str('source')).firstOrNull case final s?)
          if (e.integer('line') case final n? when n > 0 && n <= s.lines.length && seen.add((s.id, n))) _evidence(s, n),
    ],
    steps: [
      for (final s in a['steps'] is List ? (a['steps'] as List).take(8) : const [])
        if ('$s'.trim().isNotEmpty) '$s'.trim(),
    ],
  );
}

Evidence _evidence(AskSource s, int line) {
  final from = (line - 7).clamp(0, s.lines.length), to = (line + 6).clamp(0, s.lines.length);
  return Evidence(s.title, line, s.lines[line - 1], route: s.route, around: s.lines.sublist(from, to), first: from + 1);
}
