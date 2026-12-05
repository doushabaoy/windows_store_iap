#ifndef FLUTTER_PLUGIN_WINDOWS_IAP_PLUGIN_H_
#define FLUTTER_PLUGIN_WINDOWS_IAP_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <atomic>
#include <chrono>
#include <functional>
#include <memory>

#include "store_api.h"

namespace windows_iap {

class StoreRequestManager;
class StoreUpdatePolicy;
class StoreUpdateProgress;

enum class StoreUiOperation { kNone, kPurchase, kReview, kUpdate };

class WindowsIapPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  WindowsIapPlugin(
      flutter::BinaryMessenger* messenger, std::function<HWND()> view_window,
      StoreApiFactory store_factory = CreateStoreApi,
      std::chrono::milliseconds query_timeout = std::chrono::seconds(30),
      std::shared_ptr<StoreUpdatePolicy> update_policy = nullptr);

  virtual ~WindowsIapPlugin();

  // Disallow copy and assign.
  WindowsIapPlugin(const WindowsIapPlugin&) = delete;
  WindowsIapPlugin& operator=(const WindowsIapPlugin&) = delete;

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::function<HWND()> view_window_;
  StoreApiFactory store_factory_;
  DWORD platform_thread_;
  std::chrono::milliseconds query_timeout_;
  std::shared_ptr<std::atomic_bool> alive_;
  std::unique_ptr<StoreRequestManager> requests_;
  std::shared_ptr<std::atomic<StoreUiOperation>> ui_pending_;
  std::shared_ptr<StoreUpdatePolicy> update_policy_;
  std::shared_ptr<StoreUpdateProgress> update_progress_;

  std::shared_ptr<StoreApi> CreateStoreForRequest() const;

  // Called when a method is called on this plugin's channel from Dart.
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

}  // namespace windows_iap

#endif  // FLUTTER_PLUGIN_WINDOWS_IAP_PLUGIN_H_
