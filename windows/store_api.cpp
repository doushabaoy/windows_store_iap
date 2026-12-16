#include "store_api.h"

#include <appmodel.h>
#include <shobjidl.h>
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Networking.Connectivity.h>

namespace windows_iap {
namespace {

using namespace winrt;
using namespace Windows::Services::Store;

class WindowsStoreApi final : public StoreApi {
 public:
  explicit WindowsStoreApi(HWND window)
      : store_(winrt::Windows::Services::Store::StoreContext::GetDefault()) {
    if (!store_) {
      throw winrt::hresult_error(E_UNEXPECTED, L"StoreContext is unavailable.");
    }
    winrt::check_hresult(
        store_.as<IInitializeWithWindow>()->Initialize(window));
  }

  winrt::Windows::Foundation::IAsyncOperation<
      winrt::Windows::Services::Store::StorePurchaseResult>
  RequestPurchaseAsync(winrt::hstring store_id) override {
    return store_.RequestPurchaseAsync(store_id);
  }

  winrt::Windows::Foundation::IAsyncOperation<
      winrt::Windows::Services::Store::StoreRateAndReviewResult>
  RequestRateAndReviewAppAsync() override {
    // Query the versioned interface so unsupported systems fail explicitly.
    const auto review_context =
        store_.try_as<winrt::Windows::Services::Store::IStoreContext4>();
    if (!review_context) {
      throw winrt::hresult_error(
          E_NOTIMPL,
          L"In-app reviews require Windows 10 version 1809 or later.");
    }
    return review_context.RequestRateAndReviewAppAsync();
  }

  winrt::Windows::Foundation::IAsyncOperation<
      winrt::Windows::Services::Store::StoreProductQueryResult>
  GetProductsAsync() override {
    return store_.GetAssociatedStoreProductsAsync(
        {L"Consumable", L"Durable", L"UnmanagedConsumable"});
  }

  winrt::Windows::Foundation::IAsyncOperation<
      winrt::Windows::Services::Store::StoreProductQueryResult>
  GetUserCollectionAsync() override {
    return store_.GetUserCollectionAsync({L"Durable"});
  }

  winrt::Windows::Foundation::IAsyncOperation<
      winrt::Windows::Services::Store::StoreAppLicense>
  GetAppLicenseAsync() override {
    return store_.GetAppLicenseAsync();
  }

  hstring GetStoreUpdatePackageFamilyName() override {
    UINT32 length = 0;
    const auto identity = ::GetCurrentPackageFullName(&length, nullptr);
    if (identity != ERROR_INSUFFICIENT_BUFFER) {
      check_hresult(HRESULT_FROM_WIN32(identity));
      throw hresult_error(E_UNEXPECTED, L"Unable to resolve package identity.");
    }
    const auto id = Windows::ApplicationModel::Package::Current().Id();
    PackageOrigin origin{};
    check_hresult(HRESULT_FROM_WIN32(
        ::GetStagedPackageOrigin(id.FullName().c_str(), &origin)));
    return origin == PackageOrigin_Store ? id.FamilyName() : hstring();
  }

  void EnsureStoreUpdateNetwork() override {
    using namespace Windows::Networking::Connectivity;
    const auto profile = NetworkInformation::GetInternetConnectionProfile();
    if (!profile || profile.GetNetworkConnectivityLevel() !=
                        NetworkConnectivityLevel::InternetAccess) {
      throw hresult_error(HRESULT_FROM_WIN32(ERROR_NETWORK_UNREACHABLE),
                          L"Windows reports no internet connection.");
    }
  }

  Windows::Foundation::IAsyncAction GetAppUpdatesAsync(
      std::shared_ptr<StoreUpdateCandidates> candidates) override {
    const auto cancellation = co_await get_cancellation_token();
    cancellation.enable_propagation();
    const auto query = store_.GetAppAndOptionalStorePackageUpdatesAsync();
    if (!query) {
      throw hresult_error(E_UNEXPECTED, L"Microsoft Store did not start the update query.");
    }
    const auto updates = co_await query;
    if (!updates) {
      throw hresult_error(E_UNEXPECTED, L"Microsoft Store returned no update list.");
    }
    for (const auto& update : updates) {
      const auto package = update ? update.Package() : nullptr;
      const auto family = package ? package.Id().FamilyName() : hstring();
      if (family.empty()) {
        throw hresult_error(
            E_UNEXPECTED, L"Microsoft Store returned an invalid package update.");
      }
      candidates->push_back({family, update.Mandatory(), update});
    }
  }

  StoreUpdateOperation InstallAppUpdatesAsync(
      const StoreUpdateCandidates& candidates) override {
    auto packages = single_threaded_vector<StorePackageUpdate>();
    for (const auto& candidate : candidates) packages.Append(candidate.package);
    return store_.RequestDownloadAndInstallStorePackageUpdatesAsync(packages);
  }

 private:
  winrt::Windows::Services::Store::StoreContext store_;
};

}  // namespace

winrt::Windows::Foundation::IAsyncOperation<
    winrt::Windows::Services::Store::StoreProductQueryResult>
StoreApi::GetUserCollectionAsync() {
  throw winrt::hresult_not_implemented();
}

winrt::hstring StoreApi::GetStoreUpdatePackageFamilyName() {
  throw winrt::hresult_not_implemented();
}

void StoreApi::EnsureStoreUpdateNetwork() {
  throw winrt::hresult_not_implemented();
}

winrt::Windows::Foundation::IAsyncAction StoreApi::GetAppUpdatesAsync(
    std::shared_ptr<StoreUpdateCandidates>) {
  throw winrt::hresult_not_implemented();
}

StoreUpdateOperation StoreApi::InstallAppUpdatesAsync(const StoreUpdateCandidates&) {
  throw winrt::hresult_not_implemented();
}

HWND ResolveStoreWindow(HWND view_window) {
  if (!view_window || !::IsWindow(view_window)) {
    return nullptr;
  }
  const HWND root = ::GetAncestor(view_window, GA_ROOT);
  return root && ::IsWindow(root) ? root : nullptr;
}

std::shared_ptr<StoreApi> CreateStoreApi(HWND window) {
  if (!window || !::IsWindow(window)) {
    throw winrt::hresult_error(
        HRESULT_FROM_WIN32(ERROR_INVALID_WINDOW_HANDLE),
        L"A valid Flutter window is required for Microsoft Store operations.");
  }
  return std::make_shared<WindowsStoreApi>(window);
}

}  // namespace windows_iap
