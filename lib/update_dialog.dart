import 'package:flutter/material.dart';

import 'data/app_updater.dart';

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdater updater,
  required AppVersion currentVersion,
  required AppUpdateRelease release,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AppUpdateDialog(
      updater: updater,
      currentVersion: currentVersion,
      release: release,
    ),
  );
}

enum _UpdateDialogStep { idle, downloading, needsPermission, error }

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.updater,
    required this.currentVersion,
    required this.release,
  });

  final AppUpdater updater;
  final AppVersion currentVersion;
  final AppUpdateRelease release;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  _UpdateDialogStep _step = _UpdateDialogStep.idle;
  int _receivedBytes = 0;
  int? _totalBytes;
  String? _downloadedPath;
  String? _errorMessage;

  String _formatMegabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _startDownloadAndInstall() async {
    setState(() {
      _step = _UpdateDialogStep.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkSizeBytes;
      _errorMessage = null;
    });
    try {
      final path = await widget.updater.downloadApk(
        widget.release,
        onProgress: (received, total) {
          if (!mounted) {
            return;
          }
          setState(() {
            _receivedBytes = received;
            _totalBytes = total ?? _totalBytes;
          });
        },
      );
      if (!mounted) {
        return;
      }
      _downloadedPath = path;
      await _launchInstaller(path);
    } on UpdateOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _step = _UpdateDialogStep.error;
        _errorMessage =
            'No internet connection. Connect and try downloading again.';
      });
    } on UpdateApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _step = _UpdateDialogStep.error;
        _errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _step = _UpdateDialogStep.error;
        _errorMessage = 'Could not download update: $error';
      });
    }
  }

  Future<void> _launchInstaller(String path) async {
    try {
      final status = await widget.updater.installDownloadedApk(path);
      if (!mounted) {
        return;
      }
      if (status == ApkInstallStatus.needsPermission) {
        setState(() {
          _step = _UpdateDialogStep.needsPermission;
          _errorMessage = null;
        });
        return;
      }
      if (status == ApkInstallStatus.unsupported) {
        setState(() {
          _step = _UpdateDialogStep.error;
          _errorMessage =
              'Direct APK installation is only supported on Android.';
        });
        return;
      }
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _step = _UpdateDialogStep.error;
        _errorMessage = 'Could not launch installer: $error';
      });
    }
  }

  Future<void> _openSettings() async {
    try {
      await widget.updater.openUnknownSourcesSettings();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = 'Could not open settings: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    final notesText = release.notes.isNotEmpty
        ? release.notes
        : 'A new build is ready to install from GitHub Releases.';
    final total = _totalBytes ?? release.apkSizeBytes;
    final progressValue = (total != null && total > 0)
        ? (_receivedBytes / total).clamp(0.0, 1.0)
        : null;
    final progressLabel = (total != null && total > 0)
        ? '${_formatMegabytes(_receivedBytes)} / ${_formatMegabytes(total)} '
              '(${((progressValue ?? 0) * 100).round()}%)'
        : _formatMegabytes(_receivedBytes);

    return AlertDialog(
      backgroundColor: const Color(0xFFF7F5EF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(
            Icons.system_update_outlined,
            color: Color(0xFF1E50A2),
            size: 24,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Update available',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1B1C22),
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320, maxWidth: 320),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.currentVersion.displayLabel} → '
                '${release.version.displayLabel}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E50A2),
                ),
              ),
              if (release.apkSizeBytes != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Size: ${_formatMegabytes(release.apkSizeBytes!)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF565862),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDCD8CC)),
                ),
                child: Text(
                  notesText,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 18 / 12,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              if (_step == _UpdateDialogStep.downloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  key: const Key('update_dialog_progress'),
                  value: progressValue,
                  color: const Color(0xFF1E50A2),
                  backgroundColor: const Color(0xFFDDE5F3),
                ),
                const SizedBox(height: 8),
                Text(
                  progressLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF565862),
                  ),
                ),
              ],
              if (_step == _UpdateDialogStep.needsPermission) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5E6C8),
                    borderRadius: BorderRadius.circular(6),
                    border: const Border(
                      left: BorderSide(color: Color(0xFF8A5300), width: 3),
                    ),
                  ),
                  child: const Text(
                    'Allow RecallDeck to install unknown apps, then tap '
                    'Install APK. The update is already downloaded.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: Color(0xFF5C3700),
                    ),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF2F0),
                    borderRadius: BorderRadius.circular(6),
                    border: const Border(
                      left: BorderSide(color: Color(0xFFBE3119), width: 3),
                    ),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: Color(0xFF8C2312),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: switch (_step) {
        _UpdateDialogStep.idle => [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Later',
              style: TextStyle(color: Color(0xFF565862)),
            ),
          ),
          FilledButton(
            key: const Key('update_dialog_download'),
            onPressed: _startDownloadAndInstall,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
            ),
            child: const Text('Download & install'),
          ),
        ],
        _UpdateDialogStep.downloading => [
          TextButton(
            onPressed: null,
            child: Text(
              'Downloading...',
              style: TextStyle(color: const Color(0xFF565862)),
            ),
          ),
        ],
        _UpdateDialogStep.needsPermission => [
          TextButton(
            key: const Key('update_dialog_open_settings'),
            onPressed: _openSettings,
            child: const Text(
              'Open settings',
              style: TextStyle(color: Color(0xFF565862)),
            ),
          ),
          FilledButton(
            key: const Key('update_dialog_retry_install'),
            onPressed: () {
              final path = _downloadedPath;
              if (path != null) {
                _launchInstaller(path);
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
            ),
            child: const Text('Install APK'),
          ),
        ],
        _UpdateDialogStep.error => [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Close',
              style: TextStyle(color: Color(0xFF565862)),
            ),
          ),
          FilledButton(
            key: const Key('update_dialog_download'),
            onPressed: () {
              final path = _downloadedPath;
              if (path != null &&
                  _errorMessage?.contains('installer') == true) {
                _launchInstaller(path);
              } else {
                _startDownloadAndInstall();
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
            ),
            child: const Text('Retry'),
          ),
        ],
      },
    );
  }
}
