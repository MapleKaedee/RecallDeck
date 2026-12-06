import 'models.dart';

const demoCards = [
  StudyCard(
    term: '勉強',
    reading: 'べんきょう',
    meaning: 'study; learning',
    wordClass: 'Noun · suru verb',
    example: '毎日、日本語を勉強します。',
    translation: 'I study Japanese every day.',
  ),
  StudyCard(
    term: '先生',
    reading: 'せんせい',
    meaning: 'teacher',
    wordClass: 'Noun',
    example: '先生は教室にいます。',
    translation: 'The teacher is in the classroom.',
  ),
  StudyCard(
    term: '食べる',
    reading: 'たべる',
    meaning: 'to eat',
    wordClass: 'Ichidan verb',
    example: '朝ご飯を食べます。',
    translation: 'I eat breakfast.',
  ),
];

const demoDecks = [
  Deck(
    name: 'JLPT N5 Vocabulary',
    cardCount: 684,
    newCount: 10,
    learnCount: 4,
    dueCount: 38,
  ),
  Deck(
    name: 'JLPT N4 Vocabulary',
    cardCount: 632,
    newCount: 15,
    learnCount: 0,
    dueCount: 12,
  ),
  Deck(name: '日常会話', cardCount: 148, newCount: 5, learnCount: 2, dueCount: 0),
  Deck(name: '漢字の基本', cardCount: 240, newCount: 0, learnCount: 0, dueCount: 0),
  Deck(
    name: 'Food & Travel',
    cardCount: 96,
    newCount: 8,
    learnCount: 0,
    dueCount: 6,
  ),
];
