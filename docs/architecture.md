# yusea-GO 架构说明

本文是 yusea-GO 的代码地图：改功能前先按功能找到入口文件，只读相关源码与测试。源码与测试是事实源，本文与源码冲突时以源码为准。

yusea-GO 基于 ccch1mneyyy/dsh-Go v1.9.0 二次开发，整体分层沿用上游结构；二开新增模块按同一分层落位，尽量少动核心，方便后续合并上游更新。

## 总览

系统由四层组成：

1. **Flutter 共享层**（`app/lib/` + `packages/`）：界面、状态、业务逻辑，三端共用。入口链：`app/lib/main.dart` → `app/lib/app.dart` → `app/lib/ui/shell/root_gate.dart` → 三种模式（工作 / 伙伴 / 酒馆）。纯 Dart 包：`packages/dsh_client`（引擎 API 客户端）、`packages/dsh_remote`（SSH/Relay/WebRTC 远程传输）、`packages/dsh_tavern`（酒馆引擎）、`packages/dartssh2`（SSH）。
2. **平台通道层**：Dart 与原生之间以 `dsh/*` 命名的 MethodChannel/EventChannel，按平台能力降级；某通道不保证三端都有实现，改通道前先核对三端注册。
3. **原生宿主层**：Android（Kotlin，`app/android/`）、iOS（Swift，`app/ios/`）、鸿蒙（ArkTS，`app/ohos/`）。Android 是当前主要目标：`DshFlutterEngine.kt` 注册插件，PRoot/direct 两种方式运行手机内 Linux 运行时，手机操控走无障碍/Shizuku/ADB。
4. **引擎运行时层**：DeepSeek Harness 引擎跑在本机（127.0.0.1）或远程主机上。`runtime/` 负责构建手机内运行时（rootfs + Node + 引擎 + 补丁链 `runtime/patches/`），`runtime/bridge/dsh-go-bridge/` 是 App 与引擎之间的 HTTP/WS 桥（`/dsh-go/v1/*` 路由）。

云端部分：上游的 Cloudflare Worker（`services/share-worker/`，托管分享/市场/统计等）在 yusea-GO 基线版**不部署、不连接**，App 侧对应入口已关闭；代码保留在仓库中，后续自建服务时再启用。

## 仓库顶层地图

| 路径 | 职责 |
|---|---|
| `app/lib/` | Flutter 界面、状态与业务逻辑 |
| `app/android/` | Android Kotlin 宿主：引擎管理、手机操控、自更新 |
| `app/ios/`、`app/ohos/` | iOS / 鸿蒙宿主（基线版未验证） |
| `packages/` | 纯 Dart 包：引擎客户端、远程传输、酒馆、SSH |
| `runtime/` | 手机内运行时构建、引擎补丁、桥、媒体插件 |
| `sdk/plugin-kit/` | 原生插件 SDK（schema、校验器、测试宿主） |
| `examples/plugins/` | 插件示例与端到端测试 |
| `services/share-worker/` | 上游云端 Worker 代码（基线版未启用） |
| `market/` | 插件市场目录与索引构建（基线版未启用官方索引） |
| `site/` | 分享落地页静态站源码 |
| `tooling/` | 构建、打包、门禁与评测工具 |
| `docs/` | 本文档集：架构、设计记录、用户指南、插件指南、发版说明 |
| `.github/workflows/` | yusea-GO 的 CI（`yusea-build.yml`）；上游工作流存档在 `workflows-upstream/`（已停用） |

## 核心数据流

