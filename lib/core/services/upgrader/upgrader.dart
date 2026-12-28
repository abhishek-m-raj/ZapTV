import 'dart:async';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:talker_flutter/talker_flutter.dart';

import 'package:zaptv/core/config/navigator.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:flutter_device_kit/flutter_device_kit.dart';
import 'installer.dart';
import 'version.dart';
import 'package:zaptv/core/services/upgrader/widgets/zap_snackbar.dart';

class UpgraderService {
  final Dio dio;
  final HiveDb hiveDb;
  final Talker talker;

  UpgraderService({
    required this.dio,
    required this.hiveDb,
    required this.talker,
  });

  String _currentVersion = '';
  String get currentVersion => _currentVersion;
  final String releaseApiUrl =
      "https://api.github.com/repos/abhishek-m-raj/ZapTV/releases/latest";

  BuildContext? get _context => rootNavigatorKey.currentContext;

  Future<void> _ensureVersionLoaded() async {
    if (_currentVersion.isEmpty) {
      final info = await PackageInfo.fromPlatform();
      _currentVersion = info.version;
    }
  }

  Future<void> init() async {
    try {
      await _ensureVersionLoaded();

      final lastVersion = hiveDb.getLastInstalledVersion();
      if (lastVersion != null && lastVersion != _currentVersion) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_context != null && _context!.mounted) {
            ZapSnackbar(
              content: "App successfully updated to v$_currentVersion",
              actionLabel: "OK",
            ).show(_context!);
          }
        });
      }
      await hiveDb.saveLastInstalledVersion(_currentVersion);

      if (!Device.isWeb) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          check4updates();
        });
      }
    } catch (e, s) {
      talker.handle(e, s);
    }
  }

  Future<void> check4updates([bool manualCheck = false]) async {
    talker.info("Checking for ZapTV updates");
    await _ensureVersionLoaded();
    if (manualCheck && _context != null && _context!.mounted) {
      showDialog(
        context: _context!,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Theme.of(dialogContext).colorScheme.surfaceContainer,
          content: const Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text("Checking for updates..."),
            ],
          ),
        ),
      );
    }

    try {
      final response = await dio.get(releaseApiUrl);

      if (manualCheck && _context != null && _context!.mounted) {
        Navigator.of(_context!, rootNavigator: true).pop();
      }

      if (response.data is Map) {
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          response.data as Map,
        );
        final VersionInfo versionInfo = VersionInfo.parse(
          current: currentVersion,
          data: data,
        );

        if (versionInfo.hasNewUpdate) {
          talker.info("New ZapTV update available: v${versionInfo.latest}");
          _showUpdateDialog(versionInfo);
        } else {
          talker.info("No new update available");
          if (versionInfo.clearData) {
            talker.info("Clearing app data for new version");
            hiveDb.clearAllData();
            if (_context != null && _context!.mounted) {
              ZapSnackbar(
                content: "App data cleared for new version",
                actionLabel: "OK",
              ).show(_context!);
            }
          }
          if (manualCheck && _context != null && _context!.mounted) {
            showDialog(
              context: _context!,
              builder: (dialogContext) => AlertDialog(
                title: const Text("You are up to date"),
                content: Text(
                  "ZapTV v$currentVersion is currently the latest version available.",
                ),
                actions: [
                  TextButton(
                    autofocus: true,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text("OK"),
                  ),
                ],
              ),
            );
          }
        }
      }
    } catch (e, s) {
      talker.handle(e, s);
      if (manualCheck && _context != null && _context!.mounted) {
        try {
          Navigator.of(_context!, rootNavigator: true).pop();
        } catch (_) {}
        showDialog(
          context: _context!,
          builder: (dialogContext) => AlertDialog(
            title: const Text("Check Failed"),
            content: Text("Could not fetch update information: $e"),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text("OK"),
              ),
            ],
          ),
        );
      }
    }
  }

  void _showUpdateDialog(VersionInfo versionInfo) {
    final context = _context;
    if (context == null || !context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: !versionInfo.forceUpdate,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final platformFile = versionInfo.files.fromPlatform();

        return AlertDialog(
          backgroundColor: theme.colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Text(
            "✨ New Version Available! v${versionInfo.latest}",
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (versionInfo.description.isNotEmpty) ...[
                  Text(
                    "What's New:",
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    versionInfo.description,
                    style: theme.textTheme.bodyMedium,
                  ),
                ] else
                  const Text(
                    "A new update for ZapTV is available for download.",
                  ),
              ],
            ),
          ),
          actions: [
            if (!versionInfo.forceUpdate)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text("LATER"),
              ),
            if (platformFile != null && platformFile.isNotEmpty)
              ElevatedButton(
                autofocus: true,
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                ),
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  AppInstaller(
                    dio: dio,
                    talker: talker,
                    hiveDb: hiveDb,
                    versionInfo: versionInfo,
                  ).updateApp();
                },
                child: const Text("UPDATE NOW"),
              ),
          ],
        );
      },
    );
  }
}
