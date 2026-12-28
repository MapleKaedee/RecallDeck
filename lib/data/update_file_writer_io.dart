import 'dart:io';

import 'package:path/path.dart' as p;

Future<String> writeUpdateStreamToFile({
  required String directoryPath,
  required String fileName,
  required Stream<List<int>> byteStream,
  int? totalBytes,
  void Function(int receivedBytes, int? totalBytes)? onProgress,
}) async {
  final dir = Directory(directoryPath);
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }

  // Clean up previous update APK/part files to keep app cache lean.
  try {
    await for (final entity in dir.list()) {
      if (entity is File) {
        final lower = p.basename(entity.path).toLowerCase();
        if (lower.endsWith('.apk') || lower.endsWith('.part')) {
          try {
            await entity.delete();
          } catch (_) {
            // Best-effort cleanup.
          }
        }
      }
    }
  } catch (_) {
    // Best-effort cleanup.
  }

  final safeName = p.basename(fileName);
  final targetFile = File(p.join(dir.path, safeName));
  final partFile = File('${targetFile.path}.part');
  final sink = partFile.openWrite();
  var received = 0;

  try {
    await for (final chunk in byteStream) {
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, totalBytes);
    }
    await sink.flush();
    await sink.close();
    if (targetFile.existsSync()) {
      await targetFile.delete();
    }
    await partFile.rename(targetFile.path);
    return targetFile.path;
  } catch (_) {
    await sink.close();
    if (partFile.existsSync()) {
      try {
        await partFile.delete();
      } catch (_) {
        // Ignore cleanup failures.
      }
    }
    rethrow;
  }
}
