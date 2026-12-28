import 'models.dart';

String formatThousands(int n) {
  final s = '$n';
  var result = '';
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      result += ',';
    }
    result += s[i];
  }
  return result;
}

String deckSummary(int deckCount, int cardCount) {
  final deckLabel = deckCount == 1 ? 'deck' : 'decks';
  final cardLabel = cardCount == 1 ? 'card' : 'cards';
  return '$deckCount $deckLabel · ${formatThousands(cardCount)} $cardLabel';
}

int totalCardsCount(List<Deck> decks) {
  var total = 0;
  for (final deck in decks) {
    total += deck.cardCount;
  }
  return total;
}

int totalDueToday(List<Deck> decks) {
  var total = 0;
  for (final deck in decks) {
    total += deck.newCount + deck.learnCount + deck.dueCount;
  }
  return total;
}

String dueTodaySummary(int count) {
  final cardLabel = count == 1 ? 'card' : 'cards';
  return '${formatThousands(count)} $cardLabel due today';
}

String cardCountLabel(int count) {
  final cardLabel = count == 1 ? 'card' : 'cards';
  return '${formatThousands(count)} $cardLabel';
}

List<BrowserCard> filterBrowserCards(
  List<BrowserCard> cards, {
  String query = '',
  String? deckName,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return cards.where((card) {
    if (deckName != null && card.deckName != deckName) {
      return false;
    }
    if (normalizedQuery.isEmpty) {
      return true;
    }
    return card.term.toLowerCase().contains(normalizedQuery) ||
        card.reading.toLowerCase().contains(normalizedQuery) ||
        card.meaning.toLowerCase().contains(normalizedQuery);
  }).toList();
}

String cardInfoSummary(BrowserCard card) {
  final status = switch (card.dueStatus) {
    CardDueStatus.dueToday => 'Due today',
    CardDueStatus.learn => 'Learning',
    CardDueStatus.newCard => 'New card',
    CardDueStatus.scheduled => 'Due in ${card.dueLabel}',
  };
  final reviews = card.reviewCount == 1
      ? 'reviewed 1 time'
      : 'reviewed ${formatThousands(card.reviewCount)} times';
  return '$status · $reviews';
}

String reviewActivitySummary(int totalReviews, int dayCount) {
  final reviewLabel = totalReviews == 1 ? 'review' : 'reviews';
  final avg = dayCount > 0 ? (totalReviews / dayCount).round() : 0;
  return '${formatThousands(totalReviews)} $reviewLabel · '
      '${formatThousands(avg)} per day';
}

List<int> cardCountPercentages(
  int newCount,
  int learningCount,
  int youngCount,
  int matureCount,
) {
  final total = newCount + learningCount + youngCount + matureCount;
  if (total == 0) {
    return const [0, 0, 0, 0];
  }
  return [
    (newCount * 100 / total).round(),
    (learningCount * 100 / total).round(),
    (youngCount * 100 / total).round(),
    (matureCount * 100 / total).round(),
  ];
}

String homeDueSubtitle(int dueCount) {
  if (dueCount <= 0) {
    return 'All caught up';
  }
  final cardLabel = dueCount == 1 ? 'card' : 'cards';
  final minutes = (dueCount / 7).round().clamp(1, 9999);
  return '${formatThousands(dueCount)} $cardLabel due '
      '(${formatThousands(minutes)} min)';
}

String catalogDeckCountLabel(int count) {
  final deckLabel = count == 1 ? 'deck' : 'decks';
  return '${formatThousands(count)} $deckLabel available';
}

List<CatalogDeck> filterCatalogDecks(
  List<CatalogDeck> decks, {
  String query = '',
  String? level,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return decks.where((deck) {
    if (level != null && deck.level != level) {
      return false;
    }
    if (normalizedQuery.isEmpty) {
      return true;
    }
    return deck.name.toLowerCase().contains(normalizedQuery) ||
        deck.description.toLowerCase().contains(normalizedQuery) ||
        deck.level.toLowerCase().contains(normalizedQuery);
  }).toList();
}

String studiedTodaySummary(int reviewedCount, int studyMinutes) {
  if (reviewedCount <= 0) {
    return 'No cards studied today yet';
  }
  final cardLabel = reviewedCount == 1 ? 'card' : 'cards';
  return 'Studied ${formatThousands(reviewedCount)} $cardLabel '
      'in ${formatThousands(studyMinutes)} min today';
}

String formatIntervalDays(int days) {
  if (days >= 60) {
    return '${(days / 30).round()} mo';
  }
  return '$days d';
}

String formatSyncAgo(DateTime syncedAt, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toUtc();
  final diff = current.difference(syncedAt.toUtc());
  if (diff.inSeconds < 60) {
    return 'Synced just now';
  }
  if (diff.inMinutes < 60) {
    return 'Synced ${diff.inMinutes} min ago';
  }
  if (diff.inHours < 24) {
    return 'Synced ${diff.inHours} hr ago';
  }
  return 'Synced ${diff.inDays} d ago';
}
