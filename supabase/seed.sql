insert into public.catalog_decks (
  slug,
  name,
  description,
  level,
  author_name,
  is_official,
  status,
  version
)
values
  (
    'jlpt-n5-vocab',
    'JLPT N5 Vocabulary',
    'Essential beginner vocabulary for JLPT N5.',
    'N5',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'jlpt-n4-vocab',
    'JLPT N4 Vocabulary',
    'Everyday vocabulary for JLPT N4 reading and listening.',
    'N4',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'jlpt-n3-vocab',
    'JLPT N3 Vocabulary',
    'Core intermediate vocabulary for JLPT N3 reading and listening.',
    'N3',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'jlpt-n2-vocab',
    'JLPT N2 Vocabulary',
    'Upper-intermediate vocabulary for JLPT N2 articles and work.',
    'N2',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'travel-phrases',
    'Travel Phrases',
    'Practical Japanese phrases for hotels, trains, and restaurants.',
    'Conversation',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'katakana-loanwords',
    'Katakana Loanwords',
    'Everyday gairaigo loanwords written in katakana.',
    'N5',
    'RecallDeck',
    true,
    'published',
    1
  ),
  (
    'kanji-basics',
    '漢字の基本',
    'Foundational kanji readings and meanings for daily reading.',
    'Kanji',
    'RecallDeck',
    true,
    'published',
    1
  )
on conflict (slug) do update set
  name = excluded.name,
  description = excluded.description,
  level = excluded.level,
  author_name = excluded.author_name,
  is_official = excluded.is_official,
  status = excluded.status,
  version = excluded.version,
  updated_at = now();

