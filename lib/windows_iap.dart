/// Microsoft Store purchases, product data, and subscription entitlements for
/// Flutter applications running on Windows.
///
/// Prefer importing `package:windows_store_iap/windows_store_iap.dart` in new
/// applications. This library remains available for source compatibility with
/// the original package.
library windows_iap;

import 'dart:io';

import 'package:flutter/services.dart';

import 'models/product.dart';
import 'models/store_app_license.dart';
import 'models/store_app_update.dart';
import 'models/store_license.dart';
import 'models/store_review_result.dart';
import 'windows_iap_platform_interface.dart';

export 'models/product.dart';
export 'models/store_app_license.dart';
export 'models/store_app_update.dart';
export 'models/store_availability.dart';
export 'models/store_collection_data.dart';
export 'models/store_license.dart';
export 'models/store_price.dart';
export 'models/store_review_result.dart';
export 'models/store_sku.dart';
export 'models/store_subscription_info.dart';

/// Result returned by the Microsoft Store purchase UI.
enum StorePurchaseStatus {
  /// The purchase completed successfully.
  succeeded,

  /// The user already owns the requested durable product.
  alreadyPurchased,

  /// The purchase was cancelled or otherwise not completed.
  notPurchased,

  /// The Store could not complete the purchase because of a network error.
  networkError,

  /// The Store service returned an error.
  serverError,
}

/// Full result returned after the Microsoft Store purchase UI closes.
class StorePurchaseDetails {
  /// Store-defined outcome of the purchase request.
  final StorePurchaseStatus status;

  /// HRESULT reported by Store when it provides additional failure detail.
  ///
  /// The value is formatted as an eight-digit hexadecimal code, such as
  /// `0x80072EE7`. It can be present for non-success statuses such as
  /// [StorePurchaseStatus.networkError] or [StorePurchaseStatus.serverError].
  final String? extendedErrorCode;

  /// Creates a purchase result.
  const StorePurchaseDetails({required this.status, this.extendedErrorCode});

  /// Whether Microsoft Store supplied an additional HRESULT.
  bool get hasExtendedError =>
      extendedErrorCode != null && extendedErrorCode!.isNotEmpty;
}

/// Client API for Microsoft Store purchases and license information.
///
/// This API can only be called from a packaged Windows application associated
/// with a Microsoft Store product. For authoritative commercial subscription
/// state, validate the entitlement on your server as well.
class WindowsIap {
  void _ensureWindows() {
    if (!Platform.isWindows) {
      throw UnsupportedError('windows_store_iap is only available on Windows.');
    }
  }

  /// Opens the Microsoft Store purchase UI for [storeId].
  ///
  /// [storeId] must be a non-empty Product Store ID. A `null` result means the
  /// native Store returned an unknown status value.
  Future<StorePurchaseStatus?> makePurchase(String storeId) {
    _ensureWindows();
    if (storeId.trim().isEmpty) {
      throw ArgumentError.value(storeId, 'storeId', 'Must not be empty.');
    }
    return WindowsIapPlatform.instance.makePurchase(storeId.trim());
  }

  /// Opens the Microsoft Store purchase UI and returns status plus any
  /// Store-provided extended error code.
  ///
  /// Use this method when the application needs to distinguish a Store status
  /// from its HRESULT diagnostics. Transport and initialization failures are
  /// still reported as [PlatformException] by Flutter.
  Future<StorePurchaseDetails> makePurchaseDetailed(String storeId) {
    _ensureWindows();
    if (storeId.trim().isEmpty) {
      throw ArgumentError.value(storeId, 'storeId', 'Must not be empty.');
    }
    return WindowsIapPlatform.instance.makePurchaseDetailed(storeId.trim());
  }

  /// Opens Microsoft's in-app review dialog for the current Store application.
  ///
  /// Requires Windows 10 1809+, a Store-associated package and a non-elevated
  /// process. This user interaction has no artificial timeout. While a review
  /// or purchase dialog is open, another UI request throws [PlatformException].
  /// Initialization and native failures also throw [PlatformException].
  /// No review history is stored or queried by this method.
  Future<StoreReviewResult> requestReview() {
    _ensureWindows();
    return WindowsIapPlatform.instance.requestReview();
  }

