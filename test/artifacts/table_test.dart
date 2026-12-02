import 'dart:convert';

import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The standard AG-UI `Table`: rows compared on the same typed columns, sorted by a click, grouped, opening onto a detail, and,
// with actions, a table that asks: a click answers the action and the row, then the table is answered.

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData.light(useMaterial3: true),
      home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 900, child: child))),
    );

Map<String, dynamic> _inbox({List<Map<String, dynamic>>? actions, Function? onSubmit}) => {
      'title': 'Inbox',
      'caption': 'Received today',
      'columns': [
        {'label': 'Priority', 'type': 'status'},
        {'label': 'From'},
        {'label': 'Amount', 'type': 'number'},
        {'label': 'Done', 'type': 'progress'},
        {'label': 'Link', 'type': 'link'},
      ],
      'rows': [
        {
          'id': 'm1',
          'group': 'Urgent',
          'cells': [
            {'label': 'Urgent', 'tone': 'danger'},
            'Sarah Chen',
            1200,
            40,
            {'label': 'Open', 'href': 'https://example.com/m1'},
          ],
          'detail': {'text': '**Draft reply** to Sarah'},
        },
        {
          'id': 'm2',
          'group': 'Pending',
          'cells': ['🟡 Pending', 'Marcus Webb', 35, 90, 'https://example.com/m2'],
        },
        {
          'id': 'm3',
          'group': 'Urgent',
          'cells': ['🔴 Urgent', 'Ada Byron', 7, 10, null],
        },
      ],
      if (actions != null) 'actions': actions,
      if (onSubmit != null) '__onSubmit': onSubmit,
    };

void main() {
  testWidgets('a table shows its title, columns, typed cells and how many rows it has', (tester) async {
    await tester.pumpWidget(_wrap(AgTable(props: _inbox())));
    await tester.pumpAndSettle();

    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Received today'), findsOneWidget);
    for (final label in ['Priority', 'From', 'Amount', 'Done', 'Link']) {
      expect(find.text(label), findsOneWidget);
    }
    // A status, a mark at the start of a status text: badges with their label.
    expect(find.text('Urgent'), findsWidgets);
    expect(find.text('Pending'), findsWidgets);
    expect(find.text('🟡 Pending'), findsNothing);
    // A number with its thousands, a progress in percent, a link by its label.
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('3 rows'), findsOneWidget);
  });

  testWidgets('the rows of a group are shown together under its name, in the order groups first appear', (tester) async {
    await tester.pumpWidget(_wrap(AgTable(props: _inbox())));
    await tester.pumpAndSettle();

    expect(find.text('Urgent · 2'), findsOneWidget);
    expect(find.text('Pending · 1'), findsOneWidget);
    final urgent = tester.getTopLeft(find.text('Urgent · 2')).dy;
    final pending = tester.getTopLeft(find.text('Pending · 1')).dy;
    final ada = tester.getTopLeft(find.text('Ada Byron')).dy;
    expect(urgent < ada && ada < pending, isTrue, reason: 'Ada (Urgent) is shown with Sarah, before the Pending group');
  });

  testWidgets('a click on a column sorts the rows by it, and a second click the other way', (tester) async {
    await tester.pumpWidget(_wrap(AgTable(props: {..._inbox(), 'rows': [for (final r in _inbox()['rows'] as List) {...r as Map<String, dynamic>, 'group': null}]})));
    await tester.pumpAndSettle();
    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    await tester.tap(find.byKey(const ValueKey('ag-table-header-2')));
    await tester.pumpAndSettle();
    expect(top('7') < top('35') && top('35') < top('1,200'), isTrue);

    await tester.tap(find.byKey(const ValueKey('ag-table-header-2')));
    await tester.pumpAndSettle();
    expect(top('1,200') < top('35') && top('35') < top('7'), isTrue);
  });

  testWidgets('a row opens onto its detail when it is clicked', (tester) async {
    await tester.pumpWidget(_wrap(AgTable(props: _inbox())));
    await tester.pumpAndSettle();
    expect(find.textContaining('to Sarah'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ag-table-row-m1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('to Sarah'), findsOneWidget);
  });

  testWidgets('a cell may hold a widget that only shows, never one that asks', (tester) async {
    await tester.pumpWidget(_wrap(const AgTable(props: {
      'title': 'Checks',
      'columns': [
        {'label': 'Item'},
        {'label': 'Outcome'},
      ],
      'rows': [
        {
          'cells': [
            'Backup',
            {'widget': {'type': 'StatusCard', 'props': {'title': 'Backup', 'status': 'success', 'message': 'All files saved'}}},
          ],
        },
        {
          'cells': [
            'Approval',
            {'widget': {'type': 'ConfirmCard', 'props': {'title': 'Approve?', 'message': 'Approve it?'}}},
          ],
        },
      ],
    })));
    await tester.pumpAndSettle();

    expect(find.text('All files saved'), findsOneWidget);
    expect(find.text('Approve it?'), findsNothing);
    expect(find.text('ConfirmCard'), findsOneWidget);
  });

  testWidgets('with actions, a click answers the action and the row, then the table is answered', (tester) async {
    final answers = <String>[];
    await tester.pumpWidget(_wrap(AgTable(props: _inbox(actions: [{'id': 'reply', 'label': 'Reply', 'tone': 'primary'}], onSubmit: (String answer) => answers.add(answer)))));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ag-table-action-reply-m2')));
    await tester.pumpAndSettle();
    expect(answers, hasLength(1));
    expect(jsonDecode(answers.single), {'action': 'reply', 'row': 'm2', 'label': 'Reply'});

    // Answered: the other buttons do nothing any more.
    await tester.tap(find.byKey(const ValueKey('ag-table-action-reply-m1')));
    await tester.pumpAndSettle();
    expect(answers, hasLength(1));
    expect(find.text('✓ Reply'), findsOneWidget);
  });

  testWidgets('short of room, the buttons of a row are under it, in sight without scrolling sideways', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 420, child: AgTable(props: _inbox(actions: [{'id': 'reply', 'label': 'Reply', 'tone': 'primary'}], onSubmit: (String _) {}))))),
    ));
    await tester.pumpAndSettle();

    final button = tester.getRect(find.byKey(const ValueKey('ag-table-action-reply-m1')));
    final row = tester.getRect(find.text('Sarah Chen'));
    expect(button.right <= 420, isTrue, reason: 'the button is in the visible width');
    expect(button.top > row.top, isTrue, reason: 'the button is under the cells of its row');
  });

  test('a table only shows, unless it has actions: then it asks', () {
    final registry = AgArtifactsBundle.registry();
    expect(registry.isDisplay('Table', _inbox()), isTrue);
    expect(registry.isDisplay('Table', _inbox(actions: [{'id': 'reply', 'label': 'Reply'}])), isFalse);
    final rowAction = _inbox();
    (rowAction['rows'] as List).first['actions'] = [{'id': 'archive', 'label': 'Archive'}];
    expect(registry.isDisplay('Table', rowAction), isFalse);
    // Other widgets are as they were.
    expect(registry.isDisplay('KeyValue', const {}), isTrue);
    expect(registry.isDisplay('ConfirmCard', const {}), isFalse);
  });
}
