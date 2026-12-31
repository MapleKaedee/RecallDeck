import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'account_page.dart';
import 'card_browser_page.dart';
import 'card_editor_page.dart';
import 'config/supabase_config.dart';
import 'create_deck_dialog.dart';
import 'data/app_database.dart';
import 'data/app_updater.dart';
import 'data/audio_service.dart';
import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/cloud_sync_models.dart';
import 'data/cloud_sync_service.dart';
import 'data/deck_file_service.dart';
import 'data/deck_package.dart';
import 'data/notification_service.dart';
import 'data/recall_repository.dart';
import 'data/srs_scheduler.dart';
import 'data/supabase_auth_client.dart';
import 'delete_dialog.dart';
import 'demo_data.dart';
import 'download_decks_page.dart';
import 'formatters.dart';
import 'import_deck_dialog.dart';
import 'models.dart';
import 'notification_settings_dialog.dart';
import 'publish_deck_page.dart';
import 'sidebar.dart';
import 'statistics_page.dart';
import 'streak_dialog.dart';
import 'update_dialog.dart';

export 'account_page.dart';
export 'card_browser_page.dart';
export 'card_editor_page.dart';
export 'config/supabase_config.dart';
export 'create_deck_dialog.dart';
export 'data/app_database.dart';
export 'data/app_updater.dart';
export 'data/audio_service.dart';
export 'data/auth_session_store.dart';
export 'data/catalog_api_client.dart';
export 'data/cloud_sync_models.dart';
export 'data/cloud_sync_service.dart';
export 'data/deck_file_service.dart';
export 'data/deck_package.dart';
export 'data/notification_service.dart';
export 'data/recall_repository.dart';
export 'data/recall_time.dart';
export 'data/reminder_schedule.dart';
export 'data/srs_scheduler.dart';
export 'data/study_streak.dart';
export 'data/supabase_auth_client.dart';
export 'delete_dialog.dart';
export 'download_decks_page.dart';
export 'formatters.dart';
export 'import_deck_dialog.dart';
export 'moderation_queue_page.dart';
export 'my_submissions_page.dart';
export 'notification_settings_dialog.dart';
export 'publish_deck_page.dart';
export 'sidebar.dart';
export 'statistics_page.dart';
export 'streak_dialog.dart';
export 'update_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  RecallRepository? repository;
  AuthSessionStore sessionStore = MemoryAuthSessionStore();
  if (!kIsWeb) {
    final db = await AppDatabase.open();
    repository = RecallRepository(db);
    sessionStore = SqliteAuthSessionStore(db);
  }
  final supabaseConfig = SupabaseConfig.fromEnvironment();
  final catalogApiClient = supabaseConfig == null
      ? null
      : CatalogApiClient(
          baseUrl: supabaseConfig.url,
          publishableKey: supabaseConfig.publishableKey,
        );
  final authClient = supabaseConfig == null
      ? null
      : SupabaseAuthClient(
          baseUrl: supabaseConfig.url,
          publishableKey: supabaseConfig.publishableKey,
          sessionStore: sessionStore,
        );
  final cloudSyncClient = supabaseConfig == null
      ? null
      : CloudSyncClient(
          baseUrl: supabaseConfig.url,
          publishableKey: supabaseConfig.publishableKey,
        );
  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final appUpdater = isAndroid ? AppUpdater() : null;
  final notificationService = isAndroid ? AppNotificationService() : null;
  final audioService = isAndroid ? AppAudioService() : null;
  runApp(
    RecallDeckApp(
      decks: const [],
      cards: const [],
      browserCards: const [],
      repository: repository,
      catalogApiClient: catalogApiClient,
      authClient: authClient,
      cloudSyncClient: cloudSyncClient,
      deckFileService: const PlatformDeckFileService(),
      appUpdater: appUpdater,
      notificationService: notificationService,
      audioService: audioService,
    ),
  );
}

class RecallDeckApp extends StatelessWidget {
  const RecallDeckApp({
    super.key,
    this.decks = demoDecks,
    this.cards = demoCards,
    this.browserCards = demoBrowserCards,
    this.repository,
    this.catalogApiClient,
    this.authClient,
    this.cloudSyncClient,
    this.deckFileService,
    this.appUpdater,
    this.notificationService,
    this.audioService,
    this.initialStreak,
  });

  final List<Deck> decks;
  final List<StudyCard> cards;
  final List<BrowserCard> browserCards;
  final RecallRepository? repository;
  final CatalogApiClient? catalogApiClient;
  final SupabaseAuthClient? authClient;
  final CloudSyncClient? cloudSyncClient;
  final DeckFileService? deckFileService;
  final AppUpdater? appUpdater;
  final AppNotificationService? notificationService;
  final AppAudioService? audioService;
  final StudyStreak? initialStreak;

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
      home: RecallDeckShell(
        decks: decks,
        cards: cards,
        browserCards: browserCards,
        repository: repository,
        catalogApiClient: catalogApiClient,
        authClient: authClient,
        cloudSyncClient: cloudSyncClient,
        deckFileService: deckFileService,
        appUpdater: appUpdater,
        notificationService: notificationService,
        audioService: audioService,
        initialStreak: initialStreak,
      ),
    );
  }
}

class RecallDeckShell extends StatefulWidget {
  const RecallDeckShell({
    super.key,
    this.decks = demoDecks,
    this.cards = demoCards,
    this.browserCards = demoBrowserCards,
    this.catalogDecks = demoCatalogDecks,
    this.storageStatus = 'Stored locally · Offline ready',
    this.repository,
    this.catalogApiClient,
    this.authClient,
    this.cloudSyncClient,
    this.deckFileService,
    this.appUpdater,
    this.notificationService,
    this.audioService,
    this.initialStreak,
  });

  final List<Deck> decks;
  final List<StudyCard> cards;
  final List<BrowserCard> browserCards;
  final List<CatalogDeck> catalogDecks;
  final String storageStatus;
  final RecallRepository? repository;
  final CatalogApiClient? catalogApiClient;
  final SupabaseAuthClient? authClient;
  final CloudSyncClient? cloudSyncClient;
  final DeckFileService? deckFileService;
  final AppUpdater? appUpdater;
  final AppNotificationService? notificationService;
  final AppAudioService? audioService;
  final StudyStreak? initialStreak;

  @override
  State<RecallDeckShell> createState() => _RecallDeckShellState();
}

class _RecallDeckShellState extends State<RecallDeckShell> {
  static const _knownCatalogLevels = <String>[
    'N5',
    'N4',
    'N3',
    'N2',
    'N1',
    'Kanji',
    'Conversation',
  ];

  AppDestination _destination = AppDestination.decks;
  bool _isCatalogOffline = false;
  bool _isDemoOffline = false;
  bool _isLoading = false;
  bool _isSyncing = false;
  List<CatalogDeck> _catalogDecks = const [];
  bool _hasLoadedCatalog = false;
  bool _isCatalogLoading = false;
  String? _catalogErrorMessage;
  Set<String> _downloadingSlugs = <String>{};
  AuthSession? _authSession;
  late final ValueNotifier<CloudSyncUiState> _syncUiState;
  late final ValueNotifier<List<Deck>> _decksNotifier;
  late List<Deck> _decks;
  late List<BrowserCard> _browserCards;
  DeckStatistics _allDeckStats = demoAllDeckStatistics;
  Map<String, DeckStatistics> _statsByDeck = demoDeckStatisticsByName;
  AppUpdateRelease? _availableUpdate;
  AppVersion? _installedVersion;
  bool _updateBannerDismissed = false;
  bool _isCheckingUpdate = false;
  bool _hasCheckedNotificationPermission = false;
  StudyStreak _studyStreak = demoStudyStreak;
  String _todaySummary = 'Studied 24 cards in 4 min today';

  DeckStatistics _emptyDeckStatistics() {
    return DeckStatistics(
      reviewedToday: 0,
      studyMinutes: 0,
      recallRatePercent: 0,
      newCount: 0,
      learningCount: 0,
      youngCount: 0,
      matureCount: 0,
      activityByRange: {
        ReviewActivityRange.days30: ReviewActivitySeries(
          bars: List<int>.filled(30, 0),
          dayCount: 30,
          yMax: 10,
          startLabel: '',
          midLabel: '',
          endLabel: 'Today',
        ),
        ReviewActivityRange.months3: ReviewActivitySeries(
          bars: List<int>.filled(13, 0),
          dayCount: 90,
          yMax: 10,
          startLabel: '',
          midLabel: '',
          endLabel: 'Today',
        ),
        ReviewActivityRange.year1: ReviewActivitySeries(
          bars: List<int>.filled(12, 0),
          dayCount: 365,
          yMax: 10,
          startLabel: '',
          midLabel: '',
          endLabel: 'Today',
        ),
      },
      progressRows: const [],
    );
  }

