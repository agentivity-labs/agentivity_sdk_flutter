import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('The fields read are those written {{vibeapp.<field>}}, each once whatever its case, in the order they come', () {
    final graph = {
      'nodes': [
        {'arguments': {'system_prompt': 'Client {{vibeapp.clientId}}, trip {{ vibeapp.tripId }}.'}},
        {'arguments': {'fixed_arguments': {'client': '{{vibeapp.CLIENTID}}'}}},
        {'arguments': {'text': '{{ step.output }} and {{global.key}}'}},
      ],
    };
    expect(vibeAppFieldsRead(graph), ['clientId', 'tripId']);
  });

  test('The setting goes and comes back as JSON, a demo of its type, an empty demo not sent', () {
    const field = VibeAppField(name: 'budget', type: 'number', description: 'In euros', required: false, demo: 1200);
    final json = field.toJson();
    expect(json, {'name': 'budget', 'type': 'number', 'description': 'In euros', 'required': false, 'demo': 1200});
    final back = VibeAppField.fromJson(json);
    expect((back.name, back.type, back.description, back.required, back.demo), ('budget', 'number', 'In euros', false, 1200));

    expect(const VibeAppField(name: 'clientId', demo: ' ').toJson().containsKey('demo'), isFalse);
  });

  test('A workflow says its setting only when it has one: a save without it keeps the one saved', () {
    final without = WorkflowEntity.fromJson({'id': 'w', 'name': 'W', 'nodes': [], 'connections': []});
    expect(without.vibeAppContext, isNull);
    expect(without.toJson().containsKey('vibeAppContext'), isFalse);

    final withIt = WorkflowEntity.fromJson({
      'id': 'w',
      'name': 'W',
      'nodes': [],
      'connections': [],
      'vibeAppContext': [
        {'name': 'clientId', 'demo': 'demo-client-001'},
      ],
    });
    expect(withIt.vibeAppContext!.single.demo, 'demo-client-001');
    expect(withIt.toJson()['vibeAppContext'], [
      {'name': 'clientId', 'type': 'text', 'required': true, 'demo': 'demo-client-001'},
    ]);
  });
}
