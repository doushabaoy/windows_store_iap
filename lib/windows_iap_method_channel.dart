import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/utils.dart';
import 'windows_iap.dart';
import 'windows_iap_platform_interface.dart';

/// MethodChannel implementation for Microsoft Store on Windows.
class MethodChannelWindowsIap extends WindowsIapPlatform
    implements WindowsIapCollectionProvider {
  static int _nextUpdateProgressId = 0;

  /// Channel used to communicate with the Windows plugin.
  @visibleForTesting
  final MethodChannel methodChannel;

  /// Creates a MethodChannel implementation.
  ///
  /// Supplying [methodChannel] is primarily useful for tests.
  MethodChannelWindowsIap({
    this.methodChannel = const MethodChannel('windows_store_iap'),
  });

  @override
  Future<StorePurchaseStatus?> makePurchase(String storeId) async {
    final result = await methodChannel.invokeMethod<int>('makePurchase', {
      'storeId': storeId,
    });
    if (result == null || result < 0 || result > 4) return null;
    return StorePurchaseStatus.values[result];
  }

  @override
  Future<StorePurchaseDetails> makePurchaseDetailed(String storeId) async {
    final result = await methodChannel.invokeMethod<dynamic>(
      'makePurchaseDetailed',
      {'storeId': storeId},
    );
    final value = asStringKeyedMap(result);
    final statusValue = value['status'];
    if (statusValue is! int ||
        statusValue < 0 ||
        statusValue >= StorePurchaseStatus.values.length) {
      throw const FormatException(
        'Microsoft Store returned an invalid purchase status.',
      );
    }
    final extendedErrorCode = value['extendedErrorCode'];
    if (extendedErrorCode != null && extendedErrorCode is! String) {
      throw const FormatException(
        'Microsoft Store returned an invalid extended error code.',
      );
    }
    return StorePurchaseDetails(
      status: StorePurchaseStatus.values[statusValue],
      extendedErrorCode: extendedErrorCode as String?,
    );
  }

  @override
  Future<StoreReviewResult> requestReview() async {
    final result = await methodChannel.invokeMethod<Object?>('requestReview');
    return StoreReviewResult.fromJson(asStringKeyedMap(result));
  }

  @override
  Future<StoreAppUpdateCheckResult> checkForAppUpdates() async {
    try {
      final response = await methodChannel.invokeMethod<Object?>(
        'checkForAppUpdates',
      );
      return StoreAppUpdateCheckResult.fromJson(asStringKeyedMap(response));
    } on PlatformException catch (error) {
      return StoreAppUpdateCheckResult(
        success: false,
        errorCode: error.code,
        errorMessage: error.message,
      );
    } on MissingPluginException catch (error) {
      return StoreAppUpdateCheckResult(
        success: false,
        errorCode: 'plugin_unavailable',
        errorMessage: error.message,
      );
    }
  }

  @override
  Future<StoreAppUpdateInstallResult> installAvailableUpdates({
    void Function(StoreAppUpdateProgress progress)? onProgress,
  }) async {
    final id = '${++_nextUpdateProgressId}';
    final arguments = {'progressId': id};
    var active = true;
    var readingProgress = false;
    var revision = 0;

    void reportProgress(Object? response) {
      if (!active || onProgress == null || response == null) return;
      final data = asStringKeyedMap(response);
      final nextRevision = data['revision'];
      if (nextRevision is! int || nextRevision <= revision) return;
      final progress = StoreAppUpdateProgress.fromJson(data);
      revision = nextRevision;
      Zone.current.runGuarded(() => onProgress(progress));
    }

    final timer = onProgress == null
        ? null
        : Timer.periodic(const Duration(milliseconds: 250), (_) async {
            if (readingProgress) return;
            readingProgress = true;
            try {
              reportProgress(
                await methodChannel.invokeMethod<Object?>(
                  'getAppUpdateProgress',
                  arguments,
                ),
              );
            } on PlatformException {
              // The installation reply owns transport failures.
            } on MissingPluginException {
              // The plugin can disappear while the app is shutting down.
            } finally {
              readingProgress = false;
            }
          });

    try {
      final response = await methodChannel.invokeMethod<Object?>(
        'installAvailableUpdates',
        arguments,
      );
      final data = asStringKeyedMap(response);
      reportProgress(data['progress']);
      return StoreAppUpdateInstallResult.fromJson(data);
    } on PlatformException catch (error) {
      return StoreAppUpdateInstallResult(
        status: StoreAppUpdateInstallStatus.failed,
        errorCode: error.code,
        errorMessage: error.message,
      );
    } on MissingPluginException catch (error) {
      return StoreAppUpdateInstallResult(
        status: StoreAppUpdateInstallStatus.failed,
        errorCode: 'plugin_unavailable',
        errorMessage: error.message,
      );
    } finally {
      active = false;
      timer?.cancel();
    }
  }

  @override
  Future<List<Product>> getProducts() => _readProducts('getProducts');

  @override
  Future<List<Product>> getUserCollection() =>
      _readProducts('getUserCollection');

  Future<List<Product>> _readProducts(String method) async {
    final result = await methodChannel.invokeMethod<dynamic>(method);
    if (result == null) return const [];

    final dynamic decoded = result is String ? jsonDecode(result) : result;
    if (decoded is! List) {
      throw const FormatException(
        'Microsoft Store returned an invalid product payload.',
      );
    }
    return decoded
        .map((item) => Product.fromJson(asStringKeyedMap(item)))
        .toList(growable: false);
  }

  @override
  Future<bool> checkPurchase({required String storeId}) async {
    final result = await methodChannel.invokeMethod<bool>('checkPurchase', {
      'storeId': storeId,
    });
    return result ?? false;
  }

  @override
  Future<Map<String, StoreLicense>> getAddonLicenses() async {
    final result = await methodChannel.invokeMethod<dynamic>(
      'getAddonLicenses',
    );
    if (result == null) return const {};

    final dynamic decoded = result is String ? jsonDecode(result) : result;
    final licenses = asStringKeyedMap(decoded);
    return licenses.map((key, value) {
      final dynamic licenseValue = value is String ? jsonDecode(value) : value;
      return MapEntry(
        key,
        StoreLicense.fromJson(asStringKeyedMap(licenseValue)),
      );
    });
  }

  @override
  Future<StoreAppLicense> getAppLicense() async {
    final result = await methodChannel.invokeMethod<dynamic>('getAppLicense');
    if (result == null) {
      throw const FormatException(
        'Microsoft Store returned an empty app license payload.',
      );
    }
    final dynamic decoded = result is String ? jsonDecode(result) : result;
    return StoreAppLicense.fromJson(asStringKeyedMap(decoded));
  }
}
