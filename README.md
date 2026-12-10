# CarWithin 长安启源 A07 CarPlay / ICCOA CarLink 适配资料

本仓库整理 **iPhone 上运行的 CarPlay → 长安启源 A07 原车 ICCOA CarLink** 的适配源码、连接说明与实测记录，供对此方案感兴趣的车友和开发者查阅、研究与复用。车机无需另装 APK，也不需要第二部安卓手机。

**仓库状态：资料留存，不再维护。**

仓库提供适配补丁、源码参考和实测记录，使用时需整合到对应上游工程。安装包不在本仓库提供。当前验证范围见下表。

## 实车环境

| 项目 | 当前记录 |
| --- | --- |
| 手机 | iPhone 16 Pro |
| iOS | 26.5 |
| 车型 | 2024 款长安启源 A07 |
| 车机系统 | 2.3 |
| 接收端 | 原车 ICCOA CarLink，应用版本尚未取得 |
| 适配基线 | QiYuan Link 0.2.17（21），基于 CarWithin v1.1.0 |
| 可选诊断 | 0.2.20（24）的 Wi-Fi 连续性日志增量 |

**2.3 是车机系统版本，不是已确认的 ICCOA CarLink 版本。** QiYuan Link 只是区分测试安装包的名称。

## 仓库结构

- `docs/`：连接说明、已知问题、技术说明与日志摘录。
- `materials/`：适配补丁与源码清单。
- `source-reference/`：可浏览的源码参考。

[下载仓库 ZIP](https://github.com/GongYuanQiang/CarWithin-A07-Adaptation/archive/refs/heads/main.zip)

## 文档

- [A07 连接说明](docs/A07连接说明.md)
- [优化内容与已知问题](docs/优化与已知问题.md)
- [关键调试问题与技术说明](docs/技术文件说明.md)
- [构建与复测说明](docs/构建与复测说明.md)
- [脱敏实车日志摘录](docs/实车日志摘录.md)

## 当前连接流程

**首次连接：打开车机 CarLink 页面 → App 扫描并选择车机 → 先输入车机当前显示的六位连接码 → App 发起连接并协商网络 → 加入协商出的 Wi-Fi → 完成认证 → 点击车机应用图标进入 CarPlay。**

**再次连接：已有有效信任记录时可走快速认证；若车机重新要求连接码，按 App 提示输入。**

当前流程无需手机个人热点或其他起始网络。若签名配置缺少自动加入 Wi-Fi 的权限，需在 iPhone 系统设置里手动加入协商网络。

### 车机 Wi-Fi 名称设置

本车测试中，默认情况下车机热点会临时改为每轮协商的 Wi-Fi 名称，退出连接后恢复原始名称（如 `A07`）。手动将车机热点设为 `DIRECT-ICCOA-…` 格式后，后续协商名称保持一致，减少了连接操作。

建议使用这台车此前实际协商出的完整名称；`…` / `XXX` 为示例占位。实际连接使用 App 本轮返回的名称与密码。此操作记录来自上述测试环境，车机内部的判定规则尚未确认。

## 实测结果与已知限制

已有实车反馈确认 0.2.17 能显示 CarPlay、铺满投屏区域，切换至手机相机后本轮连接继续保持。

现有实现的限制与未验证项：

- 当前输出为 **1280×640 / 30 FPS / H.264**，画面清晰度不足，尚无原生 2K 实车验证。
- 连接成功后，仍需手动点击车机上的投屏应用图标；自动进入 CarPlay 尚未可靠实现。
- 重连、热点复用、退出恢复与长时间后台仍需更完整验证。
- 定位未授权时唤醒 Siri 曾导致 App 崩溃并断链；授权后恢复，尚无崩溃栈确认根因。
- 触控、音频／通话、方向盘按键等尚无完整逐项验收记录。

0.2.18 的自动尺寸、手动边距和拖拽实验曾导致黑屏，已经撤回，未纳入本仓库的稳定适配补丁。

## 源码与补丁

| 材料 | 用途 |
| --- | --- |
| [核心适配补丁](materials/A07核心适配.patch) | 相对真实 CarWithin v1.1.0 基线的 42 文件适配 |
| [可选 Wi-Fi 诊断增量](materials/可选WiFi诊断增量.patch) | 在稳定适配后比较两轮请求／返回名称是否变化 |
| [工具链兼容参考](materials/工具链兼容参考.patch) | 独立列出的编译器兼容修正，并非 A07 业务功能 |
| [可浏览源码快照](source-reference/) | 52 个适配／构建参考／来源文件，不是完整工程 |
| [逐文件清单与散列](materials/源码清单.json) | 来源、职责分类及 SHA-256 |
| [核验记录](docs/核验记录.md) | 补丁应用、内容比对及材料筛选记录 |

上游基线：CarWithin `v1.1.0`，提交 `a4c926f8831bf954db70b84a8ff4d7e39862ba9b`。稳定适配快照来自 `55d11b863297a890af4c7ed1ac165772bd772e5b`，可选诊断来自 `4535b7c902ab287d8beeceb347de16bc140e56d1`。

核心补丁已在对应上游文件基线上应用，结果逐文件匹配稳定快照；两个可选补丁也已核对。实验工程已通过协议、真实视频转换、完整媒体启动／重连及 iPhone Release 编译。整合到其他上游版本后，需重新构建与实车复测。

建议按发现建链、A07 控制交互、媒体与收尾拆分评审。A07 的画布和音频等选择应按车型／能力隔离，避免影响其他 CarLink 车机。源码快照中的历史 README、版本号和命名是参考，最新使用结论以本仓库首页和 `docs/` 为准。

## 来源与许可

完整分工见[参考项目与来源](docs/参考项目与来源.md)。

- iOS 底座：[CarWithin v1.1.0](https://github.com/xmz28/CarWithin/tree/v1.1.0)。
- CarLink 协议与媒体实现：[OpenXPlay-Stream](https://github.com/OpenXPlay/OpenXPlay-Stream)，固定上游提交 `5bedbd0713d6262c6f58cdbb75e31c2aaca2b598`。
- ICCOA 应用目录与控制交互格式的研究参考：[MiAuto](https://github.com/PiggyBackBayonet/MiAuto) 的公开协议资料，以及 [FT 的相关车机反馈](https://github.com/OneAboveAll1964/ft-app/issues/11)。资料用于交互格式与实测现象对照。
- CarWithin 底座已有实现标注的来源包括 [PlayPort](https://github.com/youcci/playport)、[DiPlay](https://github.com/shihabal3amri/DiPlay) 和 [xcertplay](https://github.com/shilapi/xcertplay)，详细文件归属见第三方声明。
- 原有许可与第三方声明保留在 [LICENSE](LICENSE)、[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) 及源码参考文件中。

实车联调所需的有效 MFi 身份和 Apple 签名材料需自行准备。公开材料为源码、补丁及脱敏记录。

本仓库不是长安汽车、ICCOA 或 Apple 的官方产品。
