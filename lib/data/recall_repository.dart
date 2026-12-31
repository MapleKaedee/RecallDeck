import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../demo_data.dart';
import '../formatters.dart';
import '../models.dart';
import 'app_database.dart';
import 'cloud_sync_models.dart';
import 'deck_package.dart';
import 'recall_time.dart';
import 'srs_scheduler.dart';
import 'study_streak.dart';

class RecallSnapshot {
  const RecallSnapshot({
    required this.decks,
    required this.browserCards,
    required this.allDeckStats,
    required this.statsByDeck,
    required this.reviewedToday,
    required this.studyMinutesToday,
    this.studyStreak = StudyStreak.empty,
  });

  final List<Deck> decks;
  final List<BrowserCard> browserCards;
  final DeckStatistics allDeckStats;
  final Map<String, DeckStatistics> statsByDeck;
  final int reviewedToday;
  final int studyMinutesToday;
  final StudyStreak studyStreak;
}

class RecallRepository {
  RecallRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Database db;
  final DateTime Function() _clock;
  final math.Random _random = math.Random();

  static const _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const _starterWordClasses = <String, String>{
    '勉強': 'Noun · suru verb',
    '先生': 'Noun',
    '食べる': 'Ichidan verb',
  };

  String _nextRandomHex() {
    return _random.nextInt(0x1000000).toRadixString(16).padLeft(6, '0');
  }

  Future<void> seedIfEmpty() async {
    final countResult = await db.rawQuery('SELECT COUNT(*) AS cnt FROM decks');
    final deckCount = Sqflite.firstIntValue(countResult) ?? 0;
    if (deckCount > 0) {
      return;
    }

    final now = _clock();
    final today = SrsScheduler.startOfDay(now);
    final baseCreatedAt = now.millisecondsSinceEpoch;

    await db.transaction((txn) async {
      final deckIdsByName = <String, int>{};
      for (var i = 0; i < demoDecks.length; i++) {
        final deck = demoDecks[i];
        final syncId = AppDatabase.deterministicDeckSyncId(
          name: deck.name,
          slug: deck.sourceSlug,
        );
        final deckId = await txn.insert('decks', {
          'name': deck.name,
          'slug': deck.sourceSlug,
          'sync_id': syncId,
          'created_at': baseCreatedAt + i,
          // Keep seeded rows at updated_at = 1 so fresh installs never
          // overwrite real user edits or reviews pulled from the cloud.
          'updated_at': 1,
          'deleted_at': null,
          'dirty': 1,
        });
        deckIdsByName[deck.name] = deckId;
      }

      for (var i = 0; i < demoBrowserCards.length; i++) {
        final card = demoBrowserCards[i];
        final deckId = deckIdsByName[card.deckName]!;
        final (stateStr, dueAtMs, intervalDays) = _seedSchedule(
          card,
          now,
          today,
        );
        await txn.insert('cards', {
          'id': card.id,
          'deck_id': deckId,
          'term': card.term,
          'reading': card.reading,
          'meaning': card.meaning,
          'word_class': _starterWordClasses[card.term] ?? '',
          'example': card.example,
          'translation': card.translation,
          'state': stateStr,
          'due_at': dueAtMs,
          'interval_days': intervalDays,
          'ease_factor': 2.5,
          'review_count': card.reviewCount,
          'created_at': baseCreatedAt - 1000 - i,
          'updated_at': 1,
          'deleted_at': null,
          'dirty': 1,
        });
      }
    });
  }

  (String, int?, int) _seedSchedule(
    BrowserCard card,
    DateTime now,
    DateTime today,
  ) {
    return switch (card.dueStatus) {
      CardDueStatus.newCard => ('new', null, 0),
      CardDueStatus.learn => ('learning', now.millisecondsSinceEpoch, 0),
      CardDueStatus.dueToday => ('review', today.millisecondsSinceEpoch, 7),
      CardDueStatus.scheduled => _parseScheduledSeed(card.dueLabel, today),
    };
  }

  (String, int?, int) _parseScheduledSeed(String dueLabel, DateTime today) {
    final trimmed = dueLabel.trim().toLowerCase();
    final parts = trimmed.split(RegExp(r'\s+'));
    var days = 7;
    if (parts.length == 2) {
      final value = int.tryParse(parts[0]) ?? 7;
      days = parts[1].startsWith('mo') ? value * 30 : value;
    }
    return (
      'review',
      today.add(Duration(days: days)).millisecondsSinceEpoch,
      days,
    );
  }

