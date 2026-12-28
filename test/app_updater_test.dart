import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

import 'package:recalldeck/main.dart';

http.Response _jsonResponse(Object payload, {int statusCode = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

class _FakeUpdateBridge implements UpdatePlatformBridge {
  _FakeUpdateBridge({
    this.cacheDirPath = '',
    this.nextInstallStatus = ApkInstallStatus.launched,
  });

  @override
  bool isSupported = true;

  AppVersion currentVersion = const AppVersion(
    major: 1,
    minor: 0,
    patch: 0,
    buildNumber: 1,
    raw: '1.0.0+1',
  );
  String cacheDirPath;
  ApkInstallStatus nextInstallStatus;
  final List<String> installedPaths = [];
  int openSettingsCalls = 0;

  @override
  Future<AppVersion> getAppVersion() async => currentVersion;

  @override
  Future<String> getUpdateCacheDir() async => cacheDirPath;

  @override
  Future<ApkInstallStatus> installApk(String filePath) async {
    installedPaths.add(filePath);
    return nextInstallStatus;
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    openSettingsCalls++;
  }
}

void main() {
  group('AppVersion', () {
    test('parses semver tags, extracts embedded versions, and rejects G1', () {
      expect(AppVersion.tryParse('G1'), isNull);
      expect(AppVersion.tryParse('beta-release'), isNull);
      expect(AppVersion.extractFromText('G1'), isNull);

      final v100b1 = AppVersion.tryParse('1.0.0+1')!;
      final v100 = AppVersion.tryParse('v1.0.0')!;
      final v100b2 = AppVersion.tryParse('v1.0.0+2')!;
      final v101 = AppVersion.tryParse('v1.0.1')!;
      final v123b4 = AppVersion.tryParse('v1.2.3-b4')!;

      expect(v101.isNewerThan(v100b1), isTrue);
      expect(v100b2.isNewerThan(v100b1), isTrue);
      expect(v100.isNewerThan(v100b1), isFalse);
      expect(v100b1.isNewerThan(v100b1), isFalse);
      expect(v123b4.displayLabel, 'v1.2.3+4');

      expect(
        AppVersion.extractFromText('RecallDeck-v1.0.0+2.apk')?.displayLabel,
        'v1.0.0+2',
      );
      expect(
        AppVersion.extractFromText('RecallDeck test (v1.0.1+3)')?.displayLabel,
        'v1.0.1+3',
      );
    });
  });

  group('AppUpdater REST and file download', () {
    test('checkForUpdate picks highest version across test prerelease and G tags', () async {
      final bridge = _FakeUpdateBridge();

      // Rolling `test` pre-release wins alongside G1 (no APK) and draft release.
      final testUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient((request) async {
          expect(
            request.url.toString(),
            'https://api.github.com/repos/MapleKaedee/RecallDeck/releases?per_page=20',
          );
          return _jsonResponse([
            {
              'tag_name': 'G1',
              'name': 'G1',
              'draft': false,
              'prerelease': false,
              'assets': const [],
            },
            {
              'tag_name': 'test',
              'name': 'RecallDeck test (v9.9.9+99)',
              'draft': true,
              'prerelease': true,
              'assets': [
                {
                  'name': 'RecallDeck-v9.9.9+99.apk',
                  'browser_download_url': 'https://example.com/draft.apk',
                  'size': 1024,
                },
              ],
            },
            {
              'tag_name': 'test',
              'name': 'RecallDeck test (v1.0.0+2)',
              'body': '- Rolling test build',
              'draft': false,
              'prerelease': true,
              'html_url':
                  'https://github.com/MapleKaedee/RecallDeck/releases/tag/test',
              'published_at': '2026-12-28T14:00:00Z',
              'assets': [
                {
                  'name': 'RecallDeck-debug.apk',
                  'browser_download_url': 'https://example.com/debug.apk',
                  'size': 1024,
                },
                {
                  'name': 'RecallDeck-v1.0.0+2.apk',
                  'browser_download_url': 'https://example.com/test.apk',
                  'size': 2048,
                },
              ],
            },
          ]);
        }),
      );
      final testResult = await testUpdater.checkForUpdate();
      expect(testResult.hasUpdate, isTrue);
      expect(testResult.latestRelease!.tagName, 'test');
      expect(testResult.latestRelease!.version.displayLabel, 'v1.0.0+2');
      expect(testResult.latestRelease!.apkName, 'RecallDeck-v1.0.0+2.apk');
      expect(testResult.latestRelease!.notes, '- Rolling test build');
      testUpdater.close();

      // Official G2 release beats older rolling test pre-release.
      final g2Updater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse([
            {
              'tag_name': 'test',
              'name': 'RecallDeck test (v1.0.0+2)',
              'draft': false,
              'prerelease': true,
              'assets': [
                {
                  'name': 'RecallDeck-v1.0.0.2.apk',
                  'browser_download_url': 'https://example.com/test.apk',
                  'size': 2048,
                },
              ],
            },
            {
              'tag_name': 'G2',
              'name': 'RecallDeck G2 (v1.1.0+5)',
              'draft': false,
              'prerelease': false,
              'assets': [
                {
                  'name': 'RecallDeck-v1.1.0+5.apk',
                  'browser_download_url': 'https://example.com/g2.apk',
                  'size': 4096,
                },
              ],
            },
          ]),
        ),
      );
      final g2Result = await g2Updater.checkForUpdate();
      expect(g2Result.hasUpdate, isTrue);
      expect(g2Result.latestRelease!.tagName, 'G2');
      expect(g2Result.latestRelease!.version.displayLabel, 'v1.1.0+5');
      g2Updater.close();

      // Up-to-date.
      final sameUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse([
            {
              'tag_name': 'v1.0.0',
              'name': 'RecallDeck v1.0.0',
              'draft': false,
              'assets': [
                {
                  'name': 'RecallDeck-v1.0.0.apk',
                  'browser_download_url': 'https://example.com/v100.apk',
                  'size': 1024,
                },
              ],
            },
          ]),
        ),
      );
      expect((await sameUpdater.checkForUpdate()).hasUpdate, isFalse);
      sameUpdater.close();

      // Missing APK asset ignored.
      final noApkUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse([
            {
              'tag_name': 'v2.0.0',
              'draft': false,
              'assets': [
                {
                  'name': 'notes.txt',
                  'browser_download_url': 'https://example.com/notes.txt',
                },
              ],
            },
          ]),
        ),
      );
      expect((await noApkUpdater.checkForUpdate()).hasUpdate, isFalse);
      noApkUpdater.close();

      // 404 returns no update.
      final notFoundUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse(const [], statusCode: 404),
        ),
      );
      expect((await notFoundUpdater.checkForUpdate()).hasUpdate, isFalse);
      notFoundUpdater.close();

      // 500 throws UpdateApiException.
      final errorUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse(const {}, statusCode: 500),
        ),
      );
      await expectLater(
        errorUpdater.checkForUpdate(),
        throwsA(isA<UpdateApiException>()),
      );
      errorUpdater.close();

      // Offline throws UpdateOfflineException.
      final offlineUpdater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => throw http.ClientException('Offline'),
        ),
      );
      await expectLater(
        offlineUpdater.checkForUpdate(),
        throwsA(isA<UpdateOfflineException>()),
      );
      offlineUpdater.close();
    });

    test(
      'downloadApk streams bytes, cleans old APKs, and reports progress',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'recalldeck_upd_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });
        final oldApk = File(p.join(tempDir.path, 'old.apk'));
        await oldApk.writeAsBytes([1, 2, 3]);

        final payload = List<int>.filled(1024, 42);
        final bridge = _FakeUpdateBridge(cacheDirPath: tempDir.path);
        final updater = AppUpdater(
          bridge: bridge,
          httpClient: MockClient.streaming((request, _) async {
            return http.StreamedResponse(
              Stream.fromIterable([
                payload.sublist(0, 512),
                payload.sublist(512),
              ]),
              200,
              contentLength: payload.length,
            );
          }),
        );
        final release = AppUpdateRelease(
          tagName: 'test',
          version: AppVersion.tryParse('v1.0.0+2')!,
          name: 'RecallDeck test (v1.0.0+2)',
          notes: 'Notes',
          apkName: 'RecallDeck-v1.0.0+2.apk',
          downloadUrl: 'https://example.com/RecallDeck-v1.0.0+2.apk',
          apkSizeBytes: payload.length,
        );

        final progressEvents = <int>[];
        final path = await updater.downloadApk(
          release,
          onProgress: (received, total) {
            progressEvents.add(received);
            expect(total, payload.length);
          },
        );

        expect(oldApk.existsSync(), isFalse);
        expect(File(path).readAsBytesSync(), payload);
        expect(progressEvents, [512, 1024]);

        expect(
          await updater.installDownloadedApk(path),
          ApkInstallStatus.launched,
        );
        bridge.nextInstallStatus = ApkInstallStatus.needsPermission;
        expect(
          await updater.installDownloadedApk(path),
          ApkInstallStatus.needsPermission,
        );
        updater.close();
      },
    );
  });

  group('AppUpdater UI flows', () {
    testWidgets(
      'shows startup banner for rolling test release, downloads once, handles permission, and retries install',
      (WidgetTester tester) async {
        final tempDir = Directory.systemTemp.createTempSync('recalldeck_ui_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        var downloadRequests = 0;
        final bridge = _FakeUpdateBridge(
          cacheDirPath: tempDir.path,
          nextInstallStatus: ApkInstallStatus.needsPermission,
        );
        final updater = AppUpdater(
          bridge: bridge,
          httpClient: MockClient.streaming((request, _) async {
            if (request.url.host == 'api.github.com') {
              final body = utf8.encode(
                jsonEncode([
                  {
                    'tag_name': 'test',
                    'name': 'RecallDeck test (v1.0.0+2)',
                    'body': 'Faster sync and bug fixes.',
                    'draft': false,
                    'prerelease': true,
                    'assets': [
                      {
                        'name': 'RecallDeck-v1.0.0+2.apk',
                        'browser_download_url':
                            'https://example.com/RecallDeck-v1.0.0+2.apk',
                        'size': 256,
                      },
                    ],
                  },
                ]),
              );
              return http.StreamedResponse(
                Stream.value(body),
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            downloadRequests++;
            return http.StreamedResponse(
              Stream.value(List<int>.filled(256, 7)),
              200,
              contentLength: 256,
            );
          }),
        );
        addTearDown(updater.close);

        await tester.pumpWidget(RecallDeckApp(appUpdater: updater));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('home_update_banner')), findsOneWidget);
        expect(find.text('Update available · v1.0.0+2'), findsOneWidget);

        // Open dialog and download APK.
        await tester.tap(find.byKey(const Key('home_update_banner_action')));
        await tester.pumpAndSettle();
        expect(find.text('v1.0.0+1 → v1.0.0+2'), findsOneWidget);
        expect(find.text('Faster sync and bug fixes.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('update_dialog_download')));
        for (var i = 0; i < 60; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          if (find
              .byKey(const Key('update_dialog_retry_install'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pumpAndSettle();

        expect(downloadRequests, 1);
        expect(bridge.installedPaths.length, 1);
        expect(
          find.byKey(const Key('update_dialog_open_settings')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('update_dialog_retry_install')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('update_dialog_open_settings')));
        await tester.pump();
        expect(bridge.openSettingsCalls, 1);

        // Grant permission and retry install without re-downloading.
        bridge.nextInstallStatus = ApkInstallStatus.launched;
        await tester.tap(find.byKey(const Key('update_dialog_retry_install')));
        await tester.pumpAndSettle();

        expect(downloadRequests, 1);
        expect(bridge.installedPaths.length, 2);
        expect(find.byType(AppUpdateDialog), findsNothing);

        // Dismiss banner.
        await tester.tap(find.byKey(const Key('home_update_banner_dismiss')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home_update_banner')), findsNothing);
      },
    );

    testWidgets('manual Check for updates shows up-to-date SnackBar', (
      WidgetTester tester,
    ) async {
      final bridge = _FakeUpdateBridge();
      final updater = AppUpdater(
        bridge: bridge,
        httpClient: MockClient(
          (_) async => _jsonResponse([
            {
              'tag_name': 'test',
              'name': 'RecallDeck test (v1.0.0+1)',
              'draft': false,
              'prerelease': true,
              'assets': [
                {
                  'name': 'RecallDeck-v1.0.0+1.apk',
                  'browser_download_url': 'https://example.com/v100.apk',
                  'size': 256,
                },
              ],
            },
          ]),
        ),
      );
      addTearDown(updater.close);

      await tester.pumpWidget(RecallDeckApp(appUpdater: updater));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_update_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('home_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_menu_check_updates')));
      await tester.pumpAndSettle();

      expect(find.text('RecallDeck is up to date (v1.0.0+1).'), findsOneWidget);
    });
  });
}
