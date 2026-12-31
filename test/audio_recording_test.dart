import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

class _FakeAudioBridge implements AudioPlatformBridge {
  _FakeAudioBridge({
    this.status = MicrophonePermissionStatus.notDetermined,
    this.nextRequestResult,
  });

  @override
  bool isSupported = true;

  MicrophonePermissionStatus status;
  MicrophonePermissionStatus? nextRequestResult;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  int startRecordingCalls = 0;
  int stopRecordingCalls = 0;
  int recordSeq = 0;
  String? lastRecordedPath;
  bool? lastRecordedTemporary;
  final List<String> playedPaths = [];
  int stopPlaybackCalls = 0;
  final List<String> deletedPaths = [];
  final StreamController<String> _completionController =
      StreamController<String>.broadcast();

  void emitPlaybackCompleted(String path) {
    _completionController.add(path);
  }

  void dispose() {
    _completionController.close();
  }

  @override
  Stream<String> get onPlaybackCompleted => _completionController.stream;

  @override
  Future<MicrophonePermissionStatus> getPermissionStatus() async => status;

  @override
  Future<MicrophonePermissionStatus> requestPermission() async {
    requestPermissionCalls++;
    status = nextRequestResult ?? status;
    return status;
  }

  @override
  Future<void> openAppSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<AudioRecordStartResult> startRecording({
    bool temporary = false,
  }) async {
    startRecordingCalls++;
    lastRecordedTemporary = temporary;
    final prefix = temporary ? '/tmp/voice_check' : '/files/card_audio';
    final path = '$prefix/rec_${++recordSeq}.m4a';
    lastRecordedPath = path;
    return AudioRecordStartResult(started: true, path: path);
  }

  @override
  Future<String?> stopRecording() async {
    stopRecordingCalls++;
    return lastRecordedPath;
  }

  @override
  Future<bool> startPlayback(String path) async {
    playedPaths.add(path);
    return true;
  }

  @override
  Future<void> stopPlayback() async {
    stopPlaybackCalls++;
  }

