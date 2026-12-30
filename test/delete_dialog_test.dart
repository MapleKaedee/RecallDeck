import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

void main() {
  test('deleteDialogTitle and deleteDialogBody handle singular and plural', () {
    expect(deleteDialogTitle(1), 'Delete this card?');
    expect(
      deleteDialogBody(1),
      "Its review history is deleted too. You can't undo this.",
    );
    expect(deleteDialogTitle(2), 'Delete 2 cards?');
    expect(
      deleteDialogBody(2),
      "Their review history is deleted too. You can't undo this.",
    );
    expect(deleteDialogTitle(1200), 'Delete 1,200 cards?');
  });

  testWidgets(
    '09 Delete Dialog – Selected cancels, ignores outside tap, and deletes',
    (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

      await tester.tap(find.byIcon(Icons.checklist));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('card_row_2')));
      await tester.tap(find.byKey(const Key('card_row_3')));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      expect(find.byType(DeleteCardDialog), findsOneWidget);
      expect(find.text('Delete 2 cards?'), findsOneWidget);
      expect(
        find.text("Their review history is deleted too. You can't undo this."),
        findsOneWidget,
      );

      final cancelButton = tester.widget<TextButton>(
        find.byKey(const Key('delete_dialog_cancel')),
      );
      final confirmButton = tester.widget<TextButton>(
        find.byKey(const Key('delete_dialog_confirm')),
      );
      expect(
        cancelButton.style?.foregroundColor?.resolve({}),
        const Color(0xFF1E50A2),
      );
      expect(
        confirmButton.style?.foregroundColor?.resolve({}),
        const Color(0xFFBE3119),
      );

      // Tapping outside the dialog does not dismiss it.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(DeleteCardDialog), findsOneWidget);

      // Cancel keeps selection mode and cards intact.
      await tester.tap(find.byKey(const Key('delete_dialog_cancel')));
      await tester.pumpAndSettle();

      expect(find.byType(DeleteCardDialog), findsNothing);
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('学校'), findsOneWidget);
      expect(find.text('先生'), findsOneWidget);

      // Confirm deletes selected cards and exits selection mode.
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('delete_dialog_confirm')));
      await tester.pumpAndSettle();

      expect(find.byType(DeleteCardDialog), findsNothing);
      expect(find.text('9 cards'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('学校'), findsNothing);
      expect(find.text('先生'), findsNothing);
      expect(find.text('勉強'), findsOneWidget);
    },
  );

  testWidgets('09 Delete Dialog – This card shows singular copy and deletes', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

    await tester.longPress(find.byKey(const Key('card_row_1')));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    expect(find.text('Delete this card?'), findsOneWidget);
    expect(
      find.text("Its review history is deleted too. You can't undo this."),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('delete_dialog_confirm')));
    await tester.pumpAndSettle();

    expect(find.text('10 cards'), findsOneWidget);
    expect(find.text('勉強'), findsNothing);
    expect(find.text('学校'), findsOneWidget);
  });

  testWidgets(
    'showDeleteCardDialog returns false on cancel and true on delete',
    (WidgetTester tester) async {
      bool? lastResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  lastResult = await showDeleteCardDialog(context);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete_dialog_cancel')));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete_dialog_confirm')));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
    },
  );

  testWidgets('delete action is disabled when no cards are selected', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CardBrowserPage()));

    await tester.tap(find.byIcon(Icons.checklist));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    expect(find.byType(DeleteCardDialog), findsNothing);
  });

  test('deleteDeckDialogTitle and deleteDeckDialogBody handle 0, 1, and plural cards', () {
    expect(deleteDeckDialogTitle('JLPT N5'), 'Delete "JLPT N5"?');
    expect(
      deleteDeckDialogBody(0),
      "This deck will be deleted. You can't undo this.",
    );
    expect(
      deleteDeckDialogBody(1),
      "1 card and its review history will be deleted too. You can't undo this.",
    );
    expect(
      deleteDeckDialogBody(1200),
      "1,200 cards and their review history will be deleted too. You can't undo this.",
    );
  });

  testWidgets('showDeleteDeckDialog returns false on cancel and true on delete', (
    WidgetTester tester,
  ) async {
    bool? lastResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                lastResult = await showDeleteDeckDialog(
                  context,
                  deckName: 'JLPT N5',
                  cardCount: 5,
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
    expect(find.text('Delete "JLPT N5"?'), findsOneWidget);
    expect(
      find.text(
        "5 cards and their review history will be deleted too. You can't undo this.",
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('delete_deck_dialog_cancel')));
    await tester.pumpAndSettle();
    expect(lastResult, isFalse);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_deck_dialog_confirm')));
    await tester.pumpAndSettle();
    expect(lastResult, isTrue);
  });
}
