import 'package:flutter/material.dart';

import 'demo_data.dart';
import 'formatters.dart';
import 'models.dart';

class DownloadDecksPage extends StatefulWidget {
  const DownloadDecksPage({
    super.key,
    this.catalogDecks = demoCatalogDecks,
    this.levels = demoCatalogLevels,
    this.downloadedSlugs = const {
      'jlpt-n5-vocab',
      'jlpt-n4-vocab',
      'kanji-basics',
    },
    this.isOffline = false,
    this.isLoading = false,
    this.errorMessage,
    this.downloadingSlugs = const {},
    this.onToggleOffline,
    this.onRetry,
    this.onRefresh,
    this.onOpenAccount,
    this.isSignedIn = false,
    this.onDownloadDeck,
    this.drawer,
  });

  final List<CatalogDeck> catalogDecks;
  final List<String> levels;
  final Set<String> downloadedSlugs;
  final bool isOffline;
  final bool isLoading;
  final String? errorMessage;
  final Set<String> downloadingSlugs;
  final VoidCallback? onToggleOffline;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onOpenAccount;
  final bool isSignedIn;
  final ValueChanged<CatalogDeck>? onDownloadDeck;
  final Widget? drawer;

  @override
  State<DownloadDecksPage> createState() => _DownloadDecksPageState();
}

class _DownloadDecksPageState extends State<DownloadDecksPage> {
  final TextEditingController _searchController = TextEditingController();

  late Set<String> _downloadedSlugs;
  late bool _isOffline;
  String _query = '';
  String? _selectedLevel;

  @override
  void initState() {
    super.initState();
    _downloadedSlugs = Set<String>.of(widget.downloadedSlugs);
    _isOffline = widget.isOffline;
  }

