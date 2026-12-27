import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:share_plus/share_plus.dart';

class PickedDeckFile {
  const PickedDeckFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

abstract class DeckFileService {
  Future<PickedDeckFile?> pickDeckFile();

  Future<void> shareDeckFile({
    required String fileName,
    required Uint8List bytes,
    String? subject,
  });
}

class PlatformDeckFileService implements DeckFileService {
  const PlatformDeckFileService();

  @override
  Future<PickedDeckFile?> pickDeckFile() async {
    final file = await file_selector.openFile();
    if (file == null) {
      return null;
    }
    final bytes = await file.readAsBytes();
    return PickedDeckFile(name: file.name, bytes: bytes);
  }

  @override
  Future<void> shareDeckFile({
    required String fileName,
    required Uint8List bytes,
    String? subject,
  }) async {
    final xFile = XFile.fromData(
      bytes,
      name: fileName,
      mimeType: 'application/json',
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        fileNameOverrides: [fileName],
        subject: subject,
      ),
    );
  }
}