- **对话**：界面 → `app/lib/state/chat_state.dart` → 引擎 `POST /api/session/prompt`；下行事件经 WebSocket 多路复用（首帧 `ready`）→ transcript 应用 → 聊天列表渲染。业务错误以 HTTP 200 + `result.ok:false` 返回，与传输故障区分；事件序号严格连续，审批/提问按事件 ID 去重。
- **连接装配**：本机（127.0.0.1 token）、SSH 转发、Relay/WebRTC 隧道三条路统一收口到同一个客户端载体，`app/lib/state/hosts_state.dart` 与 `connection_state.dart` 管理主机与连接状态。
- **原生插件**：插件按 `sdk/plugin-kit` 契约注册，桥暴露 `/dsh-go/v1/*` 路由（能力、清单、视图、调用、文件、插件配置等），App 侧在 `app/lib/plugins/` 渲染与调度。
- **手机操控**：引擎发出工具调用 → Android 侧经 `SafetyGate` 审批门 → 无障碍/虚拟屏/shell 执行；失败不自动跨路线重放。
- **本地引擎生命周期**：唯一事实源在原生层（Android `RuntimeController.kt`），Dart 侧只镜像事件；分层升级事务替换引擎层并保留用户数据。
- **自更新**：只查本仓库 GitHub Releases（`app/lib/update/update_config.dart` 的 `updateRepo`），下载后校验 SHA-256 与签名再安装。
- **提供商直连**：预设目录只负责填充表单；保存仍走引擎注册（`ProviderActions.save`）与安全存储。表单内的直连测试与微信自动回复走 `ProviderDirectClient`，按协议分发到 `/chat/completions`、`/responses`、Anthropic `/messages` 或 Gemini `streamGenerateContent`，不经过引擎。
- **本地模型闭环**：ModelScope 搜索与文件列表 → `.part` 断点下载（Range 续传、SHA-256/GGUF 魔数校验）→ `fllama_cpp` 加载推理 → loopback `127.0.0.1` OpenAI 兼容服务 → 注册为本地提供商供引擎与直连层共用。推理内存与速度必须真机验证。
- **微信 ClawBot**：iLink 协议（`ilinkai.weixin.qq.com`）扫码绑定 → `getupdates` 长轮询（游标与 context_token 持久化、消息 ID 去重）→ 本地模型/DeepSeek/自定义提供商生成回复 → `sendmessage` 回送。仅支持用户本人 1:1 私聊，不做群聊与批量推送；Bot 凭证只存安全存储，永不写日志。Android 后台保活靠前台服务，仍受系统电池策略影响，必须真机验证。

## 按功能找文件

| 功能 | 先看哪里 |
|---|---|
| 外壳、模式、深链 | `app/lib/ui/shell/`、`app/lib/ui/modes/`、`app/lib/links/page_links.dart` |
| 对话与流式渲染 | `app/lib/ui/chat/`、`app/lib/state/chat_state.dart`、`packages/dsh_client/` |
| 模型与提供商 | `app/lib/ui/providers/`（含预设目录 `provider_catalog_page.dart`）、`app/lib/state/provider_catalog.dart`（63 个预设）、`app/lib/state/provider_direct_client.dart`（OpenAI/Responses/Anthropic/Gemini 直连与流式）、`app/lib/state/providers_state.dart`、`packages/dsh_client/lib/src/providers_api.dart` |
| 本地模型 | `app/lib/local_models/`（ModelScope 搜索/断点下载/校验、`fllama_cpp` 推理、loopback OpenAI 兼容服务）、`app/lib/ui/local_models/`；加载后经 `ProviderActions.save` 注册为本地提供商 |
| 微信连接 | `app/lib/wechat/`（iLink 扫码绑定、长轮询、发消息、自动回复）、`app/lib/ui/wechat/`；Android 前台服务 `app/android/.../wechat/WechatBackgroundService.kt`，通道 `io.github.bilibilichengbuwan.yusea_go/wechat_background` |
| 液态玻璃与品牌 | `app/lib/ui/theme/yusea_design.dart`（玻璃卡片/按钮/顶栏/底栏、错峰入场、数字滚动、紫色折线、`YuseaMark` 品牌图形）；开关在 `settings_state.dart` 的 `liquidGlassEnabled`，经 `app.dart` 汇入既有玻璃材质管线 |
| 本地引擎 | `app/lib/runtime/`、`app/android/.../runtime/`、`runtime/build-runtime.sh` |
| 远程主机 | `app/lib/ui/remote/`、`app/lib/state/hosts_state.dart`、`packages/dsh_remote/` |
| 手机操控 | `app/lib/ui/phone/`、`app/android/.../phone/` |
| 插件 | `app/lib/ui/plugins/`、`app/lib/plugins/`、`sdk/plugin-kit/` |
| 伙伴/酒馆/桌宠 | `app/lib/companion/`、`app/lib/tavern/`、`app/lib/pets/` |
| 语音 | `app/lib/speech/`、`app/lib/voice/`、`runtime/bridge/dsh-go-bridge/lib/speech.js` |
| 分享 | `app/lib/share_code/`、`app/lib/share_hosted/`（托管分享基线版关闭） |
| 更新 | `app/lib/update/`、`app/lib/state/update_state.dart` |
| 文案与指南 | `app/lib/l10n/parts/`（改这里）、`docs/guide/`（改这里，生成同步） |

