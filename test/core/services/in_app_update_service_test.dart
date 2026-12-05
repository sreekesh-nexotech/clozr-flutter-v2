import 'package:clozrapp/core/services/in_app_update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update/in_app_update.dart';

/// The exact error UAT-19 reported (111 events, 32 users) from every
/// sideloaded / UAT install.
final _notOwned = PlatformException(
  code: 'TASK_FAILURE',
  message: '-10: Install Error(-10): The app is not owned by any user on this '
      'device. An app is "owned" if it has been acquired from Play. '
      '(https://developer.android.com/reference/com/google/android/play/core/'
      'install/model/InstallErrorCode#ERROR_APP_NOT_OWNED)',
);

void main() {
  late List<String> reported;
  late List<String> crumbs;
  late Future<AppUpdateInfo> Function() originalCheck;
  late bool Function() originalIsAndroid;
  late void Function(Object, StackTrace, String) originalReport;
  late void Function(String, Map<String, dynamic>) originalCrumb;

  setUp(() {
    reported = [];
    crumbs = [];
    originalCheck = InAppUpdateService.checkForUpdate;
    originalIsAndroid = InAppUpdateService.isAndroid;
    originalReport = InAppUpdateService.reportError;
    originalCrumb = InAppUpdateService.breadcrumb;
    InAppUpdateService.isAndroid = () => true;
    InAppUpdateService.reportError =
        (error, _, message) => reported.add('$message: $error');
    InAppUpdateService.breadcrumb = (message, _) => crumbs.add(message);
  });

  tearDown(() {
    InAppUpdateService.checkForUpdate = originalCheck;
    InAppUpdateService.isAndroid = originalIsAndroid;
    InAppUpdateService.reportError = originalReport;
    InAppUpdateService.breadcrumb = originalCrumb;
  });

  test('ERROR_APP_NOT_OWNED (-10) is skipped silently, never reported',
      () async {
    InAppUpdateService.checkForUpdate = () async => throw _notOwned;
    await InAppUpdateService.checkAndPrompt();
    expect(reported, isEmpty);
    expect(crumbs, hasLength(1));
  });

  test('recognises the other "not a Play install" codes', () {
    expect(InAppUpdateService.isUnsupportedInstall(_notOwned), isTrue);
    expect(
        InAppUpdateService.isUnsupportedInstall(PlatformException(
            code: 'TASK_FAILURE',
            message: '-9: Install Error(-9): The Play Store app is either not '
                'installed or not the official version.')),
        isTrue);
    expect(
        InAppUpdateService.isUnsupportedInstall(PlatformException(
            code: 'TASK_FAILURE',
            message: '-2: Install Error(-2): ERROR_API_NOT_AVAILABLE')),
        isTrue);
  });

  test('a genuine failure of the check is still reported', () async {
    final internal = PlatformException(
        code: 'TASK_FAILURE',
        message: '-100: Install Error(-100): Internal error.');
    expect(InAppUpdateService.isUnsupportedInstall(internal), isFalse);
    InAppUpdateService.checkForUpdate = () async => throw internal;
    await InAppUpdateService.checkAndPrompt();
    expect(reported, hasLength(1));
    expect(reported.single, startsWith('InAppUpdate check failed'));
    expect(crumbs, isEmpty);
  });

  test('non-platform errors are not mistaken for an unsupported install', () {
    expect(InAppUpdateService.isUnsupportedInstall(StateError('-10')), isFalse);
  });

  test('off Android the plugin is never called', () async {
    var called = false;
    InAppUpdateService.isAndroid = () => false;
    InAppUpdateService.checkForUpdate = () async {
      called = true;
      throw _notOwned;
    };
    await InAppUpdateService.checkAndPrompt();
    expect(called, isFalse);
    expect(reported, isEmpty);
  });
}