  Future<RecallSnapshot> loadSnapshot() async {
    final now = _clock();
    final today = SrsScheduler.startOfDay(now);
    final todayKey = RecallTime.calendarDayKey(now);
    final endOfTodayMs = SrsScheduler.endOfDay(now).millisecondsSinceEpoch;
    final startOfTodayMs = today.millisecondsSinceEpoch;
    final yearAgoMs = RecallTime.fromUtcPlus7Wall(
      todayKey.year - 1,
      todayKey.month,
      1,
    ).millisecondsSinceEpoch;

    final deckRows = await db.query(
      'decks',
      where: 'deleted_at IS NULL',
      orderBy: 'id ASC',
    );
    final cardRows = await db.query(
      'cards',
      where: 'deleted_at IS NULL',
      orderBy: 'created_at DESC, id ASC',
    );
    final logRows = await db.rawQuery(
      '''
      SELECT r.* FROM review_logs r
      INNER JOIN cards c ON c.id = r.card_id
      INNER JOIN decks d ON d.id = r.deck_id
      WHERE r.reviewed_at >= ?
        AND c.deleted_at IS NULL
        AND d.deleted_at IS NULL
      ORDER BY r.reviewed_at ASC
      ''',
      [yearAgoMs],
    );
    final allReviewTimestampRows = await db.rawQuery(
      'SELECT reviewed_at FROM review_logs',
    );
    final studyStreak = StudyStreakCalculator.compute(
      allReviewTimestampRows.map((row) => row['reviewed_at']! as int),
      now: now,
    );

    final deckNamesById = <int, String>{};
    final cardsByDeckId = <int, List<Map<String, Object?>>>{};
    final logsByDeckId = <int, List<Map<String, Object?>>>{};

    for (final row in deckRows) {
      final id = row['id']! as int;
      deckNamesById[id] = row['name']! as String;
      cardsByDeckId[id] = <Map<String, Object?>>[];
      logsByDeckId[id] = <Map<String, Object?>>[];
    }

    final browserCards = <BrowserCard>[];
    for (final row in cardRows) {
      final deckId = row['deck_id']! as int;
      if (!deckNamesById.containsKey(deckId)) {
        continue;
      }
      cardsByDeckId[deckId]!.add(row);
      browserCards.add(
        _mapBrowserCard(row, deckNamesById[deckId]!, today, endOfTodayMs),
      );
    }

    for (final log in logRows) {
      final deckId = log['deck_id']! as int;
      logsByDeckId.putIfAbsent(deckId, () => <Map<String, Object?>>[]).add(log);
    }

    final decks = <Deck>[];
    final progressRows = <DeckProgress>[];
    final statsByDeck = <String, DeckStatistics>{};

    for (final row in deckRows) {
      final deckId = row['id']! as int;
      final name = row['name']! as String;
      final slug = row['slug'] as String?;
      final deckCards = cardsByDeckId[deckId] ?? const [];
      final deckLogs = logsByDeckId[deckId] ?? const [];

      var newCount = 0;
      var learnCount = 0;
      var dueCount = 0;
      var youngCount = 0;
      var matureCount = 0;

      for (final card in deckCards) {
        final state = card['state']! as String;
        final dueAt = card['due_at'] as int?;
        final intervalDays = card['interval_days']! as int;
        if (state == 'new') {
          newCount++;
        } else if (state == 'learning') {
          learnCount++;
        } else {
          if (dueAt == null || dueAt <= endOfTodayMs) {
            dueCount++;
          }
          if (intervalDays >= 21) {
            matureCount++;
          } else {
            youngCount++;
          }
        }
      }

      decks.add(
        Deck(
          name: name,
          cardCount: deckCards.length,
          newCount: newCount,
          learnCount: learnCount,
          dueCount: dueCount,
          sourceSlug: slug,
        ),
      );

      final learnedPercent = deckCards.isEmpty
          ? 0
          : ((youngCount + matureCount) * 100 / deckCards.length).round();
      final rowProgress = DeckProgress(
        deckName: name,
        learnedPercent: learnedPercent,
      );
      progressRows.add(rowProgress);

      statsByDeck[name] = _buildDeckStatistics(
        newCount: newCount,
        learningCount: learnCount,
        youngCount: youngCount,
        matureCount: matureCount,
        logs: deckLogs,
        progressRows: [rowProgress],
        today: today,
        startOfTodayMs: startOfTodayMs,
        endOfTodayMs: endOfTodayMs,
      );
    }

    var totalNew = 0;
    var totalLearning = 0;
    var totalYoung = 0;
    var totalMature = 0;
    for (final stats in statsByDeck.values) {
      totalNew += stats.newCount;
      totalLearning += stats.learningCount;
      totalYoung += stats.youngCount;
      totalMature += stats.matureCount;
    }

    final allDeckStats = _buildDeckStatistics(
      newCount: totalNew,
      learningCount: totalLearning,
      youngCount: totalYoung,
      matureCount: totalMature,
      logs: logRows,
      progressRows: progressRows,
      today: today,
      startOfTodayMs: startOfTodayMs,
      endOfTodayMs: endOfTodayMs,
    );

    return RecallSnapshot(
      decks: decks,
      browserCards: browserCards,
      allDeckStats: allDeckStats,
      statsByDeck: statsByDeck,
      reviewedToday: allDeckStats.reviewedToday,
      studyMinutesToday: allDeckStats.studyMinutes,
      studyStreak: studyStreak,
    );
  }

  BrowserCard _mapBrowserCard(
    Map<String, Object?> row,
    String deckName,
    DateTime today,
    int endOfTodayMs,
  ) {
    final state = row['state']! as String;
    final dueAtMs = row['due_at'] as int?;
    final (dueStatus, dueLabel) = switch (state) {
      'new' => (CardDueStatus.newCard, 'New'),
      'learning' => (CardDueStatus.learn, 'Learn'),
      _ when dueAtMs == null || dueAtMs <= endOfTodayMs => (
        CardDueStatus.dueToday,
        'Today',
      ),
      _ => _formatFutureDue(dueAtMs, today),
    };

    return BrowserCard(
      id: row['id']! as String,
      term: row['term']! as String,
      reading: row['reading']! as String,
      meaning: row['meaning']! as String,
      wordClass: row['word_class']! as String,
      example: row['example']! as String,
      translation: row['translation']! as String,
      reviewCount: row['review_count']! as int,
      audioPath: (row['audio_path'] as String?) ?? '',
      dueLabel: dueLabel,
      dueStatus: dueStatus,
      deckName: deckName,
    );
  }

  (CardDueStatus, String) _formatFutureDue(int dueAtMs, DateTime today) {
    final dueDay = RecallTime.calendarDayKey(
      DateTime.fromMillisecondsSinceEpoch(dueAtMs),
    );
    final todayKey = RecallTime.calendarDayKey(today);
    final daysAhead = dueDay.difference(todayKey).inDays.clamp(1, 3650);
    return (CardDueStatus.scheduled, formatIntervalDays(daysAhead));
  }

