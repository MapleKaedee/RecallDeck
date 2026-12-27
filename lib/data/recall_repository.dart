import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../demo_data.dart';
import '../formatters.dart';
import '../models.dart';
import 'deck_package.dart';
import 'srs_scheduler.dart';

class RecallSnapshot {
  const RecallSnapshot({
    required this.decks,
    required this.browserCards,
    required this.allDeckStats,
    required this.statsByDeck,
    required this.reviewedToday,
    required this.studyMinutesToday,
  });

  final List<Deck> decks;
  final List<BrowserCard> browserCards;
  final DeckStatistics allDeckStats;
  final Map<String, DeckStatistics> statsByDeck;
  final int reviewedToday;
  final int studyMinutesToday;
}

class RecallRepository {
  RecallRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Database db;
  final DateTime Function() _clock;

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
        final deckId = await txn.insert('decks', {
          'name': deck.name,
          'slug': deck.sourceSlug,
          'created_at': baseCreatedAt + i,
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
    final endOfTodayMs = SrsScheduler.endOfDay(now).millisecondsSinceEpoch;
    final startOfTodayMs = today.millisecondsSinceEpoch;
    final yearAgoMs = DateTime(
      today.year - 1,
      today.month,
      1,
    ).millisecondsSinceEpoch;

    final deckRows = await db.query('decks', orderBy: 'id ASC');
    final cardRows = await db.query(
      'cards',
      orderBy: 'created_at DESC, id ASC',
    );
    final logRows = await db.query(
      'review_logs',
      where: 'reviewed_at >= ?',
      whereArgs: [yearAgoMs],
      orderBy: 'reviewed_at ASC',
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
      cardsByDeckId
          .putIfAbsent(deckId, () => <Map<String, Object?>>[])
          .add(row);
      browserCards.add(
        _mapBrowserCard(row, deckNamesById[deckId] ?? '', today, endOfTodayMs),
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
      dueLabel: dueLabel,
      dueStatus: dueStatus,
      deckName: deckName,
    );
  }

  (CardDueStatus, String) _formatFutureDue(int dueAtMs, DateTime today) {
    final dueDate = DateTime.fromMillisecondsSinceEpoch(dueAtMs);
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final daysAhead = (dueDay.difference(today).inHours / 24).round().clamp(
      1,
      3650,
    );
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

      final logDt = DateTime.fromMillisecondsSinceEpoch(reviewedAtMs);
      final logDay = DateTime(logDt.year, logDt.month, logDt.day);
      final daysAgo = (today.difference(logDay).inHours / 24).round();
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
          (today.year - logDt.year) * 12 + (today.month - logDt.month);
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

    final start30d = today.subtract(const Duration(days: 29));
    final mid30d = today.subtract(const Duration(days: 15));
    final start3m = today.subtract(const Duration(days: 90));
    final mid3m = today.subtract(const Duration(days: 45));
    final start1y = DateTime(today.year, today.month - 11, 1);
    final mid1y = DateTime(today.year, today.month - 5, 1);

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
      );
    }).toList();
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
        'created_at': createdAt,
      });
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
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in cardIds) {
        batch.delete('cards', where: 'id = ?', whereArgs: [id]);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> importCatalogDeck(
    CatalogDeck catalogDeck, {
    List<BrowserCard>? cards,
  }) async {
    final nowMs = _clock().millisecondsSinceEpoch;
    final cardsToInsert = cards ?? catalogDeck.sampleCards;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'decks',
        columns: ['id'],
        where: 'slug = ? OR name = ?',
        whereArgs: [catalogDeck.slug, catalogDeck.name],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return;
      }
      final deckId = await txn.insert('decks', {
        'name': catalogDeck.name,
        'slug': catalogDeck.slug,
        'created_at': nowMs,
      });
      final batch = txn.batch();
      for (var i = 0; i < cardsToInsert.length; i++) {
        final card = cardsToInsert[i];
        batch.insert('cards', {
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
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<DeckPackage> exportDeckPackage(String deckName) async {
    final deckRows = await db.query(
      'decks',
      columns: ['id', 'name'],
      where: 'name = ?',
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
      where: 'deck_id = ?',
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
    await db.transaction((txn) async {
      final rows = await txn.query(
        'cards',
        where: 'id = ?',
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

      await txn.update(
        'cards',
        {
          'state': _serializeCardState(result.state),
          'due_at': result.dueAt.millisecondsSinceEpoch,
          'interval_days': result.intervalDays,
          'ease_factor': result.easeFactor,
          'review_count': reviewCount + 1,
        },
        where: 'id = ?',
        whereArgs: [cardId],
      );

      await txn.insert('review_logs', {
        'card_id': cardId,
        'deck_id': deckId,
        'rating': rating.value,
        'duration_ms': math.max(0, durationMs),
        'reviewed_at': now.millisecondsSinceEpoch,
      });
    });
  }

  Future<int> _ensureDeckId(Transaction txn, String deckName, int nowMs) async {
    final existing = await txn.query(
      'decks',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [deckName],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return existing.first['id']! as int;
    }
    return txn.insert('decks', {
      'name': deckName,
      'slug': null,
      'created_at': nowMs,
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
