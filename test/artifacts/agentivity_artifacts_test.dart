import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ── helpers ──────────────────────────────────────────────────────────────────

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData.light(useMaterial3: true),
      home: Scaffold(
        body: SingleChildScrollView(child: child),
      ),
    );

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('AgArtifactCard', () {
    testWidgets('renders title and type badge', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactCard(
          title: 'My Card',
          type: 'Test',
          child: Text('content'),
        ),
      ));
      expect(find.text('My Card'), findsOneWidget);
      expect(find.text('Test'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
    });

    // Found in the chat: an image's caption as the card's title ran past its right edge.
    testWidgets('a long title stays inside a narrow card', (tester) async {
      await tester.pumpWidget(_wrap(
        const SizedBox(
          width: 240,
          child: AgArtifactCard(
            title: 'Warm illustration of a cafe owner roasting coffee beans in a small roaster at the back of the shop',
            child: Text('content'),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    });
  });

  group('AgArtifactViewer', () {
    testWidgets('unknown type shows error widget', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'DoesNotExist',
          props: {},
        ),
      ));
      expect(find.textContaining('Unknown artifact type: DoesNotExist'),
          findsOneWidget);
    });

    testWidgets('routes BarChart', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'BarChart',
          props: {
            'title': 'Revenue',
            'labels': ['Q1', 'Q2'],
            'datasets': [
              {
                'label': '2024',
                'data': <num>[100, 200],
              },
            ],
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Revenue'), findsOneWidget);
    });

    testWidgets('routes LineChart', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'LineChart',
          props: {
            'title': 'Growth',
            'labels': ['Jan', 'Feb'],
            'datasets': [
              {
                'label': 'Users',
                'data': <num>[100, 200],
              },
            ],
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Growth'), findsOneWidget);
    });

    testWidgets('routes MetricCard', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'MetricCard',
          props: {'title': 'ARR', 'value': '€ 1.2M', 'trend': 'up'},
        ),
      ));
      await tester.pump();
      expect(find.text('ARR'), findsOneWidget);
      expect(find.text('€ 1.2M'), findsOneWidget);
    });

    testWidgets('routes KeyValue', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'KeyValue',
          props: {
            'title': 'Order',
            'items': [
              {'key': 'Status', 'value': 'Shipped'},
            ],
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Order'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Shipped'), findsOneWidget);
    });

    testWidgets('routes CodeBlock', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'CodeBlock',
          props: {
            'title': 'Hello',
            'language': 'dart',
            'code': 'void main() {}',
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Hello'), findsOneWidget);
    });

    testWidgets('routes JsonViewer', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'JsonViewer',
          props: {
            'title': 'Response',
            'data': {'status': 'ok', 'count': 3},
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Response'), findsOneWidget);
    });

    testWidgets('routes StatusCard success', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'StatusCard',
          props: {
            'title': 'Done',
            'status': 'success',
            'message': 'All good',
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('All good'), findsOneWidget);
    });

    testWidgets('routes Timeline', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'Timeline',
          props: {
            'title': 'Pipeline',
            'events': [
              {'label': 'Build', 'status': 'success', 'time': '09:00'},
            ],
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Pipeline'), findsOneWidget);
      expect(find.text('Build'), findsOneWidget);
    });

    testWidgets('routes Svg', (tester) async {
      await tester.pumpWidget(_wrap(
        const AgArtifactViewer(
          type: 'Svg',
          props: {
            'title': 'Icon',
            'svg':
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
                    '<circle cx="5" cy="5" r="5"/></svg>',
          },
        ),
      ));
      await tester.pump();
      expect(find.text('Icon'), findsOneWidget);
    });
  });

  group('buildArtifactsRegistry', () {
    test('contains all expected type keys', () {
      final reg = buildArtifactsRegistry();
      const expected = [
        'BarChart',
        'LineChart',
        'PieChart',
        'AreaChart',
        'MetricCard',
        'StatGrid',
        'KeyValue',
        'CodeBlock',
        'JsonViewer',
        'StatusCard',
        'Timeline',
        'Latex',
        'Svg',
      ];
      for (final key in expected) {
        expect(reg.containsKey(key), isTrue, reason: 'Missing key: $key');
      }
    });

    testWidgets('registry builder returns a widget', (tester) async {
      final reg = buildArtifactsRegistry();
      await tester.pumpWidget(_wrap(
        Builder(
          builder: (context) => reg['BarChart']!(
            context,
            {
              'title': 'Test',
              'labels': ['A'],
              'datasets': [
                {'data': <num>[1]},
              ],
            },
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('Test'), findsOneWidget);
    });
  });

  // Confirmed in production: AgQuestionForm/AgChoiceCard used to wrap their
  // own content in IgnorePointer+Opacity(0.5) the instant they were
  // submitted — stacked on top of the chat panel's OWN disabled-dimming
  // wrapper (_MessageBubble._dimIfDisabled) once the parent caught up, the
  // combined opacity rendered the just-typed/just-picked answer at ~10%,
  // indistinguishable from "the text got erased". These widgets must not
  // apply any Opacity/IgnorePointer of their own — dimming is owned
  // entirely by whatever renders them (the chat panel).
  group('AgQuestionForm', () {
    testWidgets('typed answer stays fully opaque and visible after submit', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'title': 'Quick check',
            'questions': [
              {'id': 'q1', 'label': 'Your name?'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      await tester.enterText(find.byType(TextField), 'Ada');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, '• Your name? → Ada');
      expect(find.text('Ada'), findsOneWidget);
      // No artificially-dimmed ancestor left behind by this widget itself —
      // Material's own internal IgnorePointer usage (TextField, FilledButton)
      // is unrelated and expected, so only opacity < 1.0 is checked.
      expect(find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1.0), findsNothing);
    });

    testWidgets('a choice question offers its options as buttons, and reports the one picked', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'platform', 'label': 'Platform', 'type': 'choice', 'options': ['LinkedIn', 'Instagram', 'X']},
              {'id': 'idea', 'label': 'Post idea', 'type': 'multiline'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      expect(find.widgetWithText(OutlinedButton, 'Instagram'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Instagram'));
      await tester.enterText(find.byType(TextField), 'Batch roasting\nonce a week');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, '• Platform → Instagram\n• Post idea → Batch roasting\nonce a week');
    });

    testWidgets('a date question opens the calendar of Agentivity instead of a text field, and reports the ISO date', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'start', 'label': 'Departure date', 'type': 'date'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      // No plain text entry — tapping the field opens the calendar; a shortcut chooses today.
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byType(AgCalendar), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, matches(RegExp(r'^• Departure date → \d{4}-\d{2}-\d{2}$')));
    });

    testWidgets('a host that takes values is given each answer with the type its question asks', (tester) async {
      TypedValues? values;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'platform', 'label': 'Platform', 'type': 'choice', 'options': ['LinkedIn', 'X']},
              {'id': 'idea', 'label': 'Post idea', 'type': 'multiline'},
            ],
            '__onSubmit': (String value, [TypedValues? given]) => values = given,
          },
        ),
      ));

      await tester.tap(find.widgetWithText(OutlinedButton, 'X'));
      await tester.enterText(find.byType(TextField), 'Batch roasting');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(values!.choice('platform'), 'X');
      expect(values!.text('idea'), 'Batch roasting');
      expect(() => values!.number('platform'), throwsA(isA<TypedValueException>()));
    });

    testWidgets('a number question only accepts digits', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'travelers', 'label': 'Travelers', 'type': 'number'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      await tester.enterText(find.byType(TextField), '2abc');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, '• Travelers → 2');
    });

    testWidgets('a question that can be left blank says Optional, in English', (tester) async {
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'notes', 'label': 'Anything else?', 'required': false},
            ],
            '__onSubmit': (String _) {},
          },
        ),
      ));

      expect(find.text('Optional'), findsOneWidget);
    });

    testWidgets('a boolean question is two Yes/No buttons, no text field at all', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'car', 'label': 'Need a rental car?', 'type': 'boolean'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('No'));
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, '• Need a rental car? → No');
    });

    testWidgets('an unknown type falls back to text, so a client ahead of an older SDK never breaks', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgQuestionForm(
          props: {
            'questions': [
              {'id': 'x', 'label': 'X', 'type': 'currency'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      await tester.enterText(find.byType(TextField), 'EUR');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, '• X → EUR');
    });
  });

  group('AgChoiceCard', () {
    testWidgets('selected option stays fully opaque and visible after submit', (tester) async {
      String? submitted;
      await tester.pumpWidget(_wrap(
        AgChoiceCard(
          props: {
            'title': 'Pick one',
            'options': [
              {'id': 'a', 'label': 'Option A'},
            ],
            '__onSubmit': (String value) => submitted = value,
          },
        ),
      ));

      await tester.tap(find.text('Option A'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pump();

      expect(submitted, 'Choice: Option A');
      expect(find.text('Option A'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1.0), findsNothing);
    });
  });
}
