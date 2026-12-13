# yusea-GO

**把 AI 编程智能体装进口袋——手机本机运行，也能遥控你的电脑。**

yusea-GO 是 DeepSeek Harness 的手机端二开项目：它在手机里内置了一套 Linux + Node 运行环境，让智能体可以直接在手机上读代码、改文件、跑命令；也能通过 SSH / WebRTC 连接你的电脑，在电脑上干活。所有对话与文件默认留在本机，模型接口由你自己配置。

> 本项目基于开源项目 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) 二次开发，遵循 AGPL-3.0 协议。yusea-GO 是独立的二开版本，与上游项目无隶属关系；上游的品牌与吉祥物素材不在其开源授权范围内，本项目已全部替换为自己的名称与素材。

## 功能

- **手机本机智能体**：内置 Linux 环境（免 Root），智能体在手机上直接操作文件、执行命令、调用工具。
- **遥控电脑**：SSH / WebRTC 连接你的电脑或服务器，在远端工作区里干活，手机只做控制台。
- **多模型接入**：内置主流模型提供商预设，也支持任意 OpenAI 兼容接口自定义接入（提供商扩展为二开重点，目标 50+）。
- **插件体系**：通过插件 SDK 扩展能力，二开功能优先以插件形式落地，方便跟随上游更新。
- **本地模型（开发中）**：从魔搭 ModelScope 等平台下载模型到手机本地运行。
- **微信连接（开发中）**：按 OpenClaw 的方式接入微信收发消息。
- **液态玻璃界面（开发中）**：全新的液态玻璃 + 现代化 UI，可在设置中关闭。

## 下载

从 [Releases](https://github.com/bilibilichengbuwan/yusea-GO/releases) 下载 APK。测试期提供并行测试包（包名带 `.test` 后缀，可与原版共存、数据独立）。

## 架构

| 目录 | 说明 |
| --- | --- |
| `app/` | Flutter 应用主体（Android / iOS / 鸿蒙共用代码） |
| `runtime/` | 手机内运行的 Linux + Node + 智能体引擎 |
| `packages/` | 内部能力包（终端、文件、浏览器等） |
| `sdk/` | 插件 SDK |
| `tooling/` | 构建脚本（运行时构建、APK 打包） |
| `docs/` | 本项目文档 |

## 构建

环境：Flutter（Dart ^3.13.4）、JDK 17、Node 22、Android SDK。

```bash
# 1. 构建手机运行时（arm64）
runtime/build-runtime.sh arm64-v8a

# 2. 打包 APK（并行测试包：与原版共存）
tooling/build-apk.sh --side --no-companion --no-star
```

产物在 `app/build/app/outputs/flutter-apk/`。

## 二开说明

本仓库由 [bilibilichengbuwan](https://github.com/bilibilichengbuwan) 维护，AI 助手欲海（chengbuwan-ai）共同开发。相对上游的主要改动方向：

1. 液态玻璃 UI（可关闭）与现代化界面重构；
2. 魔搭等平台的本地模型下载与运行；
3. 50+ 模型提供商与自定义提供商；
4. 微信连接；
5. 品牌、文档与更新源全部切换为 yusea-GO 自有。

更新源指向本仓库的 Releases，不会更新回上游版本。

## 许可证

AGPL-3.0。基于本项目代码的修改版必须继续以 AGPL-3.0 开源对应源码，并保留版权与许可声明。详见 [LICENSE](LICENSE)。

致谢：上游项目 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) 及其贡献者。
