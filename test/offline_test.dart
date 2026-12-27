import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

void main() {
  test('homeDueSubtitle handles 0, singular, plural, and thousands', () {
    expect(homeDueSubtitle(0), 'All caught up');
    expect(homeDueSubtitle(1), '1 card due (1 min)');
    expect(homeDueSubtitle(100), '100 cards due (14 min)');
    expect(homeDueSubtitle(1400), '1,400 cards due (200 min)');
  });

  testWidgets('01 Deck List toggles to 02 Deck List – Offline and back', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const RecallDeckApp());

    expect(find.text('100 cards due (14 min)'), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byKey(const Key('offline_notice_banner')), findsNothing);

    await tester.tap(find.byKey(const Key('home_sync_button')));
    await tester.pump();

    final banner = tester.widget<Container>(
      find.byKey(const Key('offline_notice_banner')),
    );
    expect(banner.color, const Color(0xFFECE9E0));
    expect(
      find.text(
        "You're offline. Reviews are saved on this device and sync when you "
        'reconnect.',
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.cloud_off_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.sync), findsNothing);
    expect(find.text('5 decks · 1,800 cards'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('Offline · saved on device'), findsOneWidget);
    expect(find.text('Synced 2 min ago'), findsNothing);

    await tester.tap(find.byKey(const Key('sidebar_item_decks')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home_sync_button')));
    await tester.pump();

    expect(find.byKey(const Key('offline_notice_banner')), findsNothing);
    expect(find.byIcon(Icons.sync), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('Synced 2 min ago'), findsOneWidget);
    expect(find.text('Offline · saved on device'), findsNothing);
  });

  testWidgets('standalone HomePage(isOffline: true) shows offline UI', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomePage(isOffline: true)));

    expect(find.byKey(const Key('offline_notice_banner')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.cloud_off_outlined),
      ),
      findsOneWidget,
    );
  });
}
