import 'package:flutter/material.dart';

import 'card_editor_page.dart';
import 'data/audio_service.dart';
import 'delete_dialog.dart';
import 'demo_data.dart';
import 'formatters.dart';
import 'models.dart';

const _allDecksValue = '__all__';

class CardBrowserPage extends StatefulWidget {
  const CardBrowserPage({
    super.key,
    this.cards = demoBrowserCards,
    this.decks = demoDecks,
    this.drawer,
    this.onCreateCard,
    this.onUpdateCard,
    this.onDeleteCards,
    this.audioService,
  });

  final List<BrowserCard> cards;
  final List<Deck> decks;
  final Widget? drawer;
  final ValueChanged<BrowserCard>? onCreateCard;
  final ValueChanged<BrowserCard>? onUpdateCard;
  final ValueChanged<Set<String>>? onDeleteCards;
  final AppAudioService? audioService;

  @override
  State<CardBrowserPage> createState() => _CardBrowserPageState();
}

class _CardBrowserPageState extends State<CardBrowserPage> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = <String>{};

  late List<BrowserCard> _cards;
  String _query = '';
  String? _selectedDeck;
  bool _isSelectMode = false;

  @override
  void initState() {
    super.initState();
    _cards = List<BrowserCard>.of(widget.cards);
  }

  @override
  void didUpdateWidget(covariant CardBrowserPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cards != oldWidget.cards) {
      _cards = List<BrowserCard>.of(widget.cards);
      final validIds = _cards.map((card) => card.id).toSet();
      _selectedIds.removeWhere((id) => !validIds.contains(id));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _enterSelectMode() {
    setState(() {
      _isSelectMode = true;
    });
  }

  void _exitSelectMode() {
    setState(() {
      _isSelectMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String cardId) {
    setState(() {
      if (!_selectedIds.add(cardId)) {
        _selectedIds.remove(cardId);
      }
    });
  }

  void _startSelectionWith(String cardId) {
    setState(() {
      _isSelectMode = true;
      _selectedIds.add(cardId);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
    });
  }

  Future<void> _confirmDeleteSelected() async {
    if (_selectedIds.isEmpty) {
      return;
    }
    final confirmed = await showDeleteCardDialog(
      context,
      count: _selectedIds.length,
    );
    if (!mounted || !confirmed) {
      return;
    }
    final deletedIds = Set<String>.of(_selectedIds);
    if (widget.onDeleteCards != null) {
      widget.onDeleteCards!(deletedIds);
    }
    setState(() {
      _cards.removeWhere((card) => deletedIds.contains(card.id));
      _selectedIds.clear();
      _isSelectMode = false;
    });
  }

  Future<void> _openNewCard() async {
    final result = await Navigator.of(context).push<CardEditorResult>(
      MaterialPageRoute(
        builder: (context) => CardEditorPage(
          decks: widget.decks,
          initialDeckName: _selectedDeck,
          audioService: widget.audioService,
        ),
      ),
    );
    if (!mounted || result is! CardEditorSaved) {
      return;
    }
    if (widget.onCreateCard != null) {
      widget.onCreateCard!(result.card);
    } else {
      setState(() {
        _cards.insert(0, result.card);
      });
    }
  }

  Future<void> _openEditCard(BrowserCard card) async {
    final result = await Navigator.of(context).push<CardEditorResult>(
      MaterialPageRoute(
        builder: (context) => CardEditorPage(
          card: card,
          decks: widget.decks,
          audioService: widget.audioService,
        ),
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    switch (result) {
      case CardEditorSaved(card: final updated):
        if (widget.onUpdateCard != null) {
          widget.onUpdateCard!(updated);
        } else {
          setState(() {
            final index = _cards.indexWhere((c) => c.id == updated.id);
            if (index != -1) {
              _cards[index] = updated;
            }
          });
        }
      case CardEditorDeleted(:final cardId):
        if (widget.onDeleteCards != null) {
          widget.onDeleteCards!({cardId});
        } else {
          setState(() {
            _cards.removeWhere((c) => c.id == cardId);
          });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredCards = filterBrowserCards(
      _cards,
      query: _query,
      deckName: _selectedDeck,
    );

    const headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 16 / 12,
      color: Color(0xFF565862),
    );

    return PopScope(
      canPop: !_isSelectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectMode) {
          _exitSelectMode();
        }
      },
      child: Scaffold(
        drawer: _isSelectMode ? null : widget.drawer,
        drawerScrimColor: const Color(0x66000000),
        appBar: _isSelectMode
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Exit selection',
                  onPressed: _exitSelectMode,
                ),
                titleSpacing: 8,
                title: Text(
                  '${_selectedIds.length} selected',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    height: 22 / 18,
                  ),
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.delete),
                    tooltip: 'Delete selected',
                    onPressed: _selectedIds.isEmpty
                        ? null
                        : _confirmDeleteSelected,
                  ),
                ],
                backgroundColor: const Color(0xFF172F66),
                foregroundColor: Colors.white,
              )
            : AppBar(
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
                title: PopupMenuButton<String>(
                  tooltip: 'Filter by deck',
                  onSelected: (value) {
                    setState(() {
                      _selectedDeck = value == _allDecksValue ? null : value;
                    });
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem<String>(
                      value: _allDecksValue,
                      child: Text('All decks'),
                    ),
                    for (final deck in widget.decks)
                      PopupMenuItem<String>(
                        value: deck.name,
                        child: Text(deck.name),
                      ),
                  ],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _selectedDeck ?? 'All decks',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                                height: 22 / 18,
                              ),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 24),
                        ],
                      ),
                      Text(
                        cardCountLabel(filteredCards.length),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          height: 17 / 13,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.checklist),
                    tooltip: 'Select cards',
                    onPressed: _enterSelectMode,
                  ),
                ],
                backgroundColor: const Color(0xFF1E50A2),
                foregroundColor: Colors.white,
              ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                          hintText: 'Search term, reading or meaning',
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
            Container(
              height: 32,
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
              ),
              child: Padding(
                key: const Key('card_browser_table_header_padding'),
                padding: EdgeInsets.only(
                  left: _isSelectMode ? 44 : 16,
                  right: 16,
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 104,
                      child: Text('Term', style: headerStyle),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('Meaning', style: headerStyle)),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 48),
                      child: const Text(
                        'Due',
                        textAlign: TextAlign.right,
                        style: headerStyle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: filteredCards.isEmpty
                  ? const Center(
                      child: Text(
                        'No cards found',
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF565862),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.only(bottom: _isSelectMode ? 16 : 88),
                      itemCount: filteredCards.length,
                      itemBuilder: (context, index) {
                        final card = filteredCards[index];
                        final isSelected = _selectedIds.contains(card.id);
                        return _CardBrowserRow(
                          card: card,
                          isSelectMode: _isSelectMode,
                          isSelected: isSelected,
                          onTap: _isSelectMode
                              ? () => _toggleSelection(card.id)
                              : () => _openEditCard(card),
                          onLongPress: _isSelectMode
                              ? null
                              : () => _startSelectionWith(card.id),
                        );
                      },
                    ),
            ),
          ],
        ),
        floatingActionButton: _isSelectMode
            ? null
            : FloatingActionButton(
                onPressed: _openNewCard,
                backgroundColor: const Color(0xFF1E50A2),
                foregroundColor: Colors.white,
                child: const Icon(Icons.add),
              ),
      ),
    );
  }
}

