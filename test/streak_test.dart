import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/main.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('StudyStreakCalculator', () {
    final baseNow = DateTime(2026, 12, 31, 14, 0);

    test('returns empty streak when there are no reviews', () {
      final streak = StudyStreakCalculator.compute(const [], now: baseNow);
      expect(streak.currentDays, 0);
      expect(streak.longestDays, 0);
      expect(streak.studiedToday, isFalse);
      expect(streak.last7DaysStudied, List<bool>.filled(7, false));
    });

    test('counts single day once even with multiple reviews', () {
      final streak = StudyStreakCalculator.compute([
        DateTime(2026, 12, 31, 8, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 31, 12, 30).millisecondsSinceEpoch,
        DateTime(2026, 12, 31, 13, 59).millisecondsSinceEpoch,
      ], now: baseNow);
      expect(streak.currentDays, 1);
      expect(streak.longestDays, 1);
      expect(streak.studiedToday, isTrue);
      expect(streak.last7DaysStudied, [
        false,
        false,
        false,
        false,
        false,
        false,
        true,
      ]);
    });

    test('does not increment yesterday streak before studying today', () {
      final yesterdayOnly = StudyStreakCalculator.compute([
        DateTime(2026, 12, 30, 21, 0).millisecondsSinceEpoch,
      ], now: baseNow);
      expect(yesterdayOnly.currentDays, 1);
      expect(yesterdayOnly.longestDays, 1);
      expect(yesterdayOnly.studiedToday, isFalse);

      final withToday = StudyStreakCalculator.compute([
        DateTime(2026, 12, 30, 21, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 31, 9, 0).millisecondsSinceEpoch,
      ], now: baseNow);
      expect(withToday.currentDays, 2);
      expect(withToday.longestDays, 2);
      expect(withToday.studiedToday, isTrue);
    });

    test('resets current streak after missing a full day and preserves best', () {
      final broken = StudyStreakCalculator.compute([
        DateTime(2026, 12, 20, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 21, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 22, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 23, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 29, 10, 0).millisecondsSinceEpoch,
      ], now: baseNow);
      expect(broken.currentDays, 0);
      expect(broken.longestDays, 4);
      expect(broken.studiedToday, isFalse);

      final resumed = StudyStreakCalculator.compute([
        DateTime(2026, 12, 20, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 21, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 22, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 23, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 29, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 30, 10, 0).millisecondsSinceEpoch,
        DateTime(2026, 12, 31, 10, 0).millisecondsSinceEpoch,
      ], now: baseNow);
      expect(resumed.currentDays, 3);
      expect(resumed.longestDays, 4);
      expect(resumed.studiedToday, isTrue);
      expect(resumed.last7DaysStudied, [
        false,
        false,
        false,
        false,
        true,
        true,
        true,
      ]);
    });
  });

  group('Home streak badge & dialog UI', () {
    late Database db;
    late DateTime currentTime;
    late RecallRepository repo;

    setUp(() async {
      currentTime = DateTime(2026, 12, 30, 10, 0);
      db = await AppDatabase.openInMemory(databaseFactoryFfi);
      repo = RecallRepository(db, clock: () => currentTime);
    });

    tearDown(() async {
      await repo.close();
    });

    Future<void> pumpUntil(
      WidgetTester tester,
      bool Function() predicate,
    ) async {
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
        if (predicate()) {
          return;
        }
      }
      throw TestFailure('Timed out waiting for async streak state.');
    }

    testWidgets(
      'streak pill sits left of sync and increments only once per studied day',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await tester.runAsync(() => repo.seedIfEmpty());

        await tester.pumpWidget(RecallDeckApp(repository: repo));
        await pumpUntil(
          tester,
          () => find.byKey(const Key('home_streak_button')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        final streakFinder = find.byKey(const Key('home_streak_button'));
        final syncFinder = find.byKey(const Key('home_sync_button'));
        expect(
          tester.getRect(streakFinder).right,
          lessThanOrEqualTo(tester.getRect(syncFinder).left),
        );
        expect(
          find.descendant(of: streakFinder, matching: find.text('0')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: streakFinder,
            matching: find.byIcon(Icons.local_fire_department_outlined),
          ),
          findsOneWidget,
        );

        // Study 1 card on day 1 -> streak becomes 1 (lit).
        await tester.tap(find.text('JLPT N5 Vocabulary'));
        await pumpUntil(
          tester,
          () => find.text('Show Answer').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Answer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Good'));
        await pumpUntil(
          tester,
          () => find.text('Show Answer').evaluate().isNotEmpty ||
              find.text('Back to decks').evaluate().isNotEmpty,
        );
        await tester.pageBack();
        await pumpUntil(
          tester,
          () => find
              .descendant(of: streakFinder, matching: find.text('1'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: streakFinder,
            matching: find.byIcon(Icons.local_fire_department),
          ),
          findsOneWidget,
        );

        // Study a second card on the same day -> streak remains 1.
        await tester.tap(find.text('JLPT N5 Vocabulary'));
        await pumpUntil(
          tester,
          () => find.text('Show Answer').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Answer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Good'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pageBack();
        await pumpUntil(
          tester,
          () => find
              .descendant(of: streakFinder, matching: find.text('1'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: streakFinder, matching: find.text('1')),
          findsOneWidget,
        );

        // Next day before studying -> streak stays 1 (outlined/inactive).
        currentTime = DateTime(2026, 12, 31, 10, 0);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(RecallDeckApp(repository: repo));
        await pumpUntil(
          tester,
          () => find
              .descendant(
                of: find.byKey(const Key('home_streak_button')),
                matching: find.text('1'),
              )
              .evaluate()
              .isNotEmpty,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('home_streak_button')),
            matching: find.byIcon(Icons.local_fire_department_outlined),
          ),
          findsOneWidget,
        );

        // Study 1 card on day 2 -> streak increments to 2 (lit).
        await tester.tap(find.text('JLPT N5 Vocabulary'));
        await pumpUntil(
          tester,
          () => find.text('Show Answer').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show Answer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Good'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pageBack();
        await pumpUntil(
          tester,
          () => find
              .descendant(
                of: find.byKey(const Key('home_streak_button')),
                matching: find.text('2'),
              )
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('home_streak_button')),
            matching: find.byIcon(Icons.local_fire_department),
          ),
          findsOneWidget,
        );

        // Open streak dialog and verify contents.
        await tester.tap(find.byKey(const Key('home_streak_button')));
        await tester.pumpAndSettle();
        expect(find.text('2 days streak'), findsOneWidget);
        expect(find.text('Studied today · Streak active'), findsOneWidget);
        expect(find.text('Best: 2 days'), findsOneWidget);
        expect(find.byKey(const Key('streak_weekly_card')), findsOneWidget);

        await tester.tap(find.byKey(const Key('streak_dialog_close')));
        await tester.pumpAndSettle();
        expect(find.byType(StudyStreakDialog), findsNothing);
      },
    );
  });
}
