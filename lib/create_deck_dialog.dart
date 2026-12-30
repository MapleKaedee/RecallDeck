import 'package:flutter/material.dart';

Future<String?> showCreateDeckDialog(
  BuildContext context, {
  required List<String> existingDeckNames,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (context) => CreateDeckDialog(
      existingDeckNames: existingDeckNames,
    ),
  );
}

class CreateDeckDialog extends StatefulWidget {
  const CreateDeckDialog({
    super.key,
    required this.existingDeckNames,
  });

  final List<String> existingDeckNames;

  @override
  State<CreateDeckDialog> createState() => _CreateDeckDialogState();
}

class _CreateDeckDialogState extends State<CreateDeckDialog> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmedName = _nameController.text.trim();
    final isDuplicate =
        trimmedName.isNotEmpty &&
        widget.existingDeckNames.any(
          (name) => name.trim().toLowerCase() == trimmedName.toLowerCase(),
        );
    final canSubmit = trimmedName.isNotEmpty && !isDuplicate;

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
                  'Create deck',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    height: 26 / 20,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Enter a name for your new deck.',
                  style: TextStyle(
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
                  key: const Key('create_deck_name_field'),
                  controller: _nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    if (canSubmit) {
                      Navigator.of(context).pop(trimmedName);
                    }
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF1B1C22),
                  ),
                  decoration: InputDecoration(
                    labelText: 'Deck name',
                    hintText: 'e.g. JLPT N5 Verbs',
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF565862),
                    ),
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF6C6E78),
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
              if (isDuplicate) ...[
                const SizedBox(height: 6),
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Text(
                    'A deck with this name already exists.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      color: Color(0xFFBE3119),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('create_deck_dialog_cancel'),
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
                      key: const Key('create_deck_dialog_confirm'),
                      onPressed: canSubmit
                          ? () => Navigator.of(context).pop(trimmedName)
                          : null,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF1E50A2),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Create',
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
