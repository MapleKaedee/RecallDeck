import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

void main() {
  test('cardInfoSummary formats all due statuses and pluralization', () {
    expect(
      cardInfoSummary(demoBrowserCards.first),
      'Due today · reviewed 14 times',
    );
    expect(
      cardInfoSummary(demoBrowserCards.first.copyWith(reviewCount: 1)),
      'Due today · reviewed 1 time',
    );
    expect(
      cardInfoSummary(
        const BrowserCard(
          id: 'n1',
          term: '水',
          reading: 'みず',
          meaning: 'water',
          dueLabel: 'New',
          dueStatus: CardDueStatus.newCard,
          deckName: 'JLPT N5 Vocabulary',
          reviewCount: 0,
        ),
      ),
      'New card · reviewed 0 times',
    );
    expect(cardInfoSummary(demoBrowserCards[4]), 'Learning · reviewed 2 times');
    expect(
      cardInfoSummary(demoBrowserCards[1]),
      'Due in 3 d · reviewed 6 times',
    );
  });

  testWidgets('10 New Card validates required fields and saves new card', (
    WidgetTester tester,
  ) async {
    CardEditorResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await Navigator.of(context).push<CardEditorResult>(
                  MaterialPageRoute(
                    builder: (context) => const CardEditorPage(),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('New card'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.byKey(const Key('card_editor_delete')), findsNothing);
    expect(find.text('JLPT N5 Vocabulary'), findsOneWidget);
    expect(find.text('Term'), findsOneWidget);
    expect(find.text('Japanese word'), findsOneWidget);
    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Kana reading'), findsOneWidget);
    expect(find.text('Meaning'), findsOneWidget);
    expect(find.text('English meaning'), findsOneWidget);
    expect(find.text('Example (optional)'), findsOneWidget);
    expect(find.text('Sentence using this word'), findsOneWidget);
    expect(find.text('Translation (optional)'), findsOneWidget);
    expect(find.text('English translation'), findsOneWidget);
    expect(find.textContaining('reviewed'), findsNothing);

    await tester.tap(find.byKey(const Key('card_editor_save')));
    await tester.pump();
    expect(find.text('Required'), findsNWidgets(3));
    expect(find.byType(CardEditorPage), findsOneWidget);

    await tester.enterText(find.byKey(const Key('card_field_term')), '水');
    await tester.enterText(find.byKey(const Key('card_field_reading')), 'みず');
    await tester.enterText(
      find.byKey(const Key('card_field_meaning')),
      'water',
    );
    await tester.tap(find.byKey(const Key('card_editor_save')));
    await tester.pumpAndSettle();

    expect(result, isA<CardEditorSaved>());
    final saved = (result! as CardEditorSaved).card;
    expect(saved.term, '水');
    expect(saved.reading, 'みず');
    expect(saved.meaning, 'water');
    expect(saved.dueStatus, CardDueStatus.newCard);
    expect(saved.dueLabel, 'New');
    expect(saved.deckName, 'JLPT N5 Vocabulary');
  });

  testWidgets('CardBrowserPage FAB creates and prepends new card', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('card_field_term')), '水');
    await tester.enterText(find.byKey(const Key('card_field_reading')), 'みず');
    await tester.enterText(
      find.byKey(const Key('card_field_meaning')),
      'water',
    );
    await tester.tap(find.byKey(const Key('card_editor_save')));
    await tester.pumpAndSettle();

    expect(find.text('12 cards'), findsOneWidget);
    expect(find.text('水'), findsOneWidget);
    expect(find.text('みず'), findsOneWidget);
    expect(find.text('water'), findsOneWidget);
    expect(find.text('New'), findsWidgets);
    expect(
      tester.getTopLeft(find.text('水')).dy,
      lessThan(tester.getTopLeft(find.text('勉強')).dy),
    );
  });

  testWidgets('11 Edit Card pre-fills card details and updates card on save', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

    await tester.tap(find.byKey(const Key('card_row_1')));
    await tester.pumpAndSettle();

    expect(find.text('Edit card'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byKey(const Key('card_editor_delete')), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('勉強'), findsOneWidget);
    expect(find.text('べんきょう'), findsOneWidget);
    expect(find.text('study; learning'), findsOneWidget);
    expect(find.text('毎日、日本語を勉強します。'), findsOneWidget);
    expect(find.text('I study Japanese every day.'), findsOneWidget);
    expect(find.text('Due today · reviewed 14 times'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('card_field_meaning')),
      'studying; learning',
    );
    await tester.tap(find.byKey(const Key('card_editor_save')));
    await tester.pumpAndSettle();

    expect(find.text('11 cards'), findsOneWidget);
    expect(find.text('studying; learning'), findsOneWidget);
  });

  testWidgets('11 Edit Card delete confirms via Delete this card dialog', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

    await tester.tap(find.byKey(const Key('card_row_1')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('card_editor_delete')));
    await tester.pumpAndSettle();

    expect(find.text('Delete this card?'), findsOneWidget);
    expect(
      find.text("Its review history is deleted too. You can't undo this."),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('delete_dialog_cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(CardEditorPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('card_editor_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_dialog_confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(CardBrowserPage), findsOneWidget);
    expect(find.text('10 cards'), findsOneWidget);
    expect(find.text('勉強'), findsNothing);
    expect(find.text('学校'), findsOneWidget);
  });

  testWidgets('HomePage FAB opens New card and persists to Card Browser', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const RecallDeckApp());

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('New card'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('card_field_term')), '犬');
    await tester.enterText(find.byKey(const Key('card_field_reading')), 'いぬ');
    await tester.enterText(find.byKey(const Key('card_field_meaning')), 'dog');
    await tester.tap(find.byKey(const Key('card_editor_save')));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
    await tester.pumpAndSettle();

    expect(find.text('12 cards'), findsOneWidget);
    expect(find.text('犬'), findsOneWidget);
    expect(find.text('いぬ'), findsOneWidget);
    expect(find.text('dog'), findsOneWidget);
  });
}