  /// Checks Microsoft Store for updates to the main package.
  ///
  /// Requires a Store-installed MSIX with an active app license. Check when
  /// the application starts, typically once a day. Recent successful results
  /// may be served from memory. Inspect [StoreAppUpdateCheckResult.success]
  /// before using [StoreAppUpdateCheckResult.hasUpdate].
  Future<StoreAppUpdateCheckResult> checkForAppUpdates() {
    _ensureWindows();
    return WindowsIapPlatform.instance.checkForAppUpdates();
  }

  /// Requests interactive download and installation of the main package update.
  ///
  /// Call only after an explicit user action. The Store rechecks applicability
  /// and handles consent and application restart. Save user work before calling
  /// because Windows can terminate the process before this future completes.
  /// [onProgress] receives snapshots of the Store's combined download and
  /// installation progress while the Flutter engine is running.
  Future<StoreAppUpdateInstallResult> installAvailableUpdates({
    void Function(StoreAppUpdateProgress progress)? onProgress,
  }) {
    _ensureWindows();
    return WindowsIapPlatform.instance.installAvailableUpdates(
      onProgress: onProgress,
    );
  }

  /// Gets the associated Microsoft Store products, including SKU,
  /// subscription period, price, trial and availability data.
  Future<List<Product>> getProducts() {
    _ensureWindows();
    return WindowsIapPlatform.instance.getProducts();
  }

  /// Performs a best-effort client-side entitlement check.
  ///
  /// Microsoft Store add-on `StoreLicense.isActive` is not used because the
  /// native property currently always returns true. A license must be present
  /// in AddOnLicenses and its UTC expiration time must still be in the future.
  /// An empty [storeId] checks whether any add-on is currently entitled.
  ///
  /// For authoritative auto-renewal, refund, revocation and dunning state,
  /// verify the subscription with Microsoft's server-side Recurrence API.
  Future<bool> checkPurchase({String storeId = ''}) {
    _ensureWindows();
    return WindowsIapPlatform.instance.checkPurchase(storeId: storeId.trim());
  }

  /// Returns the add-on licenses currently reported by Microsoft Store.
  ///
  /// Map keys are the identifiers supplied by `StoreAppLicense.AddOnLicenses`.
  /// Use [StoreLicense.isCurrentlyEntitled] instead of `isActive` when making a
  /// client-side entitlement decision.
  Future<Map<String, StoreLicense>> getAddonLicenses() {
    _ensureWindows();
    return WindowsIapPlatform.instance.getAddonLicenses();
  }

  /// Gets the current app license and its add-on license collection.
  ///
  /// The Windows API can return cached information while offline. Treat this
  /// result as a client-side convenience, not as a server-authoritative record.
  Future<StoreAppLicense> getAppLicense() {
    _ensureWindows();
    return WindowsIapPlatform.instance.getAppLicense();
  }
}

/// Optional capability for Store backends and test doubles.
abstract class WindowsIapCollectionProvider {
  /// Reads the current user's durable add-ons for this app.
  Future<List<Product>> getUserCollection();
}

/// Keeps existing implementations of [WindowsIap] source compatible.
extension WindowsIapUserCollection on WindowsIap {
  /// Reads owned Durable SKUs, including those absent from the sales catalog.
  ///
  /// Match the license SKU before reading [StoreCollectionData.isTrial].
  /// Use [WindowsIap.getAddonLicenses] to check current entitlement.
  Future<List<Product>> getUserCollection() {
    final Object client = this;
    if (client is WindowsIapCollectionProvider) {
      return client.getUserCollection();
    }
    _ensureWindows();
    final Object platform = WindowsIapPlatform.instance;
    if (platform is WindowsIapCollectionProvider) {
      return platform.getUserCollection();
    }
    throw UnsupportedError('This backend does not support getUserCollection.');
  }
}
