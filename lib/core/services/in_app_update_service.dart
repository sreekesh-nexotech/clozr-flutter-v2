import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';

import '../monitoring/app_monitoring.dart';

/// Prompts a Play Store update when one is available (Play Core's in-app
/// update API), so a fix or a feature reaches installed devices without
/// everyone having to remember to visit the Store.
///
/// Android-only — there is no iOS equivalent, and the plugin itself throws a
/// `MissingPluginException` off-Android, so [Platform.isAndroid] guards every
/// call rather than trusting the plugin to no-op quietly. Silent on every
/// other outcome too (no Play Store install, nothing newer published, a check
/// that throws): update-nagging is never worth interrupting a screen for.
class InAppUpdateService {
  InAppUpdateService._();

  /// Seams for tests: the plugin's check, the platform probe and the two
  /// monitoring calls. Production code never assigns them.
  @visibleForTesting
  static Future<AppUpdateInfo> Function() checkForUpdate =
      InAppUpdate.checkForUpdate;
  @visibleForTesting
  static bool Function() isAndroid = () => Platform.isAndroid;
  @visibleForTesting
  static void Function(Object error, StackTrace stack, String message)
      reportError = (error, stack, message) => unawaited(
          AppMonitoring.captureError(error, stack, message: message));
  @visibleForTesting
  static void Function(String message, Map<String, dynamic> data) breadcrumb =
      (message, data) =>
          AppMonitoring.breadcrumb(message, category: 'update', data: data);

  /// Play Core install-error codes that mean "this install cannot use the
  /// in-app update API at all", not that the check broke:
  ///
  /// * `-10` ERROR_APP_NOT_OWNED — sideloaded / UAT / Firebase App
  ///   Distribution builds, or a Play account that did not install the app.
  /// * `-9` ERROR_PLAY_STORE_NOT_FOUND — no Play Store on the device.
  /// * `-2` ERROR_API_NOT_AVAILABLE — Play services too old or absent.
  ///
  /// UAT-19 (111 events / 32 users) was `-10` on every UAT install.
  static const Set<int> _unsupportedInstallCodes = {-10, -9, -2};

  static final RegExp _installErrorCode =
      RegExp(r'Install Error\((-?\d+)\)|^\s*(-?\d+)\s*:');

  /// Whether [error] is the plugin reporting that this install is not one Play
  /// can update (see [_unsupportedInstallCodes]) — an environment fact to skip
  /// over, not a defect to report.
  static bool isUnsupportedInstall(Object error) {
    if (error is! PlatformException) return false;
    final text = '${error.message ?? ''} ${error.details ?? ''}';
    if (text.contains('ERROR_APP_NOT_OWNED') ||
        text.contains('ERROR_PLAY_STORE_NOT_FOUND') ||
        text.contains('ERROR_API_NOT_AVAILABLE')) {
      return true;
    }
    final match = _installErrorCode.firstMatch(error.message ?? '');
    final code = int.tryParse(match?.group(1) ?? match?.group(2) ?? '');
    return code != null && _unsupportedInstallCodes.contains(code);
  }

  static Future<void> checkAndPrompt() async {
    if (!isAndroid()) return;
    try {
      final info = await checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;

      // Immediate hands the whole screen to Play until the user updates or
      // backs out — the right default while the app has no install base yet
      // to protect from that disruption. Flexible (background download,
      // installed on the next call once it finishes) is the fallback for the
      // rarer update Play itself marks ineligible for the immediate flow.
      if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
      } else if (info.flexibleUpdateAllowed) {
        final result = await InAppUpdate.startFlexibleUpdate();
        if (result == AppUpdateResult.success) {
          await InAppUpdate.completeFlexibleUpdate();
        }
      }
    } on Object catch (error, stack) {
      if (isUnsupportedInstall(error)) {
        // Not installed from Play (UAT/sideload): nothing to update through,
        // and nothing wrong. A breadcrumb keeps it visible on any later event.
        breadcrumb('In-app update skipped: install not managed by Play', {
          if (error is PlatformException) 'code': error.code,
        });
        return;
      }
      // Never worth surfacing to the user — but worth knowing if the check
      // itself starts failing across a fleet.
      reportError(error, stack, 'InAppUpdate check failed');
    }
  }
}
