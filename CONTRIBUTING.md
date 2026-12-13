# 参与 yusea-GO

yusea-GO 是 ccch1mneyyy/dsh-Go 的二开项目，欢迎 Issue 与 Pull Request。

## 提 Issue

- Bug：写清机型、Android 版本、yusea-GO 版本、复现步骤；能附日志更好（App 内诊断导出前请确认已脱敏）。
- 功能建议：说清使用场景与期望行为。

## 提 Pull Request

1. 先开 Issue 或在现有 Issue 下说明打算改什么，避免撞车。
2. 改动尽量小而聚焦；新功能优先放新模块，少动核心，方便合并上游更新。
3. 提交前跑对应验证（见下表），并说明真机验证情况（没验就明说未验）。
4. 文案改动同步中英（`app/lib/l10n/parts/` 的 `*_zh.arb` 与 `*_en.arb`），改完跑 `python3 app/tool/l10n_merge.py`；指南改动改 `docs/guide/` 后跑 `python3 app/tool/guide_sync.py`。不要手改生成物（`app/lib/l10n/gen/` 等）。
5. 不要提交任何密钥、token、keystore 或个人数据。

## 本地验证

| 改动面 | 命令 |
|---|---|
| Flutter | `(cd app && flutter analyze && flutter test)` |
| Dart 包 | `(cd packages/<包名> && dart analyze && dart test)` |
| 运行时补丁 | `python3 -I runtime/tests/test_patch_dsh.py` |
| 插件 SDK | `(cd sdk/plugin-kit && npm test)` |
| 文案/指南生成 | `python3 app/tool/l10n_merge.py --check && python3 app/tool/guide_sync.py --check` |

构建方法见 README「构建」一节。手机操控、运行时启动、自更新等改动必须真机验证，CI 通过不等于真机可用。

## 许可证

提交即同意你的贡献以 AGPL-3.0 发布。品牌素材的说明见 [ASSETS.md](ASSETS.md)。