  DeckStatistics _buildDeckStatistics({
    required int newCount,
    required int learningCount,
    required int youngCount,
    required int matureCount,
    required List<Map<String, Object?>> logs,
    required List<DeckProgress> progressRows,
    required DateTime today,
    required int startOfTodayMs,
    required int endOfTodayMs,
  }) {
    var reviewedToday = 0;
    var durationTodayMs = 0;
    var passedCount = 0;

    final bars30d = List<int>.filled(30, 0);
    final bars3m = List<int>.filled(13, 0);
    final bars1y = List<int>.filled(12, 0);

    final todayKey = RecallTime.calendarDayKey(today);
    for (final log in logs) {
      final reviewedAtMs = log['reviewed_at']! as int;
      final rating = log['rating']! as int;
      final durationMs = log['duration_ms']! as int;
      if (rating >= ReviewRating.hard.value) {
        passedCount++;
      }
      if (reviewedAtMs >= startOfTodayMs && reviewedAtMs <= endOfTodayMs) {
        reviewedToday++;
        durationTodayMs += durationMs;
      }

      final logDay = RecallTime.calendarDayKey(
        DateTime.fromMillisecondsSinceEpoch(reviewedAtMs),
      );
      final daysAgo = todayKey.difference(logDay).inDays;
      if (daysAgo >= 0 && daysAgo < 30) {
        bars30d[29 - daysAgo]++;
      }
      if (daysAgo >= 0 && daysAgo < 13 * 7) {
        final weekBucket = 12 - (daysAgo ~/ 7);
        if (weekBucket >= 0 && weekBucket < 13) {
          bars3m[weekBucket]++;
        }
      }
      final monthsAgo =
          (todayKey.year - logDay.year) * 12 + (todayKey.month - logDay.month);
      if (monthsAgo >= 0 && monthsAgo < 12) {
        bars1y[11 - monthsAgo]++;
      }
    }

    final studyMinutes = durationTodayMs == 0
        ? 0
        : (durationTodayMs / 60000).round();
    final recallRatePercent = logs.isEmpty
        ? 0
        : (passedCount * 100 / logs.length).round();

    final start30d = todayKey.subtract(const Duration(days: 29));
    final mid30d = todayKey.subtract(const Duration(days: 15));
    final start3m = todayKey.subtract(const Duration(days: 90));
    final mid3m = todayKey.subtract(const Duration(days: 45));
    final start1y = DateTime.utc(todayKey.year, todayKey.month - 11, 1);
    final mid1y = DateTime.utc(todayKey.year, todayKey.month - 5, 1);

    return DeckStatistics(
      reviewedToday: reviewedToday,
      studyMinutes: studyMinutes,
      recallRatePercent: recallRatePercent,
      newCount: newCount,
      learningCount: learningCount,
      youngCount: youngCount,
      matureCount: matureCount,
      activityByRange: {
        ReviewActivityRange.days30: ReviewActivitySeries(
          bars: bars30d,
          dayCount: 30,
          yMax: _yMaxFor(bars30d),
          startLabel: _formatMonthDay(start30d),
          midLabel: _formatMonthDay(mid30d),
          endLabel: 'Today',
        ),
        ReviewActivityRange.months3: ReviewActivitySeries(
          bars: bars3m,
          dayCount: 90,
          yMax: _yMaxFor(bars3m),
          startLabel: _formatMonthDay(start3m),
          midLabel: _formatMonthDay(mid3m),
          endLabel: 'Today',
        ),
        ReviewActivityRange.year1: ReviewActivitySeries(
          bars: bars1y,
          dayCount: 365,
          yMax: _yMaxFor(bars1y),
          startLabel: _monthNames[start1y.month - 1],
          midLabel: _monthNames[mid1y.month - 1],
          endLabel: 'Today',
        ),
      },
      progressRows: progressRows,
    );
  }

  String _formatMonthDay(DateTime dt) =>
      '${_monthNames[dt.month - 1]} ${dt.day}';

  int _yMaxFor(List<int> bars) {
    var peak = 0;
    for (final value in bars) {
      if (value > peak) {
        peak = value;
      }
    }
    if (peak <= 10) {
      return 10;
    }
    if (peak <= 20) {
      return 20;
    }
    if (peak <= 40) {
      return 40;
    }
    if (peak <= 80) {
      return 80;
    }
    if (peak <= 160) {
      return 160;
    }
    return ((peak + 99) ~/ 100) * 100;
  }

  Future<List<StudyCard>> loadStudyQueue(String deckName) async {
    final endOfTodayMs = SrsScheduler.endOfDay(_clock()).millisecondsSinceEpoch;
    final rows = await db.rawQuery(
      '''
      SELECT c.* FROM cards c
      INNER JOIN decks d ON d.id = c.deck_id
      WHERE d.name = ?
        AND d.deleted_at IS NULL
        AND c.deleted_at IS NULL
        AND (
          c.state = 'learning'
          OR c.state = 'new'
          OR (c.state = 'review' AND (c.due_at IS NULL OR c.due_at <= ?))
        )
      ORDER BY
        CASE c.state
          WHEN 'learning' THEN 0
          WHEN 'review' THEN 1
          ELSE 2
        END ASC,
        COALESCE(c.due_at, 0) ASC,
        c.created_at ASC
      ''',
      [deckName, endOfTodayMs],
    );

    return rows.map((row) {
      final state = _parseCardState(row['state']! as String);
      return StudyCard(
        id: row['id']! as String,
        term: row['term']! as String,
        reading: row['reading']! as String,
        meaning: row['meaning']! as String,
        wordClass: row['word_class']! as String,
        example: row['example']! as String,
        translation: row['translation']! as String,
        state: state,
        intervalDays: row['interval_days']! as int,
        easeFactor: (row['ease_factor']! as num).toDouble(),
        audioPath: (row['audio_path'] as String?) ?? '',
      );
    }).toList();
  }

