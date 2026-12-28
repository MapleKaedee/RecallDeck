import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'update_file_writer.dart';

class UpdateOfflineException implements Exception {
  const UpdateOfflineException([this.message = 'No internet connection.']);

  final String message;

  @override
  String toString() => 'UpdateOfflineException: $message';
}

class UpdateApiException implements Exception {
  const UpdateApiException(this.message, {this.statusCode});

  final int? statusCode;
  final String message;

  @override
  String toString() => 'UpdateApiException($statusCode): $message';
}

class AppVersion {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
    required this.raw,
  });

  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;
  final String raw;

  static final RegExp _semverPattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:(?:\+|-b)(\d+))?$',
  );
  static final RegExp _embeddedVersionPattern = RegExp(
    r'(?:^|[^0-9A-Za-z])v?(\d+\.\d+\.\d+(?:(?:\+|-b)\d+)?)',
  );

  static AppVersion? extractFromText(String text) {
    AppVersion? best;
    for (final match in _embeddedVersionPattern.allMatches(text)) {
      final candidate = tryParse(match.group(1)!);
      if (candidate == null) {
        continue;
      }
      if (best == null || candidate.isNewerThan(best)) {
        best = candidate;
      }
    }
    return best;
  }

  static AppVersion? tryParse(String raw) {
    final trimmed = raw.trim();
    final match = _semverPattern.firstMatch(trimmed);
    if (match == null) {
      return null;
    }
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = int.tryParse(match.group(3)!);
    final buildRaw = match.group(4);
    final buildNumber = buildRaw == null ? null : int.tryParse(buildRaw);
    if (major == null || minor == null || patch == null) {
      return null;
    }
    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
      raw: trimmed,
    );
  }

  bool isNewerThan(AppVersion other) {
    if (major != other.major) {
      return major > other.major;
    }
    if (minor != other.minor) {
      return minor > other.minor;
    }
    if (patch != other.patch) {
      return patch > other.patch;
    }
    final thisBuild = buildNumber;
    if (thisBuild == null) {
      return false;
    }
    return thisBuild > (other.buildNumber ?? 0);
  }

  String get displayLabel {
    final base = 'v$major.$minor.$patch';
    return buildNumber != null ? '$base+$buildNumber' : base;
  }

  @override
  String toString() => displayLabel;
}

class AppUpdateRelease {
  const AppUpdateRelease({
    required this.tagName,
    required this.version,
    required this.name,
    required this.notes,
    required this.apkName,
    required this.downloadUrl,
    this.apkSizeBytes,
    this.htmlUrl,
    this.publishedAt,
  });

  final String tagName;
  final AppVersion version;
  final String name;
  final String notes;
  final String apkName;
  final String downloadUrl;
  final int? apkSizeBytes;
  final String? htmlUrl;
  final DateTime? publishedAt;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    this.latestRelease,
    required this.hasUpdate,
  });

  final AppVersion currentVersion;
  final AppUpdateRelease? latestRelease;
  final bool hasUpdate;
}

enum ApkInstallStatus { launched, needsPermission, unsupported }

abstract class UpdatePlatformBridge {
  bool get isSupported;

  Future<AppVersion> getAppVersion();

  Future<String> getUpdateCacheDir();

  Future<ApkInstallStatus> installApk(String filePath);

  Future<void> openUnknownSourcesSettings();
}

class AndroidUpdatePlatformBridge implements UpdatePlatformBridge {
  const AndroidUpdatePlatformBridge({
    this.channel = const MethodChannel('com.maplekaedee.recalldeck/updater'),
  });

  final MethodChannel channel;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<AppVersion> getAppVersion() async {
    if (!isSupported) {
      return const AppVersion(major: 0, minor: 0, patch: 0, raw: '0.0.0');
    }
    final result = await channel.invokeMapMethod<String, dynamic>(
      'getAppVersion',
    );
    final versionName = (result?['versionName'] as String?) ?? '0.0.0';
    final versionCode = (result?['versionCode'] as num?)?.toInt();
    final parsed = AppVersion.tryParse(versionName);
    if (parsed != null) {
      return AppVersion(
        major: parsed.major,
        minor: parsed.minor,
        patch: parsed.patch,
        buildNumber: parsed.buildNumber ?? versionCode,
        raw: versionName,
      );
    }
    return AppVersion(
      major: 0,
      minor: 0,
      patch: 0,
      buildNumber: versionCode,
      raw: versionName,
    );
  }

