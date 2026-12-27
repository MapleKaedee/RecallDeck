import 'package:flutter/material.dart';

import 'delete_dialog.dart';
import 'demo_data.dart';
import 'formatters.dart';
import 'models.dart';

int _generatedCardSeq = 0;

sealed class CardEditorResult {
  const CardEditorResult();
}

class CardEditorSaved extends CardEditorResult {
  const CardEditorSaved(this.card);

  final BrowserCard card;
}

class CardEditorDeleted extends CardEditorResult {
  const CardEditorDeleted(this.cardId);

  final String cardId;
}

class CardEditorPage extends StatefulWidget {
  const CardEditorPage({
    super.key,
    this.card,
    this.decks = demoDecks,
    this.initialDeckName,
  });

  final BrowserCard? card;
  final List<Deck> decks;
  final String? initialDeckName;

  bool get isEditing => card != null;

  @override
  State<CardEditorPage> createState() => _CardEditorPageState();
}

class _CardEditorPageState extends State<CardEditorPage> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _termController;
  late final TextEditingController _readingController;
  late final TextEditingController _meaningController;
  late final TextEditingController _exampleController;
  late final TextEditingController _translationController;

  late final FocusNode _termFocus;
  late final FocusNode _readingFocus;
  late final FocusNode _meaningFocus;
  late final FocusNode _exampleFocus;
  late final FocusNode _translationFocus;

  late final List<String> _deckOptions;
  late String _selectedDeck;

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _termController = TextEditingController(text: card?.term ?? '');
    _readingController = TextEditingController(text: card?.reading ?? '');
    _meaningController = TextEditingController(text: card?.meaning ?? '');
    _exampleController = TextEditingController(text: card?.example ?? '');
    _translationController = TextEditingController(
      text: card?.translation ?? '',
    );

    _termFocus = FocusNode();
    _readingFocus = FocusNode();
    _meaningFocus = FocusNode();
    _exampleFocus = FocusNode();
    _translationFocus = FocusNode();

    final options = <String>[];
    for (final deck in widget.decks) {
      if (!options.contains(deck.name)) {
        options.add(deck.name);
      }
    }
    final defaultDeck =
        card?.deckName ??
        widget.initialDeckName ??
        (options.isNotEmpty ? options.first : 'Default');
    if (!options.contains(defaultDeck)) {
      options.insert(0, defaultDeck);
    }
    _deckOptions = options;
    _selectedDeck = defaultDeck;
  }

  @override
  void dispose() {
    _termController.dispose();
    _readingController.dispose();
    _meaningController.dispose();
    _exampleController.dispose();
    _translationController.dispose();
    _termFocus.dispose();
    _readingFocus.dispose();
    _meaningFocus.dispose();
    _exampleFocus.dispose();
    _translationFocus.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    return null;
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final term = _termController.text.trim();
    final reading = _readingController.text.trim();
    final meaning = _meaningController.text.trim();
    final example = _exampleController.text.trim();
    final translation = _translationController.text.trim();

    final existing = widget.card;
    final savedCard = existing != null
        ? existing.copyWith(
            deckName: _selectedDeck,
            term: term,
            reading: reading,
            meaning: meaning,
            example: example,
            translation: translation,
          )
        : BrowserCard(
            id: 'new_${++_generatedCardSeq}',
            deckName: _selectedDeck,
            term: term,
            reading: reading,
            meaning: meaning,
            example: example,
            translation: translation,
            dueLabel: 'New',
            dueStatus: CardDueStatus.newCard,
            reviewCount: 0,
          );

    Navigator.of(context).pop(CardEditorSaved(savedCard));
  }

  Future<void> _confirmDelete() async {
    final existing = widget.card;
    if (existing == null) {
      return;
    }
    final confirmed = await showDeleteCardDialog(context);
    if (!mounted || !confirmed) {
      return;
    }
    Navigator.of(context).pop(CardEditorDeleted(existing.id));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.isEditing;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(isEditing ? Icons.arrow_back : Icons.close),
          tooltip: isEditing ? 'Back' : 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 8,
        title: Text(
          isEditing ? 'Edit card' : 'New card',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            height: 22 / 18,
          ),
        ),
        actions: [
          if (isEditing)
            IconButton(
              key: const Key('card_editor_delete'),
              icon: const Icon(Icons.delete),
              tooltip: 'Delete card',
              onPressed: _confirmDelete,
            ),
          TextButton(
            key: const Key('card_editor_save'),
            onPressed: _save,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Save',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                height: 20 / 15,
              ),
            ),
          ),
        ],
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Deck',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 16 / 12,
                        color: Color(0xFF565862),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.only(bottom: 4),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Color(0xFFDCD8CC),
                            width: 1,
                          ),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: const Key('card_field_deck'),
                          value: _selectedDeck,
                          isExpanded: true,
                          isDense: true,
                          dropdownColor: const Color(0xFFF7F5EF),
                          icon: const Icon(
                            Icons.arrow_drop_down,
                            size: 24,
                            color: Color(0xFF565862),
                          ),
                          style: DefaultTextStyle.of(context).style.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            height: 24 / 16,
                            color: const Color(0xFF1B1C22),
                          ),
                          items: [
                            for (final deckName in _deckOptions)
                              DropdownMenuItem<String>(
                                value: deckName,
                                child: Text(
                                  deckName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() {
                                _selectedDeck = value;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _CardTextField(
                  fieldKey: const Key('card_field_term'),
                  label: 'Term',
                  hint: 'Japanese word',
                  controller: _termController,
                  focusNode: _termFocus,
                  autofocus: !isEditing,
                  textInputAction: TextInputAction.next,
                  validator: _requiredValidator,
                ),
                const SizedBox(height: 20),
                _CardTextField(
                  fieldKey: const Key('card_field_reading'),
                  label: 'Reading',
                  hint: 'Kana reading',
                  controller: _readingController,
                  focusNode: _readingFocus,
                  textInputAction: TextInputAction.next,
                  validator: _requiredValidator,
                ),
                const SizedBox(height: 20),
                _CardTextField(
                  fieldKey: const Key('card_field_meaning'),
                  label: 'Meaning',
                  hint: 'English meaning',
                  controller: _meaningController,
                  focusNode: _meaningFocus,
                  textInputAction: TextInputAction.next,
                  validator: _requiredValidator,
                ),
                const SizedBox(height: 20),
                _CardTextField(
                  fieldKey: const Key('card_field_example'),
                  label: 'Example (optional)',
                  hint: 'Sentence using this word',
                  controller: _exampleController,
                  focusNode: _exampleFocus,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 20),
                _CardTextField(
                  fieldKey: const Key('card_field_translation'),
                  label: 'Translation (optional)',
                  hint: 'English translation',
                  controller: _translationController,
                  focusNode: _translationFocus,
                  textInputAction: TextInputAction.done,
                ),
                if (isEditing) ...[
                  const SizedBox(height: 20),
                  Text(
                    cardInfoSummary(widget.card!),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      height: 18 / 13,
                      color: Color(0xFF565862),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardTextField extends StatefulWidget {
  const _CardTextField({
    required this.fieldKey,
    required this.label,
    required this.hint,
    required this.controller,
    required this.focusNode,
    this.autofocus = false,
    this.textInputAction,
    this.validator,
  });

  final Key fieldKey;
  final String label;
  final String hint;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final FormFieldValidator<String>? validator;

  @override
  State<_CardTextField> createState() => _CardTextFieldState();
}

class _CardTextFieldState extends State<_CardTextField> {
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _hasFocus = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _CardTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_handleFocusChange);
      _hasFocus = widget.focusNode.hasFocus;
      widget.focusNode.addListener(_handleFocusChange);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (_hasFocus != widget.focusNode.hasFocus) {
      setState(() {
        _hasFocus = widget.focusNode.hasFocus;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: widget.controller.text,
      validator: widget.validator,
      builder: (state) {
        final labelColor = state.hasError
            ? const Color(0xFFBE3119)
            : (_hasFocus ? const Color(0xFF1E50A2) : const Color(0xFF565862));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                height: 16 / 12,
                color: labelColor,
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              key: widget.fieldKey,
              controller: widget.controller,
              focusNode: widget.focusNode,
              autofocus: widget.autofocus,
              textInputAction: widget.textInputAction,
              onChanged: state.didChange,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                height: 24 / 16,
                color: Color(0xFF1B1C22),
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  height: 24 / 16,
                  color: Color(0xFF6C6E78),
                ),
                isDense: true,
                contentPadding: const EdgeInsets.only(bottom: 4),
                errorText: state.errorText,
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFDCD8CC), width: 1),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFF1E50A2), width: 2),
                ),
                errorBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFBE3119), width: 1),
                ),
                focusedErrorBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFBE3119), width: 2),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
