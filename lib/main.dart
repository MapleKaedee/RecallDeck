import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'account_page.dart';
import 'card_browser_page.dart';
import 'card_editor_page.dart';
import 'config/supabase_config.dart';
import 'data/app_database.dart';
import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/deck_file_service.dart';
import 'data/deck_package.dart';
import 'data/recall_repository.dart';
import 'data/srs_scheduler.dart';
import 'data/supabase_auth_client.dart';
import 'demo_data.dart';
import 'download_decks_page.dart';
import 'formatters.dart';
import 'import_deck_dialog.dart';
import 'models.dart';
import 'publish_deck_page.dart';
import 'sidebar.dart';
import 'statistics_page.dart';

export 'account_page.dart';
export 'card_browser_page.dart';
export 'card_editor_page.dart';
export 'config/supabase_config.dart';
export 'data/app_database.dart';
export 'data/auth_session_store.dart';
export 'data/catalog_api_client.dart';
export 'data/deck_file_service.dart';
export 'data/deck_package.dart';
export 'data/recall_repository.dart';
export 'data/srs_scheduler.dart';
export 'data/supabase_auth_client.dart';
export 'delete_dialog.dart';
export 'download_decks_page.dart';
export 'formatters.dart';
export 'import_deck_dialog.dart';
export 'moderation_queue_page.dart';
export 'my_submissions_page.dart';
export 'publish_deck_page.dart';
export 'sidebar.dart';
export 'statistics_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  RecallRepository? repository;
  AuthSessionStore sessionStore = MemoryAuthSessionStore();
  if (!kIsWeb) {
    final db = await AppDatabase.open();
    repository = RecallRepository(db);
    await repository.seedIfEmpty();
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
  runApp(
    RecallDeckApp(
      repository: repository,
      catalogApiClient: catalogApiClient,
      authClient: authClient,
      deckFileService: const PlatformDeckFileService(),
    ),
  );
}

class RecallDeckApp extends StatelessWidget {
  const RecallDeckApp({
    super.key,
    this.repository,
    this.catalogApiClient,
    this.authClient,
    this.deckFileService,
  });