class _CardBrowserRow extends StatelessWidget {
  const _CardBrowserRow({
    required this.card,
    required this.isSelectMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final BrowserCard card;
  final bool isSelectMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  Color _dueColor(CardDueStatus status) {
    return switch (status) {
      CardDueStatus.dueToday => const Color(0xFF00763F),
      CardDueStatus.learn => const Color(0xFFBE3119),
      CardDueStatus.newCard => const Color(0xFF1E50A2),
      CardDueStatus.scheduled => const Color(0xFF565862),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      key: Key('card_row_${card.id}'),
      color: isSelected ? const Color(0xFFDDE5F3) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (isSelectMode) ...[
                Container(
                  key: Key('card_checkbox_${card.id}'),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF1E50A2)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: isSelected
                        ? null
                        : Border.all(color: const Color(0xFF6C6E78), width: 2),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 8),
              ],
              SizedBox(
                width: 104,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            card.term,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              height: 22 / 16,
                              color: Color(0xFF1B1C22),
                            ),
                          ),
                        ),
                        if (card.audioPath.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.volume_up_outlined,
                            size: 15,
                            color: Color(0xFF1E50A2),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      card.reading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 16 / 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  card.meaning,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    height: 20 / 14,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48),
                child: Text(
                  card.dueLabel,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    height: 18 / 13,
                    color: _dueColor(card.dueStatus),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