  @override
  void initState() {
    super.initState();
    _decks = List<Deck>.of(widget.decks);
    _decksNotifier = ValueNotifier<List<Deck>>(_decks);
    _syncUiState = ValueNotifier<CloudSyncUiState>(CloudSyncUiState.signedOut);
    _browserCards = List<BrowserCard>.of(widget.browserCards);
    if (widget.repository != null) {
      _isLoading = true;
      _studyStreak = StudyStreak.empty;
      _reloadFromRepository();
    } else if (widget.decks.isEmpty && widget.browserCards.isEmpty) {
      _allDeckStats = _emptyDeckStatistics();
      _statsByDeck = const {};
      _todaySummary = studiedTodaySummary(0, 0);
      _studyStreak = widget.initialStreak ?? StudyStreak.empty;
    } else {
      _studyStreak = widget.initialStreak ?? demoStudyStreak;
    }
    _restoreAuthSession();
    if (widget.appUpdater != null) {
      unawaited(_checkForUpdates(manual: false));
    }
    if (widget.notificationService != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_initializeNotificationPermission());
        }
      });
    }
  }

  Future<void> _checkForUpdates({required bool manual}) async {
    final updater = widget.appUpdater;
    if (updater == null || _isCheckingUpdate) {
      return;
    }
    _isCheckingUpdate = true;
    try {
      final result = await updater.checkForUpdate();
      if (!mounted) {
        return;
      }
      if (result.hasUpdate && result.latestRelease != null) {
        setState(() {
          _availableUpdate = result.latestRelease;
          _installedVersion = result.currentVersion;
          _updateBannerDismissed = false;
        });
        if (manual) {
          await showAppUpdateDialog(
            context,
            updater: updater,
            currentVersion: result.currentVersion,
            release: result.latestRelease!,
          );
        }
      } else if (manual) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              'RecallDeck is up to date (${result.currentVersion.displayLabel}).',
            ),
          ),
        );
      }
    } on UpdateOfflineException {
      if (mounted && manual) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('No internet connection to check for updates.'),
          ),
        );
      }
    } on UpdateApiException catch (error) {
      if (mounted && manual) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted && manual) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not check for updates: $error')),
        );
      }
    } finally {
      _isCheckingUpdate = false;
    }
  }

  void _openAvailableUpdateDialog() {
    final updater = widget.appUpdater;
    final release = _availableUpdate;
    final currentVersion = _installedVersion;
    if (updater == null || release == null || currentVersion == null) {
      return;
    }
    showAppUpdateDialog(
      context,
      updater: updater,
      currentVersion: currentVersion,
      release: release,
    );
  }

  Future<void> _initializeNotificationPermission() async {
    final service = widget.notificationService;
    if (service == null || _hasCheckedNotificationPermission) {
      return;
    }
    _hasCheckedNotificationPermission = true;
    try {
      await service.requestPermissionIfFirstLaunch();
    } catch (_) {
      // Non-blocking startup permission check.
    }
    await _syncReminderSchedule();
  }

  Future<void> _syncReminderSchedule() async {
    final service = widget.notificationService;
    if (service == null) {
      return;
    }
    try {
      await service.syncDailyReminders(
        streak: _studyStreak,
        dueCardsCount: totalDueToday(_decks),
      );
    } catch (_) {
      // Non-blocking reminder sync.
    }
  }

  void _openNotificationSettingsDialog() {
    final service = widget.notificationService;
    if (service == null) {
      return;
    }
    showNotificationSettingsDialog(
      context,
      notificationService: service,
      streak: _studyStreak,
      dueCardsCount: totalDueToday(_decks),
    );
  }

  @override
  void dispose() {
    _syncUiState.dispose();
    _decksNotifier.dispose();
    super.dispose();
  }

  Future<void> _restoreAuthSession() async {
    final authClient = widget.authClient;
    if (authClient == null) {
      _syncUiState.value = CloudSyncUiState.signedOut;
      return;
    }
    final stored = await authClient.loadStoredSession();
    final repo = widget.repository;
    final syncState =
        (stored != null && repo != null && widget.cloudSyncClient != null)
        ? await repo.loadSyncState()
        : null;
    if (!mounted || widget.authClient != authClient) {
      return;
    }
    setState(() {
      _authSession = stored;
    });
    if (stored == null) {
      _syncUiState.value = CloudSyncUiState.signedOut;
      return;
    }
    if (repo != null && widget.cloudSyncClient != null && syncState != null) {
      _syncUiState.value = CloudSyncUiState(
        phase: syncState.lastSyncedAt != null
            ? CloudSyncPhase.synced
            : CloudSyncPhase.idle,
        lastSyncedAt: syncState.lastSyncedAt,
        pendingChanges: syncState.pendingChanges,
        lastError: syncState.lastError,
      );
      unawaited(_runCloudSync(silent: true));
    } else {
      _syncUiState.value = const CloudSyncUiState(phase: CloudSyncPhase.idle);
    }
  }

  Future<void> _refreshPendingSyncCount() async {
    final repo = widget.repository;
    if (repo == null ||
        _authSession == null ||
        widget.cloudSyncClient == null ||
        _isSyncing) {
      return;
    }
    final syncState = await repo.loadSyncState();
    if (!mounted || _authSession == null || _isSyncing) {
      return;
    }
    final current = _syncUiState.value;
    _syncUiState.value = current.copyWith(
      lastSyncedAt: current.lastSyncedAt ?? syncState.lastSyncedAt,
      pendingChanges: syncState.pendingChanges,
    );
  }

  Future<void> _runCloudSync({required bool silent}) async {
    final session = _authSession;
    final repo = widget.repository;
    final cloudSyncClient = widget.cloudSyncClient;
    final authClient = widget.authClient;
    if (session == null ||
        repo == null ||
        cloudSyncClient == null ||
        authClient == null ||
        _isSyncing) {
      return;
    }
    _isSyncing = true;
    _syncUiState.value = _syncUiState.value.copyWith(
      phase: CloudSyncPhase.syncing,
      clearLastError: true,
    );
    try {
      final service = CloudSyncService(
        authClient: authClient,
        cloudSyncClient: cloudSyncClient,
        repository: repo,
      );
      final result = await service.syncNow(session);
      if (!mounted) {
        return;
      }
      if (result.session.accessToken != session.accessToken ||
          result.session.refreshToken != session.refreshToken ||
          result.session.isAdmin != session.isAdmin) {
        setState(() {
          _authSession = result.session;
        });
      }
      await _reloadFromRepository();
      final syncState = await repo.loadSyncState();
      if (!mounted) {
        return;
      }
      _syncUiState.value = CloudSyncUiState(
        phase: CloudSyncPhase.synced,
        lastSyncedAt: result.syncedAt,
        pendingChanges: syncState.pendingChanges,
      );
    } on CloudSyncOfflineException {
      if (!mounted) {
        return;
      }
      final syncState = await repo.loadSyncState();
      if (!mounted) {
        return;
      }
      _syncUiState.value = CloudSyncUiState(
        phase: CloudSyncPhase.offline,
        lastSyncedAt: syncState.lastSyncedAt ?? _syncUiState.value.lastSyncedAt,
        pendingChanges: syncState.pendingChanges,
      );
      if (!silent) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              "You're offline. Reviews are saved on this device and "
              'sync when you reconnect.',
            ),
          ),
        );
      }
    } on CloudSyncApiException catch (error) {
      if (!mounted) {
        return;
      }
      await repo.saveSyncState(lastError: error.message);
      final syncState = await repo.loadSyncState();
      if (!mounted) {
        return;
      }
      _syncUiState.value = CloudSyncUiState(
        phase: CloudSyncPhase.error,
        lastSyncedAt: syncState.lastSyncedAt ?? _syncUiState.value.lastSyncedAt,
        pendingChanges: syncState.pendingChanges,
        lastError: error.message,
      );
      if (!silent) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Sync failed: ${error.message}')),
        );
      }
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void didUpdateWidget(covariant RecallDeckShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.notificationService != oldWidget.notificationService &&
        widget.notificationService != null) {
      _hasCheckedNotificationPermission = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_initializeNotificationPermission());
        }
      });
    }
    if (widget.authClient != oldWidget.authClient ||
        widget.cloudSyncClient != oldWidget.cloudSyncClient) {
      _authSession = null;
      _syncUiState.value = CloudSyncUiState.signedOut;
      _restoreAuthSession();
    }
    if (widget.catalogApiClient != oldWidget.catalogApiClient) {
      _catalogDecks = const [];
      _hasLoadedCatalog = false;
      _isCatalogLoading = false;
      _isCatalogOffline = false;
      _catalogErrorMessage = null;
      _downloadingSlugs = <String>{};
      if (widget.catalogApiClient != null &&
          _destination == AppDestination.downloadDecks) {
        _loadCatalog();
      }
    }
    if (widget.repository != oldWidget.repository) {
      if (widget.repository != null) {
        _isLoading = true;
        _studyStreak = StudyStreak.empty;
        _reloadFromRepository();
      } else {
        _isLoading = false;
        _decks = List<Deck>.of(widget.decks);
        _decksNotifier.value = _decks;
        _browserCards = List<BrowserCard>.of(widget.browserCards);
        if (widget.decks.isEmpty && widget.browserCards.isEmpty) {
          _allDeckStats = _emptyDeckStatistics();
          _statsByDeck = const {};
          _todaySummary = studiedTodaySummary(0, 0);
          _studyStreak = widget.initialStreak ?? StudyStreak.empty;
        } else {
          _allDeckStats = demoAllDeckStatistics;
          _statsByDeck = demoDeckStatisticsByName;
          _todaySummary = 'Studied 24 cards in 4 min today';
          _studyStreak = widget.initialStreak ?? demoStudyStreak;
        }
      }
      return;
    }
    if (widget.repository == null) {
      if (widget.decks != oldWidget.decks) {
        _decks = List<Deck>.of(widget.decks);
        _decksNotifier.value = _decks;
      }
      if (widget.browserCards != oldWidget.browserCards) {
        _browserCards = List<BrowserCard>.of(widget.browserCards);
      }
      if ((widget.decks != oldWidget.decks ||
              widget.browserCards != oldWidget.browserCards) &&
          widget.decks.isEmpty &&
          widget.browserCards.isEmpty) {
        _allDeckStats = _emptyDeckStatistics();
        _statsByDeck = const {};
        _todaySummary = studiedTodaySummary(0, 0);
        _studyStreak = widget.initialStreak ?? StudyStreak.empty;
      } else if (widget.initialStreak != oldWidget.initialStreak) {
        _studyStreak =
            widget.initialStreak ??
            ((widget.decks.isEmpty && widget.browserCards.isEmpty)
                ? StudyStreak.empty
                : demoStudyStreak);
      }
    }
  }

  Future<void> _reloadFromRepository() async {
    final repo = widget.repository;
    if (repo == null) {
      return;
    }
    final snapshot = await repo.loadSnapshot();
    if (!mounted) {
      return;
    }
    setState(() {
      _decks = snapshot.decks;
      _decksNotifier.value = snapshot.decks;
      _browserCards = snapshot.browserCards;
      _allDeckStats = snapshot.allDeckStats;
      _statsByDeck = snapshot.statsByDeck;
      _todaySummary = studiedTodaySummary(
        snapshot.reviewedToday,
        snapshot.studyMinutesToday,
      );
      _studyStreak = snapshot.studyStreak;
      _isLoading = false;
    });
    unawaited(_syncReminderSchedule());
    await _refreshPendingSyncCount();
  }

  Future<void> _handleCreateDeck(BuildContext context) async {
    final deckName = await showCreateDeckDialog(
      context,
      existingDeckNames: _decks.map((deck) => deck.name).toList(),
    );
    if (deckName == null || !mounted) {
      return;
    }
    final repo = widget.repository;
    if (repo != null) {
      try {
        await repo.createDeck(deckName);
      } catch (error) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
          SnackBar(content: Text('Unable to create deck: $error')),
        );
        return;
      }
      await _reloadFromRepository();
      if (_authSession != null && widget.cloudSyncClient != null) {
        unawaited(_runCloudSync(silent: true));
      }
    } else {
      setState(() {
        _decks = [
          ..._decks,
          Deck(
            name: deckName,
            cardCount: 0,
            newCount: 0,
            learnCount: 0,
            dueCount: 0,
          ),
        ];
        _decksNotifier.value = _decks;
      });
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
      SnackBar(content: Text('Created deck "$deckName"')),
    );
  }

  Future<void> _handleAddCard(BuildContext context, {Deck? deck}) async {
    final result = await Navigator.of(context).push<CardEditorResult>(
      MaterialPageRoute(
        builder: (context) => CardEditorPage(
          decks: _decks,
          initialDeckName: deck?.name,
          audioService: widget.audioService,
        ),
      ),
    );
    if (!mounted || result is! CardEditorSaved) {
      return;
    }
    final repo = widget.repository;
    if (repo != null) {
      await repo.createCard(result.card);
      await _reloadFromRepository();
      if (_authSession != null && widget.cloudSyncClient != null) {
        unawaited(_runCloudSync(silent: true));
      }
    } else {
      setState(() {
        _browserCards = [result.card, ..._browserCards];
        final index = _decks.indexWhere((d) => d.name == result.card.deckName);
        if (index >= 0) {
          final existing = _decks[index];
          _decks = [
            for (var i = 0; i < _decks.length; i++)
              if (i == index)
                Deck(
                  name: existing.name,
                  cardCount: existing.cardCount + 1,
                  newCount: existing.newCount + 1,
                  learnCount: existing.learnCount,
                  dueCount: existing.dueCount,
                  sourceSlug: existing.sourceSlug,
                )
              else
                _decks[i],
          ];
        } else {
          _decks = [
            ..._decks,
            Deck(
              name: result.card.deckName,
              cardCount: 1,
              newCount: 1,
              learnCount: 0,
              dueCount: 0,
            ),
          ];
        }
        _decksNotifier.value = _decks;
      });
    }
  }

  Future<void> _handleDeleteDeck(BuildContext context, Deck deck) async {
    final confirmed = await showDeleteDeckDialog(
      context,
      deckName: deck.name,
      cardCount: deck.cardCount,
    );
    if (!mounted || !confirmed) {
      return;
    }
    final repo = widget.repository;
    if (repo != null) {
      await repo.deleteDeck(deck.name);
      await _reloadFromRepository();
      if (_authSession != null && widget.cloudSyncClient != null) {
        unawaited(_runCloudSync(silent: true));
      }
    } else {
      setState(() {
        _decks = _decks.where((d) => d.name != deck.name).toList();
        _decksNotifier.value = _decks;
        _browserCards = _browserCards
            .where((card) => card.deckName != deck.name)
            .toList();
      });
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
      SnackBar(content: Text('Deleted deck "${deck.name}"')),
    );
  }

  Future<void> _openDeckFromHome(BuildContext context, Deck deck) async {
    final repo = widget.repository;
    if (repo == null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => StudyPage(
            deck: deck,
            cards: widget.cards,
            audioService: widget.audioService,
          ),
        ),
      );
      return;
    }
    final queue = await repo.loadStudyQueue(deck.name);
    if (!context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => StudyPage(
          deck: deck,
          cards: queue,
          audioService: widget.audioService,
          onRateCard: (card, rating, durationMs) {
            final cardId = card.id;
            if (cardId == null) {
              return Future<void>.value();
            }
            return repo.recordReview(
              cardId: cardId,
              rating: rating,
              durationMs: durationMs,
            );
          },
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _reloadFromRepository();
  }

  List<String> _deriveCatalogLevels(List<CatalogDeck> decks) {
    final present = decks.map((deck) => deck.level).toSet();
    final ordered = <String>[
      for (final level in _knownCatalogLevels)
        if (present.contains(level)) level,
    ];
    final extras =
        present.where((level) => !_knownCatalogLevels.contains(level)).toList()
          ..sort();
    return [...ordered, ...extras];
  }

  Future<void> _loadCatalog({bool force = false}) async {
    final apiClient = widget.catalogApiClient;
    if (apiClient == null) {
      return;
    }
    if (_isCatalogLoading || (_hasLoadedCatalog && !force)) {
      return;
    }
    setState(() {
      _isCatalogLoading = true;
      _isCatalogOffline = false;
      _catalogErrorMessage = null;
    });
    try {
      final decks = await apiClient.fetchCatalogDecks();
      if (!mounted) {
        return;
      }
      setState(() {
        _catalogDecks = decks;
        _hasLoadedCatalog = true;
        _isCatalogLoading = false;
        _isCatalogOffline = false;
        _catalogErrorMessage = null;
      });
    } on CatalogOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _isCatalogLoading = false;
        _isCatalogOffline = true;
        _catalogErrorMessage = null;
      });
    } on CatalogApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isCatalogLoading = false;
        _isCatalogOffline = false;
        _catalogErrorMessage = error.message;
      });
    }
  }

  Future<void> _handleDownloadDeck(CatalogDeck catalogDeck) async {
    final alreadyExists = _decks.any(
      (deck) => deck.sourceSlug == catalogDeck.slug,
    );
    if (alreadyExists || _downloadingSlugs.contains(catalogDeck.slug)) {
      return;
    }

    final repo = widget.repository;
    final apiClient = widget.catalogApiClient;
    if (apiClient != null) {
      setState(() {
        _downloadingSlugs = {..._downloadingSlugs, catalogDeck.slug};
      });
      try {
        final cards = await apiClient.fetchDeckCards(catalogDeck);
        if (!mounted) {
          return;
        }
        if (repo != null) {
          await repo.importCatalogDeck(catalogDeck, cards: cards);
          await _reloadFromRepository();
          if (_authSession != null && widget.cloudSyncClient != null) {
            unawaited(_runCloudSync(silent: true));
          }
        } else {
          setState(() {
            _decks = [
              ..._decks,
              Deck(
                name: catalogDeck.name,
                sourceSlug: catalogDeck.slug,
                cardCount: cards.isNotEmpty
                    ? cards.length
                    : catalogDeck.cardCount,
                newCount:
                    (cards.isNotEmpty ? cards.length : catalogDeck.cardCount)
                        .clamp(0, 20),
                learnCount: 0,
                dueCount: 0,
              ),
            ];
            _decksNotifier.value = _decks;
            if (cards.isNotEmpty) {
              _browserCards = [...cards, ..._browserCards];
            }
          });
        }
      } on CatalogOfflineException {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              'Unable to download ${catalogDeck.name}: no internet connection.',
            ),
          ),
        );
      } on CatalogApiException catch (error) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              'Unable to download ${catalogDeck.name}: ${error.message}',
            ),
          ),
        );
      } finally {
        if (mounted) {
          setState(() {
            final next = Set<String>.of(_downloadingSlugs)
              ..remove(catalogDeck.slug);
            _downloadingSlugs = next;
          });
        }
      }
      return;
    }

    if (repo != null) {
      await repo.importCatalogDeck(catalogDeck);
      await _reloadFromRepository();
      if (_authSession != null && widget.cloudSyncClient != null) {
        unawaited(_runCloudSync(silent: true));
      }
      return;
    }
    setState(() {
      _decks = [
        ..._decks,
        Deck(
          name: catalogDeck.name,
          sourceSlug: catalogDeck.slug,
          cardCount: catalogDeck.cardCount,
          newCount: catalogDeck.cardCount.clamp(0, 20),
          learnCount: 0,
          dueCount: 0,
        ),
      ];
      _decksNotifier.value = _decks;
      if (catalogDeck.sampleCards.isNotEmpty) {
        _browserCards = [...catalogDeck.sampleCards, ..._browserCards];
      }
    });
  }

  Future<void> _handleCreateCard(BrowserCard card) async {
    final repo = widget.repository;
    if (repo != null) {
      await repo.createCard(card);
      await _reloadFromRepository();
      return;
    }
    setState(() {
      _browserCards = [card, ..._browserCards];
      if (!_decks.any((deck) => deck.name == card.deckName)) {
        _decks = [
          ..._decks,
          Deck(
            name: card.deckName,
            cardCount: 1,
            newCount: 1,
            learnCount: 0,
            dueCount: 0,
          ),
        ];
        _decksNotifier.value = _decks;
      }
    });
  }

  Future<void> _handleUpdateCard(BrowserCard updated) async {
    final repo = widget.repository;
    if (repo != null) {
      await repo.updateCard(updated);
      await _reloadFromRepository();
      return;
    }
    setState(() {
      _browserCards = _browserCards
          .map((card) => card.id == updated.id ? updated : card)
          .toList();
    });
  }

  Future<void> _handleDeleteCards(Set<String> ids) async {
    final repo = widget.repository;
    if (repo != null) {
      await repo.deleteCards(ids);
      await _reloadFromRepository();
      return;
    }
    setState(() {
      _browserCards = _browserCards
          .where((card) => !ids.contains(card.id))
          .toList();
    });
  }

  DeckFileService get _effectiveDeckFileService =>
      widget.deckFileService ?? const PlatformDeckFileService();

  Future<void> _handleExportDeck(BuildContext context, Deck deck) async {
    final repo = widget.repository;
    try {
      final DeckPackage package;
      if (repo != null) {
        package = await repo.exportDeckPackage(deck.name);
      } else {
        final cards = _browserCards
            .where((card) => card.deckName == deck.name)
            .map(
              (card) => DeckPackageCard(
                term: card.term,
                reading: card.reading,
                meaning: card.meaning,
                wordClass: card.wordClass,
                example: card.example,
                translation: card.translation,
              ),
            )
            .toList();
        package = DeckPackage(
          exportedAt: DateTime.now().toUtc(),
          deckName: deck.name,
          cards: cards,
        );
      }
      if (!mounted) {
        return;
      }
      if (package.cards.isEmpty) {
        ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
          const SnackBar(content: Text('This deck has no cards to export.')),
        );
        return;
      }
      final bytes = DeckPackageCodec.encode(package);
      final fileName = DeckPackageCodec.suggestFileName(deck.name);
      await _effectiveDeckFileService.shareDeckFile(
        fileName: fileName,
        bytes: bytes,
        subject: 'RecallDeck: ${deck.name}',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.maybeOf(
        this.context,
      )?.showSnackBar(SnackBar(content: Text('Unable to export deck: $error')));
    }
  }

  Future<void> _handleImportDeck(BuildContext context) async {
    final PickedDeckFile? picked;
    try {
      picked = await _effectiveDeckFileService.pickDeckFile();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.maybeOf(
        this.context,
      )?.showSnackBar(SnackBar(content: Text('Unable to open file: $error')));
      return;
    }
    if (picked == null || !mounted) {
      return;
    }

    final DeckPackage package;
    try {
      package = DeckPackageCodec.decodeBytes(picked.bytes);
    } on DeckPackageFormatException catch (error) {
      ScaffoldMessenger.maybeOf(this.context)
          ?.showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }

    final chosenName = await showImportDeckDialog(
      this.context,
      package: package,
      existingDeckNames: _decks.map((deck) => deck.name).toList(),
    );
    if (chosenName == null || !mounted) {
      return;
    }

    final repo = widget.repository;
    if (repo != null) {
      await repo.importDeckPackage(package, targetDeckName: chosenName);
      await _reloadFromRepository();
    } else {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final importedCards = <BrowserCard>[
        for (var i = 0; i < package.cards.length; i++)
          BrowserCard(
            id: 'imp_${nowMs}_$i',
            term: package.cards[i].term,
            reading: package.cards[i].reading,
            meaning: package.cards[i].meaning,
            dueLabel: 'New',
            dueStatus: CardDueStatus.newCard,
            deckName: chosenName,
            wordClass: package.cards[i].wordClass,
            example: package.cards[i].example,
            translation: package.cards[i].translation,
            reviewCount: 0,
          ),
      ];
      setState(() {
        final existingIndex = _decks.indexWhere(
          (deck) => deck.name == chosenName,
        );
        if (existingIndex >= 0) {
          final existing = _decks[existingIndex];
          _decks = [
            for (var i = 0; i < _decks.length; i++)
              if (i == existingIndex)
                Deck(
                  name: existing.name,
                  cardCount: existing.cardCount + importedCards.length,
                  newCount: existing.newCount + importedCards.length,
                  learnCount: existing.learnCount,
                  dueCount: existing.dueCount,
                  sourceSlug: existing.sourceSlug,
                )
              else
                _decks[i],
          ];
        } else {
          _decks = [
            ..._decks,
            Deck(
              name: chosenName,
              cardCount: importedCards.length,
              newCount: importedCards.length,
              learnCount: 0,
              dueCount: 0,
            ),
          ];
        }
        _decksNotifier.value = _decks;
        _browserCards = [...importedCards, ..._browserCards];
      });
    }

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
      SnackBar(
        content: Text(
          'Imported ${cardCountLabel(package.cards.length)} '
          'into "$chosenName"',
        ),
      ),
    );
  }

  Future<DeckPackage> _exportDeckPackageForUi(String deckName) async {
    final repo = widget.repository;
    if (repo != null) {
      return repo.exportDeckPackage(deckName);
    }
    final cards = _browserCards
        .where((card) => card.deckName == deckName)
        .map(
          (card) => DeckPackageCard(
            term: card.term,
            reading: card.reading,
            meaning: card.meaning,
            wordClass: card.wordClass,
            example: card.example,
            translation: card.translation,
          ),
        )
        .toList();
    return DeckPackage(
      exportedAt: DateTime.now().toUtc(),
      deckName: deckName,
      cards: cards,
    );
  }

  Future<void> _openAccountPage(
    BuildContext context, {
    String? initialPublishDeckName,
  }) async {
    final authClient = widget.authClient;
    final catalogApiClient = widget.catalogApiClient;
    if (authClient == null || catalogApiClient == null) {
      return;
    }

    final currentSession = _authSession;
    if (initialPublishDeckName != null && currentSession != null) {
      final submitted = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => PublishDeckPage(
            authClient: authClient,
            catalogApiClient: catalogApiClient,
            session: currentSession,
            onSessionUpdated: (next) {
              if (mounted) {
                setState(() => _authSession = next);
              }
            },
            decks: _decks,
            onExportDeckPackage: _exportDeckPackageForUi,
            initialDeckName: initialPublishDeckName,
          ),
        ),
      );
      if (mounted && submitted == true) {
        ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
          const SnackBar(content: Text('Deck submitted for admin review.')),
        );
      }
      return;
    }

    final hasCloudSync =
        widget.cloudSyncClient != null && widget.repository != null;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => AccountPage(
          authClient: authClient,
          catalogApiClient: catalogApiClient,
          initialSession: _authSession,
          onSessionChanged: (next) {
            if (!mounted) {
              return;
            }
            final previousUserId = _authSession?.userId;
            setState(() => _authSession = next);
            if (next == null) {
              _syncUiState.value = CloudSyncUiState.signedOut;
            } else if (previousUserId != next.userId) {
              _syncUiState.value = const CloudSyncUiState(
                phase: CloudSyncPhase.idle,
              );
              if (hasCloudSync) {
                unawaited(_runCloudSync(silent: false));
              }
            }
          },
          decks: _decks,
          onExportDeckPackage: _exportDeckPackageForUi,
          onCatalogChanged: () => _loadCatalog(force: true),
          initialPublishDeckName: initialPublishDeckName,
          syncStateListenable: hasCloudSync ? _syncUiState : null,
          decksListenable: _decksNotifier,
          onSyncNow: hasCloudSync ? () => _runCloudSync(silent: false) : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFF7F5EF),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1E50A2)),
        ),
      );
    }

    final downloadedSlugs = _decks
        .map((deck) => deck.sourceSlug)
        .whereType<String>()
        .toSet();
    final hasAuth = widget.authClient != null;
    final hasCloudSync =
        hasAuth && widget.cloudSyncClient != null && widget.repository != null;
    final isSignedIn = _authSession != null;

    return ValueListenableBuilder<CloudSyncUiState>(
      valueListenable: _syncUiState,
      builder: (context, syncState, _) {
        final IconData sidebarIcon;
        final String sidebarText;
        final VoidCallback? sidebarOnTapStatus;

        if (!hasAuth) {
          sidebarIcon = _isDemoOffline
              ? Icons.cloud_off_outlined
              : Icons.smartphone_outlined;
          sidebarText = _isDemoOffline
              ? 'Offline · saved on device'
              : widget.storageStatus;
          sidebarOnTapStatus = null;
        } else if (!isSignedIn) {
          sidebarIcon = Icons.smartphone_outlined;
          sidebarText = 'Offline · local only';
          sidebarOnTapStatus = () => _openAccountPage(context);
        } else if (syncState.isSyncing) {
          sidebarIcon = Icons.sync;
          sidebarText = 'Syncing...';
          sidebarOnTapStatus = () => _openAccountPage(context);
        } else if (syncState.isOffline) {
          sidebarIcon = Icons.cloud_off_outlined;
          sidebarText = 'Offline · saved on device';
          sidebarOnTapStatus = () => _openAccountPage(context);
        } else if (syncState.lastSyncedAt != null) {
          sidebarIcon = Icons.cloud_done;
          sidebarText = formatSyncAgo(syncState.lastSyncedAt!);
          sidebarOnTapStatus = () => _openAccountPage(context);
        } else {
          sidebarIcon = Icons.cloud_done;
          sidebarText = 'Online · ready to sync';
          sidebarOnTapStatus = () => _openAccountPage(context);
        }

        final sidebar = RecallDeckSidebar(
          selected: _destination,
          dueTodayCount: totalDueToday(_decks),
          storageStatus: sidebarText,
          statusIcon: sidebarIcon,
          onTapStatus: sidebarOnTapStatus,
          onSelect: (destination) {
            setState(() {
              _destination = destination;
            });
            if (destination == AppDestination.downloadDecks) {
              _loadCatalog();
            }
          },
        );

        final bool homeIsOffline = hasAuth
            ? (!isSignedIn || syncState.isOffline)
            : _isDemoOffline;
        final bool homeShowOfflineBanner = hasAuth
            ? (isSignedIn && syncState.isOffline)
            : _isDemoOffline;

        final Widget page = switch (_destination) {
          AppDestination.decks => HomePage(
            key: const ValueKey(AppDestination.decks),
            decks: _decks,
            cards: widget.cards,
            drawer: sidebar,
            todaySummary: _todaySummary,
            isSignedIn: isSignedIn,
            isOffline: homeIsOffline,
            isSyncing: syncState.isSyncing,
            showOfflineBanner: homeShowOfflineBanner,
            availableUpdate: _updateBannerDismissed ? null : _availableUpdate,
            onOpenUpdateDialog: _openAvailableUpdateDialog,
            onDismissUpdateBanner: () =>
                setState(() => _updateBannerDismissed = true),
            onCheckForUpdates: widget.appUpdater != null
                ? () => _checkForUpdates(manual: true)
                : null,
            onOpenNotifications: widget.notificationService != null
                ? _openNotificationSettingsDialog
                : null,
            audioService: widget.audioService,
            studyStreak: _studyStreak,
            onTapStreak: () =>
                showStudyStreakDialog(context, streak: _studyStreak),
            onOpenDeck: (deck) => _openDeckFromHome(context, deck),
            onOpenDownloadDecks: () {
              setState(() {
                _destination = AppDestination.downloadDecks;
              });
              _loadCatalog();
            },
            onOpenAccount: (hasAuth && widget.catalogApiClient != null)
                ? () => _openAccountPage(context)
                : null,
            onSync: (hasCloudSync && isSignedIn)
                ? () => _runCloudSync(silent: false)
                : null,
            onToggleOffline: !hasAuth
                ? () => setState(() => _isDemoOffline = !_isDemoOffline)
                : null,
            onAddCard: () => _handleAddCard(context),
            onCreateDeck: () => _handleCreateDeck(context),
            onAddCardToDeck: (deck) => _handleAddCard(context, deck: deck),
            onDeleteDeck: (deck) => _handleDeleteDeck(context, deck),
            onImportDeck: () => _handleImportDeck(context),
            onExportDeck: (deck) => _handleExportDeck(context, deck),
            onPublishDeck:
                (widget.authClient != null && widget.catalogApiClient != null)
                ? (deck) => _openAccountPage(
                    context,
                    initialPublishDeckName: deck.name,
                  )
                : null,
          ),
          AppDestination.cardBrowser => CardBrowserPage(
            key: const ValueKey(AppDestination.cardBrowser),
            cards: _browserCards,
            decks: _decks,
            drawer: sidebar,
            audioService: widget.audioService,
            onCreateCard: _handleCreateCard,
            onUpdateCard: _handleUpdateCard,
            onDeleteCards: _handleDeleteCards,
          ),
          AppDestination.statistics => StatisticsPage(
            key: const ValueKey(AppDestination.statistics),
            decks: _decks,
            allDeckStats: _allDeckStats,
            statsByDeck: _statsByDeck,
            drawer: sidebar,
          ),
          AppDestination.downloadDecks =>
            widget.catalogApiClient != null
                ? DownloadDecksPage(
                    key: const ValueKey(AppDestination.downloadDecks),
                    catalogDecks: _catalogDecks,
                    levels: _deriveCatalogLevels(_catalogDecks),
                    downloadedSlugs: downloadedSlugs,
                    isOffline: _isCatalogOffline,
                    isLoading: _isCatalogLoading,
                    errorMessage: _catalogErrorMessage,
                    downloadingSlugs: _downloadingSlugs,
                    onRetry: () => _loadCatalog(force: true),
                    onRefresh: () => _loadCatalog(force: true),
                    onOpenAccount: widget.authClient != null
                        ? () => _openAccountPage(context)
                        : null,
                    isSignedIn: isSignedIn,
                    onDownloadDeck: _handleDownloadDeck,
                    drawer: sidebar,
                  )
                : DownloadDecksPage(
                    key: const ValueKey(AppDestination.downloadDecks),
                    catalogDecks: widget.catalogDecks,
                    downloadedSlugs: downloadedSlugs,
                    isOffline: _isCatalogOffline,
                    onToggleOffline: () {
                      setState(() {
                        _isCatalogOffline = !_isCatalogOffline;
                      });
                    },
                    onDownloadDeck: _handleDownloadDeck,
                    drawer: sidebar,
                  ),
        };

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: page,
        );
      },
    );
  }
}

