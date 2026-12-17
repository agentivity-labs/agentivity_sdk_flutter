import 'package:flutter/foundation.dart';

/// Who works in an agent or a team, from the workspace that runs it: how many agents (nested teams included), and the faces
/// of the first of them, the one who leads first.
@immutable
class AgentivityFaces {
  const AgentivityFaces({this.agents = 0, this.faces = const []});

  final int agents;
  final List<AgentivityFace> faces;

  static const none = AgentivityFaces();

  /// [baseUrl] makes the portraits' addresses absolute, the platform giving them relative to itself.
  factory AgentivityFaces.fromJson(Map<String, dynamic> json, {String? baseUrl}) => AgentivityFaces(
        agents: (json['agents'] as num?)?.toInt() ?? 0,
        faces: [
          for (final f in (json['faces'] as List?) ?? const [])
            if (f is Map) AgentivityFace.fromJson(Map<String, dynamic>.from(f), baseUrl: baseUrl),
        ],
      );

  /// The face of an agent, found by its id, else by its name whatever its case; null when it is not among them.
  AgentivityFace? find({String? agentId, String? name}) {
    if (agentId != null) {
      for (final f in faces) {
        if (f.agentId == agentId) return f;
      }
    }
    final wanted = name?.trim().toLowerCase();
    if (wanted == null || wanted.isEmpty) return null;
    for (final f in faces) {
      if (f.name.toLowerCase() == wanted) return f;
    }
    return null;
  }
}

/// One agent as a person sees it: its name in the team, one line on what it does, whether it leads, and its portrait — an
/// image like any other, whose address changes when the portrait does (null when it has none: show its initials).
@immutable
class AgentivityFace {
  const AgentivityFace({required this.agentId, required this.name, this.line, this.lead = false, this.portraitUrl});

  final String agentId;
  final String name;
  final String? line;
  final bool lead;
  final String? portraitUrl;

  factory AgentivityFace.fromJson(Map<String, dynamic> json, {String? baseUrl}) {
    final portrait = json['portrait']?.toString();
    return AgentivityFace(
      agentId: json['agentId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      line: json['line']?.toString(),
      lead: json['lead'] == true,
      portraitUrl: portrait == null || portrait.isEmpty ? null : absoluteUrl(portrait, baseUrl),
    );
  }
}

/// [path] on the platform at [baseUrl]: an address given relative to the platform, made whole.
String absoluteUrl(String path, String? baseUrl) {
  if (path.startsWith('http://') || path.startsWith('https://') || baseUrl == null || baseUrl.isEmpty) return path;
  final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  return path.startsWith('/') ? '$base$path' : '$base/$path';
}
