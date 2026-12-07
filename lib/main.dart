import 'package:flutter/material.dart';

import 'models.dart';
import 'demo_data.dart';

void main() {
  runApp(const RecallDeckApp());
}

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

class RecallDeckApp extends StatelessWidget {
  const RecallDeckApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RecallDeck',
      theme: ThemeData(
        fontFamily: 'JetBrains Mono',
        colorScheme: ColorScheme.fromSeed(seedColor: Color(0xFF1E50A2)),
        scaffoldBackgroundColor: Color(0xFFF7F5EF),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      fontSize: 12,
      color: Color(0xFF565862),
      fontWeight: FontWeight.w500,
    );
    var totalCards = 0;
    for (final deck in demoDecks) {
      totalCards += deck.cardCount;
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('RecallDeck'),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            // Handle menu button press
          },
        ),
        actions: [IconButton(icon: const Icon(Icons.sync), onPressed: () {})],
        backgroundColor: Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 12),
            child: SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      deckSummary(demoDecks.length, totalCards),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      'New',
                      textAlign: TextAlign.right,
                      style: labelStyle,
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      'Learn',
                      textAlign: TextAlign.right,
                      style: labelStyle,
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      'Due',
                      textAlign: TextAlign.right,
                      style: labelStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: demoDecks.length,
              itemBuilder: (context, index) => DeckRow(deck: demoDecks[index]),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {},
        backgroundColor: Color(0xFF1E50A2),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: const SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            'Studied 24 cards in 4 min today',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF565862),
              height: 18 / 13,
            ),
          ),
        ),
      ),
    );
  }
}

class DeckRow extends StatelessWidget {
  const DeckRow({super.key, required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => StudyPage(deck: deck, cards: demoCards),
          ),
        );
      },
      child: Padding(
        padding: EdgeInsets.only(left: 16, right: 12),
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deck.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        color: Color(0xFF1B1C22),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '${deck.cardCount} cards',
                      style: TextStyle(fontSize: 13, color: Color(0xFF565862)),
                    ),
                  ],
                ),
              ),
              CountCell(count: deck.newCount, color: Color(0xFF1E50A2)),
              CountCell(count: deck.learnCount, color: Color(0xFFBE3119)),
              CountCell(count: deck.dueCount, color: Color(0xFF00763F)),
            ],
          ),
        ),
      ),
    );
  }
}

class CountCell extends StatelessWidget {
  const CountCell({super.key, required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      child: Text(
        '$count',
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 15,
          color: count == 0 ? Color(0xFF6C6E78) : color,
          fontWeight: count == 0 ? FontWeight.w400 : FontWeight.w500,
        ),
      ),
    );
  }
}

class StudyPage extends StatefulWidget {
  const StudyPage({super.key, required this.deck, required this.cards});

  final Deck deck;
  final List<StudyCard> cards;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  bool showAnswer = false;
  int index = 0;
  void rate() {
    setState(() {
      index++;
      showAnswer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (index == widget.cards.length) {
      return FinishedView(deck: widget.deck);
    }
    final card = widget.cards[index];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck.name),
        backgroundColor: Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Container(
            height: 32,
            color: Color(0xFFDDE5F3),
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '${widget.deck.newCount}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1E50A2),
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      '${widget.deck.learnCount}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFBE3119),
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      '${widget.deck.dueCount}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF00763F),
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
                Text(
                  '00:12',
                  style: TextStyle(fontSize: 13, color: Color(0xFF565862)),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Color(0xFFDCD8CC)),
                ),
                child: Column(
                  children: [
                    SizedBox(height: 136),
                    Opacity(
                      opacity: showAnswer ? 1 : 0,
                      child: Text(
                        card.reading,
                        style: TextStyle(
                          fontSize: 16,
                          color: Color(0xFF565862),
                        ),
                      ),
                    ),
                    Text(
                      card.term,
                      style: TextStyle(fontSize: 72, color: Color(0xFF1B1C22)),
                    ),
                    if (showAnswer) AnswerDetails(card: card),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 64,
          child: showAnswer
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: RatingButton(
                        label: 'Again',
                        interval: '< 10 min',
                        color: Color(0xFFBE3119),
                        onPressed: rate,
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Hard',
                        interval: '4 d',
                        color: Color(0xFF4A4F5C),
                        onPressed: rate,
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Good',
                        interval: '9 d',
                        color: Color(0xFF00763F),
                        onPressed: rate,
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Easy',
                        interval: '16 d',
                        color: Color(0xFF1E50A2),
                        onPressed: rate,
                      ),
                    ),
                  ],
                )
              : FilledButton(
                  onPressed: () {
                    setState(() {
                      showAnswer = true;
                    });
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Color(0xFF1E50A2),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(),
                  ),
                  child: Text(
                    'Show Answer',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ),
        ),
      ),
    );
  }
}

class FinishedView extends StatelessWidget {
  const FinishedView({super.key, required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(deck.name),
        backgroundColor: Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'お疲れさま',
              style: TextStyle(fontSize: 44, color: Color(0xFF1B1C22)),
            ),
            SizedBox(height: 8),
            Text(
              'Good work! This deck is done for today.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Color(0xFF565862)),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 64,
          child: FilledButton(
            onPressed: () {
              Navigator.pop(context);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Color(0xFF1E50A2),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(),
            ),
            child: Text(
              'Back to decks',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }
}

class AnswerDetails extends StatelessWidget {
  const AnswerDetails({super.key, required this.card});

  final StudyCard card;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(height: 12),
        Container(width: 288, height: 1, color: Color(0xFFDCD8CC)),
        SizedBox(height: 24),
        Text(
          card.meaning,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w500,
            color: Color(0xFF1B1C22),
          ),
        ),
        SizedBox(height: 4),
        Text(
          card.wordClass,
          style: TextStyle(fontSize: 13, color: Color(0xFF565862)),
        ),
        SizedBox(height: 30),
        Text(
          card.example,
          style: TextStyle(fontSize: 16, color: Color(0xFF1B1C22)),
        ),
        SizedBox(height: 4),
        Text(
          card.translation,
          style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
        ),
      ],
    );
  }
}

class RatingButton extends StatelessWidget {
  const RatingButton({
    super.key,
    required this.label,
    required this.interval,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final String interval;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(interval, style: TextStyle(fontSize: 12)),
          SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
