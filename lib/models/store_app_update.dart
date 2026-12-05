/// Result of checking for updates to the current application's main package.
class StoreAppUpdateCheckResult {
  /// Whether the update check succeeded.
  final bool success;

  /// The number of available updates to the main package.
  final int updateCount;

  /// Whether an available main package update is marked mandatory in Store.
  final bool hasMandatoryUpdate;

  /// Whether the plugin returned its recent successful result.
  final bool isCached;

  /// The failure code or hexadecimal HRESULT, when available.
  final String? errorCode;

  /// The failure description, when available.
  final String? errorMessage;

  /// Creates an update check result.
  const StoreAppUpdateCheckResult({
    required this.success,
    this.updateCount = 0,
    this.hasMandatoryUpdate = false,
    this.isCached = false,
    this.errorCode,
    this.errorMessage,
  });

  /// Whether a successful check found an update to the main package.
  bool get hasUpdate => success && updateCount > 0;

  /// Decodes the plugin's structured native response.
  factory StoreAppUpdateCheckResult.fromJson(Map<String, dynamic> json) {
    final success = json['success'];
    final count = json['updateCount'];
    final hasUpdate = json['hasUpdate'];
    final mandatory = json['hasMandatoryUpdate'];
    final cached = json['isCached'];
    if (success is! bool ||
        count is! int ||
        count < 0 ||
        hasUpdate != (success && count > 0) ||
        mandatory is! bool ||
        (mandatory && hasUpdate != true) ||
        (cached != null && cached is! bool)) {
      throw const FormatException('Invalid Microsoft Store update check.');
    }
    return StoreAppUpdateCheckResult(
      success: success,
      updateCount: count,
      hasMandatoryUpdate: mandatory,
      isCached: cached == true,
      errorCode: _optionalString(json['errorCode']),
      errorMessage: _optionalString(json['errorMessage']),
    );
  }
}

/// State reported by Microsoft Store for a package update.
enum StorePackageUpdateState {
  /// The download has yet to start.
  pending,

  /// The package is downloading.
  downloading,

  /// The package is being installed.
  deploying,

  /// The operation completed.
  completed,

  /// The operation was canceled.
  canceled,

  /// Microsoft Store reported an unspecified error.
  otherError,

  /// Battery power was insufficient.
  errorLowBattery,

  /// Microsoft Store recommended Wi-Fi.
  errorWiFiRecommended,

  /// Microsoft Store required Wi-Fi.
  errorWiFiRequired,

  /// The Store reported an unrecognized state.
  unknown;

  static StorePackageUpdateState _decode(Object? value) {
    if (value is! int) {
      throw const FormatException('Invalid Microsoft Store package state.');
    }
    return value >= 0 && value < unknown.index ? values[value] : unknown;
  }
}

/// Progress reported by Microsoft Store during download and installation.
class StoreAppUpdateProgress {
  /// The package family currently being processed.
  final String packageFamilyName;

  /// Package progress from zero to one.
  ///
  /// Microsoft Store uses zero to 0.8 for download and 0.8 to one for install.
  final double packageProgress;

  /// Total progress for the request from zero to one.
  final double totalProgress;

  /// The current package state.
  final StorePackageUpdateState state;

  /// Creates a progress snapshot.
  const StoreAppUpdateProgress({
    required this.packageFamilyName,
    required this.packageProgress,
    required this.totalProgress,
    required this.state,
  });

  /// Decodes the plugin's structured native progress snapshot.
  factory StoreAppUpdateProgress.fromJson(Map<String, dynamic> json) {
    final family = json['packageFamilyName'];
    final package = json['packageProgress'];
    final total = json['totalProgress'];
    if (family is! String || package is! num || total is! num) {
      throw const FormatException('Invalid Microsoft Store update progress.');
    }
    return StoreAppUpdateProgress(
      packageFamilyName: family,
      packageProgress: package.toDouble(),
      totalProgress: total.toDouble(),
      state: StorePackageUpdateState._decode(json['state']),
    );
  }
}

/// Outcome of a user-initiated installation request.
enum StoreAppUpdateInstallStatus {
  /// No update was available for the main package at recheck.
  noUpdate,

  /// Microsoft Store reported completion.
  completed,

  /// Microsoft Store or the user canceled the operation.
  canceled,

  /// The update check, download, or installation failed.
  failed,
}

/// Result of a user-initiated Store update request.
class StoreAppUpdateInstallResult {
  /// The outcome of the request, including an empty recheck or cancellation.
  final StoreAppUpdateInstallStatus status;

  /// The final native state when Microsoft Store supplied one.
  final StorePackageUpdateState? overallState;

  /// The failure code or hexadecimal HRESULT, when available.
  final String? errorCode;

  /// The failure description, when available.
  final String? errorMessage;

  /// Creates an installation result.
  const StoreAppUpdateInstallResult({
    required this.status,
    this.overallState,
    this.errorCode,
    this.errorMessage,
  });

  /// Whether the request completed or the recheck found no update.
  bool get success =>
      status == StoreAppUpdateInstallStatus.completed ||
      status == StoreAppUpdateInstallStatus.noUpdate;

  /// Decodes the plugin's structured native response.
  factory StoreAppUpdateInstallResult.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final state = json['overallState'];
    if (status is! String ||
        !StoreAppUpdateInstallStatus.values.any(
          (item) => item.name == status,
        )) {
      throw const FormatException('Invalid Microsoft Store install result.');
    }
    return StoreAppUpdateInstallResult(
      status: StoreAppUpdateInstallStatus.values.byName(status),
      overallState: state == null
          ? null
          : StorePackageUpdateState._decode(state),
      errorCode: _optionalString(json['errorCode']),
      errorMessage: _optionalString(json['errorMessage']),
    );
  }
}

String? _optionalString(Object? value) {
  if (value == null || value is String) return value as String?;
  throw const FormatException('Invalid Microsoft Store update error.');
}
