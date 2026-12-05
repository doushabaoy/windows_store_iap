#include "store_updates.h"

#include <algorithm>

namespace windows_iap {

StoreUpdatePolicy::Decision StoreUpdatePolicy::Decide(bool install,
                                                     Clock::time_point now) {
  using namespace std::chrono_literals;
  const auto retained = std::find_if(attempts_.begin(), attempts_.end(),
                                    [now](auto time) { return now - time < 24h; });
  attempts_.erase(attempts_.begin(), retained);
  if (!attempts_.empty() && now - attempts_.back() < 30min) {
    if (!cached_) return Decision::kRateLimited;
    if (!install) return Decision::kUseCache;

    // Store serves cached detection status inside its cooldown. An explicit
    // install still needs update objects from a new native API invocation.
    return Decision::kQuery;
  }
  if (attempts_.size() >= 10) return Decision::kRateLimited;
  attempts_.push_back(now);
  return Decision::kQuery;
}

void StoreUpdateProgress::Record(
    const winrt::Windows::Services::Store::StorePackageUpdateStatus& status) {
  std::lock_guard<std::mutex> lock(mutex_);
  status_ = status;
  ++revision_;
  if (status.PackageUpdateState ==
      winrt::Windows::Services::Store::StorePackageUpdateState::Deploying) {
    deploying_ = true;
  }
}

flutter::EncodableValue StoreUpdateProgress::Snapshot() const {
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  std::lock_guard<std::mutex> lock(mutex_);
  if (!status_) return EncodableValue();
  return EncodableValue(EncodableMap{
      {EncodableValue("revision"), EncodableValue(revision_)},
      {EncodableValue("packageFamilyName"),
       EncodableValue(winrt::to_string(status_->PackageFamilyName))},
      {EncodableValue("packageProgress"),
       EncodableValue(status_->PackageDownloadProgress)},
      {EncodableValue("totalProgress"),
       EncodableValue(status_->TotalDownloadProgress)},
      {EncodableValue("state"),
       EncodableValue(static_cast<int32_t>(status_->PackageUpdateState))},
  });
}

bool StoreUpdateProgress::deploying() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return deploying_;
}

AppUpdateSummary SelectMainPackageUpdates(const winrt::hstring& family_name,
                                         StoreUpdateCandidates& candidates) {
  candidates.erase(std::remove_if(candidates.begin(), candidates.end(),
                                  [&family_name](const auto& candidate) {
                                    return candidate.family_name != family_name;
                                  }),
                   candidates.end());
  return {static_cast<int64_t>(candidates.size()),
          std::any_of(candidates.begin(), candidates.end(),
                      [](const auto& candidate) { return candidate.mandatory; })};
}

}  // namespace windows_iap
