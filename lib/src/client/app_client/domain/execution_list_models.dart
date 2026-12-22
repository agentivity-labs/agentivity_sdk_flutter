import 'typed_value.dart';

/// Who started an execution: a person of the workspace, a key, or a user of a key ([appUser], then `keyId` and `userId` say which).
enum ExecutionStarterKind { person, key, appUser }

/// One execution of a list (`GET /api/v1/executions`): what runs, its state, who started it, and what it waits on.
class ExecutionListItem {
  const ExecutionListItem({
    required this.executionId,
    required this.state,
    this.entityId,
    this.entityName,
    this.entityKind,
    this.createdAt,
    this.updatedAt,
    this.spaceId,
    this.origin,
    this.startedBy,
    this.startedById,
    this.startedByKind,
    this.keyId,
    this.userId,
    this.participation,
    this.runId,
    this.channels = const {},
    this.subject,
    this.question,
    this.questions = 0,
    this.error,
    this.vibeApp,
  });

  final String executionId;
  final String state;
  final String? entityId;

  /// The name of what runs, as it is now; null once it is deleted.
  final String? entityName;
  final String? entityKind;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? spaceId;

  /// What started it when no one did (a schedule: `schedule:<id>`).
  final String? origin;

  /// The name of who started it.
  final String? startedBy;
  final String? startedById;
  final ExecutionStarterKind? startedByKind;

  /// The key a user of a key started it through.
  final String? keyId;

  /// The id in the app of the user of a key who started it, as the app gave it.
  final String? userId;

  /// `started` (the caller's), `reply` or `read` (shared with them); null when seen with the right to see others'.
  final String? participation;

  /// Its run now.
  final String? runId;

  /// Its conversations, by channel (`chat` → its thread id): where a message is posted into it.
  final Map<String, String> channels;

  /// What it is about, from what started it.
  final String? subject;

  /// The latest question it waits on, and how many it waits on.
  final String? question;
  final int questions;

  /// Why it failed.
  final String? error;

  /// The fields its application gave it (its VibeApp Context), with their types: what it works on (a client), found back without
  /// writing it in a message.
  final TypedValues? vibeApp;

  factory ExecutionListItem.fromJson(Map<String, dynamic> json) {
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    DateTime? instant(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final rawChannels = json['channels'];
    final kind = text(json['startedByKind']);
    return ExecutionListItem(
      executionId: (json['executionId'] ?? '').toString().trim(),
      state: (json['state'] ?? '').toString().trim(),
      entityId: text(json['entityId']),
      entityName: text(json['entityName']),
      entityKind: text(json['entityKind']),
      createdAt: instant(json['createdAt']),
      updatedAt: instant(json['updatedAt']),
      spaceId: text(json['spaceId']),
      origin: text(json['origin']),
      startedBy: text(json['startedBy']),
      startedById: text(json['startedById']),
      startedByKind: ExecutionStarterKind.values.where((k) => k.name == kind).firstOrNull,
      keyId: text(json['keyId']),
      userId: text(json['userId']),
      participation: text(json['participation']),
      runId: text(json['runId']),
      channels:
          rawChannels is Map
              ? {
                for (final e in rawChannels.entries)
                  if (e.value is String) e.key.toString(): e.value as String,
              }
              : const {},
      subject: text(json['subject']),
      question: text(json['question']),
      questions: json['questions'] is num ? (json['questions'] as num).toInt() : 0,
      error: text(json['error']),
      vibeApp: _vibeAppOf(json['vibeApp']),
    );
  }
}

// The fields given, when they read as named values; none otherwise.
TypedValues? _vibeAppOf(Object? json) {
  if (json is! Map) return null;
  try {
    return TypedValues.fromJson(json);
  } on Object {
    return null;
  }
}

/// A page of executions, newest first: [total] counts all those the filters keep.
class ExecutionPage {
  const ExecutionPage({required this.executions, required this.total, this.skip = 0, this.take});

  final List<ExecutionListItem> executions;
  final int total;
  final int skip;
  final int? take;

  factory ExecutionPage.fromJson(Map<String, dynamic> json) {
    final items = (json['executions'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => ExecutionListItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    return ExecutionPage(
      executions: items,
      total: json['total'] is num ? (json['total'] as num).toInt() : items.length,
      skip: json['skip'] is num ? (json['skip'] as num).toInt() : 0,
      take: json['take'] is num ? (json['take'] as num).toInt() : null,
    );
  }
}
