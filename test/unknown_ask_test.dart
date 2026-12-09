import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A question asked with a custom widget this app does not have, and no options in it, still shows: what it says, and a field to
/// answer (found on a real run: a "TripCover" drew nothing and the run waited for an answer nobody could give).
void main() {
  Future<void> show(WidgetTester tester, Widget widget) => tester.pumpWidget(MaterialApp(home: Scaffold(body: widget)));

  Map<String, dynamic> cover(void Function(String) onSubmit) => {
    'destination': 'Lisbon',
    'startDate': '2026-03-12',
    'travelers': 2,
    'coverImageQuery': 'Lisbon Alfama sunset',
    '__onSubmit': onSubmit,
  };

  testWidgets('what the widget says shows, its picture query aside', (tester) async {
    await show(tester, AgUnknownAsk(type: 'TripCover', props: cover((_) {})));

    expect(find.text('Trip cover'), findsOneWidget);
    expect(find.textContaining('Lisbon', findRichText: true), findsOneWidget);
    expect(find.textContaining('Alfama', findRichText: true), findsNothing);
    expect(find.text('Waiting for your answer'), findsOneWidget);
  });

  testWidgets('the answer written is sent once', (tester) async {
    final answers = <String>[];
    await show(tester, AgUnknownAsk(type: 'TripCover', props: cover(answers.add)));

    await tester.enterText(find.byKey(const ValueKey('unknown-ask-answer')), 'Yes, go ahead');
    await tester.tap(find.byKey(const ValueKey('unknown-ask-send')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('unknown-ask-send')));

    expect(answers, ['Yes, go ahead']);
  });

  test('a type reads as words', () {
    expect(AgUnknownAsk.titleOf('TripCover'), 'Trip cover');
    expect(AgUnknownAsk.titleOf('hotel_pick'), 'Hotel pick');
  });
}
