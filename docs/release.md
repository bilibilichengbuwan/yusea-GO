# yusea-GO 发版流程

## 版本与渠道

- 版本号：`app/pubspec.yaml` 的 version name 是占位，实际 versionCode 由构建分钟生成（`tooling/build_number.py`），保证新包能覆盖旧包；发版时用 `--build-name` 指定对外版本号。
- 渠道：只走 GitHub Releases（仓库 bilibilichengbuwan/yusea-GO）。App 内更新检查同一来源（`app/lib/update/update_config.dart`），无第三方镜像与渠道服务。
- 包形态：基线与测试期发 `--side` 并行包（包名 `.test` 后缀、应用名「yusea-GO 测试」），与原版 dsh-Go 共存、数据独立；正式版切正式包名与正式签名（见 [yusea-signing.md](yusea-signing.md)）。

## 本地发版构建

环境：Flutter 3.47.7、JDK 17、Node 24、Android SDK。

```bash
bash runtime/build-runtime.sh arm64-v8a
tooling/build-apk.sh --side --no-companion --no-star --build-name <版本号>
```

产物在 `app/build/app/outputs/flutter-apk/`。发版前计算校验和：

```bash
cd app/build/app/outputs/flutter-apk
sha256sum *.apk > SHA256SUMS
```

## 云端构建（备份）

`.github/workflows/yusea-build.yml` 在 push main、手动触发与打 `v*` tag 时运行：装 JDK 17 / Node 24 / Flutter 3.47.7，构建运行时与 APK，上传 artifact；tag 时自动建 Release 并附 APK 与 SHA256SUMS。

## 发版清单

1. 确认 `flutter analyze` 与相关测试通过；真机装一遍新包（能打开、能配模型、能跑一轮对话、更新检查指向本仓库）。
2. 更新 `docs/changelog.md`。
3. 打 tag（`v<版本号>`），或在 GitHub 手动建 Release：附 APK + SHA256SUMS，写明与上一版的差异、签名形态（debug/正式）、已知限制。
4. Release 正文注明：本项目为 ccch1mneyyy/dsh-Go 的二开，AGPL-3.0，源码即本仓库。

## 签名

基线包用 debug 签名（可安装、不可覆盖正式版）。正式签名的一次性配置见 [yusea-signing.md](yusea-signing.md)：仓库所有者在 Secrets 里添加 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD` 后，CI 与本地正式构建改用正式签名；keystore 文件永不进仓库。
