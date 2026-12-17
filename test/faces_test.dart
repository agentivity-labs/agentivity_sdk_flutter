import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final faces = AgentivityFaces.fromJson({
    'agents': 3,
    'faces': [
      {'agentId': 'a1', 'name': 'Leo', 'line': 'Compares the quotes', 'lead': true, 'portrait': '/api/v1/portraits/a1/abc'},
      {'agentId': 'a2', 'name': 'Noah', 'line': null, 'lead': false, 'portrait': null},
    ],
  }, baseUrl: 'https://work.example.test/');

  test('the faces of a team, their portraits made whole on the platform', () {
    expect(faces.agents, 3);
    expect(faces.faces.first.lead, isTrue);
    expect(faces.faces.first.portraitUrl, 'https://work.example.test/api/v1/portraits/a1/abc');
    expect(faces.faces.last.portraitUrl, isNull);
  });

  test('a chat finds who speaks by their id, else by their name; one without a portrait keeps what the app gives', () {
    final resolve = faceAvatarResolver(faces, fallback: (m) => const AgUiMemberAvatar(emoji: '*'));
    expect(resolve(const AgUiChatMember(memberEntityId: 'a1'))?.imageUrl, 'https://work.example.test/api/v1/portraits/a1/abc');
    expect(resolve(const AgUiChatMember(displayName: 'leo'))?.imageUrl, 'https://work.example.test/api/v1/portraits/a1/abc');
    expect(resolve(const AgUiChatMember(displayName: 'Noah'))?.emoji, '*');
    expect(faceAvatarResolver(null)(const AgUiChatMember(displayName: 'Leo')), isNull);
  });
}