  @override
  Future<String> getUpdateCacheDir() async {
    final path = await channel.invokeMethod<String>('getUpdateCacheDir');
    if (path == null || path.isEmpty) {
      throw const UpdateApiException('Could not resolve update cache folder.');
    }
    return path;
  }

  @override
  Future<ApkInstallStatus> installApk(String filePath) async {
    if (!isSupported) {
      return ApkInstallStatus.unsupported;
    }
    final status = await channel.invokeMethod<String>(
      'installApk',
      <String, Object?>{'path': filePath},
    );
    return switch (status) {
      'needs_permission' => ApkInstallStatus.needsPermission,
      'launched' => ApkInstallStatus.launched,
      _ => ApkInstallStatus.unsupported,
    };
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    if (!isSupported) {
      return;
    }
    await channel.invokeMethod<bool>('openUnknownSourcesSettings');
  }
}

class AppUpdater {
  AppUpdater({
    this.owner = 'MapleKaedee',
    this.repo = 'RecallDeck',
    UpdatePlatformBridge? bridge,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
  }) : bridge = bridge ?? const AndroidUpdatePlatformBridge(),
       _httpClient = httpClient ?? http.Client();

  final String owner;
  final String repo;
  final UpdatePlatformBridge bridge;
  final http.Client _httpClient;
  final Duration timeout;