  @override
  Future<void> deleteAudioFile(String path) async {
    deletedPaths.add(path);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('AppAudioService', () {
    test(
      'blocks recording when denied/permanentlyDenied and requests only once when notDetermined',
      () async {
        final permanentBridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.permanentlyDenied,
        );
        addTearDown(permanentBridge.dispose);
        final permanentService = AppAudioService(bridge: permanentBridge);
        final permanentResult = await permanentService.startRecording();
        expect(permanentResult.started, isFalse);
        expect(permanentResult.permissionDenied, isTrue);
        expect(permanentBridge.requestPermissionCalls, 0);
        expect(permanentBridge.startRecordingCalls, 0);

        final deniedBridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.notDetermined,
          nextRequestResult: MicrophonePermissionStatus.denied,
        );
        addTearDown(deniedBridge.dispose);
        final deniedService = AppAudioService(bridge: deniedBridge);
        final deniedResult = await deniedService.startRecording();
        expect(deniedResult.started, isFalse);
        expect(deniedResult.permissionDenied, isTrue);
        expect(deniedBridge.requestPermissionCalls, 1);
        expect(deniedBridge.startRecordingCalls, 0);

        final grantBridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.notDetermined,
          nextRequestResult: MicrophonePermissionStatus.granted,
        );
        addTearDown(grantBridge.dispose);
        final grantService = AppAudioService(bridge: grantBridge);
        final grantResult = await grantService.startRecording(temporary: true);
        expect(grantResult.started, isTrue);
        expect(grantResult.path, '/tmp/voice_check/rec_1.m4a');
        expect(grantBridge.requestPermissionCalls, 1);
        expect(grantBridge.startRecordingCalls, 1);
        expect(grantBridge.lastRecordedTemporary, isTrue);
      },
    );
  });

  group('SQLite v3 -> v4 audio_path migration & repository persistence', () {
    test('upgrades v3 schema to v4 and persists audio_path', () async {
      final tempDir = await Directory.systemTemp.createTemp('recalldeck_v4_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbPath = p.join(tempDir.path, 'legacy_v3.db');

      // Build a minimal v3 database without audio_path.
      final legacyDb = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE decks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE,
                slug TEXT UNIQUE,
                sync_id TEXT UNIQUE,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL DEFAULT 0,
                deleted_at INTEGER,
                dirty INTEGER NOT NULL DEFAULT 1
              )
            ''');
            await db.execute('''
              CREATE TABLE cards (
                id TEXT PRIMARY KEY,
                deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
                term TEXT NOT NULL,
                reading TEXT NOT NULL,
                meaning TEXT NOT NULL,
                word_class TEXT NOT NULL DEFAULT '',
                example TEXT NOT NULL DEFAULT '',
                translation TEXT NOT NULL DEFAULT '',
                state TEXT NOT NULL DEFAULT 'new',
                due_at INTEGER,
                interval_days INTEGER NOT NULL DEFAULT 0,
                ease_factor REAL NOT NULL DEFAULT 2.5,
                review_count INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL DEFAULT 0,
                deleted_at INTEGER,
                dirty INTEGER NOT NULL DEFAULT 1
              )
            ''');
            await db.execute('''
              CREATE TABLE review_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                sync_id TEXT UNIQUE,
                card_id TEXT NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
                deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
                rating INTEGER NOT NULL,
                duration_ms INTEGER NOT NULL DEFAULT 0,
                reviewed_at INTEGER NOT NULL,
                dirty INTEGER NOT NULL DEFAULT 1
              )
            ''');
            await db.insert('decks', {
              'id': 1,
              'name': 'Listening Deck',
              'sync_id': 'deck_1',
              'created_at': 100,
              'updated_at': 100,
            });
            await db.insert('cards', {
              'id': 'c1',
              'deck_id': 1,
              'term': '音楽',
              'reading': 'おんがく',
              'meaning': 'music',
              'created_at': 100,
              'updated_at': 100,
            });
          },
        ),
      );
      await legacyDb.close();

      final upgradedDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      final repo = RecallRepository(upgradedDb);
      addTearDown(repo.close);

      var snapshot = await repo.loadSnapshot();
      expect(snapshot.browserCards.single.audioPath, '');

      final withAudio = snapshot.browserCards.single.copyWith(
        audioPath: '/files/card_audio/music.m4a',
      );
      await repo.updateCard(withAudio);

      snapshot = await repo.loadSnapshot();
      expect(
        snapshot.browserCards.single.audioPath,
        '/files/card_audio/music.m4a',
      );
      final queue = await repo.loadStudyQueue('Listening Deck');
      expect(queue.single.audioPath, '/files/card_audio/music.m4a');
    });
  });

  group('Audio UI flows', () {
    testWidgets(
      'CardEditorPage handles permanentlyDenied and records/plays/saves audioPath',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final deniedBridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.permanentlyDenied,
        );
        addTearDown(deniedBridge.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: CardEditorPage(
              audioService: AppAudioService(bridge: deniedBridge),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('card_audio_record_button')),
        );
        await tester.tap(find.byKey(const Key('card_audio_record_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('card_audio_permission_notice')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('card_audio_open_settings')));
        await tester.pump();
        expect(deniedBridge.openSettingsCalls, 1);

        // Granted recording + playback + save flow.
        final bridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.granted,
        );
        addTearDown(bridge.dispose);
        CardEditorResult? savedResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    savedResult = await Navigator.of(context)
                        .push<CardEditorResult>(
                          MaterialPageRoute(
                            builder: (_) => CardEditorPage(
                              audioService: AppAudioService(bridge: bridge),
                            ),
                          ),
                        );
                  },
                  child: const Text('Open editor'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open editor'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('card_field_term')), '猫');
        await tester.enterText(
          find.byKey(const Key('card_field_reading')),
          'ねこ',
        );
        await tester.enterText(
          find.byKey(const Key('card_field_meaning')),
          'cat',
        );

        await tester.ensureVisible(
          find.byKey(const Key('card_audio_record_button')),
        );
        await tester.tap(find.byKey(const Key('card_audio_record_button')));
        await tester.pumpAndSettle();
        expect(bridge.startRecordingCalls, 1);
        expect(bridge.lastRecordedTemporary, isFalse);

        await tester.tap(
          find.byKey(const Key('card_audio_stop_record_button')),
        );
        await tester.pumpAndSettle();
        expect(bridge.stopRecordingCalls, 1);

        await tester.tap(find.byKey(const Key('card_audio_play_button')));
        await tester.pumpAndSettle();
        expect(bridge.playedPaths, ['/files/card_audio/rec_1.m4a']);
        bridge.emitPlaybackCompleted('/files/card_audio/rec_1.m4a');
        await tester.pumpAndSettle();
        expect(find.text('Play audio'), findsOneWidget);

        await tester.tap(find.byKey(const Key('card_editor_save')));
        await tester.pumpAndSettle();

        expect(savedResult, isA<CardEditorSaved>());
        expect(
          (savedResult! as CardEditorSaved).card.audioPath,
          '/files/card_audio/rec_1.m4a',
        );
      },
    );

    testWidgets(
      'StudyPage plays card listening audio on Question side and cleans up temporary voice check on rate',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final bridge = _FakeAudioBridge(
          status: MicrophonePermissionStatus.granted,
        );
        addTearDown(bridge.dispose);
        final service = AppAudioService(bridge: bridge);

        const deck = Deck(
          name: 'Listening',
          cardCount: 2,
          newCount: 2,
          learnCount: 0,
          dueCount: 0,
        );
        const cards = [
          StudyCard(
            id: '1',
            term: '犬',
            reading: 'いぬ',
            meaning: 'dog',
            wordClass: 'Noun',
            example: '犬が走っています。',
            translation: 'The dog is running.',
            audioPath: '/files/card_audio/dog.m4a',
          ),
          StudyCard(
            id: '2',
            term: '鳥',
            reading: 'とり',
            meaning: 'bird',
            wordClass: 'Noun',
            example: '鳥が空を飛びます。',
            translation: 'Birds fly in the sky.',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: StudyPage(deck: deck, cards: cards, audioService: service),
          ),
        );
        await tester.pumpAndSettle();

        // Listening audio button visible on Question side before Show Answer.
        expect(
          find.byKey(const Key('study_play_card_audio')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('study_play_card_audio')));
        await tester.pumpAndSettle();
        expect(bridge.playedPaths, ['/files/card_audio/dog.m4a']);
        bridge.emitPlaybackCompleted('/files/card_audio/dog.m4a');
        await tester.pumpAndSettle();

        // Record temporary voice check and replay it.
        await tester.tap(find.byKey(const Key('study_record_voice_button')));
        await tester.pumpAndSettle();
        expect(bridge.startRecordingCalls, 1);
        expect(bridge.lastRecordedTemporary, isTrue);

        await tester.tap(find.byKey(const Key('study_record_voice_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('study_replay_voice_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('study_replay_voice_button')));
        await tester.pumpAndSettle();
        expect(bridge.playedPaths.last, '/tmp/voice_check/rec_1.m4a');

        // Advance to next card -> temp voice check clip is deleted and card 2 has no card audio button.
        await tester.tap(find.text('Show Answer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Good'));
        await tester.pumpAndSettle();

        expect(bridge.deletedPaths, contains('/tmp/voice_check/rec_1.m4a'));
        expect(find.byKey(const Key('study_play_card_audio')), findsNothing);
        expect(
          find.byKey(const Key('study_replay_voice_button')),
          findsNothing,
        );
      },
    );
  });
}
