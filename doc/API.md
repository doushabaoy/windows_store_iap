# windows_store_iap API

本文档对应 `windows_store_iap 0.5.0`。序列化后的日期时间字段使用 Unix epoch 毫秒，以 UTC 表示。

## 导入和入口

```dart
import 'package:flutter/services.dart';
import 'package:windows_store_iap/windows_store_iap.dart';

final store = WindowsStoreIap();
```

`WindowsIap` 与 `WindowsStoreIap` 提供相同能力。前者用于兼容原 `windows_iap` 源码，新的应用建议使用 `WindowsStoreIap`。

插件只支持 Windows。其他平台调用会抛出 `UnsupportedError`。应用必须以 MSIX 等形式关联 Microsoft Store 产品；未建立 Store 许可证上下文时，原生 API 可能返回错误。

## 异步错误与生命周期

只读查询 `getProducts`、`getUserCollection`、`checkPurchase`、`getAddonLicenses` 和 `getAppLicense`
在 30 秒后返回 `PlatformException(code: 'store_timeout')`，并请求取消原生操作。
迟到结果不会再次回复。插件销毁时未完成请求返回 `plugin_disposed`。

购买请求不使用查询超时，进行中的购买仍会阻止第二次购买请求；`plugin_disposed`
不代表 Microsoft Store 已取消付款。应用下次启动应查询许可证，确认购买后的权益。
Windows 的取消为尽力而为，不保证 Store 操作立即停止。

## WindowsStoreIap

### 应用更新

```dart
Future<StoreAppUpdateCheckResult> checkForAppUpdates()
Future<StoreAppUpdateInstallResult> installAvailableUpdates({
  void Function(StoreAppUpdateProgress progress)? onProgress,
})
```

`WindowsStoreIap` 和 `WindowsIap` 均可调用。检查需要 Windows 上有包身份、由 Microsoft Store
安装且拥有有效应用许可证的 MSIX。StoreContext 检查当前包的可用更新，插件按包系列名仅保留主包。

| `StoreAppUpdateCheckResult` 字段 | 含义 |
| --- | --- |
| `success` | 检查操作是否成功，失败时读取错误字段 |
| `hasUpdate`、`updateCount` | 是否存在主包更新及其数量 |
| `hasMandatoryUpdate` | 是否有主包更新被 Partner Center 标记为强制，应用决定如何执行 |
| `isCached` | 本次是否使用插件进程内的近期成功检测结果 |
| `errorCode`、`errorMessage` | 失败代码与说明，成功时为 `null` |

同进程的 Flutter 引擎共用检测状态。检测起点相隔至少 30 分钟，滚动 24 小时最多 10 次。
30 分钟内普通检查复用近期成功摘要。没有可用成功摘要且触及限制时返回 `update_rate_limited`。
失败检测计入频率预算。进程重启后，Microsoft Store 自身继续限频。触发安装时插件会重新调用 Store
获取本次操作的更新对象，Store 在限频窗口内可能沿用它最近一次的检测状态。`isCached` 只标记插件自己的摘要缓存。

用户点击更新后，`installAvailableUpdates` 会复查主包并在 Flutter 平台线程打开微软的确认界面。
预检查采用 30 秒请求超时，确认、下载和安装阶段由 Microsoft Store 管理。
购买、评价和安装共用交互锁。安装期间新的更新请求会得到 `update_in_progress`。

`StoreAppUpdateInstallResult.status` 为 `noUpdate`、`completed`、`canceled` 或 `failed`。
`overallState` 保留微软返回的最终状态。预检查失败等未取得原生状态的情况为 `null`。
`onProgress` 提供 Store 最新进度快照，包含包系列名、当前包、总体进度及状态。
微软组合进度的下载区间是 0 至 0.8，安装区间是 0.8 至 1.0。
Windows 可能关闭或重启应用，调用前请先保存用户数据。进程被关闭时，Dart Future 可能无法交付最终结果。