  Future<UpdateCheckResult> checkForUpdate() async {
    final currentVersion = await bridge.getAppVersion();
    final uri = Uri.https('api.github.com', '/repos/$owner/$repo/releases', {
      'per_page': '20',
    });
    final http.Response response;
    try {
      response = await _httpClient
          .get(
            uri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'RecallDeck-Updater',
            },
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const UpdateOfflineException('Update check timed out.');
    } on http.ClientException catch (error) {
      throw UpdateOfflineException(error.message);
    }

    if (response.statusCode == 404) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        latestRelease: null,
        hasUpdate: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UpdateApiException(
        'Could not check for updates (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const UpdateApiException('Invalid response from GitHub Releases.');
    }
    if (decoded is! List) {
      throw const UpdateApiException('Unexpected GitHub Releases payload.');
    }

    AppUpdateRelease? bestRelease;
    for (final item in decoded) {
      if (item is! Map) {
        continue;
      }
      final json = Map<String, dynamic>.from(item);
      if (json['draft'] == true) {
        continue;
      }
      final asset = _selectApkAsset(json['assets']);
      if (asset == null) {
        continue;
      }
      final tagName = (json['tag_name'] as String?)?.trim() ?? '';
      final releaseName = (json['name'] as String?)?.trim() ?? '';
      final resolvedVersion = _highestVersion([
        AppVersion.tryParse(tagName),
        AppVersion.extractFromText(asset.name),
        AppVersion.extractFromText(releaseName),
      ]);
      if (resolvedVersion == null) {
        continue;
      }

      final publishedRaw = json['published_at'];
      final candidate = AppUpdateRelease(
        tagName: tagName,
        version: resolvedVersion,
        name: releaseName.isNotEmpty ? releaseName : tagName,
        notes: (json['body'] as String?)?.trim() ?? '',
        apkName: asset.name,
        downloadUrl: asset.downloadUrl,
        apkSizeBytes: asset.sizeBytes,
        htmlUrl: json['html_url'] as String?,
        publishedAt: publishedRaw is String
            ? DateTime.tryParse(publishedRaw)?.toUtc()
            : null,
      );

      if (bestRelease == null) {
        bestRelease = candidate;
      } else if (candidate.version.isNewerThan(bestRelease.version)) {
        bestRelease = candidate;
      } else if (!bestRelease.version.isNewerThan(candidate.version) &&
          candidate.publishedAt != null &&
          (bestRelease.publishedAt == null ||
              candidate.publishedAt!.isAfter(bestRelease.publishedAt!))) {
        bestRelease = candidate;
      }
    }

    if (bestRelease == null) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        latestRelease: null,
        hasUpdate: false,
      );
    }

    return UpdateCheckResult(
      currentVersion: currentVersion,
      latestRelease: bestRelease,
      hasUpdate: bestRelease.version.isNewerThan(currentVersion),
    );
  }

  AppVersion? _highestVersion(List<AppVersion?> candidates) {
    AppVersion? best;
    for (final candidate in candidates) {
      if (candidate == null) {
        continue;
      }
      if (best == null || candidate.isNewerThan(best)) {
        best = candidate;
      }
    }
    return best;
  }

  _ApkAsset? _selectApkAsset(Object? rawAssets) {
    if (rawAssets is! List) {
      return null;
    }
    final candidates = <_ApkAsset>[];
    for (final item in rawAssets) {
      if (item is! Map) {
        continue;
      }
      final name = (item['name'] as String?)?.trim() ?? '';
      final url = (item['browser_download_url'] as String?)?.trim() ?? '';
      if (!name.toLowerCase().endsWith('.apk') || url.isEmpty) {
        continue;
      }
      final sizeBytes = (item['size'] as num?)?.toInt();
      candidates.add(
        _ApkAsset(
          name: name,
          downloadUrl: url,
          sizeBytes: sizeBytes,
          embeddedVersion: AppVersion.extractFromText(name),
        ),
      );
    }
    if (candidates.isEmpty) {
      return null;
    }
    candidates.sort((a, b) {
      if (a.embeddedVersion != null && b.embeddedVersion != null) {
        if (a.embeddedVersion!.isNewerThan(b.embeddedVersion!)) {
          return -1;
        }
        if (b.embeddedVersion!.isNewerThan(a.embeddedVersion!)) {
          return 1;
        }
      } else if (a.embeddedVersion != null) {
        return -1;
      } else if (b.embeddedVersion != null) {
        return 1;
      }
      final aScore = _apkPreferenceScore(a.name);
      final bScore = _apkPreferenceScore(b.name);
      return bScore.compareTo(aScore);
    });
    return candidates.first;
  }

  int _apkPreferenceScore(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('debug')) {
      return -1;
    }
    if (lower.contains('release') || lower.contains('universal')) {
      return 2;
    }
    return 1;
  }

  Future<String> downloadApk(
    AppUpdateRelease release, {
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    final cacheDir = await bridge.getUpdateCacheDir();
    final request = http.Request('GET', Uri.parse(release.downloadUrl))
      ..headers['Accept'] = 'application/octet-stream'
      ..headers['User-Agent'] = 'RecallDeck-Updater';

    final http.StreamedResponse response;
    try {
      response = await _httpClient.send(request).timeout(timeout);
    } on TimeoutException {
      throw const UpdateOfflineException('APK download timed out.');
    } on http.ClientException catch (error) {
      throw UpdateOfflineException(error.message);
    }

    if (response.statusCode != 200) {
      throw UpdateApiException(
        'APK download failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final totalBytes = response.contentLength ?? release.apkSizeBytes;
    try {
      return await writeUpdateStreamToFile(
        directoryPath: cacheDir,
        fileName: release.apkName,
        byteStream: response.stream,
        totalBytes: totalBytes,
        onProgress: onProgress,
      );
    } on TimeoutException {
      throw const UpdateOfflineException('APK download timed out.');
    } on http.ClientException catch (error) {
      throw UpdateOfflineException(error.message);
    }
  }

  Future<ApkInstallStatus> installDownloadedApk(String filePath) {
    return bridge.installApk(filePath);
  }

  Future<void> openUnknownSourcesSettings() {
    return bridge.openUnknownSourcesSettings();
  }

  void close() => _httpClient.close();
}

class _ApkAsset {
  const _ApkAsset({
    required this.name,
    required this.downloadUrl,
    this.sizeBytes,
    this.embeddedVersion,
  });

  final String name;
  final String downloadUrl;
  final int? sizeBytes;
  final AppVersion? embeddedVersion;
}
