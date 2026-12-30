import 'package:flutter/material.dart';

import 'formatters.dart';

String deleteDialogTitle(int count) {
  assert(count >= 1);
  if (count == 1) {
    return 'Delete this card?';
  }
  return 'Delete ${formatThousands(count)} cards?';
}

String deleteDialogBody(int count) {
  assert(count >= 1);
  if (count == 1) {
    return "Its review history is deleted too. You can't undo this.";
  }
  return "Their review history is deleted too. You can't undo this.";
}

Future<bool> showDeleteCardDialog(BuildContext context, {int count = 1}) async {
  assert(count >= 1);
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x66000000),
    builder: (context) => DeleteCardDialog(count: count),
  );
  return result ?? false;
}

class DeleteCardDialog extends StatelessWidget {
  const DeleteCardDialog({super.key, this.count = 1}) : assert(count >= 1);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 312),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  deleteDialogTitle(count),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    height: 26 / 20,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  deleteDialogBody(count),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    height: 20 / 14,
                    color: Color(0xFF565862),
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
                      key: const Key('delete_dialog_cancel'),
                      onPressed: () => Navigator.of(context).pop(false),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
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
                      key: const Key('delete_dialog_confirm'),
                      onPressed: () => Navigator.of(context).pop(true),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFBE3119),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Delete',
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

String deleteDeckDialogTitle(String deckName) => 'Delete "$deckName"?';

String deleteDeckDialogBody(int cardCount) {
  if (cardCount <= 0) {
    return "This deck will be deleted. You can't undo this.";
  }
  if (cardCount == 1) {
    return "1 card and its review history will be deleted too. You can't undo this.";
  }
  return "${formatThousands(cardCount)} cards and their review history will be deleted too. You can't undo this.";
}

Future<bool> showDeleteDeckDialog(
  BuildContext context, {
  required String deckName,
  required int cardCount,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x66000000),
    builder: (context) => DeleteDeckDialog(
      deckName: deckName,
      cardCount: cardCount,
    ),
  );
  return result ?? false;
}

class DeleteDeckDialog extends StatelessWidget {
  const DeleteDeckDialog({
    super.key,
    required this.deckName,
    required this.cardCount,
  });

  final String deckName;
  final int cardCount;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 312),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  deleteDeckDialogTitle(deckName),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    height: 26 / 20,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  deleteDeckDialogBody(cardCount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    height: 20 / 14,
                    color: Color(0xFF565862),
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
                      key: const Key('delete_deck_dialog_cancel'),
                      onPressed: () => Navigator.of(context).pop(false),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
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
                      key: const Key('delete_deck_dialog_confirm'),
                      onPressed: () => Navigator.of(context).pop(true),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFBE3119),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Delete',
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