  final RecallRepository? repository;
  final CatalogApiClient? catalogApiClient;
  final SupabaseAuthClient? authClient;
  final DeckFileService? deckFileService;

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
        decks: demoDecks,
        cards: demoCards,
        repository: repository,
        catalogApiClient: catalogApiClient,
        authClient: authClient,
        deckFileService: deckFileService,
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
    this.deckFileService,
  });

  final List<Deck> decks;
  final List<StudyCard> cards;
  final List<BrowserCard> browserCards;
  final List<CatalogDeck> catalogDecks;
  final String storageStatus;
  final RecallRepository? repository;
  final CatalogApiClient? catalogApiClient;
  final SupabaseAuthClient? authClient;
  final DeckFileService? deckFileService;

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
  bool _isLoading = false;
  List<CatalogDeck> _catalogDecks = const [];
  bool _hasLoadedCatalog = false;
  bool _isCatalogLoading = false;
  String? _catalogErrorMessage;
  Set<String> _downloadingSlugs = <String>{};
  AuthSession? _authSession;
  late List<Deck> _decks;
  late List<BrowserCard> _browserCards;
  DeckStatistics _allDeckStats = demoAllDeckStatistics;
  Map<String, DeckStatistics> _statsByDeck = demoDeckStatisticsByName;
  String _todaySummary = 'Studied 24 cards in 4 min today';

  @override
  void initState() {
    super.initState();
    _decks = List<Deck>.of(widget.decks);
    _browserCards = List<BrowserCard>.of(widget.browserCards);
    if (widget.repository != null) {
      _isLoading = true;
      _reloadFromRepository();
    }
    _restoreAuthSession();
  }

  Future<void> _restoreAuthSession() async {
    final authClient = widget.authClient;
    if (authClient == null) {
      return;
    }
    final stored = await authClient.loadStoredSession();
    if (!mounted || widget.authClient != authClient) {
      return;
    }
    setState(() {
      _authSession = stored;
    });
  }

  @override
  void didUpdateWidget(covariant RecallDeckShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.authClient != oldWidget.authClient) {
      _authSession = null;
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
        _reloadFromRepository();
      } else {
        _isLoading = false;
        _decks = List<Deck>.of(widget.decks);
        _browserCards = List<BrowserCard>.of(widget.browserCards);
        _allDeckStats = demoAllDeckStatistics;
        _statsByDeck = demoDeckStatisticsByName;
        _todaySummary = 'Studied 24 cards in 4 min today';
      }
      return;
    }
    if (widget.repository == null) {
      if (widget.decks != oldWidget.decks) {
        _decks = List<Deck>.of(widget.decks);
      }
      if (widget.browserCards != oldWidget.browserCards) {
        _browserCards = List<BrowserCard>.of(widget.browserCards);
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
      _browserCards = snapshot.browserCards;
      _allDeckStats = snapshot.allDeckStats;
      _statsByDeck = snapshot.statsByDeck;
      _todaySummary = studiedTodaySummary(
        snapshot.reviewedToday,
        snapshot.studyMinutesToday,
      );
      _isLoading = false;
    });
  }

  Future<void> _openNewCardFromHome(BuildContext context) async {
    final result = await Navigator.of(context).push<CardEditorResult>(
      MaterialPageRoute(builder: (context) => CardEditorPage(decks: _decks)),
    );
    if (!mounted || result is! CardEditorSaved) {
      return;
    }
    final repo = widget.repository;
    if (repo != null) {
      await repo.createCard(result.card);
      await _reloadFromRepository();
    } else {
      setState(() {
        _browserCards = [result.card, ..._browserCards];
      });
    }
  }

  Future<void> _openDeckFromHome(BuildContext context, Deck deck) async {
    final repo = widget.repository;
    if (repo == null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => StudyPage(deck: deck, cards: widget.cards),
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

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => AccountPage(
          authClient: authClient,
          catalogApiClient: catalogApiClient,
          initialSession: _authSession,
          onSessionChanged: (next) {
            if (mounted) {
              setState(() => _authSession = next);
            }
          },
          decks: _decks,
          onExportDeckPackage: _exportDeckPackageForUi,
          onCatalogChanged: () => _loadCatalog(force: true),
          initialPublishDeckName: initialPublishDeckName,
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

    final sidebar = RecallDeckSidebar(
      selected: _destination,
      dueTodayCount: totalDueToday(_decks),
      storageStatus: widget.storageStatus,
      onSelect: (destination) {
        setState(() {
          _destination = destination;
        });
        if (destination == AppDestination.downloadDecks) {
          _loadCatalog();
        }
      },
    );

    final Widget page = switch (_destination) {
      AppDestination.decks => HomePage(
        key: const ValueKey(AppDestination.decks),
        decks: _decks,
        cards: widget.cards,
        drawer: sidebar,
        todaySummary: _todaySummary,
        onOpenDeck: (deck) => _openDeckFromHome(context, deck),
        onOpenDownloadDecks: () {
          setState(() {
            _destination = AppDestination.downloadDecks;
          });
          _loadCatalog();
        },
        onAddCard: () => _openNewCardFromHome(context),
        onImportDeck: () => _handleImportDeck(context),
        onExportDeck: (deck) => _handleExportDeck(context, deck),
        onPublishDeck:
            (widget.authClient != null && widget.catalogApiClient != null)
            ? (deck) =>
                  _openAccountPage(context, initialPublishDeckName: deck.name)
            : null,
      ),
      AppDestination.cardBrowser => CardBrowserPage(
        key: const ValueKey(AppDestination.cardBrowser),
        cards: _browserCards,
        decks: _decks,
        drawer: sidebar,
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
                isSignedIn: _authSession != null,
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

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    this.decks = demoDecks,
    this.cards = demoCards,
    this.drawer,
    this.todaySummary = 'Studied 24 cards in 4 min today',
    this.onOpenDeck,
    this.onOpenDownloadDecks,
    this.onAddCard,
    this.onImportDeck,
    this.onExportDeck,
    this.onPublishDeck,
  });

  final List<Deck> decks;
  final List<StudyCard> cards;
  final Widget? drawer;
  final String todaySummary;
  final ValueChanged<Deck>? onOpenDeck;
  final VoidCallback? onOpenDownloadDecks;
  final VoidCallback? onAddCard;
  final VoidCallback? onImportDeck;
  final ValueChanged<Deck>? onExportDeck;
  final ValueChanged<Deck>? onPublishDeck;

  void _showDeckExportPicker(BuildContext context) {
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
                        onExportDeck?.call(deck);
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

  void _showDeckActionsSheet(BuildContext context, Deck deck) {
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deck.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1B1C22),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    cardCountLabel(deck.cardCount),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF565862),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              key: const Key('deck_action_study'),
              leading: const Icon(
                Icons.play_arrow_outlined,
                color: Color(0xFF1E50A2),
              ),
              title: const Text(
                'Study deck',
                style: TextStyle(fontSize: 14, color: Color(0xFF1B1C22)),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                if (onOpenDeck != null) {
                  onOpenDeck!(deck);
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => StudyPage(deck: deck, cards: cards),
                    ),
                  );
                }
              },
            ),
            ListTile(
              key: const Key('deck_action_export'),
              leading: const Icon(
                Icons.ios_share_outlined,
                color: Color(0xFF1E50A2),
              ),
              title: const Text(
                'Export deck (.rdeck)',
                style: TextStyle(fontSize: 14, color: Color(0xFF1B1C22)),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                onExportDeck?.call(deck);
              },
            ),
            if (onPublishDeck != null)
              ListTile(
                key: const Key('deck_action_publish'),
                leading: const Icon(
                  Icons.upload_outlined,
                  color: Color(0xFF1E50A2),
                ),
                title: const Text(
                  'Publish to catalog',
                  style: TextStyle(fontSize: 14, color: Color(0xFF1B1C22)),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  onPublishDeck!(deck);
                },
              ),
            const SizedBox(height: 8),
          ],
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
    final totalCards = totalCardsCount(decks);
    final dueToday = totalDueToday(decks);
    return Scaffold(
      drawer: drawer,
      drawerScrimColor: const Color(0x66000000),
      appBar: AppBar(
        leading: const _DrawerMenuButton(),
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'RecallDeck',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 22 / 18,
              ),
            ),
            Text(
              homeDueSubtitle(dueToday),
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
          IconButton(
            key: const Key('home_download_button'),
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Download decks',
            onPressed: onOpenDownloadDecks ?? () {},
          ),
          PopupMenuButton<String>(
            key: const Key('home_more_menu'),
            icon: const Icon(Icons.more_vert),
            tooltip: 'More options',
            color: Colors.white,
            onSelected: (value) {
              if (value == 'import') {
                onImportDeck?.call();
              } else if (value == 'export') {
                _showDeckExportPicker(context);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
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
              PopupMenuItem<String>(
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
            ],
          ),
        ],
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
                      deckSummary(decks.length, totalCards),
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
              itemCount: decks.length,
              itemBuilder: (context, index) {
                final deck = decks[index];
                return DeckRow(
                  deck: deck,
                  cards: cards,
                  onTap: onOpenDeck == null ? null : () => onOpenDeck!(deck),
                  onLongPress: () => _showDeckActionsSheet(context, deck),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: onAddCard ?? () {},
        backgroundColor: Color(0xFF1E50A2),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            todaySummary,
            textAlign: TextAlign.center,
            style: const TextStyle(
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
  const DeckRow({
    super.key,
    required this.deck,
    this.cards = demoCards,
    this.onTap,
    this.onLongPress,
  });

  final Deck deck;
  final List<StudyCard> cards;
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
                builder: (context) => StudyPage(deck: deck, cards: cards),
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
  const StudyPage({
    super.key,
    required this.deck,
    required this.cards,
    this.onRateCard,
  });

  final Deck deck;
  final List<StudyCard> cards;
  final Future<void> Function(
    StudyCard card,
    ReviewRating rating,
    int durationMs,
  )?
  onRateCard;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  final Stopwatch _stopwatch = Stopwatch();
  bool showAnswer = false;
  int index = 0;

  @override
  void initState() {
    super.initState();
    if (widget.cards.isNotEmpty) {
      _stopwatch.start();
    }
  }

  @override
  void dispose() {
    _stopwatch.stop();
    super.dispose();
  }

  Future<void> _rate(ReviewRating rating) async {
    final elapsedMs = _stopwatch.elapsedMilliseconds;
    final card = widget.cards[index];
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
