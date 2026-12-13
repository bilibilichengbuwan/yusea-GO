# yusea-GO 正式签名说明

基线包（v0.1.0-baseline）使用 Android debug 签名，可直接安装测试，但不能作为长期正式版分发：
debug 签名的包与正式签名包互不覆盖，换签名需要卸载重装（数据会清）。

正式发布前，仓库所有者 bilibilichengbuwan 需要做一次性的签名配置：

1. 本地生成 keystore（只需一次，妥善备份，丢失后无法再发可覆盖升级的包）：

   ```bash
   keytool -genkeypair -v -keystore yusea-go-release.jks -alias yusea-go \
     -keyalg RSA -keysize 2048 -validity 10000
   ```

2. 把 keystore 转成 base64 文本：

   ```bash
   base64 -w0 yusea-go-release.jks > yusea-go-release.jks.b64
   ```

3. 在 GitHub 仓库 bilibilichengbuwan/yusea-GO 的
   Settings → Secrets and variables → Actions → New repository secret
   添加以下四个 Secret（名称必须完全一致）：

   - `ANDROID_KEYSTORE_BASE64`：第 2 步得到的 base64 文本
   - `ANDROID_KEYSTORE_PASSWORD`：keystore 密码
   - `ANDROID_KEY_ALIAS`：`yusea-go`
   - `ANDROID_KEY_PASSWORD`：key 密码（与 keystore 密码相同时填同一个）

4. 不要把 `.jks` 或 `.b64` 文件提交进仓库（`.gitignore` 已忽略 `*.jks`、`*.keystore`）。

Secret 配置完成后，CI 会自动改用正式签名构建（工作流里已预留分支），
正式包与基线 debug 包签名不同，首次切换需卸载基线包后安装。
