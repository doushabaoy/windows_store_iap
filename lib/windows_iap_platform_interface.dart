import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'windows_iap.dart';
import 'windows_iap_method_channel.dart';

/// Contract implemented by platform-specific `windows_store_iap` backends.
abstract class WindowsIapPlatform extends PlatformInterface {
  /// Constructs a WindowsIapPlatform.
  WindowsIapPlatform() : super(token: _token);

  static final Object _token = Object();

  static WindowsIapPlatform _instance = MethodChannelWindowsIap();

  /// The default instance of [WindowsIapPlatform] to use.
  ///
  /// Defaults to [MethodChannelWindowsIap].
  static WindowsIapPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [WindowsIapPlatform] when
  /// they register themselves.
  static set instance(WindowsIapPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Opens the Store purchase UI for [storeId].
  Future<StorePurchaseStatus?> makePurchase(String storeId) {
    throw UnimplementedError('makePurchase() has not been implemented.');
  }

  /// Opens the Store purchase UI and returns status with HRESULT diagnostics.
  Future<StorePurchaseDetails> makePurchaseDetailed(String storeId) {
    throw UnimplementedError(
      'makePurchaseDetailed() has not been implemented.',
    );
  }

  /// Opens Microsoft's in-app review UI and returns its result.
  Future<StoreReviewResult> requestReview() {
    throw UnimplementedError('requestReview() has not been implemented.');
  }

  /// Checks Microsoft Store for updates to the main package.
  Future<StoreAppUpdateCheckResult> checkForAppUpdates() {
    throw UnimplementedError('checkForAppUpdates() has not been implemented.');
  }

  /// Requests interactive installation and reports progress to [onProgress].
  Future<StoreAppUpdateInstallResult> installAvailableUpdates({
    void Function(StoreAppUpdateProgress progress)? onProgress,
  }) {
    throw UnimplementedError(
      'installAvailableUpdates() has not been implemented.',
    );
  }

  /// Returns products associated with the current Store application.
  Future<List<Product>> getProducts() {
    throw UnimplementedError('getProducts() has not been implemented.');
  }

  /// Checks a client-side add-on entitlement for [storeId].
  Future<bool> checkPurchase({required String storeId}) {
    throw UnimplementedError('checkPurchase() has not been implemented.');
  }

  /// Returns the current add-on license collection.
  Future<Map<String, StoreLicense>> getAddonLicenses() {
    throw UnimplementedError('getAddonLicenses() has not been implemented.');
  }

  /// Returns the current application license and add-on licenses.
  Future<StoreAppLicense> getAppLicense() {
    throw UnimplementedError('getAppLicense() has not been implemented.');
  }
}