class _DrawerMenuButton extends StatelessWidget {
  const _DrawerMenuButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.menu),
      tooltip: 'Open navigation menu',
      onPressed: () {
        final scaffold = Scaffold.of(context);
        if (scaffold.hasDrawer) {
          scaffold.openDrawer();
        }
      },
    );
  }
}

class _HomeStreakBadge extends StatelessWidget {
  const _HomeStreakBadge({required this.streak, this.onTap});

  final StudyStreak streak;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = streak.studiedToday;
    final hasStreak = streak.currentDays > 0;
    final fillColor = isActive
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.08);
    final border = isActive
        ? Border.all(color: const Color(0x66FFB74D), width: 1)
        : null;
    final iconColor = isActive
        ? const Color(0xFFFF9F43)
        : hasStreak
        ? Colors.white.withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.60);
    final textColor = isActive
        ? Colors.white
        : hasStreak
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.72);
    final tooltip = isActive
        ? '${streak.currentDays} ${streak.currentDays == 1 ? 'day' : 'days'} streak · studied today'
        : hasStreak
        ? '${streak.currentDays} ${streak.currentDays == 1 ? 'day' : 'days'} streak · study today to continue'
        : '0 day streak · study today to start';

    return Center(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('home_streak_button'),
            borderRadius: BorderRadius.circular(15),
            onTap: onTap,
            child: Container(
              height: 30,
              padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(15),
                border: border,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isActive
                        ? Icons.local_fire_department
                        : Icons.local_fire_department_outlined,
                    size: 16,
                    color: iconColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${streak.currentDays}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      height: 16 / 13,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.decks = demoDecks,
    this.cards = demoCards,
    this.drawer,
    this.todaySummary = 'Studied 24 cards in 4 min today',
    this.isSignedIn = false,
    this.isOffline = false,
    this.isSyncing = false,
    this.showOfflineBanner = false,
    this.availableUpdate,
    this.onOpenUpdateDialog,
    this.onDismissUpdateBanner,
    this.onCheckForUpdates,
    this.onOpenNotifications,
    this.audioService,
    this.studyStreak = StudyStreak.empty,
    this.onTapStreak,
    this.onOpenDeck,
    this.onOpenDownloadDecks,
    this.onOpenAccount,
    this.onSync,
    this.onToggleOffline,
    this.onAddCard,
    this.onCreateDeck,
    this.onAddCardToDeck,
    this.onDeleteDeck,
    this.onImportDeck,
    this.onExportDeck,
    this.onPublishDeck,
  });

  final List<Deck> decks;
  final List<StudyCard> cards;
  final Widget? drawer;
  final String todaySummary;
  final bool isSignedIn;
  final bool isOffline;
  final bool isSyncing;
  final bool showOfflineBanner;
  final AppUpdateRelease? availableUpdate;
  final VoidCallback? onOpenUpdateDialog;
  final VoidCallback? onDismissUpdateBanner;
  final VoidCallback? onCheckForUpdates;
  final VoidCallback? onOpenNotifications;
  final AppAudioService? audioService;
  final StudyStreak studyStreak;
  final VoidCallback? onTapStreak;
  final ValueChanged<Deck>? onOpenDeck;
  final VoidCallback? onOpenDownloadDecks;
  final VoidCallback? onOpenAccount;
  final VoidCallback? onSync;
  final VoidCallback? onToggleOffline;
  final VoidCallback? onAddCard;
  final VoidCallback? onCreateDeck;
  final ValueChanged<Deck>? onAddCardToDeck;
  final ValueChanged<Deck>? onDeleteDeck;
  final VoidCallback? onImportDeck;
  final ValueChanged<Deck>? onExportDeck;
  final ValueChanged<Deck>? onPublishDeck;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _isFabExpanded = false;

  void _collapseFab() {
    if (_isFabExpanded) {
      setState(() => _isFabExpanded = false);
    }
  }

  void _showDeckExportPicker(BuildContext context) {
    final decks = widget.decks;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Export deck (.rdeck)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1B1C22),
                ),
              ),
            ),
            if (decks.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Text(
                  'No decks to export.',
                  style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: decks.length,
                  itemBuilder: (context, index) {
                    final deck = decks[index];
                    return ListTile(
                      leading: const Icon(
                        Icons.ios_share_outlined,
                        color: Color(0xFF1E50A2),
                      ),
                      title: Text(
                        deck.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1B1C22),
                        ),
                      ),
                      subtitle: Text(
                        cardCountLabel(deck.cardCount),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF565862),
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        widget.onExportDeck?.call(deck);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showDeckActionsDialog(BuildContext context, Deck deck) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: SingleChildScrollView(
            child: Column(
              key: const Key('deck_actions_dialog'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                  child: Text(
                    deck.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      height: 26 / 20,
                      color: Color(0xFF1B1C22),
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('deck_action_add_card'),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    widget.onAddCardToDeck?.call(deck);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Text(
                      'Add card',
                      style: TextStyle(
                        fontSize: 15,
                        height: 20 / 15,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('deck_action_export'),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    widget.onExportDeck?.call(deck);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Text(
                      'Export deck',
                      style: TextStyle(
                        fontSize: 15,
                        height: 20 / 15,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('deck_action_delete'),
                  onTap: () {
                    Navigator.pop(dialogContext);
                    widget.onDeleteDeck?.call(deck);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Text(
                      'Delete deck',
                      style: TextStyle(
                        fontSize: 15,
                        height: 20 / 15,
                        color: Color(0xFFBE3119),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      fontSize: 12,
      color: Color(0xFF565862),
      fontWeight: FontWeight.w500,
    );
    final decks = widget.decks;
    final totalCards = totalCardsCount(decks);
    final dueToday = totalDueToday(decks);
    return PopScope(
      canPop: !_isFabExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFabExpanded) {
          _collapseFab();
        }
      },
      child: Scaffold(
        drawer: widget.drawer,
        drawerScrimColor: const Color(0x66000000),
        appBar: AppBar(
          leading: const _DrawerMenuButton(),
          titleSpacing: 4,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'RecallDeck',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  height: 22 / 18,
                ),
              ),
              Text(
                homeDueSubtitle(dueToday),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 17 / 13,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          actions: [
            _HomeStreakBadge(
              streak: widget.studyStreak,
              onTap: widget.onTapStreak,
            ),
            const SizedBox(width: 2),
            IconButton(
              key: const Key('home_sync_button'),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 48),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              icon: widget.isSyncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      widget.isOffline ? Icons.cloud_off_outlined : Icons.sync,
                    ),
              tooltip: widget.isSyncing
                  ? 'Syncing...'
                  : widget.isSignedIn
                  ? (widget.isOffline
                        ? 'Offline · tap to retry sync'
                        : 'Sync now')
                  : (widget.onToggleOffline != null
                        ? (widget.isOffline ? 'Offline' : 'Sync')
                        : 'Offline · tap to sign in'),
              onPressed: widget.isSyncing
                  ? null
                  : (widget.isSignedIn
                        ? (widget.onSync ?? widget.onOpenAccount)
                        : (widget.onToggleOffline ?? widget.onOpenAccount)),
            ),
            IconButton(
              key: const Key('home_account_button'),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 48),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                widget.isSignedIn ? Icons.person : Icons.person_outline,
              ),
              tooltip: widget.isSignedIn ? 'Account' : 'Sign in',
              onPressed: () {
                if (widget.onOpenAccount != null) {
                  widget.onOpenAccount!();
                } else {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(
                      content: Text('Cloud account is not configured.'),
                    ),
                  );
                }
              },
            ),
            PopupMenuButton<String>(
              key: const Key('home_more_menu'),
              icon: const Icon(Icons.more_vert),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                minimumSize: const Size(40, 48),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              tooltip: 'More options',
              color: Colors.white,
              onSelected: (value) {
                if (value == 'download') {
                  widget.onOpenDownloadDecks?.call();
                } else if (value == 'import') {
                  widget.onImportDeck?.call();
                } else if (value == 'export') {
                  _showDeckExportPicker(context);
                } else if (value == 'check_update') {
                  widget.onCheckForUpdates?.call();
                } else if (value == 'notifications') {
                  widget.onOpenNotifications?.call();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  value: 'download',
                  key: Key('home_menu_download_decks'),
                  child: Row(
                    children: [
                      Icon(
                        Icons.download_outlined,
                        size: 20,
                        color: Color(0xFF565862),
                      ),
                      SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          'Download decks',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'import',
                  key: Key('home_menu_import_deck'),
                  child: Row(
                    children: [
                      Icon(
                        Icons.file_open_outlined,
                        size: 20,
                        color: Color(0xFF565862),
                      ),
                      SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          'Import deck (.rdeck)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'export',
                  key: Key('home_menu_export_deck'),
                  child: Row(
                    children: [
                      Icon(
                        Icons.ios_share_outlined,
                        size: 20,
                        color: Color(0xFF565862),
                      ),
                      SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          'Export deck (.rdeck)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onOpenNotifications != null)
                  const PopupMenuItem<String>(
                    value: 'notifications',
                    key: Key('home_menu_notifications'),
                    child: Row(
                      children: [
                        Icon(
                          Icons.notifications_outlined,
                          size: 20,
                          color: Color(0xFF565862),
                        ),
                        SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'Notifications',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (widget.onCheckForUpdates != null)
                  const PopupMenuItem<String>(
                    value: 'check_update',
                    key: Key('home_menu_check_updates'),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update_outlined,
                          size: 20,
                          color: Color(0xFF565862),
                        ),
                        SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'Check for updates',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          backgroundColor: const Color(0xFF1E50A2),
          foregroundColor: Colors.white,
        ),
        body: Stack(
          children: [
            Column(
              children: [
                if (widget.showOfflineBanner)
                  Container(
                    key: const Key('offline_notice_banner'),
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 52),
                    color: const Color(0xFFECE9E0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 24,
                          color: Color(0xFF565862),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            "You're offline. Reviews are saved on this device and "
                            'sync when you reconnect.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              height: 18 / 12,
                              color: Color(0xFF1B1C22),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (widget.availableUpdate != null)
                  Container(
                    key: const Key('home_update_banner'),
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 48),
                    color: const Color(0xFFDDE5F3),
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.system_update_outlined,
                          size: 20,
                          color: Color(0xFF1E50A2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Update available · ${widget.availableUpdate!.version.displayLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF1E50A2),
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('home_update_banner_action'),
                          onPressed: widget.onOpenUpdateDialog,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF1E50A2),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 36),
                          ),
                          child: const Text(
                            'Update',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('home_update_banner_dismiss'),
                          onPressed: widget.onDismissUpdateBanner,
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Color(0xFF1E50A2),
                          ),
                          tooltip: 'Dismiss update notice',
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 12),
                  child: SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            deckSummary(decks.length, totalCards),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF565862),
                            ),
                          ),
                        ),
                        if (decks.isNotEmpty) ...[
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
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: decks.isEmpty
                      ? _EmptyDecksBody(
                          onOpenDownloadDecks: widget.onOpenDownloadDecks,
                          onImportDeck: widget.onImportDeck,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: decks.length,
                          itemBuilder: (context, index) {
                            final deck = decks[index];
                            return DeckRow(
                              deck: deck,
                              cards: widget.cards,
                              audioService: widget.audioService,
                              onTap: widget.onOpenDeck == null
                                  ? null
                                  : () => widget.onOpenDeck!(deck),
                              onLongPress: () =>
                                  _showDeckActionsDialog(context, deck),
                            );
                          },
                        ),
                ),
              ],
            ),
            if (_isFabExpanded)
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('home_fab_scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _collapseFab,
                  child: const ColoredBox(color: Color(0xBFF7F5EF)),
                ),
              ),
            Positioned(
              right: 16,
              bottom: 16,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                ),
                child: _isFabExpanded
                    ? Column(
                        key: const Key('home_fab_menu'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _HomeFabPill(
                            key: const Key('home_fab_download_deck'),
                            icon: Icons.download_outlined,
                            label: 'Download deck',
                            backgroundColor: const Color(0xFFDDE5F3),
                            foregroundColor: const Color(0xFF1B1C22),
                            height: 52,
                            elevation: 4,
                            shadowColor: const Color(0x33000000),
                            padding: const EdgeInsets.fromLTRB(18, 0, 20, 0),
                            onPressed: () {
                              _collapseFab();
                              widget.onOpenDownloadDecks?.call();
                            },
                          ),
                          const SizedBox(height: 12),
                          _HomeFabPill(
                            key: const Key('home_fab_create_deck'),
                            icon: Icons.create_new_folder_outlined,
                            label: 'Create deck',
                            backgroundColor: const Color(0xFFDDE5F3),
                            foregroundColor: const Color(0xFF1B1C22),
                            height: 52,
                            elevation: 4,
                            shadowColor: const Color(0x33000000),
                            padding: const EdgeInsets.fromLTRB(18, 0, 20, 0),
                            onPressed: () {
                              _collapseFab();
                              widget.onCreateDeck?.call();
                            },
                          ),
                          const SizedBox(height: 12),
                          _HomeFabPill(
                            key: const Key('home_fab_add_card'),
                            icon: Icons.add_box_outlined,
                            label: 'Add card',
                            backgroundColor: const Color(0xFF1E50A2),
                            foregroundColor: Colors.white,
                            height: 56,
                            elevation: 6,
                            shadowColor: const Color(0x40000000),
                            padding: const EdgeInsets.fromLTRB(20, 0, 22, 0),
                            onPressed: () {
                              _collapseFab();
                              widget.onAddCard?.call();
                            },
                          ),
                        ],
                      )
                    : FloatingActionButton(
                        key: const Key('home_fab'),
                        onPressed: () => setState(() => _isFabExpanded = true),
                        backgroundColor: const Color(0xFF1E50A2),
                        foregroundColor: Colors.white,
                        child: const Icon(Icons.add),
                      ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              widget.todaySummary,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF565862),
                height: 18 / 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeFabPill extends StatelessWidget {
  const _HomeFabPill({
    super.key,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.height,
    required this.elevation,
    required this.shadowColor,
    required this.padding,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final double height;
  final double elevation;
  final Color shadowColor;
  final EdgeInsets padding;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      elevation: elevation,
      shadowColor: shadowColor,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: foregroundColor),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyDecksBody extends StatelessWidget {
  const _EmptyDecksBody({
    this.onOpenDownloadDecks,
    this.onImportDeck,
  });

  final VoidCallback? onOpenDownloadDecks;
  final VoidCallback? onImportDeck;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const Key('home_empty_decks_state'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFECE9E0),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.layers_outlined,
                size: 32,
                color: Color(0xFF565862),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No decks yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1B1C22),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: const Text(
                'Download decks from the catalog, import a .rdeck file, '
                'or tap + to get started.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 18 / 13,
                  color: Color(0xFF565862),
                ),
              ),
            ),
            if (onOpenDownloadDecks != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('home_empty_download_button'),
                onPressed: onOpenDownloadDecks,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text(
                  'Download decks',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: 20 / 15,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E50A2),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
            if (onImportDeck != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('home_empty_import_button'),
                onPressed: onImportDeck,
                icon: const Icon(Icons.file_open_outlined, size: 18),
                label: const Text(
                  'Import deck (.rdeck)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    height: 20 / 15,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1E50A2),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFDCD8CC)),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class DeckRow extends StatelessWidget {
  const DeckRow({
    super.key,
    required this.deck,
    this.cards = demoCards,
    this.audioService,
    this.onTap,
    this.onLongPress,
  });

  final Deck deck;
  final List<StudyCard> cards;
  final AppAudioService? audioService;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onLongPress: onLongPress,
      onTap:
          onTap ??
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => StudyPage(
                  deck: deck,
                  cards: cards,
                  audioService: audioService,
                ),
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

enum _StudyPlaybackKind { none, card, voiceCheck }

class StudyPage extends StatefulWidget {
  const StudyPage({
    super.key,
    required this.deck,
    required this.cards,
    this.onRateCard,
    this.audioService,
  });

  final Deck deck;
  final List<StudyCard> cards;
  final Future<void> Function(
    StudyCard card,
    ReviewRating rating,
    int durationMs,
  )?
  onRateCard;
  final AppAudioService? audioService;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  final Stopwatch _stopwatch = Stopwatch();
  bool showAnswer = false;
  int index = 0;

  StreamSubscription<String>? _playbackSub;
  Timer? _recordTimer;
  bool _isRecordingVoice = false;
  int _recordSeconds = 0;
  String? _voiceCheckPath;
  _StudyPlaybackKind _playbackKind = _StudyPlaybackKind.none;
  String? _audioNotice;
  bool _showOpenSettings = false;

  @override
  void initState() {
    super.initState();
    if (widget.cards.isNotEmpty) {
      _stopwatch.start();
    }
    _bindPlaybackListener(widget.audioService);
  }

  void _bindPlaybackListener(AppAudioService? service) {
    _playbackSub?.cancel();
    _playbackSub = null;
    if (service == null) {
      return;
    }
    _playbackSub = service.onPlaybackCompleted.listen((_) {
      if (!mounted) {
        return;
      }
      if (_playbackKind != _StudyPlaybackKind.none) {
        setState(() {
          _playbackKind = _StudyPlaybackKind.none;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant StudyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.audioService != oldWidget.audioService) {
      _bindPlaybackListener(widget.audioService);
    }
  }

  @override
  void dispose() {
    _stopwatch.stop();
    _recordTimer?.cancel();
    _playbackSub?.cancel();
    final service = widget.audioService;
    if (service != null) {
      if (_isRecordingVoice) {
        unawaited(service.stopRecording());
      }
      if (_playbackKind != _StudyPlaybackKind.none) {
        unawaited(service.stopPlayback());
      }
      final tempPath = _voiceCheckPath;
      if (tempPath != null && tempPath.isNotEmpty) {
        unawaited(service.deleteAudioFile(tempPath));
      }
    }
    super.dispose();
  }

  String _formatRecordSeconds(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _cleanupCardAudio() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    final service = widget.audioService;
    final oldVoicePath = _voiceCheckPath;
    _isRecordingVoice = false;
    _recordSeconds = 0;
    _voiceCheckPath = null;
    _playbackKind = _StudyPlaybackKind.none;
    _audioNotice = null;
    _showOpenSettings = false;
    if (service == null) {
      return;
    }
    await service.stopRecording();
    await service.stopPlayback();
    if (oldVoicePath != null && oldVoicePath.isNotEmpty) {
      await service.deleteAudioFile(oldVoicePath);
    }
  }

  Future<void> _toggleCardAudio(StudyCard card) async {
    final service = widget.audioService;
    if (service == null || card.audioPath.isEmpty) {
      return;
    }
    if (_isRecordingVoice) {
      await _stopVoiceCheckRecording();
    }
    if (_playbackKind == _StudyPlaybackKind.card) {
      await service.stopPlayback();
      if (mounted) {
        setState(() => _playbackKind = _StudyPlaybackKind.none);
      }
      return;
    }
    final started = await service.startPlayback(card.audioPath);
    if (!mounted) {
      return;
    }
    setState(() {
      _playbackKind = started
          ? _StudyPlaybackKind.card
          : _StudyPlaybackKind.none;
      _audioNotice = started ? null : 'Audio file could not be played.';
      _showOpenSettings = false;
    });
  }

  Future<void> _toggleVoiceCheckRecording() async {
    final service = widget.audioService;
    if (service == null) {
      return;
    }
    if (_isRecordingVoice) {
      await _stopVoiceCheckRecording();
      return;
    }
    if (_playbackKind != _StudyPlaybackKind.none) {
      await service.stopPlayback();
      if (mounted) {
        setState(() => _playbackKind = _StudyPlaybackKind.none);
      }
    }
    final result = await service.startRecording(temporary: true);
    if (!mounted) {
      if (result.started) {
        unawaited(service.stopRecording());
      }
      return;
    }
    if (!result.started) {
      final status = result.permissionDenied
          ? await service.getPermissionStatus()
          : MicrophonePermissionStatus.unsupported;
      if (!mounted) {
        return;
      }
      setState(() {
        _audioNotice =
            result.errorMessage ??
            'Microphone permission is required to record audio.';
        _showOpenSettings =
            result.permissionDenied &&
            status == MicrophonePermissionStatus.permanentlyDenied;
      });
      return;
    }
    _recordTimer?.cancel();
    setState(() {
      _isRecordingVoice = true;
      _recordSeconds = 0;
      _audioNotice = null;
      _showOpenSettings = false;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_isRecordingVoice) {
        return;
      }
      setState(() {
        _recordSeconds++;
      });
    });
  }

  Future<void> _stopVoiceCheckRecording() async {
    final service = widget.audioService;
    if (service == null || !_isRecordingVoice) {
      return;
    }
    _recordTimer?.cancel();
    _recordTimer = null;
    final previousPath = _voiceCheckPath;
    final recordedPath = await service.stopRecording();
    if (!mounted) {
      return;
    }
    if (recordedPath == null || recordedPath.isEmpty) {
      setState(() {
        _isRecordingVoice = false;
        _recordSeconds = 0;
        _audioNotice = 'Recording was too short. Please try again.';
        _showOpenSettings = false;
      });
      return;
    }
    if (previousPath != null &&
        previousPath.isNotEmpty &&
        previousPath != recordedPath) {
      unawaited(service.deleteAudioFile(previousPath));
    }
    setState(() {
      _isRecordingVoice = false;
      _recordSeconds = 0;
      _voiceCheckPath = recordedPath;
      _audioNotice = null;
      _showOpenSettings = false;
    });
  }

  Future<void> _toggleVoiceCheckPlayback() async {
    final service = widget.audioService;
    final path = _voiceCheckPath;
    if (service == null || path == null || path.isEmpty) {
      return;
    }
    if (_isRecordingVoice) {
      await _stopVoiceCheckRecording();
    }
    if (_playbackKind == _StudyPlaybackKind.voiceCheck) {
      await service.stopPlayback();
      if (mounted) {
        setState(() => _playbackKind = _StudyPlaybackKind.none);
      }
      return;
    }
    final started = await service.startPlayback(path);
    if (!mounted) {
      return;
    }
    setState(() {
      _playbackKind = started
          ? _StudyPlaybackKind.voiceCheck
          : _StudyPlaybackKind.none;
      _audioNotice = started ? null : 'Recorded clip could not be played.';
      _showOpenSettings = false;
    });
  }

  Future<void> _rate(ReviewRating rating) async {
    final elapsedMs = _stopwatch.elapsedMilliseconds;
    final card = widget.cards[index];
    await _cleanupCardAudio();
    final callback = widget.onRateCard;
    if (callback != null && card.id != null) {
      await callback(card, rating, elapsedMs);
    }
    if (!mounted) {
      return;
    }
    _stopwatch
      ..reset()
      ..start();
    setState(() {
      index++;
      showAnswer = false;
    });
  }

  String _intervalLabel(StudyCard card, ReviewRating rating) {
    if (widget.onRateCard == null) {
      return switch (rating) {
        ReviewRating.again => '< 10 min',
        ReviewRating.hard => '4 d',
        ReviewRating.good => '9 d',
        ReviewRating.easy => '16 d',
      };
    }
    return SrsScheduler.schedule(
      currentState: card.state,
      intervalDays: card.intervalDays,
      easeFactor: card.easeFactor,
      rating: rating,
      now: DateTime.now(),
    ).intervalLabel;
  }

  @override
  Widget build(BuildContext context) {
    if (index >= widget.cards.length) {
      return FinishedView(deck: widget.deck);
    }
    final card = widget.cards[index];
    final hasAudioService = widget.audioService != null;
    final hasCardAudio = hasAudioService && card.audioPath.isNotEmpty;
    final hasVoiceCheck =
        _voiceCheckPath != null && _voiceCheckPath!.isNotEmpty;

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
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Color(0xFFDCD8CC)),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 24,
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 56),
                            Opacity(
                              opacity: showAnswer ? 1 : 0,
                              child: Text(
                                card.reading,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF565862),
                                ),
                              ),
                            ),
                            Text(
                              card.term,
                              style: const TextStyle(
                                fontSize: 72,
                                color: Color(0xFF1B1C22),
                              ),
                            ),
                            if (hasCardAudio) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                key: const Key('study_play_card_audio'),
                                onPressed: () => _toggleCardAudio(card),
                                icon: Icon(
                                  _playbackKind == _StudyPlaybackKind.card
                                      ? Icons.stop_outlined
                                      : Icons.volume_up_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  _playbackKind == _StudyPlaybackKind.card
                                      ? 'Stop'
                                      : 'Play audio',
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF1E50A2),
                                  side: const BorderSide(
                                    color: Color(0xFFDCD8CC),
                                  ),
                                  backgroundColor: const Color(0xFFF7F5EF),
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                              ),
                            ],
                            if (showAnswer) AnswerDetails(card: card),
                          ],
                        ),
                      ),
                    ),
                    if (hasAudioService)
                      Container(
                        key: const Key('study_voice_check_bar'),
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF7F5EF),
                          border: Border(
                            top: BorderSide(color: Color(0xFFDCD8CC)),
                          ),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(11),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key('study_record_voice_button'),
                                  onPressed: _toggleVoiceCheckRecording,
                                  icon: Icon(
                                    _isRecordingVoice
                                        ? Icons.stop_circle_outlined
                                        : Icons.mic_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _isRecordingVoice
                                        ? 'Stop (${_formatRecordSeconds(_recordSeconds)})'
                                        : 'Record voice',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _isRecordingVoice
                                        ? const Color(0xFFBE3119)
                                        : const Color(0xFF1E50A2),
                                    side: BorderSide(
                                      color: _isRecordingVoice
                                          ? const Color(0xFFBE3119)
                                          : const Color(0xFFDCD8CC),
                                    ),
                                    backgroundColor: Colors.white,
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(19),
                                    ),
                                  ),
                                ),
                                if (hasVoiceCheck && !_isRecordingVoice)
                                  FilledButton.icon(
                                    key: const Key('study_replay_voice_button'),
                                    onPressed: _toggleVoiceCheckPlayback,
                                    icon: Icon(
                                      _playbackKind ==
                                              _StudyPlaybackKind.voiceCheck
                                          ? Icons.stop_outlined
                                          : Icons.play_arrow_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _playbackKind ==
                                              _StudyPlaybackKind.voiceCheck
                                          ? 'Stop'
                                          : 'Replay',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF1E50A2),
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(19),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (_audioNotice != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                key: const Key('study_audio_permission_notice'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFDF2F0),
                                  borderRadius: BorderRadius.circular(6),
                                  border: const Border(
                                    left: BorderSide(
                                      color: Color(0xFFBE3119),
                                      width: 3,
                                    ),
                                  ),
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    Text(
                                      _audioNotice!,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        height: 15 / 11,
                                        color: Color(0xFF8C2312),
                                      ),
                                    ),
                                    if (_showOpenSettings)
                                      TextButton(
                                        key: const Key(
                                          'study_audio_open_settings',
                                        ),
                                        onPressed: () => widget.audioService
                                            ?.openAppSettings(),
                                        style: TextButton.styleFrom(
                                          foregroundColor: const Color(
                                            0xFF1E50A2,
                                          ),
                                          padding: EdgeInsets.zero,
                                          minimumSize: const Size(0, 28),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: const Text(
                                          'Open settings',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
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
                        interval: _intervalLabel(card, ReviewRating.again),
                        color: Color(0xFFBE3119),
                        onPressed: () => _rate(ReviewRating.again),
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Hard',
                        interval: _intervalLabel(card, ReviewRating.hard),
                        color: Color(0xFF4A4F5C),
                        onPressed: () => _rate(ReviewRating.hard),
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Good',
                        interval: _intervalLabel(card, ReviewRating.good),
                        color: Color(0xFF00763F),
                        onPressed: () => _rate(ReviewRating.good),
                      ),
                    ),
                    SizedBox(width: 2),
                    Expanded(
                      child: RatingButton(
                        label: 'Easy',
                        interval: _intervalLabel(card, ReviewRating.easy),
                        color: Color(0xFF1E50A2),
                        onPressed: () => _rate(ReviewRating.easy),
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
