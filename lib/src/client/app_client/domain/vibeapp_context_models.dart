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
