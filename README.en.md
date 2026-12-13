# yusea-GO

**An AI coding agent in your pocket — runs on your phone, and can remote-control your computer.**

yusea-GO is a fork of the DeepSeek Harness mobile app. It bundles a Linux + Node runtime inside the phone, so the agent can read code, edit files, and run commands directly on-device; it can also connect to your computer over SSH / WebRTC and work in a remote workspace. Conversations and files stay on your device by default, and you configure your own model endpoints.

> This project is a derivative of the open-source project [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go), licensed under AGPL-3.0. yusea-GO is an independent fork with no affiliation to upstream; upstream brand and mascot assets are not covered by its open-source license, and this project replaces them with its own name and assets.

## Features

- **On-device agent**: a built-in Linux environment (no root) lets the agent operate files, run commands, and call tools on the phone itself.
- **Remote control**: connect to your computer or server via SSH / WebRTC and work in a remote workspace from your phone.
- **Multi-model support**: presets for mainstream providers plus any OpenAI-compatible endpoint (expanding to 50+ providers is a fork priority).
- **Plugin system**: extend capabilities through the plugin SDK; fork features land as plugins where possible to ease upstream sync.
- **Local models (in progress)**: download models from ModelScope and other hubs to run on-device.
- **WeChat integration (in progress)**: send and receive WeChat messages following the OpenClaw approach.
- **Liquid Glass UI (in progress)**: a new liquid-glass, modern interface with an off switch in settings.

## Download

Get the APK from [Releases](https://github.com/bilibilichengbuwan/yusea-GO/releases). During testing we ship a side-by-side build (package suffix `.test`) that coexists with the original app with separate data.

## Architecture

| Directory | Description |
| --- | --- |
| `app/` | Flutter app (shared Android / iOS / HarmonyOS code) |
| `runtime/` | On-phone Linux + Node + agent engine |
| `packages/` | Internal capability packages (terminal, files, browser, …) |
| `sdk/` | Plugin SDK |
| `tooling/` | Build scripts (runtime build, APK packaging) |
| `docs/` | Project documentation |

## Build

Requirements: Flutter (Dart ^3.13.4), JDK 17, Node 22, Android SDK.

```bash
# 1. Build the on-phone runtime (arm64)
runtime/build-runtime.sh arm64-v8a

# 2. Package the APK (side-by-side test build)
tooling/build-apk.sh --side --no-companion --no-star
```

Output lands in `app/build/app/outputs/flutter-apk/`.

## About this fork

Maintained by [bilibilichengbuwan](https://github.com/bilibilichengbuwan) together with Yusea, his AI assistant (chengbuwan-ai). Main directions versus upstream:

1. Liquid Glass UI (optional) and a modern interface overhaul;
2. Local model downloads from ModelScope and other hubs;
3. 50+ model providers with custom provider support;
4. WeChat integration;
5. Branding, documentation, and update source switched to yusea-GO.

Updates point at this repository's Releases and never update back to upstream builds.

## License

AGPL-3.0. Derivatives must remain open source under AGPL-3.0 with copyright and license notices preserved. See [LICENSE](LICENSE).

Thanks to the upstream project [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) and its contributors.
