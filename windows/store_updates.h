#ifndef WINDOWS_STORE_IAP_STORE_UPDATES_H_
#define WINDOWS_STORE_IAP_STORE_UPDATES_H_

#include <flutter/encodable_value.h>

#include <atomic>
#include <chrono>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

#include "store_api.h"

namespace windows_iap {

struct AppUpdateSummary {
  int64_t count = 0;
  bool mandatory = false;
};

// Shared by registered engines in this process. Access to the detection history
// and cache belongs to the request holding the update slot.
class StoreUpdatePolicy {
 public:
  using Clock = std::chrono::steady_clock;
  enum class Decision { kQuery, kUseCache, kRateLimited };

  bool TryAcquire() { return !busy_.exchange(true); }
  void Release() { busy_.store(false); }
  Decision Decide(bool install, Clock::time_point now);
  const std::optional<AppUpdateSummary>& cached() const { return cached_; }
  void Cache(AppUpdateSummary summary) { cached_ = summary; }
  void Invalidate() { cached_.reset(); }

 private:
  std::atomic_bool busy_{false};
  std::vector<Clock::time_point> attempts_;
  std::optional<AppUpdateSummary> cached_;
};

// Store progress handlers can run off the Flutter platform thread. Keep a
// snapshot for Dart to retrieve through the existing MethodChannel.
class StoreUpdateProgress {
 public:
  explicit StoreUpdateProgress(std::string id) : id_(std::move(id)) {}

  const std::string& id() const { return id_; }
  void Record(const winrt::Windows::Services::Store::StorePackageUpdateStatus&
                  status);
  flutter::EncodableValue Snapshot() const;
  bool deploying() const;

 private:
  const std::string id_;
  mutable std::mutex mutex_;
  std::optional<winrt::Windows::Services::Store::StorePackageUpdateStatus>
      status_;
  int64_t revision_ = 0;
  bool deploying_ = false;
};

AppUpdateSummary SelectMainPackageUpdates(const winrt::hstring& family_name,
                                         StoreUpdateCandidates& candidates);

}  // namespace windows_iap

#endif  // WINDOWS_STORE_IAP_STORE_UPDATES_H_
