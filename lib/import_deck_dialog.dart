import 'package:flutter/material.dart';

import 'data/deck_package.dart';
import 'formatters.dart';

Future<String?> showImportDeckDialog(
  BuildContext context, {
  required DeckPackage package,
  required List<String> existingDeckNames,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (context) => ImportDeckDialog(
      package: package,
      existingDeckNames: existingDeckNames,
    ),
  );
}

class ImportDeckDialog extends StatefulWidget {
  const ImportDeckDialog({
    super.key,
    required this.package,
    required this.existingDeckNames,
  });

  final DeckPackage package;
  final List<String> existingDeckNames;

  @override
  State<ImportDeckDialog> createState() => _ImportDeckDialogState();
}

class _ImportDeckDialogState extends State<ImportDeckDialog> {
  late final TextEditingController _nameController;
  late final bool _hadNameCollision;

  @override
  void initState() {
    super.initState();
    final suggestedName = DeckPackageCodec.suggestUniqueDeckName(
      widget.package.deckName,
      widget.existingDeckNames,
    );
    _hadNameCollision =
        suggestedName.toLowerCase() !=
        widget.package.deckName.trim().toLowerCase();
    _nameController = TextEditingController(text: suggestedName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmedName = _nameController.text.trim();
    final author = widget.package.authorName.trim();
    final summary = author.isNotEmpty
        ? 'By $author · ${cardCountLabel(widget.package.cards.length)} · Cards start as New'
        : '${cardCountLabel(widget.package.cards.length)} · Cards start as New';
    final previewCards = widget.package.cards.take(3).toList();
    final remainingCount = widget.package.cards.length - previewCards.length;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Import deck',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    height: 26 / 20,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  summary,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    height: 18 / 13,
                    color: Color(0xFF565862),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextField(
                  key: const Key('import_deck_name_field'),
                  controller: _nameController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF1B1C22),
                  ),
                  decoration: InputDecoration(
                    labelText: 'Deck name',
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF565862),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFECE9E0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              if (_hadNameCollision) ...[
                const SizedBox(height: 6),
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Text(
                    'A deck with this name already exists, so it was renamed '
                    'to avoid merging. Edit it back if you want to merge.',
                    style: TextStyle(
                      fontSize: 11,
                      height: 15 / 11,
                      color: Color(0xFF565862),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECE9E0),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Preview',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF565862),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < previewCards.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 12,
                            thickness: 1,
                            color: Color(0xFFDCD8CC),
                          ),
                        _PreviewCardLine(card: previewCards[i]),
                      ],
                      if (remainingCount > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          remainingCount == 1
                              ? '+ 1 more card'
                              : '+ ${formatThousands(remainingCount)} more cards',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF565862),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('import_dialog_cancel'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF565862),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          height: 20 / 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const Key('import_dialog_confirm'),
                      onPressed: trimmedName.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(trimmedName),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Import',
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
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewCardLine extends StatelessWidget {
  const _PreviewCardLine({required this.card});

  final DeckPackageCard card;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(
            card.reading.isNotEmpty
                ? '${card.term} (${card.reading})'
                : card.term,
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
            card.meaning,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, color: Color(0xFF565862)),
          ),
        ),
      ],
    );
  }
}
