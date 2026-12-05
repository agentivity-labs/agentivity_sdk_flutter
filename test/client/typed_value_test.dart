import 'dart:convert';

import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// The one language of the platform, as the SDK speaks it: what the service writes reads here as the same types, writes back the
/// same way, and a value of another form is refused, never turned into the type asked (a file is not an image).
void main() {
  final id = 'a' * 32;

  // One value of every type, written as the service writes them (its references say their empty fields as null).
  final service = '''{
    "note": {"type":"text","value":"Check the ceiling\\nand the walls"},
    "budget": {"type":"number","value":1200},
    "rate": {"type":"number","value":0.1},
    "urgent": {"type":"boolean","value":true},
    "visit": {"type":"date","value":"2026-12-05"},
    "at": {"type":"datetime","value":"2026-12-05T14:30:00.0000000+01:00"},
    "room": {"type":"choice","value":"kitchen"},
    "flags": {"type":"textlist","value":["damp","crack"]},
    "photo": {"type":"imageref","value":{"id":"$id","url":null,"local_path":null,"file_name":"ceiling 2.jpg","mime_type":"image/jpeg","width":null,"height":null,"file_size_bytes":null,"desired_size":null,"cached_at":"2026-12-05T10:00:00+00:00"}},
    "photos": {"type":"imagesref","value":{"images":[{"id":"${'b' * 32}","file_name":"a.jpg"},{"id":"x","url":"https://example.com/b.png"}]}},
    "voice": {"type":"audioref","value":{"id":"${'c' * 32}","file_name":"note.m4a","duration_seconds":12.5}},
    "report": {"type":"fileref","value":{"id":"${'d' * 32}","area":"uploads","name":"report.pdf","mime_type":"application/pdf"}},
    "annexes": {"type":"filesref","value":[{"id":"${'e' * 32}","name":"a.pdf","mime_type":null},{"id":"${'f' * 32}","name":"b.docx","mime_type":null}]},
    "findings": {"type":"structured","value":{"room":"kitchen","defects":["damp",2]}},
    "table": {"type":"assetref","value":{"id":"t1","kind":"datatable"}},
    "smtp": {"type":"credentials","value":{"id":"c1"}}
  }''';

  test('every type the service writes reads as itself, and writes back so it reads the same', () {
    final values = TypedValues.fromJson(jsonDecode(service));

    expect(values.map((e) => e.value.type).toSet(), WorkflowArgumentType.values.toSet());
    expect(values.image('photo').id, id);
    expect(values.image('photo').fileName, 'ceiling 2.jpg');
    expect(values.file('report').name, 'report.pdf');
    expect(values.number('budget'), 1200);
    expect(values.number('rate'), 0.1);
    expect(values.date('visit'), const CalendarDay(2026, 12, 5));
    expect(values.dateTime('at').utc, DateTime.utc(2026, 12, 5, 13, 30));
    expect(values.images('photos'), hasLength(2));
    expect(values.files('annexes').map((f) => f.name), ['a.pdf', 'b.docx']);
    expect((values.structured('findings') as Map)['room'], 'kitchen');
    expect(values.asset('table'), const AssetReference('t1', kind: 'datatable'));

    final again = TypedValues.fromJson(jsonDecode(jsonEncode(values.toJson())));
    expect(jsonEncode(again.toJson()), jsonEncode(values.toJson()));
    expect(values.toJson()['visit'], {'type': 'date', 'value': '2026-12-05'});
    expect(values.toJson()['at'], {'type': 'datetime', 'value': '2026-12-05T14:30:00.0000000+01:00'});
  });

  test('a value of another form is refused, with why', () {
    final refused = [
      // A file written where an image is said, and an image where a file is said.
      {
        'type': 'imageref',
        'value': {'id': 'aaaa', 'area': 'uploads', 'name': 'photo.jpg'},
      },
      {
        'type': 'fileref',
        'value': {'id': 'aaaa', 'file_name': 'photo.jpg', 'local_path': 'c:/x.jpg'},
      },
      {
        'type': 'imageref',
        'value': {'mime_type': 'image/jpeg'},
      },
      {'type': 'number', 'value': '12'},
      {'type': 'text', 'value': 12},
      {'type': 'boolean', 'value': 'yes'},
      {'type': 'date', 'value': '05/12/2026'},
      {'type': 'date', 'value': '2026-02-30'},
      {'type': 'datetime', 'value': '2026-12-05T14:30:00'},
      {
        'type': 'textlist',
        'value': ['a', 1],
      },
      {'type': 'structured', 'value': '{"a":1}'},
      {'type': 'picture', 'value': 'x'},
      {'type': '1', 'value': 'x'},
      {'type': 'text'},
      {'type': 'text', 'value': 'x', 'label': 'y'},
      'just a text',
    ];
    for (final json in refused) {
      expect(() => TypedValue.fromJson(json), throwsA(isA<TypedValueException>()), reason: '$json');
    }
  });

  test('the typed reads say which value is missing, or which type it has', () {
    final values = TypedValues.of({'photo': TypedValue.file(FileRef(id: id, name: 'photo.jpg'))});

    expect(() => values.image('photo'), throwsA(predicate((e) => '$e' == "The value 'photo' is a file (FileRef), not an image (ImageRef).")));
    expect(() => values.number('budget'), throwsA(predicate((e) => '$e' == "No value 'budget' was given.")));
    expect(values.file('PHOTO').id, id);
  });

  test('a name is given once, whatever its case, and a refused value among several is named', () {
    expect(() => TypedValues.of({'photo': TypedValue.text('a'), 'Photo': TypedValue.text('b')}), throwsA(isA<TypedValueException>()));
    expect(
      () => TypedValues.fromJson({
        'note': {'type': 'text', 'value': 'a'},
        'budget': {'type': 'number', 'value': '12'},
      }),
      throwsA(predicate((e) => '$e'.startsWith("The value 'budget': "))),
    );
  });

  test('every type has the name the service writes it with', () {
    expect(
      WorkflowArgumentType.values.map((t) => t.wireName),
      containsAll([
        'text',
        'number',
        'boolean',
        'date',
        'datetime',
        'choice',
        'textlist',
        'imageref',
        'imagesref',
        'audioref',
        'fileref',
        'filesref',
        'structured',
        'assetref',
        'credentials',
      ]),
    );
  });
}
