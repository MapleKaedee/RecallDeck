import 'package:flutter/material.dart';

import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/deck_package.dart';
import 'data/supabase_auth_client.dart';
import 'formatters.dart';
import 'models.dart';

class PublishDeckPage extends StatefulWidget {
  const PublishDeckPage({
    super.key,
    required this.authClient,
    required this.catalogApiClient,
    required this.session,
    required this.onSessionUpdated,
    required this.decks,
    required this.onExportDeckPackage,
    this.initialDeckName,
  });

  final SupabaseAuthClient authClient;
  final CatalogApiClient catalogApiClient;
  final AuthSession session;
  final ValueChanged<AuthSession> onSessionUpdated;
  final List<Deck> decks;
  final Future<DeckPackage> Function(String deckName) onExportDeckPackage;
  final String? initialDeckName;

  @override
  State<PublishDeckPage> createState() => _PublishDeckPageState();
}

class _PublishDeckPageState extends State<PublishDeckPage> {
  static const _levelOptions = <String>[
    'N5',
    'N4',
    'N3',
    'N2',
    'N1',
    'Kanji',
    'Conversation',
  ];

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _authorController = TextEditingController();

  String? _selectedDeckName;
  String _selectedLevel = 'N5';
  DeckPackage? _previewPackage;
  bool _isLoadingPreview = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _authorController.text = widget.session.resolvedDisplayName;
    if (widget.decks.isNotEmpty) {
      final hasInitial =
          widget.initialDeckName != null &&
          widget.decks.any((deck) => deck.name == widget.initialDeckName);
      final initialName = hasInitial
          ? widget.initialDeckName!
          : widget.decks.first.name;
      _selectedDeckName = initialName;
      _titleController.text = initialName;
      _loadPreview(initialName);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _loadPreview(String deckName) async {
    setState(() {
      _isLoadingPreview = true;
    });
    try {
      final package = await widget.onExportDeckPackage(deckName);
      if (!mounted || _selectedDeckName != deckName) {
        return;
      }
      setState(() {
        _previewPackage = package;
        _isLoadingPreview = false;
      });
    } catch (_) {
      if (!mounted || _selectedDeckName != deckName) {
        return;
      }
      setState(() {
        _previewPackage = null;
        _isLoadingPreview = false;
      });
    }
  }

  Future<void> _handleSubmit() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final authorName = _authorController.text.trim();
    final package = _previewPackage;

    if (_selectedDeckName == null || package == null) {
      _showSnackBar('Select a local deck first.');
      return;
    }
    if (package.cards.isEmpty) {
      _showSnackBar('Cannot submit a deck with no cards.');
      return;
    }
    if (title.isEmpty) {
      _showSnackBar('Deck title cannot be empty.');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });
    try {
      final validSession = await widget.authClient.ensureValidSession(
        widget.session,
      );
      if (validSession.accessToken != widget.session.accessToken) {
        widget.onSessionUpdated(validSession);
      }
      await widget.catalogApiClient.submitDeck(
        accessToken: validSession.accessToken,
        authorId: validSession.userId,
        name: title,
        description: description,
        level: _selectedLevel,
        authorName: authorName.isEmpty
            ? validSession.resolvedDisplayName
            : authorName,
        cards: package.cards,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on AuthOfflineException {
      if (mounted) {
        _showSnackBar('No internet connection. Please try again online.');
      }
    } on CatalogOfflineException {
      if (mounted) {
        _showSnackBar('No internet connection. Please try again online.');
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        _showSnackBar('Unable to verify session: ${error.message}');
      }
    } on CatalogApiException catch (error) {
      if (mounted) {
        _showSnackBar('Unable to submit deck: ${error.message}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final previewCards = _previewPackage?.cards.take(3).toList() ?? const [];
    final totalCards = _previewPackage?.cards.length ?? 0;
    final remaining = totalCards - previewCards.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Publish deck',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            height: 22 / 18,
          ),
        ),
        actions: [
          TextButton(
            key: const Key('publish_submit_button'),
            onPressed: _isSubmitting || totalCards == 0 ? null : _handleSubmit,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white.withValues(alpha: 0.5),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Submit',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
          ),
        ],
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: widget.decks.isEmpty
          ? const Center(
              child: Text(
                'No local decks available to publish.',
                style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('publish_deck_dropdown'),
                    initialValue: _selectedDeckName,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Local deck',
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF565862),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFDCD8CC)),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Color(0xFF1E50A2),
                          width: 2,
                        ),
                      ),
                    ),
                    items: widget.decks
                        .map(
                          (deck) => DropdownMenuItem<String>(
                            value: deck.name,
                            child: Text(
                              '${deck.name} (${cardCountLabel(deck.cardCount)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isSubmitting
                        ? null
                        : (value) {
                            if (value == null || value == _selectedDeckName) {
                              return;
                            }
                            setState(() {
                              _selectedDeckName = value;
                              _titleController.text = value;
                            });
                            _loadPreview(value);
                          },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('publish_title_field'),
                    controller: _titleController,
                    enabled: !_isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Deck title',
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF565862),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFDCD8CC)),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Color(0xFF1E50A2),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('publish_description_field'),
                    controller: _descriptionController,
                    enabled: !_isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Short summary for learners',
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF565862),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFDCD8CC)),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Color(0xFF1E50A2),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Level',
                    style: TextStyle(fontSize: 12, color: Color(0xFF565862)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final level in _levelOptions)
                        _LevelChip(
                          itemKey: Key('publish_level_$level'),
                          label: level,
                          isSelected: _selectedLevel == level,
                          onTap: _isSubmitting
                              ? null
                              : () => setState(() => _selectedLevel = level),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('publish_author_field'),
                    controller: _authorController,
                    enabled: !_isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Author name',
                      labelStyle: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF565862),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFDCD8CC)),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Color(0xFF1E50A2),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECE9E0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Review history is excluded. Submitted decks wait for '
                      'admin approval before appearing in Download decks.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 17 / 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDCD8CC)),
                    ),
                    child: _isLoadingPreview
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF1E50A2),
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cards preview ($totalCards)',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF565862),
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (previewCards.isEmpty)
                                const Text(
                                  'This deck has no cards yet.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6C6E78),
                                  ),
                                )
                              else
                                for (
                                  var i = 0;
                                  i < previewCards.length;
                                  i++
                                ) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 12,
                                      thickness: 1,
                                      color: Color(0xFFDCD8CC),
                                    ),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          previewCards[i].reading.isNotEmpty
                                              ? '${previewCards[i].term} '
                                                    '${previewCards[i].reading}'
                                              : previewCards[i].term,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1B1C22),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          previewCards[i].meaning,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF565862),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              if (remaining > 0) ...[
                                const SizedBox(height: 8),
                                Text(
                                  remaining == 1
                                      ? '+ 1 more card'
                                      : '+ ${formatThousands(remaining)} more cards',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6C6E78),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.itemKey,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: isSelected ? const Color(0xFF1E50A2) : const Color(0xFFECE9E0),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isSelected ? Colors.white : const Color(0xFF565862),
            ),
          ),
        ),
      ),
    );
  }
}