  @override
  void didUpdateWidget(covariant DownloadDecksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.downloadedSlugs != oldWidget.downloadedSlugs) {
      _downloadedSlugs = Set<String>.of(widget.downloadedSlugs);
    }
    if (widget.isOffline != oldWidget.isOffline) {
      _isOffline = widget.isOffline;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _effectiveOffline =>
      (widget.onToggleOffline != null ||
          widget.onRetry != null ||
          widget.onRefresh != null)
      ? widget.isOffline
      : _isOffline;

  Set<String> get _effectiveDownloadedSlugs =>
      widget.onDownloadDeck != null ? widget.downloadedSlugs : _downloadedSlugs;

  void _handleToggleOffline() {
    if (widget.onToggleOffline != null) {
      widget.onToggleOffline!();
    } else {
      setState(() {
        _isOffline = !_isOffline;
      });
    }
  }

  void _handleRetry() {
    if (widget.onRetry != null) {
      widget.onRetry!();
    } else {
      _handleToggleOffline();
    }
  }

  void _handleDownload(CatalogDeck deck) {
    if (widget.onDownloadDeck != null) {
      widget.onDownloadDeck!(deck);
    } else {
      setState(() {
        _downloadedSlugs.add(deck.slug);
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOffline = _effectiveOffline;
    final downloadedSlugs = _effectiveDownloadedSlugs;
    final effectiveLevel =
        (_selectedLevel != null && widget.levels.contains(_selectedLevel))
        ? _selectedLevel
        : null;
    final filteredDecks = filterCatalogDecks(
      widget.catalogDecks,
      query: _query,
      level: effectiveLevel,
    );
    final subtitle = widget.isLoading
        ? 'Loading catalog...'
        : isOffline
        ? 'Offline'
        : widget.errorMessage != null
        ? 'Unable to load catalog'
        : catalogDeckCountLabel(filteredDecks.length);

    final listContent = filteredDecks.isEmpty
        ? LayoutBuilder(
            builder: (context, constraints) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: constraints.maxHeight,
                  child: const Center(
                    child: Text(
                      'No decks found',
                      style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
                    ),
                  ),
                ),
              ],
            ),
          )
        : ListView.builder(
            physics: widget.onRefresh != null
                ? const AlwaysScrollableScrollPhysics()
                : null,
            itemCount: filteredDecks.length,
            itemBuilder: (context, index) {
              final deck = filteredDecks[index];
              return _CatalogDeckRow(
                deck: deck,
                isDownloaded: downloadedSlugs.contains(deck.slug),
                isDownloading: widget.downloadingSlugs.contains(deck.slug),
                onDownload: () => _handleDownload(deck),
              );
            },
          );

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      drawer: widget.drawer,
      drawerScrimColor: const Color(0x66000000),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            tooltip: 'Open navigation menu',
            onPressed: () {
              final scaffold = Scaffold.of(context);
              if (scaffold.hasDrawer) {
                scaffold.openDrawer();
              }
            },
          ),
        ),
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Download decks',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 22 / 18,
              ),
            ),
            Text(
              subtitle,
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
          if (widget.onRefresh != null)
            IconButton(
              key: const Key('download_refresh_button'),
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh catalog',
              onPressed: widget.isLoading ? null : () => widget.onRefresh!(),
            )
          else
            IconButton(
              key: const Key('download_offline_toggle'),
              icon: Icon(
                isOffline ? Icons.cloud_off_outlined : Icons.wifi_outlined,
              ),
              tooltip: isOffline ? 'Go online' : 'Simulate offline',
              onPressed: _handleToggleOffline,
            ),
          if (widget.onOpenAccount != null)
            IconButton(
              key: const Key('download_account_button'),
              icon: Icon(
                widget.isSignedIn ? Icons.person : Icons.person_outline,
              ),
              tooltip: widget.isSignedIn ? 'Account' : 'Sign in',
              onPressed: widget.onOpenAccount,
            ),
        ],
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: widget.isLoading && widget.catalogDecks.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    key: Key('download_loading_indicator'),
                    color: Color(0xFF1E50A2),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Loading decks...',
                    style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
                  ),
                ],
              ),
            )
          : isOffline
          ? _OfflineBody(onRetry: _handleRetry)
          : widget.errorMessage != null
          ? _ErrorBody(message: widget.errorMessage!, onRetry: _handleRetry)
          : Column(
              children: [
                if (widget.isLoading)
                  const LinearProgressIndicator(
                    minHeight: 2,
                    color: Color(0xFF1E50A2),
                    backgroundColor: Color(0xFFDDE5F3),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECE9E0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search,
                          size: 24,
                          color: Color(0xFF565862),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              setState(() {
                                _query = value;
                              });
                            },
                            decoration: const InputDecoration(
                              hintText: 'Search decks or topics',
                              hintStyle: TextStyle(
                                fontSize: 14,
                                color: Color(0xFF565862),
                              ),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1B1C22),
                            ),
                          ),
                        ),
                        if (_query.isNotEmpty)
                          IconButton(
                            icon: const Icon(
                              Icons.close,
                              size: 18,
                              color: Color(0xFF565862),
                            ),
                            tooltip: 'Clear search',
                            onPressed: _clearSearch,
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    children: [
                      _FilterChip(
                        itemKey: const Key('catalog_filter_all'),
                        label: 'All',
                        isSelected: effectiveLevel == null,
                        onTap: () => setState(() => _selectedLevel = null),
                      ),
                      for (final level in widget.levels) ...[
                        const SizedBox(width: 8),
                        _FilterChip(
                          itemKey: Key('catalog_filter_$level'),
                          label: level,
                          isSelected: effectiveLevel == level,
                          onTap: () => setState(() => _selectedLevel = level),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFDCD8CC),
                ),
                Expanded(
                  child: widget.onRefresh != null
                      ? RefreshIndicator(
                          color: const Color(0xFF1E50A2),
                          onRefresh: widget.onRefresh!,
                          child: listContent,
                        )
                      : listContent,
                ),
              ],
            ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.itemKey,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: isSelected ? const Color(0xFF1E50A2) : const Color(0xFFECE9E0),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 16 / 12,
              color: isSelected ? Colors.white : const Color(0xFF565862),
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogDeckRow extends StatelessWidget {
  const _CatalogDeckRow({
    required this.deck,
    required this.isDownloaded,
    required this.isDownloading,
    required this.onDownload,
  });

  final CatalogDeck deck;
  final bool isDownloaded;
  final bool isDownloading;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        deck.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 22 / 16,
                          color: Color(0xFF1B1C22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDDE5F3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        deck.level,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          height: 14 / 11,
                          color: Color(0xFF1E50A2),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  deck.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    height: 18 / 13,
                    color: Color(0xFF565862),
                  ),
                ),
                const SizedBox(height: 6),
                if (deck.isOfficial)
                  Text(
                    cardCountLabel(deck.cardCount),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 16 / 12,
                      color: Color(0xFF6C6E78),
                    ),
                  )
                else
                  Row(
                    children: [
                      Container(
                        key: Key('catalog_community_${deck.slug}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5E6C8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Community',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            height: 12 / 10,
                            color: Color(0xFF8A5300),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${cardCountLabel(deck.cardCount)} · '
                          '${deck.authorName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            height: 16 / 11,
                            color: Color(0xFF6C6E78),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isDownloaded)
            Container(
              key: Key('catalog_saved_${deck.slug}'),
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFCFE6D9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check, size: 16, color: Color(0xFF00763F)),
                  SizedBox(width: 4),
                  Text(
                    'Saved',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF00763F),
                    ),
                  ),
                ],
              ),
            )
          else if (isDownloading)
            FilledButton.icon(
              key: Key('catalog_downloading_${deck.slug}'),
              onPressed: null,
              style: FilledButton.styleFrom(
                disabledBackgroundColor: const Color(0xFFDDE5F3),
                disabledForegroundColor: const Color(0xFF1E50A2),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF1E50A2),
                ),
              ),
              label: const Text(
                'Downloading',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            )
          else
            FilledButton.icon(
              key: Key('catalog_download_${deck.slug}'),
              onPressed: onDownload,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E50A2),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.download, size: 16),
              label: const Text(
                'Download',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
    );
  }
}

class _OfflineBody extends StatelessWidget {
  const _OfflineBody({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          key: const Key('download_offline_banner'),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 52),
          color: const Color(0xFFECE9E0),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  "You're offline. Connect to the internet to browse and "
                  'download new decks.',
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
        Expanded(
          child: Center(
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
                      Icons.cloud_off_outlined,
                      size: 32,
                      color: Color(0xFF565862),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No internet connection',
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
                      'Your downloaded decks are still saved on this device '
                      'and ready to study offline.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        height: 18 / 13,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('download_retry_button'),
                    onPressed: onRetry,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1E50A2),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'Try again',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        height: 20 / 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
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
                Icons.error_outline,
                size: 32,
                color: Color(0xFF565862),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Unable to load catalog',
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
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 18 / 13,
                  color: Color(0xFF565862),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('download_retry_button'),
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E50A2),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Try again',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 20 / 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
