import 'package:flutter/foundation.dart';

enum SubjectKind {
  everything('whole Coolify'),
  application('app'),
  database('database'),
  service('service'),
  deployment('deployment'),
  server('server');

  const SubjectKind(this.word);
  final String word;
}

/// What a question is about.
@immutable
class AskSubject {
  const AskSubject(this.kind, this.uuid, this.name, {this.appUuid, this.failed = false});
  final SubjectKind kind;
  final String uuid, name;

  /// The chat about everything.
  static const all = AskSubject(SubjectKind.everything, 'all', 'Everything');

  /// The app of a deployment.
  final String? appUuid;
  final bool failed;

  /// The app, database or service whose logs would be read. Null for a server.
  String? get resourceUuid => switch (kind) {
    SubjectKind.server || SubjectKind.everything => null,
    SubjectKind.deployment => appUuid,
    _ => uuid,
  };

  List<String> get suggestions => switch (kind) {
    SubjectKind.deployment => [
      failed ? 'Why did this fail?' : 'Did anything go wrong in this deployment?',
      'What took the longest?',
    ],
    SubjectKind.everything => ['Is anything wrong right now?', 'What uses the most memory?', 'What changed today?'],
    SubjectKind.server => ['Why is it slow?', "What's using the memory?", 'Is the disk filling up?'],
    _ => ["What's wrong?", 'Why did it restart?', 'Are there errors in the log?'],
  };

  @override
  bool operator ==(Object other) => other is AskSubject && other.kind == kind && other.uuid == uuid;
  @override
  int get hashCode => Object.hash(kind, uuid);
}
