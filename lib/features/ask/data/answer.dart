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

/// One bar or number in an answer.
@immutable
class Figure {
  const Figure(this.label, this.value, this.share);
  final String label, value;

  /// Out of 100, or null when it is no part of anything.
  final int? share;
}

/// Info is for an answer that explains no problem.
enum Sureness { sure, likely, unclear, info }

@immutable
class AskAnswer {
  const AskAnswer({
    required this.title,
    required this.cause,
    this.sureness = Sureness.likely,
    this.evidence = const [],
    this.steps = const [],
    this.figures = const [],
    this.links = const [],
    this.next = const [],
  });

  AskAnswer.fromJson(Json j)
    : this(
        title: j.str('title') ?? 'Answer',
        cause: j.str('cause') ?? '',
        sureness: Sureness.values.asNameMap()[j.str('sureness')] ?? Sureness.unclear,
        evidence: [for (final e in j.objects('evidence')) Evidence.fromJson(e)],
        steps: [for (final s in j['steps'] is List ? j['steps'] as List : const []) '$s'],
        figures: _figures(j),
        links: [for (final l in j.objects('links')) AskLink(l.str('name') ?? '', l.str('route') ?? '/')],
      );

  final String title, cause;
  final Sureness sureness;
  final List<Evidence> evidence;
  final List<String> steps;
  final List<Figure> figures;
  final List<AskLink> links;

  /// What could be asked next.
  final List<String> next;

  Json toJson() => {
    'title': title,
    'cause': cause,
    'sureness': sureness.name,
    'evidence': [for (final e in evidence) e.toJson()],
    'steps': steps,
    'figures': [
      for (final f in figures) {'label': f.label, 'value': f.value, 'share': f.share ?? -1},
    ],
    'links': [
      for (final l in links) {'name': l.name, 'route': l.route},
    ],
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
        'enum': ['sure', 'likely', 'unclear', 'info'],
        'description': 'info when the question is not about a problem',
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
      'figures': {
        'type': 'array',
        'description': 'Up to eight numbers worth seeing as bars, such as memory per app. Otherwise empty.',
        'items': {
          'type': 'object',
          'properties': {
            'label': {'type': 'string'},
            'value': {'type': 'string', 'description': 'Such as 1.2 GB'},
            'share': {'type': 'integer', 'description': '0 to 100, or -1 when it is no part of a whole'},
          },
          'required': ['label', 'value', 'share'],
          'additionalProperties': false,
        },
      },
      'links': {
        'type': 'array',
        'description': 'The uuids of up to three apps, databases, services or servers that the answer is about.',
        'items': {'type': 'string'},
      },
      'next': {
        'type': 'array',
        'description': 'Up to three short questions that the owner may want to ask next, in their words.',
        'items': {'type': 'string'},
      },
    },
    'required': ['title', 'cause', 'sureness', 'evidence', 'steps', 'figures', 'links', 'next'],
    'additionalProperties': false,
  },
};

/// Null when it isn't an answer in the asked form. Evidence that points at nothing is dropped.
List<Figure> _figures(Json j) => [
  for (final f in j.objects('figures').take(8))
    if (f.str('label') != null)
      Figure(f.str('label')!, f.str('value') ?? '', switch (f.integer('share')) {
        final int s when s >= 0 && s <= 100 => s,
        _ => null,
      }),
];

AskAnswer? readAnswer(String text, List<AskSource> sources, {AskLink? Function(String uuid)? link}) {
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
    figures: _figures(a),
    links: [for (final u in a['links'] is List ? (a['links'] as List).take(3) : const []) ?link?.call('$u')],
    next: [
      for (final n in a['next'] is List ? (a['next'] as List).take(3) : const [])
        if ('$n'.trim().isNotEmpty && '$n'.length <= 120) '$n'.trim(),
    ],
  );
}

Evidence _evidence(AskSource s, int line) {
  final from = (line - 7).clamp(0, s.lines.length), to = (line + 6).clamp(0, s.lines.length);
  return Evidence(s.title, line, s.lines[line - 1], route: s.route, around: s.lines.sublist(from, to), first: from + 1);
}