  Future<Deck> createDeck(String deckName) async {
    final trimmed = deckName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Deck name cannot be empty.');
    }
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'decks',
        columns: ['id', 'deleted_at'],
        where: 'LOWER(name) = LOWER(?)',
        whereArgs: [trimmed],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final deletedAt = existing.first['deleted_at'] as int?;
        if (deletedAt == null) {
          throw StateError('A deck named "$trimmed" already exists.');
        }
        await txn.update(
          'decks',
          {
            'name': trimmed,
            'deleted_at': null,
            'updated_at': nowMs,
            'dirty': 1,
          },
          where: 'id = ?',
          whereArgs: [existing.first['id']! as int],
        );
        return;
      }
      await txn.insert('decks', {
        'name': trimmed,
        'slug': null,
        'sync_id': 'deck_${nowMs}_${_nextRandomHex()}',
        'created_at': nowMs,
        'updated_at': nowMs,
        'deleted_at': null,
        'dirty': 1,
      });
    });
    return Deck(
      name: trimmed,
      cardCount: 0,
      newCount: 0,
      learnCount: 0,
      dueCount: 0,
    );
  }

  Future<BrowserCard> createCard(BrowserCard card) async {
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final deckId = await _ensureDeckId(txn, card.deckName, nowMs);
      final maxRow = await txn.rawQuery(
        'SELECT COALESCE(MAX(created_at), 0) AS max_ts FROM cards',
      );
      final maxTs = Sqflite.firstIntValue(maxRow) ?? 0;
      final createdAt = math.max(nowMs, maxTs + 1);
      await txn.insert('cards', {
        'id': card.id,
        'deck_id': deckId,
        'term': card.term,
        'reading': card.reading,
        'meaning': card.meaning,
        'word_class': card.wordClass,
        'example': card.example,
        'translation': card.translation,
        'state': 'new',
        'due_at': null,
        'interval_days': 0,
        'ease_factor': 2.5,
        'review_count': 0,
        'audio_path': card.audioPath,
        'created_at': createdAt,
        'updated_at': nowMs,
        'deleted_at': null,
        'dirty': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    return card.copyWith(
      dueLabel: 'New',
      dueStatus: CardDueStatus.newCard,
      reviewCount: 0,
    );
  }

  Future<void> updateCard(BrowserCard card) async {
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final deckId = await _ensureDeckId(txn, card.deckName, nowMs);
      await txn.update(
        'cards',
        {
          'deck_id': deckId,
          'term': card.term,
          'reading': card.reading,
          'meaning': card.meaning,
          'word_class': card.wordClass,
          'example': card.example,
          'translation': card.translation,
          'audio_path': card.audioPath,
          'updated_at': nowMs,
          'dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [card.id],
      );
    });
  }

  Future<void> deleteCards(Set<String> cardIds) async {
    if (cardIds.isEmpty) {
      return;
    }
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in cardIds) {
        batch.update(
          'cards',
          {'deleted_at': nowMs, 'updated_at': nowMs, 'dirty': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
        batch.delete('review_logs', where: 'card_id = ?', whereArgs: [id]);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> deleteDeck(String deckName) async {
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'decks',
        columns: ['id'],
        where: 'name = ? AND deleted_at IS NULL',
        whereArgs: [deckName],
        limit: 1,
      );
      if (rows.isEmpty) {
        return;
      }
      final deckId = rows.first['id']! as int;
      await txn.update(
        'decks',
        {'deleted_at': nowMs, 'updated_at': nowMs, 'dirty': 1},
        where: 'id = ?',
        whereArgs: [deckId],
      );
      await txn.update(
        'cards',
        {'deleted_at': nowMs, 'updated_at': nowMs, 'dirty': 1},
        where: 'deck_id = ? AND deleted_at IS NULL',
        whereArgs: [deckId],
      );
      await txn.delete('review_logs', where: 'deck_id = ?', whereArgs: [deckId]);
    });
  }

  Future<void> importCatalogDeck(
    CatalogDeck catalogDeck, {
    List<BrowserCard>? cards,
  }) async {
    final nowMs = _clock().millisecondsSinceEpoch;
    final cardsToInsert = cards ?? catalogDeck.sampleCards;
    final syncId = 'catalog:${catalogDeck.slug}';
    await db.transaction((txn) async {
      final existing = await txn.query(
        'decks',
        columns: ['id', 'deleted_at'],
        where: 'sync_id = ? OR slug = ? OR name = ?',
        whereArgs: [syncId, catalogDeck.slug, catalogDeck.name],
        limit: 1,
      );
      int deckId;
      if (existing.isNotEmpty) {
        final deletedAt = existing.first['deleted_at'] as int?;
        if (deletedAt == null) {
          return;
        }
        deckId = existing.first['id']! as int;
        await txn.update(
          'decks',
          {
            'slug': catalogDeck.slug,
            'sync_id': syncId,
            'deleted_at': null,
            'updated_at': nowMs,
            'dirty': 1,
          },
          where: 'id = ?',
          whereArgs: [deckId],
        );
      } else {
        deckId = await txn.insert('decks', {
          'name': catalogDeck.name,
          'slug': catalogDeck.slug,
          'sync_id': syncId,
          'created_at': nowMs,
          'updated_at': nowMs,
          'deleted_at': null,
          'dirty': 1,
        });
      }
      for (var i = 0; i < cardsToInsert.length; i++) {
        final card = cardsToInsert[i];
        final existingCard = await txn.query(
          'cards',
          columns: ['deleted_at'],
          where: 'id = ?',
          whereArgs: [card.id],
          limit: 1,
        );
        if (existingCard.isEmpty) {
          await txn.insert('cards', {
            'id': card.id,
            'deck_id': deckId,
            'term': card.term,
            'reading': card.reading,
            'meaning': card.meaning,
            'word_class': card.wordClass,
            'example': card.example,
            'translation': card.translation,
            'state': 'new',
            'due_at': null,
            'interval_days': 0,
            'ease_factor': 2.5,
            'review_count': 0,
            'created_at': nowMs + (cardsToInsert.length - i),
            'updated_at': nowMs,
            'deleted_at': null,
            'dirty': 1,
          });
        } else if (existingCard.first['deleted_at'] != null) {
          await txn.update(
            'cards',
            {
              'deck_id': deckId,
              'term': card.term,
              'reading': card.reading,
              'meaning': card.meaning,
              'word_class': card.wordClass,
              'example': card.example,
              'translation': card.translation,
              'state': 'new',
              'due_at': null,
              'interval_days': 0,
              'ease_factor': 2.5,
              'review_count': 0,
              'deleted_at': null,
              'updated_at': nowMs,
              'dirty': 1,
            },
            where: 'id = ?',
            whereArgs: [card.id],
          );
        }
      }
    });
  }

  Future<DeckPackage> exportDeckPackage(String deckName) async {
    final deckRows = await db.query(
      'decks',
      columns: ['id', 'name'],
      where: 'name = ? AND deleted_at IS NULL',
      whereArgs: [deckName],
      limit: 1,
    );
    if (deckRows.isEmpty) {
      throw StateError('Deck "$deckName" not found.');
    }
    final deckId = deckRows.first['id']! as int;
    final cardRows = await db.query(
      'cards',
      columns: [
        'term',
        'reading',
        'meaning',
        'word_class',
        'example',
        'translation',
      ],
      where: 'deck_id = ? AND deleted_at IS NULL',
      whereArgs: [deckId],
      orderBy: 'created_at ASC, id ASC',
    );
    return DeckPackage(
      exportedAt: _clock().toUtc(),
      deckName: deckRows.first['name']! as String,
      cards: cardRows
          .map(
            (row) => DeckPackageCard(
              term: row['term']! as String,
              reading: row['reading']! as String,
              meaning: row['meaning']! as String,
              wordClass: row['word_class']! as String,
              example: row['example']! as String,
              translation: row['translation']! as String,
            ),
          )
          .toList(),
    );
  }

  Future<int> importDeckPackage(
    DeckPackage package, {
    String? targetDeckName,
  }) async {
    final resolvedDeckName = (targetDeckName ?? package.deckName).trim();
    if (resolvedDeckName.isEmpty) {
      throw ArgumentError('Target deck name cannot be empty.');
    }
    final nowMs = _clock().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final deckId = await _ensureDeckId(txn, resolvedDeckName, nowMs);
      final maxRow = await txn.rawQuery(
        'SELECT COALESCE(MAX(created_at), 0) AS max_ts FROM cards',
      );
      final maxTs = Sqflite.firstIntValue(maxRow) ?? 0;
      final baseTs = math.max(nowMs, maxTs + 1);
      final batch = txn.batch();
      for (var i = 0; i < package.cards.length; i++) {
        final card = package.cards[i];
        batch.insert('cards', {
          'id': 'imp_${baseTs}_$i',
          'deck_id': deckId,
          'term': card.term,
          'reading': card.reading,
          'meaning': card.meaning,
          'word_class': card.wordClass,
          'example': card.example,
          'translation': card.translation,
          'state': 'new',
          'due_at': null,
          'interval_days': 0,
          'ease_factor': 2.5,
          'review_count': 0,
          'created_at': baseTs + (package.cards.length - i),
          'updated_at': nowMs,
          'deleted_at': null,
          'dirty': 1,
        });
      }
      await batch.commit(noResult: true);
    });
    return package.cards.length;
  }

  Future<void> recordReview({
    required String cardId,
    required ReviewRating rating,
    required int durationMs,
  }) async {
    final now = _clock();
    final nowMs = now.millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'cards',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [cardId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return;
      }
      final row = rows.first;
      final deckId = row['deck_id']! as int;
      final currentState = _parseCardState(row['state']! as String);
      final intervalDays = row['interval_days']! as int;
      final easeFactor = (row['ease_factor']! as num).toDouble();
      final reviewCount = row['review_count']! as int;

      final result = SrsScheduler.schedule(
        currentState: currentState,
        intervalDays: intervalDays,
        easeFactor: easeFactor,
        rating: rating,
        now: now,
      );

      final nextReviewCount = reviewCount + 1;
      await txn.update(
        'cards',
        {
          'state': _serializeCardState(result.state),
          'due_at': result.dueAt.millisecondsSinceEpoch,
          'interval_days': result.intervalDays,
          'ease_factor': result.easeFactor,
          'review_count': nextReviewCount,
          'updated_at': nowMs,
          'dirty': 1,
        },
        where: 'id = ?',
        whereArgs: [cardId],
      );

      await txn.insert('review_logs', {
        'sync_id': 'log_${nowMs}_${cardId}_$nextReviewCount',
        'card_id': cardId,
        'deck_id': deckId,
        'rating': rating.value,
        'duration_ms': math.max(0, durationMs),
        'reviewed_at': nowMs,
        'dirty': 1,
      });
    });
  }

  Future<SyncStateRecord> loadSyncState() async {
    final stateRows = await db.query('sync_state', where: 'id = 1', limit: 1);
    final dirtyDecks =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM decks WHERE dirty = 1'),
        ) ??
        0;
    final dirtyCards =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM cards WHERE dirty = 1'),
        ) ??
        0;
    final dirtyLogs =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM review_logs WHERE dirty = 1'),
        ) ??
        0;
    final pendingChanges = dirtyDecks + dirtyCards + dirtyLogs;

    if (stateRows.isEmpty) {
      return SyncStateRecord(pendingChanges: pendingChanges);
    }
    final row = stateRows.first;
    final lastSyncedRaw = row['last_synced_at'] as int?;
    return SyncStateRecord(
      userId: row['user_id'] as String?,
      lastSyncedAt: lastSyncedRaw == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastSyncedRaw, isUtc: true),
      lastError: row['last_error'] as String?,
      pendingChanges: pendingChanges,
    );
  }

  Future<void> saveSyncState({
    String? userId,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) async {
    final existingRows = await db.query(
      'sync_state',
      where: 'id = 1',
      limit: 1,
    );
    final existing = existingRows.isEmpty ? null : existingRows.first;
    final nextUserId = userId ?? (existing?['user_id'] as String?);
    final nextLastSyncedAt = lastSyncedAt != null
        ? lastSyncedAt.toUtc().millisecondsSinceEpoch
        : (existing?['last_synced_at'] as int?);
    final nextLastError = clearError
        ? null
        : (lastError ?? (existing?['last_error'] as String?));

    await db.insert('sync_state', {
      'id': 1,
      'user_id': nextUserId,
      'last_synced_at': nextLastSyncedAt,
      'last_error': nextLastError,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> clearLocalDataForAccountSwitch() async {
    await db.transaction((txn) async {
      await txn.delete('review_logs');
      await txn.delete('cards');
      await txn.delete('decks');
      await txn.delete('sync_state');
    });
  }

  Future<void> applyRemoteSnapshot({
    required List<SyncDeckRecord> decks,
    required List<SyncCardRecord> cards,
    required List<SyncReviewLogRecord> reviewLogs,
  }) async {
    await db.transaction((txn) async {
      // 1. Merge decks.
      for (final remote in decks) {
        Map<String, Object?>? local;
        final bySyncId = await txn.query(
          'decks',
          where: 'sync_id = ?',
          whereArgs: [remote.syncId],
          limit: 1,
        );
        if (bySyncId.isNotEmpty) {
          local = bySyncId.first;
        } else if (remote.slug != null && remote.slug!.trim().isNotEmpty) {
          final bySlug = await txn.query(
            'decks',
            where: 'slug = ?',
            whereArgs: [remote.slug],
            limit: 1,
          );
          if (bySlug.isNotEmpty) {
            local = bySlug.first;
          }
        }
        if (local == null) {
          final byName = await txn.query(
            'decks',
            where: 'name = ?',
            whereArgs: [remote.name],
            limit: 1,
          );
          if (byName.isNotEmpty) {
            local = byName.first;
          }
        }

        if (local == null) {
          final uniqueName = await _pickUniqueDeckName(txn, remote.name);
          final safeSlug = await _resolveSlugForInsert(txn, remote.slug);
          await txn.insert('decks', {
            'name': uniqueName,
            'slug': safeSlug,
            'sync_id': remote.syncId,
            'created_at': remote.createdAtMs,
            'updated_at': remote.updatedAtMs,
            'deleted_at': remote.deletedAtMs,
            'dirty': 0,
          });
        } else {
          final localId = local['id']! as int;
          final localCreatedAt = local['created_at']! as int;
          final localUpdatedAt = local['updated_at']! as int;
          final localSlug = local['slug'] as String?;
          final remoteWins = remote.updatedAtMs >= localUpdatedAt;

          if (remoteWins) {
            final uniqueName = await _pickUniqueDeckName(
              txn,
              remote.name,
              excludeDeckId: localId,
            );
            final safeSlug = await _resolveSlugForUpdate(
              txn,
              remote.slug,
              excludeDeckId: localId,
              fallbackSlug: localSlug,
            );
            await txn.update(
              'decks',
              {
                'sync_id': remote.syncId,
                'name': uniqueName,
                'slug': safeSlug,
                'created_at': math.min(localCreatedAt, remote.createdAtMs),
                'updated_at': remote.updatedAtMs,
                'deleted_at': remote.deletedAtMs,
                'dirty': 0,
              },
              where: 'id = ?',
              whereArgs: [localId],
            );
          } else {
            await txn.update(
              'decks',
              {'sync_id': remote.syncId, 'dirty': 1},
              where: 'id = ?',
              whereArgs: [localId],
            );
          }
        }
      }

      // Build sync_id -> local deck_id map after deck merge.
      final allDecks = await txn.query('decks', columns: ['id', 'sync_id']);
      final deckIdBySyncId = <String, int>{
        for (final row in allDecks)
          if (row['sync_id'] is String && (row['sync_id'] as String).isNotEmpty)
            row['sync_id']! as String: row['id']! as int,
      };

      // 2. Merge cards (content by updated_at, SRS by review_count then updated_at).
      for (final remote in cards) {
        final localDeckId = deckIdBySyncId[remote.deckSyncId];
        if (localDeckId == null) {
          continue;
        }
        final existingRows = await txn.query(
          'cards',
          where: 'id = ?',
          whereArgs: [remote.id],
          limit: 1,
        );
        if (existingRows.isEmpty) {
          await txn.insert('cards', {
            'id': remote.id,
            'deck_id': localDeckId,
            'term': remote.term,
            'reading': remote.reading,
            'meaning': remote.meaning,
            'word_class': remote.wordClass,
            'example': remote.example,
            'translation': remote.translation,
            'state': remote.state,
            'due_at': remote.dueAtMs,
            'interval_days': remote.intervalDays,
            'ease_factor': remote.easeFactor,
            'review_count': remote.reviewCount,
            'created_at': remote.createdAtMs,
            'updated_at': remote.updatedAtMs,
            'deleted_at': remote.deletedAtMs,
            'dirty': 0,
          });
          if (remote.deletedAtMs != null) {
            await txn.delete(
              'review_logs',
              where: 'card_id = ?',
              whereArgs: [remote.id],
            );
          }
        } else {
          final local = existingRows.first;
          final localUpdatedAt = local['updated_at']! as int;
          final localCreatedAt = local['created_at']! as int;
          final localReviewCount = local['review_count']! as int;
          final remoteContentWins = remote.updatedAtMs >= localUpdatedAt;
          final remoteSrsWins =
              remote.reviewCount > localReviewCount ||
              (remote.reviewCount == localReviewCount &&
                  remote.updatedAtMs >= localUpdatedAt);

          final winningDeletedAt = remoteContentWins
              ? remote.deletedAtMs
              : (local['deleted_at'] as int?);

          await txn.update(
            'cards',
            {
              'deck_id': remoteContentWins ? localDeckId : local['deck_id'],
              'term': remoteContentWins ? remote.term : local['term'],
              'reading': remoteContentWins ? remote.reading : local['reading'],
              'meaning': remoteContentWins ? remote.meaning : local['meaning'],
              'word_class': remoteContentWins
                  ? remote.wordClass
                  : local['word_class'],
              'example': remoteContentWins ? remote.example : local['example'],
              'translation': remoteContentWins
                  ? remote.translation
                  : local['translation'],
              'state': remoteSrsWins ? remote.state : local['state'],
              'due_at': remoteSrsWins ? remote.dueAtMs : local['due_at'],
              'interval_days': remoteSrsWins
                  ? remote.intervalDays
                  : local['interval_days'],
              'ease_factor': remoteSrsWins
                  ? remote.easeFactor
                  : local['ease_factor'],
              'review_count': remoteSrsWins
                  ? remote.reviewCount
                  : local['review_count'],
              'created_at': math.min(localCreatedAt, remote.createdAtMs),
              'updated_at': math.max(localUpdatedAt, remote.updatedAtMs),
              'deleted_at': winningDeletedAt,
              'dirty': (remoteContentWins && remoteSrsWins) ? 0 : 1,
            },
            where: 'id = ?',
            whereArgs: [remote.id],
          );

          if (winningDeletedAt != null) {
            await txn.delete(
              'review_logs',
              where: 'card_id = ?',
              whereArgs: [remote.id],
            );
          }
        }
      }

      // 3. Merge review logs (append-only for active cards).
      final activeCardRows = await txn.query(
        'cards',
        columns: ['id'],
        where: 'deleted_at IS NULL',
      );
      final activeCardIds = {
        for (final row in activeCardRows) row['id']! as String,
      };
      final batch = txn.batch();
      for (final remote in reviewLogs) {
        final localDeckId = deckIdBySyncId[remote.deckSyncId];
        if (localDeckId == null || !activeCardIds.contains(remote.cardId)) {
          continue;
        }
        batch.insert('review_logs', {
          'sync_id': remote.syncId,
          'card_id': remote.cardId,
          'deck_id': localDeckId,
          'rating': remote.rating,
          'duration_ms': remote.durationMs,
          'reviewed_at': remote.reviewedAtMs,
          'dirty': 0,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<PendingSyncBatch> loadDirtyBatch() async {
    final deckRows = await db.query(
      'decks',
      where: 'dirty = 1',
      orderBy: 'id ASC',
    );
    final cardRows = await db.rawQuery('''
      SELECT c.*, d.sync_id AS deck_sync_id
      FROM cards c
      INNER JOIN decks d ON d.id = c.deck_id
      WHERE c.dirty = 1
      ORDER BY c.created_at ASC, c.id ASC
    ''');
    final logRows = await db.rawQuery('''
      SELECT r.*, d.sync_id AS deck_sync_id
      FROM review_logs r
      INNER JOIN cards c ON c.id = r.card_id
      INNER JOIN decks d ON d.id = r.deck_id
      WHERE r.dirty = 1
        AND c.deleted_at IS NULL
      ORDER BY r.reviewed_at ASC, r.id ASC
    ''');

    final decksBySyncId = <String, SyncDeckRecord>{
      for (final row in deckRows)
        if (row['sync_id'] is String && (row['sync_id'] as String).isNotEmpty)
          row['sync_id']! as String: _mapSyncDeck(row),
    };
    final cardsById = <String, SyncCardRecord>{
      for (final row in cardRows)
        if (row['deck_sync_id'] is String &&
            (row['deck_sync_id'] as String).isNotEmpty)
          row['id']! as String: _mapSyncCard(row),
    };
    final logs = <SyncReviewLogRecord>[
      for (final row in logRows)
        if (row['sync_id'] is String &&
            row['deck_sync_id'] is String &&
            (row['sync_id'] as String).isNotEmpty &&
            (row['deck_sync_id'] as String).isNotEmpty)
          _mapSyncReviewLog(row),
    ];

    // Defensively include parent cards for dirty logs so Supabase FKs succeed.
    final missingCardIds = <String>{
      for (final log in logs)
        if (!cardsById.containsKey(log.cardId)) log.cardId,
    };
    for (final cardId in missingCardIds) {
      final rows = await db.rawQuery(
        '''
        SELECT c.*, d.sync_id AS deck_sync_id
        FROM cards c
        INNER JOIN decks d ON d.id = c.deck_id
        WHERE c.id = ?
        LIMIT 1
        ''',
        [cardId],
      );
      if (rows.isNotEmpty) {
        final row = rows.first;
        if (row['deck_sync_id'] is String &&
            (row['deck_sync_id'] as String).isNotEmpty) {
          cardsById[cardId] = _mapSyncCard(row);
        }
      }
    }

    // Defensively include parent decks for dirty cards & logs.
    final missingDeckSyncIds = <String>{
      for (final card in cardsById.values)
        if (!decksBySyncId.containsKey(card.deckSyncId)) card.deckSyncId,
      for (final log in logs)
        if (!decksBySyncId.containsKey(log.deckSyncId)) log.deckSyncId,
    };
    for (final syncId in missingDeckSyncIds) {
      final rows = await db.query(
        'decks',
        where: 'sync_id = ?',
        whereArgs: [syncId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        decksBySyncId[syncId] = _mapSyncDeck(rows.first);
      }
    }

    final deletedCardIds = <String>[
      for (final card in cardsById.values)
        if (card.dirty && card.deletedAtMs != null) card.id,
    ];

    return PendingSyncBatch(
      decks: decksBySyncId.values.toList(),
      cards: cardsById.values.toList(),
      reviewLogs: logs,
      deletedCardIds: deletedCardIds,
    );
  }

  Future<void> markSynced({
    required List<SyncDeckRecord> decks,
    required List<SyncCardRecord> cards,
    required List<SyncReviewLogRecord> reviewLogs,
    required String userId,
    required DateTime syncedAt,
  }) async {
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final deck in decks) {
        batch.update(
          'decks',
          {'dirty': 0},
          where: 'sync_id = ? AND updated_at <= ?',
          whereArgs: [deck.syncId, deck.updatedAtMs],
        );
      }
      for (final card in cards) {
        batch.update(
          'cards',
          {'dirty': 0},
          where: 'id = ? AND updated_at <= ?',
          whereArgs: [card.id, card.updatedAtMs],
        );
      }
      for (final log in reviewLogs) {
        batch.update(
          'review_logs',
          {'dirty': 0},
          where: 'sync_id = ?',
          whereArgs: [log.syncId],
        );
      }
      batch.insert('sync_state', {
        'id': 1,
        'user_id': userId,
        'last_synced_at': syncedAt.toUtc().millisecondsSinceEpoch,
        'last_error': null,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    });
  }

  SyncDeckRecord _mapSyncDeck(Map<String, Object?> row) {
    return SyncDeckRecord(
      syncId: row['sync_id']! as String,
      name: row['name']! as String,
      slug: row['slug'] as String?,
      createdAtMs: row['created_at']! as int,
      updatedAtMs: row['updated_at']! as int,
      deletedAtMs: row['deleted_at'] as int?,
      dirty: (row['dirty']! as int) != 0,
    );
  }

  SyncCardRecord _mapSyncCard(Map<String, Object?> row) {
    return SyncCardRecord(
      id: row['id']! as String,
      deckSyncId: row['deck_sync_id']! as String,
      term: row['term']! as String,
      reading: row['reading']! as String,
      meaning: row['meaning']! as String,
      wordClass: row['word_class']! as String,
      example: row['example']! as String,
      translation: row['translation']! as String,
      state: row['state']! as String,
      dueAtMs: row['due_at'] as int?,
      intervalDays: row['interval_days']! as int,
      easeFactor: (row['ease_factor']! as num).toDouble(),
      reviewCount: row['review_count']! as int,
      createdAtMs: row['created_at']! as int,
      updatedAtMs: row['updated_at']! as int,
      deletedAtMs: row['deleted_at'] as int?,
      dirty: (row['dirty']! as int) != 0,
    );
  }

  SyncReviewLogRecord _mapSyncReviewLog(Map<String, Object?> row) {
    return SyncReviewLogRecord(
      syncId: row['sync_id']! as String,
      cardId: row['card_id']! as String,
      deckSyncId: row['deck_sync_id']! as String,
      rating: row['rating']! as int,
      durationMs: row['duration_ms']! as int,
      reviewedAtMs: row['reviewed_at']! as int,
      dirty: (row['dirty']! as int) != 0,
    );
  }

  Future<String> _pickUniqueDeckName(
    Transaction txn,
    String desiredName, {
    int? excludeDeckId,
  }) async {
    final trimmed = desiredName.trim().isEmpty ? 'Deck' : desiredName.trim();
    var candidate = trimmed;
    var suffix = 2;
    while (true) {
      final rows = await txn.query(
        'decks',
        columns: ['id'],
        where: excludeDeckId == null ? 'name = ?' : 'name = ? AND id != ?',
        whereArgs: excludeDeckId == null
            ? [candidate]
            : [candidate, excludeDeckId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return candidate;
      }
      candidate = '$trimmed ($suffix)';
      suffix++;
    }
  }

  Future<String?> _resolveSlugForInsert(Transaction txn, String? slug) async {
    if (slug == null || slug.trim().isEmpty) {
      return null;
    }
    final rows = await txn.query(
      'decks',
      columns: ['id'],
      where: 'slug = ?',
      whereArgs: [slug],
      limit: 1,
    );
    return rows.isEmpty ? slug : null;
  }

  Future<String?> _resolveSlugForUpdate(
    Transaction txn,
    String? slug, {
    required int excludeDeckId,
    String? fallbackSlug,
  }) async {
    if (slug == null || slug.trim().isEmpty) {
      return null;
    }
    final rows = await txn.query(
      'decks',
      columns: ['id'],
      where: 'slug = ? AND id != ?',
      whereArgs: [slug, excludeDeckId],
      limit: 1,
    );
    return rows.isEmpty ? slug : fallbackSlug;
  }

  Future<int> _ensureDeckId(Transaction txn, String deckName, int nowMs) async {
    final existing = await txn.query(
      'decks',
      columns: ['id', 'deleted_at'],
      where: 'name = ?',
      whereArgs: [deckName],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final id = existing.first['id']! as int;
      if (existing.first['deleted_at'] != null) {
        await txn.update(
          'decks',
          {'deleted_at': null, 'updated_at': nowMs, 'dirty': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      return id;
    }
    final syncId = switch (deckName) {
      '日常会話' ||
      'Food & Travel' => AppDatabase.deterministicDeckSyncId(name: deckName),
      _ => 'deck_${nowMs}_${_nextRandomHex()}',
    };
    return txn.insert('decks', {
      'name': deckName,
      'slug': null,
      'sync_id': syncId,
      'created_at': nowMs,
      'updated_at': nowMs,
      'deleted_at': null,
      'dirty': 1,
    });
  }

  CardState _parseCardState(String raw) {
    return switch (raw) {
      'learning' => CardState.learning,
      'review' => CardState.review,
      _ => CardState.newCard,
    };
  }

  String _serializeCardState(CardState state) {
    return switch (state) {
      CardState.newCard => 'new',
      CardState.learning => 'learning',
      CardState.review => 'review',
    };
  }

  Future<void> close() => db.close();
}