## 工程约定

- **生成物不手改**：`app/lib/l10n/gen/` 由 `python3 app/tool/l10n_merge.py` 生成；`docs/guide/` 经 `python3 app/tool/guide_sync.py` 同步进 App 资源；回放查看器由 `python3 app/tool/make_replay_viewer.py` 生成。改输入后跑对应生成器并用 `--check` 校验。
- **状态归属**：跨页状态放 `app/lib/state/`，界面只通过 notifier 方法修改；`app/lib/ui/` 之外不 import `ui/`（`main.dart`/`app.dart` 除外）。
- **引擎补丁**：新补丁登记进 `runtime/patches/series` 与 `pins.json`，配回归测试。
- **真机验证**：手机操控、运行时启动、自更新等必须真机验，桌面测试与 CI 不能替代。
- **验证命令**：Flutter 改动跑 `(cd app && flutter analyze && flutter test)`；Dart 包在各自目录 `dart analyze && dart test`；运行时补丁跑 `python3 -I runtime/tests/test_patch_dsh.py`；插件 SDK 跑 `(cd sdk/plugin-kit && npm test)`。

## 文档索引

- 用户指南：`docs/guide/`（中英 + 鸿蒙版）
- 插件开发：`docs/plugins/`
- 设计记录：`docs/design/`（含鸿蒙专题 `docs/design/harmonyos/`）
- 发版：`docs/release.md`；签名：`docs/yusea-signing.md`；变更记录：`docs/changelog.md`
- 素材与授权：`ASSETS.md`、`THIRD_PARTY_NOTICES.md`
## 设计记录索引

以下为内部设计记录（基于上游设计整理，涉及上游在线服务的部分基线版未启用，见各文件头部说明）：

- [docs/design/bridge-contract.md](design/bridge-contract.md)
- [docs/design/companion-social.md](design/companion-social.md)
- [docs/design/companion.md](design/companion.md)
- [docs/design/delta-update.md](design/delta-update.md)
- [docs/design/dsh-ui-live-cards.md](design/dsh-ui-live-cards.md)
- [docs/design/dsh-ui-rich-replies.md](design/dsh-ui-rich-replies.md)
- [docs/design/libraries-fx.md](design/libraries-fx.md)
- [docs/design/media-generation.md](design/media-generation.md)
- [docs/design/native-plugins-protocol.md](design/native-plugins-protocol.md)
- [docs/design/native-plugins-views.md](design/native-plugins-views.md)
- [docs/design/pets.md](design/pets.md)
- [docs/design/phone-control.md](design/phone-control.md)
- [docs/design/phone-runtime.md](design/phone-runtime.md)
- [docs/design/plugin-config.md](design/plugin-config.md)
- [docs/design/plugin-seams.md](design/plugin-seams.md)
- [docs/design/polish-guide.md](design/polish-guide.md)
- [docs/design/roleplay.md](design/roleplay.md)
- [docs/design/sharing.md](design/sharing.md)
- [docs/design/theme-packs.md](design/theme-packs.md)
- [docs/design/usage-metrics.md](design/usage-metrics.md)
- [docs/design/voice-speech.md](design/voice-speech.md)
- [docs/design/whale-island.md](design/whale-island.md)
- [docs/design/workshop.md](design/workshop.md)