insert into public.catalog_cards (
  deck_slug,
  card_key,
  term,
  reading,
  meaning,
  word_class,
  example,
  translation,
  position
)
values
  -- JLPT N5 Vocabulary (10)
  ('jlpt-n5-vocab', 'n5_1', '勉強', 'べんきょう', 'study; learning', 'Noun · suru verb', '毎日、日本語を勉強します。', 'I study Japanese every day.', 1),
  ('jlpt-n5-vocab', 'n5_2', '学校', 'がっこう', 'school', 'Noun', '学校は家の近くにあります。', 'The school is near my house.', 2),
  ('jlpt-n5-vocab', 'n5_3', '先生', 'せんせい', 'teacher', 'Noun', '先生は教室にいます。', 'The teacher is in the classroom.', 3),
  ('jlpt-n5-vocab', 'n5_4', '友達', 'ともだち', 'friend', 'Noun', '友達と映画を見ました。', 'I watched a movie with a friend.', 4),
  ('jlpt-n5-vocab', 'n5_5', '食べる', 'たべる', 'to eat', 'Ichidan verb', '朝ご飯を食べます。', 'I eat breakfast.', 5),
  ('jlpt-n5-vocab', 'n5_6', '水', 'みず', 'water', 'Noun', '冷たい水をください。', 'Please give me cold water.', 6),
  ('jlpt-n5-vocab', 'n5_7', '本', 'ほん', 'book', 'Noun', '図書館で本を借りました。', 'I borrowed a book from the library.', 7),
  ('jlpt-n5-vocab', 'n5_8', '時間', 'じかん', 'time; hour', 'Noun', '今日は時間がありません。', 'I do not have time today.', 8),
  ('jlpt-n5-vocab', 'n5_9', '毎日', 'まいにち', 'every day', 'Noun · Adverb', '毎日、朝に散歩します。', 'I take a walk every morning.', 9),
  ('jlpt-n5-vocab', 'n5_10', '車', 'くるま', 'car', 'Noun', '父は新しい車を買いました。', 'My father bought a new car.', 10),

  -- JLPT N4 Vocabulary (10)
  ('jlpt-n4-vocab', 'n4_1', '飲む', 'のむ', 'to drink', 'Godan verb', '水をたくさん飲みます。', 'I drink a lot of water.', 1),
  ('jlpt-n4-vocab', 'n4_2', '電車', 'でんしゃ', 'train', 'Noun', '電車で東京へ行きます。', 'I go to Tokyo by train.', 2),
  ('jlpt-n4-vocab', 'n4_3', '天気', 'てんき', 'weather', 'Noun', '今日はいい天気ですね。', 'The weather is nice today.', 3),
  ('jlpt-n4-vocab', 'n4_4', '会社', 'かいしゃ', 'company; office', 'Noun', 'バスで会社に通っています。', 'I commute to the office by bus.', 4),
  ('jlpt-n4-vocab', 'n4_5', '病院', 'びょういん', 'hospital', 'Noun', '熱があるので病院に行きます。', 'I have a fever, so I am going to the hospital.', 5),
  ('jlpt-n4-vocab', 'n4_6', '旅行', 'りょこう', 'travel; trip', 'Noun · suru verb', '来月、京都へ旅行します。', 'Next month, I will travel to Kyoto.', 6),
  ('jlpt-n4-vocab', 'n4_7', '地図', 'ちず', 'map', 'Noun', 'スマホで地図を見ました。', 'I looked at the map on my smartphone.', 7),
  ('jlpt-n4-vocab', 'n4_8', '説明', 'せつめい', 'explanation', 'Noun · suru verb', '先生が分かりやすく説明しました。', 'The teacher explained it clearly.', 8),
  ('jlpt-n4-vocab', 'n4_9', '練習', 'れんしゅう', 'practice', 'Noun · suru verb', 'ピアノを毎日練習しています。', 'I practice the piano every day.', 9),
  ('jlpt-n4-vocab', 'n4_10', '親切', 'しんせつ', 'kind; friendly', 'Na-adjective', '駅員さんはとても親切でした。', 'The station attendant was very kind.', 10),

  -- JLPT N3 Vocabulary (12)
  ('jlpt-n3-vocab', 'n3_1', '経験', 'けいけん', 'experience', 'Noun · suru verb', 'いい経験になりました。', 'It was a good experience.', 1),
  ('jlpt-n3-vocab', 'n3_2', '準備', 'じゅんび', 'preparation', 'Noun · suru verb', '旅行の準備をします。', 'I prepare for the trip.', 2),
  ('jlpt-n3-vocab', 'n3_3', '約束', 'やくそく', 'promise; appointment', 'Noun · suru verb', '友達と約束があります。', 'I have plans with a friend.', 3),
  ('jlpt-n3-vocab', 'n3_4', '関係', 'かんけい', 'relationship; connection', 'Noun · suru verb', '二人はとてもいい関係です。', 'The two of them have a very good relationship.', 4),
  ('jlpt-n3-vocab', 'n3_5', '意見', 'いけん', 'opinion; view', 'Noun', '会議で自分の意見を言いました。', 'I shared my opinion at the meeting.', 5),
  ('jlpt-n3-vocab', 'n3_6', '理由', 'りゆう', 'reason', 'Noun', '遅れた理由を教えてください。', 'Please tell me the reason you were late.', 6),
  ('jlpt-n3-vocab', 'n3_7', '習慣', 'しゅうかん', 'habit; custom', 'Noun', '早起きの習慣をつけたいです。', 'I want to build the habit of waking up early.', 7),
  ('jlpt-n3-vocab', 'n3_8', '努力', 'どりょく', 'effort', 'Noun · suru verb', '目標のために努力しています。', 'I am putting in effort toward my goal.', 8),
  ('jlpt-n3-vocab', 'n3_9', '複雑', 'ふくざつ', 'complex; complicated', 'Na-adjective', 'この手続きは少し複雑です。', 'This procedure is a bit complicated.', 9),
  ('jlpt-n3-vocab', 'n3_10', '相談', 'そうだん', 'consultation; advice', 'Noun · suru verb', '先輩に進路を相談しました。', 'I consulted my senior about my career path.', 10),
  ('jlpt-n3-vocab', 'n3_11', '確認', 'かくにん', 'confirmation; check', 'Noun · suru verb', 'メールの内容を確認してください。', 'Please check the contents of the email.', 11),
  ('jlpt-n3-vocab', 'n3_12', '解決', 'かいけつ', 'resolution; solution', 'Noun · suru verb', 'みんなで問題を解決しました。', 'Everyone worked together to solve the problem.', 12),

  -- JLPT N2 Vocabulary (10)
  ('jlpt-n2-vocab', 'n2_1', '改善', 'かいぜん', 'improvement', 'Noun · suru verb', '作業のやり方を改善しました。', 'We improved the way we do the work.', 1),
  ('jlpt-n2-vocab', 'n2_2', '影響', 'えいきょう', 'influence; impact', 'Noun · suru verb', '台風が交通に影響を与えました。', 'The typhoon affected transportation.', 2),
  ('jlpt-n2-vocab', 'n2_3', '表現', 'ひょうげん', 'expression', 'Noun · suru verb', '日本語の自然な表現を学びます。', 'I learn natural Japanese expressions.', 3),
  ('jlpt-n2-vocab', 'n2_4', '構成', 'こうせい', 'structure; composition', 'Noun · suru verb', '記事の構成を先に考えます。', 'I think about the structure of the article first.', 4),
  ('jlpt-n2-vocab', 'n2_5', '対策', 'たいさく', 'countermeasure; step', 'Noun', '試験に向けて対策を立てました。', 'I put together a plan to prepare for the exam.', 5),
  ('jlpt-n2-vocab', 'n2_6', '調査', 'ちょうさ', 'survey; investigation', 'Noun · suru verb', '市場について調査を行います。', 'We will conduct research on the market.', 6),
  ('jlpt-n2-vocab', 'n2_7', '効率', 'こうりつ', 'efficiency', 'Noun', '仕事の効率が上がりました。', 'Work efficiency has improved.', 7),
  ('jlpt-n2-vocab', 'n2_8', '責任', 'せきにん', 'responsibility', 'Noun', '自分の行動に責任を持ちます。', 'I take responsibility for my own actions.', 8),
  ('jlpt-n2-vocab', 'n2_9', '維持', 'いじ', 'maintenance; preservation', 'Noun · suru verb', '健康を維持するために運動します。', 'I exercise to maintain my health.', 9),
  ('jlpt-n2-vocab', 'n2_10', '評価', 'ひょうか', 'evaluation; assessment', 'Noun · suru verb', '新しいサービスが高く評価された。', 'The new service was highly rated.', 10),

  -- Travel Phrases (10)
  ('travel-phrases', 'tr_1', '切符', 'きっぷ', 'ticket', 'Noun', '東京までの切符を買います。', 'I buy a ticket to Tokyo.', 1),
  ('travel-phrases', 'tr_2', '予約', 'よやく', 'reservation', 'Noun · suru verb', 'ホテルの予約があります。', 'I have a hotel reservation.', 2),
  ('travel-phrases', 'tr_3', '出口', 'でぐち', 'exit', 'Noun', '北出口を出てください。', 'Please take the north exit.', 3),
  ('travel-phrases', 'tr_4', '入口', 'いりぐち', 'entrance', 'Noun', '美術館の入口で待ちます。', 'I will wait at the museum entrance.', 4),
  ('travel-phrases', 'tr_5', '荷物', 'にもつ', 'luggage; baggage', 'Noun', '荷物を預けることはできますか。', 'Can I leave my luggage here?', 5),
  ('travel-phrases', 'tr_6', '空港', 'くうこう', 'airport', 'Noun', '空港までバスで一時間かかります。', 'It takes an hour to get to the airport by bus.', 6),
  ('travel-phrases', 'tr_7', '両替', 'りょうがえ', 'currency exchange', 'Noun · suru verb', '円に両替したいです。', 'I would like to exchange money into yen.', 7),
  ('travel-phrases', 'tr_8', '案内', 'あんない', 'guidance; information', 'Noun · suru verb', '案内所で地図をもらいました。', 'I got a map at the information desk.', 8),
  ('travel-phrases', 'tr_9', '乗り換え', 'のりかえ', 'transfer (transit)', 'Noun', '次の駅で乗り換えます。', 'I will transfer at the next station.', 9),
  ('travel-phrases', 'tr_10', '遅れる', 'おくれる', 'to be late; delayed', 'Ichidan verb', '電車が五分遅れています。', 'The train is delayed by five minutes.', 10),

  -- Katakana Loanwords (10)
  ('katakana-loanwords', 'kt_1', 'コーヒー', 'こーひー', 'coffee', 'Noun', '朝にコーヒーを飲みます。', 'I drink coffee in the morning.', 1),
  ('katakana-loanwords', 'kt_2', 'コンビニ', 'こんびに', 'convenience store', 'Noun', '駅の近くにコンビニがあります。', 'There is a convenience store near the station.', 2),
  ('katakana-loanwords', 'kt_3', 'ノート', 'のーと', 'notebook', 'Noun', 'ノートにメモを書きます。', 'I write notes in my notebook.', 3),
  ('katakana-loanwords', 'kt_4', 'パソコン', 'ぱそこん', 'personal computer', 'Noun', 'パソコンで資料を作ります。', 'I create documents on my computer.', 4),
  ('katakana-loanwords', 'kt_5', 'スマホ', 'すまほ', 'smartphone', 'Noun', 'スマホで単語を調べます。', 'I look up words on my smartphone.', 5),
  ('katakana-loanwords', 'kt_6', 'カメラ', 'かめら', 'camera', 'Noun', '旅行にカメラを持っていきます。', 'I bring a camera on the trip.', 6),
  ('katakana-loanwords', 'kt_7', 'レストラン', 'れすとらん', 'restaurant', 'Noun', '静かなレストランで夕食を食べた。', 'I had dinner at a quiet restaurant.', 7),
  ('katakana-loanwords', 'kt_8', 'タクシー', 'たくしー', 'taxi', 'Noun', '雨が強いのでタクシーに乗ります。', 'It is raining heavily, so I will take a taxi.', 8),
  ('katakana-loanwords', 'kt_9', 'ホテル', 'ほてる', 'hotel', 'Noun', '駅前のホテルに泊まります。', 'I am staying at a hotel in front of the station.', 9),
  ('katakana-loanwords', 'kt_10', 'パン', 'ぱん', 'bread', 'Noun', '朝はパンと牛乳を食べます。', 'I have bread and milk in the morning.', 10),

  -- Kanji Basics (10)
  ('kanji-basics', 'kj_1', '漢字', 'かんじ', 'kanji', 'Noun', 'この漢字は難しいです。', 'This kanji is difficult.', 1),
  ('kanji-basics', 'kj_2', '山', 'やま', 'mountain', 'Noun', '週末に高い山へ登ります。', 'I will climb a tall mountain this weekend.', 2),
  ('kanji-basics', 'kj_3', '川', 'かわ', 'river', 'Noun', '町の中を大きな川が流れています。', 'A big river flows through the town.', 3),
  ('kanji-basics', 'kj_4', '火', 'ひ', 'fire; flame', 'Noun', '火に気をつけてください。', 'Please be careful with fire.', 4),
  ('kanji-basics', 'kj_5', '木', 'き', 'tree; wood', 'Noun', '公園に古い木があります。', 'There is an old tree in the park.', 5),
  ('kanji-basics', 'kj_6', '空', 'そら', 'sky', 'Noun', '今日の空は真っ青です。', 'The sky today is deep blue.', 6),
  ('kanji-basics', 'kj_7', '雨', 'あめ', 'rain', 'Noun', '午後から雨が降るそうです。', 'I heard it will rain starting this afternoon.', 7),
  ('kanji-basics', 'kj_8', '花', 'はな', 'flower', 'Noun', '春になると桜の花が咲きます。', 'Cherry blossoms bloom when spring arrives.', 8),
  ('kanji-basics', 'kj_9', '道', 'みち', 'road; street; path', 'Noun', 'この道をまっすぐ進んでください。', 'Please go straight down this road.', 9),
  ('kanji-basics', 'kj_10', '海', 'うみ', 'sea; ocean', 'Noun', '夏休みに海で泳ぎました。', 'I swam in the sea during summer vacation.', 10)
on conflict (card_key) do update set
  deck_slug = excluded.deck_slug,
  term = excluded.term,
  reading = excluded.reading,
  meaning = excluded.meaning,
  word_class = excluded.word_class,
  example = excluded.example,
  translation = excluded.translation,
  position = excluded.position;

update public.catalog_decks d
set card_count = (
  select count(*)::integer
  from public.catalog_cards c
  where c.deck_slug = d.slug
),
updated_at = now();