| 常见错误代码 | 含义 |
| --- | --- |
| `0x80073D54` | 当前进程没有 MSIX 包身份 |
| `not_store_install` | Windows 报告的安装来源并非 Microsoft Store |
| `0x800704CF` | Windows 报告当前无互联网连接 |
| `invalid_store_license` | Store 未返回有效应用许可证 |
| `update_rate_limited` | 检查达到限频且当前没有适用缓存 |
| `store_timeout`、`plugin_disposed` | 查询超时或 Flutter 引擎退出 |
| `0x80070578`、`0x8001010E` | 窗口句柄无效或调用线程不正确 |
| `update_wifi_required`、`update_low_battery` | 微软报告 Wi-Fi 或电量条件受限，具体值见 `overallState` |
| `update_install_failed`、`update_failed` | 已进入安装阶段后失败，或 Store 未提供可确定失败阶段的信息 |

其他 WinRT 或 Store 服务异常保留十六进制 HRESULT。无效的通道数据抛出 `FormatException`。

微软参考文档涵盖 [更新检查与频率](https://learn.microsoft.com/en-us/uwp/api/windows.services.store.storecontext.getappandoptionalstorepackageupdatesasync)、
[交互式安装与授权](https://learn.microsoft.com/en-us/uwp/api/windows.services.store.storecontext.requestdownloadandinstallstorepackageupdatesasync)
以及 [进度与强制更新](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/package-updates-from-store)。

### requestReview

```dart
Future<StoreReviewResult> requestReview()
```

在 Flutter 平台 UI 线程上调用 `StoreContext.RequestRateAndReviewAppAsync()`，
使用当前 Flutter 根 HWND 初始化 StoreContext。通过 C++/WinRT 协程等待，
不阻塞 UI，也不采用 30 秒商品查询超时。支持 Windows 10 1809+、Windows 11，
要求关联商店的 MSIX、有效 Store 许可证和非管理员进程。

| `StoreReviewResult` 字段 | 类型 | 说明 |
| --- | --- | --- |
| `status` | `StoreReviewStatus` | `succeeded`、`canceledByUser`、`networkError`、`error` |
| `updatedExistingReview` | `bool?` | 成功响应 `data.updated`；true 修改、false 新评价、null 未知 |
| `extendedErrorCode` | `String?` | 非 S_OK HRESULT（例如 `0x80072EE7`），否则 null |
| `extendedJsonData` | `String?` | 完整原始 JSON，可能为空或格式错误 |

只有原生成功状态及 JSON `status == "success"`、`data.updated` 为布尔值时才返回
`updatedExistingReview`。不以官方 `WasUpdated` 属性替代 JSON 含义；该属性仅以
`wasUpdated` 保留在原生通道载荷中，非 Dart 业务模型字段。未知状态和非法通道
字段抛出 `FormatException`。系统不支持接口时返回 `0x80004001`，窗口无效返回
`0x80070578`，线程不符返回 `0x8001010E`，其他原生异常保留 HRESULT 或
`native_error`，均为 `PlatformException`。

同一插件实例的评价和购买弹窗互斥。进行中为购买时返回
`purchase_in_progress`，进行中为评价时返回 `review_in_progress`，原生调用结束后
可以重试。插件销毁时请求被取消并以 `plugin_disposed` 收尾，迟到结果不会重复回传。

本 API 不查询历史评价，不获取星级或正文，不维护“已评价”标记。需要本地记录时由
业务层在 `succeeded` 后自行持久化。完整使用代码见 [README](../README.md)，
真实 MSIX 验证步骤见 [example](../example/README.md)。

### makePurchase

```dart
Future<StorePurchaseStatus?> makePurchase(String storeId)
```

打开 Microsoft Store 购买界面。`storeId` 必须是非空的 Product Store ID，否则抛出 `ArgumentError`。

返回值：

| 值 | 含义 |
| --- | --- |
| `succeeded` | 购买成功 |
| `alreadyPurchased` | 已拥有该 Durable 商品 |
| `notPurchased` | 用户取消或购买未完成 |
| `networkError` | 网络错误 |
| `serverError` | Microsoft Store 服务错误 |
| `null` | 原生端返回了当前版本不认识的状态值 |

Flutter `PlatformException` 会保留原生 HRESULT 和错误信息，调用方应捕获并记录 `code`、`message`、`details`。

### makePurchaseDetailed

```dart
Future<StorePurchaseDetails> makePurchaseDetailed(String storeId)
```

打开 Microsoft Store 购买界面，并同时返回 `status` 与可选的
`extendedErrorCode`。当 Store 返回 `networkError`、`serverError` 等完成状态时，
该状态不会被 HRESULT 覆盖；扩展 HRESULT 以 `0x80000000` 形式单独保留。
StoreContext 初始化或通道调用本身失败时仍抛出 `PlatformException`。

插件一次只允许一个购买界面。前一个购买尚未结束时再次调用
`makePurchase` 或 `makePurchaseDetailed`，会抛出错误码为
`purchase_in_progress` 的 `PlatformException`。

### getProducts

```dart
Future<List<Product>> getProducts()
```

获取当前 Store 应用关联的商品。每个 `Product` 包含 Product Store ID、商品类型、价格、SKU、订阅周期、试用、Availability 和用户 collection 数据。没有商品时返回空列表。

### getUserCollection

```dart
Future<List<Product>> getUserCollection()
```

通过 [StoreContext.GetUserCollectionAsync](https://learn.microsoft.com/uwp/api/windows.services.store.storecontext.getusercollectionasync) 只读查询当前应用的 Durable 附加产品。结果可包含在售目录中没有的旧 SKU，其价格和可购选项可能缺失。没有持有记录时返回空列表，查询异常仍抛出。此调用不会弹出购买窗口。

```dart
Future<bool?> trialFor(WindowsIap store, StoreLicense license) async {
  final id = license.skuStoreId;
  if (id == null || id.isEmpty) return null;
  for (final product in await store.getUserCollection()) {
    for (final sku in product.skus) {
      if (sku.storeId == id) return sku.collectionData?.isTrial;
    }
  }
  return null;
}
```

仅对已核验有效的许可证使用。没有匹配、缺少字段或查询失败时，试用状态未知，不能推断已付费、已续订或授权失效。购买仍从 `getProducts()` 核价，授权仍查 `getAddonLicenses()`。请勿记录用户持有数据或原始 JSON。

普通导入即可使用。若使用 `show`，请包含扩展 `WindowsIapUserCollection`。保留客户端的静态类型 `WindowsIap` 或 `WindowsStoreIap`。现有 Fake 无需新增成员，需要替代查询时可额外实现 `WindowsIapCollectionProvider`。更新插件后需重新编译 Windows 原生代码，仅热重载无法注册新方法。

### checkPurchase

```dart
Future<bool> checkPurchase({String storeId = ''})
```

执行客户端权益检查。匹配以下任一标识：

- Product Store ID（推荐）；
- 完整 SKU Store ID；
- `AddOnLicenses` 集合 key；
- In-app offer token。

传空字符串时，只要任一 Add-on 许可证当前有效就返回 `true`。有效条件为许可证仍在 `AddOnLicenses` 中，且其 UTC 到期时间晚于当前时间。插件不会将 `StoreLicense.isActive` 作为会员依据，因为 Microsoft 文档说明 Add-on 的该属性当前始终为 `true`。

这是客户端便捷检查。离线缓存、设备时钟修改、退款、撤销、扣款重试、宽限期和自动续费开关必须由业务服务端处理。

### getAddonLicenses

```dart
Future<Map<String, StoreLicense>> getAddonLicenses()
```

返回 `StoreAppLicense.AddOnLicenses` 的结构化映射。使用 `StoreLicense.isCurrentlyEntitled()` 判断单个许可证当前是否有效。

### getAppLicense

```dart
Future<StoreAppLicense> getAppLicense()
```

返回应用许可证、试用信息和 Add-on 许可证集合。离线时 Windows 可能返回缓存数据，因此不应将它作为商业服务端的唯一凭据。

## 数据模型

### Product

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `title` / `description` | `String?` | 本地化标题和描述 |
| `price` | `String?` | 兼容旧 API 的格式化默认价格 |
| `inCollection` | `bool?` | 是否已有 SKU 在用户 collection 中 |
| `productKind` | `String?` | Durable、Consumable、UnmanagedConsumable 等商品类型 |
| `storeId` | `String?` | Product Store ID |
| `inAppOfferToken` | `String?` | 开发者配置的 offer token |
| `language` | `String?` | Store 本地化语言 |
| `storePrice` | `StorePrice?` | Product 级价格 |
| `skus` | `List<StoreSku>` | SKU 列表 |
| `extendedJsonData` | `String?` | Microsoft Store 原始扩展 JSON |

`isSubscription` 在任一 SKU 为订阅时返回 `true`。

### StoreSku

包含 `storeId`、本地化标题/描述/语言、`isInUserCollection`、`isSubscription`、`isTrial`、`customDeveloperData`、`price`、`subscriptionInfo`、`collectionData`、`availabilities` 和 `extendedJsonData`。

### StoreSubscriptionInfo

- `billingPeriod` 和 `billingPeriodUnit`：续费周期；
- `hasTrialPeriod`：是否有试用；
- `trialPeriod` 和 `trialPeriodUnit`：试用周期；
- `StoreDurationUnit`：`minute`、`hour`、`day`、`week`、`month`、`year` 或 `unknown`。

### StorePrice

提供 `currencyCode`、格式化/数值基础价、当前价、续订价、`isOnSale` 和 `saleEndsAt`。界面展示应优先使用 `formattedPrice` 或 `formattedRecurrencePrice`，避免自行拼接币种格式。

### StoreAvailability

包含 Availability Store ID、结束时间、对应价格和原始扩展 JSON。

### StoreCollectionData

包含获得时间、开始/结束时间、试用状态、剩余试用时长、campaign ID、developer offer ID 和扩展 JSON。

### StoreLicense

| 字段/方法 | 说明 |
| --- | --- |
| `productStoreId` | Product Store ID |
| `skuStoreId` | SKU Store ID |
| `inAppOfferToken` | Developer offer token |
| `expirationDateEpochMilliseconds` | UTC Unix 到期时间戳 |
| `expiresAt` | 转换后的 UTC `DateTime` |
| `isEntitled` | 原生端根据许可证存在性与到期时间计算的结果 |
| `isCurrentlyEntitled({DateTime? at})` | 在指定时间或当前时间进行客户端权益判断 |
| `isActive` | 仅为源码兼容保留，已废弃，禁止用于 Add-on 权益判断 |
| `extendedJsonData` | Microsoft Store 原始扩展 JSON |

### StoreAppLicense

包含应用的 `isActive`、`isTrial`、`skuStoreId`、`expiresAt`、`trialTimeRemaining`、`trialUniqueId`、`extendedJsonData` 和 `addOnLicenses`。

## 错误处理

```dart
try {
  final result = await store.makePurchaseDetailed(productStoreId);
  // 根据 result.status 更新 UI；成功后重新读取许可证。
  // result.extendedErrorCode 可用于分类诊断。
} on PlatformException catch (error) {
  // 记录必要的 code/message；不要默认上传许可证扩展 JSON 或用户标识。
}
```

原生 Microsoft Store 调用失败时会通过 `PlatformException` 返回；通道结构不符合预期时可能抛出 `FormatException`；空购买 ID 会抛出 `ArgumentError`。

## 商业服务端边界

不要把 Entra ID client secret、Microsoft Store 服务端访问令牌或 User Store ID key 放进此包或 Flutter 客户端。公开发布到 pub.dev 后，任何人都能读取包源码和应用二进制中的秘密。

建议业务流程：客户端购买成功后把业务用户 ID 和必要的 Store 标识发送给你的 HTTPS 服务端；服务端安全保存 Microsoft 凭据，调用 Microsoft Store Collections/Recurrence API；同时检查订阅状态和到期时间；把最终会员结果写入你自己的权益表，再向客户端返回短时有效的业务会话结果。

服务端通常还应保存：Product/SKU ID、用户与订阅的关联、订阅状态、到期时间、自动续费状态（接口提供时）、最后校验时间、最近错误以及退款/撤销结果。具体字段以你采用的 Microsoft Store 服务端 API 版本和响应为准。

## 迁移自 windows_iap

将依赖和导入改为：

```yaml
dependencies:
  windows_store_iap: ^0.3.0
```

```dart
import 'package:windows_store_iap/windows_store_iap.dart';
```

可以继续使用 `WindowsIap()`；也可以改为 `WindowsStoreIap()`。旧版 `StoreLicense.isActive` 不再代表订阅权益，请改用 `isCurrentlyEntitled()` 或 `checkPurchase()`。
