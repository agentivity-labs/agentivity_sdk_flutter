import 'dart:convert';

import 'package:flutter/foundation.dart';

/// The VibeApp Context of an agent, a team or a workflow: the fields the application that runs it gives it, beside its
/// messages and never in them (a client id, a dossier number). A field is one because a step, a prompt or a tool of it, or of
/// what it calls, reads it as `{{vibeapp.<field>}}`; its setting « VibeApp Context » says its type, whether it is needed and
/// what it is. GET /api/v1/vibeapp-context/{entityId}.
@immutable
class VibeAppContext {
  const VibeAppContext({this.fields = const [], this.unused = const []});

  /// The fields it reads, each once.
  final List<VibeAppContextField> fields;

  /// What its setting says of fields read nowhere (given, they are refused).
  final List<VibeAppContextField> unused;

  static const none = VibeAppContext();

  factory VibeAppContext.fromJson(Map<String, dynamic> json) => VibeAppContext(
        fields: _fields(json['fields']),
        unused: _fields(json['unused']),
      );

  static List<VibeAppContextField> _fields(Object? json) => [
        for (final f in (json as List?) ?? const [])
          if (f is Map) VibeAppContextField.fromJson(Map<String, dynamic>.from(f)),
      ];

  /// The field named [name] whatever its case, or null.
  VibeAppContextField? find(String name) {
    final lower = name.toLowerCase();
    for (final f in fields) {
      if (f.name.toLowerCase() == lower) return f;
    }
    return null;
  }
}

/// A field of a VibeApp Context.
@immutable
class VibeAppContextField {
  const VibeAppContextField({required this.name, this.type = 'text', this.required = true, this.description, this.demo, this.readBy = const []});

  final String name;

  /// Its type, as the types of the values are written (`text`, `number`, `boolean`, `imageRef`…).
  final String type;

  /// Whether what reads it stops without it (the default) or reads it as nothing.
  final bool required;
  final String? description;

  /// The value given when it is tried without its application (a template tried in the Studio, in the Desk).
  final Object? demo;

  /// The agents, teams and workflows that read it.
  final List<VibeAppReader> readBy;

  factory VibeAppContextField.fromJson(Map<String, dynamic> json) => VibeAppContextField(
        name: json['name']?.toString() ?? '',
        type: json['type']?.toString() ?? 'text',
        required: json['required'] as bool? ?? true,
        description: json['description']?.toString(),
        demo: json['demo'],
        readBy: [
          for (final r in (json['readBy'] as List?) ?? const [])
            if (r is Map) VibeAppReader(id: r['id']?.toString() ?? '', name: r['name']?.toString() ?? '', kind: r['kind']?.toString() ?? ''),
        ],
      );
}

/// An agent, a team or a workflow that reads a field.
@immutable
class VibeAppReader {
  const VibeAppReader({required this.id, required this.name, required this.kind});

  final String id;
  final String name;

  /// `agent`, `team` or `workflow`.
  final String kind;
}

/// What the setting « VibeApp Context » of an agent, a team or a workflow says of one field its application gives it: its type,
/// what it is, whether it is needed, and the value it is tried with without the application (in the Studio, in the Desk). The
/// fields themselves are those it reads as `{{vibeapp.<field>}}`: the setting only completes them.
@immutable
class VibeAppField {
  const VibeAppField({required this.name, this.type = 'text', this.description, this.required = true, this.demo});

  final String name;

  /// Its type, as the types of the values are written (`text`, `number`, `boolean`…).
  final String type;
  final String? description;

  /// Whether what reads it stops without it (the default) or reads it as nothing.
  final bool required;

  /// The value it is tried with without its application: plainly an example (`demo-client-001`), never real data.
  final Object? demo;

  factory VibeAppField.fromJson(Map<String, dynamic> json) => VibeAppField(
        name: json['name']?.toString() ?? '',
        type: json['type']?.toString() ?? 'text',
        description: json['description']?.toString(),
        required: json['required'] as bool? ?? true,
        demo: json['demo'],
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type,
        if (description != null && description!.trim().isNotEmpty) 'description': description!.trim(),
        'required': required,
        if (demo != null && !(demo is String && (demo as String).trim().isEmpty)) 'demo': demo,
      };

  VibeAppField copyWith({String? type, Object? description = _keep, bool? required, Object? demo = _keep}) => VibeAppField(
        name: name,
        type: type ?? this.type,
        description: identical(description, _keep) ? this.description : description as String?,
        required: required ?? this.required,
        demo: identical(demo, _keep) ? this.demo : demo,
      );

  /// The setting as JSON gives it: null when it does not say it (a save that does not say it keeps the one saved).
  static List<VibeAppField>? listFromJson(Object? json) => json is List
      ? [
          for (final f in json)
            if (f is Map) VibeAppField.fromJson(Map<String, dynamic>.from(f)),
        ]
      : null;
}

const Object _keep = Object();

/// The fields of the VibeApp Context a piece of JSON reads (`{{vibeapp.<field>}}` anywhere in it), in the order they come.
List<String> vibeAppFieldsRead(Object? json) {
  final seen = <String>{};
  final names = <String>[];
  for (final match in RegExp(r'\{\{\s*vibeapp\.([A-Za-z_][A-Za-z0-9_]*)', caseSensitive: false).allMatches(jsonEncode(json))) {
    final name = match.group(1)!;
    if (seen.add(name.toLowerCase())) names.add(name);
  }
  return names;
}
