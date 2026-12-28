Future<String> writeUpdateStreamToFile({
  required String directoryPath,
  required String fileName,
  required Stream<List<int>> byteStream,
  int? totalBytes,
  void Function(int receivedBytes, int? totalBytes)? onProgress,
}) {
  throw UnsupportedError('APK downloads are not supported on this platform.');
}
