import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windows_store_iap/windows_iap_method_channel.dart';
import 'package:windows_store_iap/windows_iap_platform_interface.dart';
import 'package:windows_store_iap/windows_store_iap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('windows_store_update_test');
  final platform = MethodChannelWindowsIap(methodChannel: channel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final count in [0, 2]) {
    test('successful check returns $count main package updates', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'checkForAppUpdates');
        return {
          'success': true,
          'hasUpdate': count > 0,
          'updateCount': count,
          'hasMandatoryUpdate': count > 0,
          'isCached': count == 0,
          'errorCode': null,
          'errorMessage': null,
        };
      });
      final result = await platform.checkForAppUpdates();
      expect(result.success, isTrue);
      expect(result.updateCount, count);
      expect(result.hasUpdate, count > 0);
      expect(result.hasMandatoryUpdate, count > 0);
      expect(result.isCached, count == 0);
      expect(result.errorCode, isNull);
    });
  }

  for (final code in [
    '0x80073D54',
    '0x800704CF',
    '0x80004005',
    'not_store_install',
    'invalid_store_license',
    'update_rate_limited',
    'store_timeout',
    'plugin_disposed',
  ]) {
    test('check reports $code as failure', () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: code, message: 'Store unavailable');
      });
      final result = await platform.checkForAppUpdates();
      expect(result.success, isFalse);
      expect(result.hasUpdate, isFalse);
      expect(result.errorCode, code);
      expect(result.errorMessage, 'Store unavailable');
    });
  }

  test('invalid check payload cannot look like a successful empty list', () {
    messenger.setMockMethodCallHandler(channel, (_) async => {});
    expect(platform.checkForAppUpdates(), throwsFormatException);
  });

  test('missing native channel returns an explicit error', () async {
    expect(
        (await platform.checkForAppUpdates()).errorCode, 'plugin_unavailable');
    expect(
      (await platform.installAvailableUpdates()).errorCode,
      'plugin_unavailable',
    );
  });

  test('returns no update, cancellation, or failure with native state',
      () async {
    for (final status in [
      StoreAppUpdateInstallStatus.noUpdate,
      StoreAppUpdateInstallStatus.canceled,
      StoreAppUpdateInstallStatus.failed,
    ]) {
      final canceled = status == StoreAppUpdateInstallStatus.canceled;
      final failed = status == StoreAppUpdateInstallStatus.failed;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'installAvailableUpdates');
        return {
          'status': status.name,
          'overallState': canceled ? 4 : (failed ? 8 : null),
          'errorCode': failed ? 'update_wifi_required' : null,
        };
      });
      final result = await platform.installAvailableUpdates();
      expect(result.status, status);
      expect(result.success, status == StoreAppUpdateInstallStatus.noUpdate);
      expect(
        result.overallState,
        canceled
            ? StorePackageUpdateState.canceled
            : (failed ? StorePackageUpdateState.errorWiFiRequired : null),
      );
      expect(result.errorCode, failed ? 'update_wifi_required' : null);
    }
  });

  test('progress reaches Dart before completion and includes last sample',
      () async {
    final finish = Completer<Object?>();
    final received = Completer<void>();
    Object? progressId;
    Map<String, Object> snapshot(int revision, double progress, int state) => {
          'revision': revision,
          'packageFamilyName': 'main_package',
          'packageProgress': progress,
          'totalProgress': progress,
          'state': state,
        };

    messenger.setMockMethodCallHandler(channel, (call) async {
      final id = (call.arguments as Map)['progressId'];
      if (call.method == 'installAvailableUpdates') {
        progressId = id;
        return finish.future;
      }
      expect(call.method, 'getAppUpdateProgress');
      expect(id, progressId);
      return snapshot(1, 0.4, 1);
    });
    final updates = <StoreAppUpdateProgress>[];
    final result = platform.installAvailableUpdates(onProgress: (progress) {
      updates.add(progress);
      if (!received.isCompleted) received.complete();
    });
    await received.future.timeout(const Duration(seconds: 3));
    finish.complete({
      'status': 'completed',
      'overallState': 3,
      'progress': snapshot(2, 1, 3),
    });

    expect((await result).status, StoreAppUpdateInstallStatus.completed);
    expect(updates.map((sample) => sample.packageProgress), [0.4, 1.0]);
    expect(updates.first.state, StorePackageUpdateState.downloading);
    expect(updates.last.state, StorePackageUpdateState.completed);
  });

  test('both public entry points delegate update APIs', () async {
    final original = WindowsIapPlatform.instance;
    addTearDown(() => WindowsIapPlatform.instance = original);
    WindowsIapPlatform.instance = platform;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'checkForAppUpdates') {
        return {
          'success': true,
          'hasUpdate': false,
          'updateCount': 0,
          'hasMandatoryUpdate': false,
        };
      }
      expect(call.method, 'installAvailableUpdates');
      return {'status': 'noUpdate'};
    });
    for (final store in [WindowsStoreIap(), WindowsIap()]) {
      expect((await store.checkForAppUpdates()).success, isTrue);
      expect((await store.installAvailableUpdates()).success, isTrue);
    }
  }, skip: !Platform.isWindows);
}
