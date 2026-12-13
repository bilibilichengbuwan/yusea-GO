# yusea-GO 素材说明

yusea-GO 的源码以 AGPL-3.0 发布（见 [LICENSE](LICENSE)）。本页说明仓库内美术素材的来源与使用条件。

## 上游品牌素材（不在 AGPL 授权内，替换中）

本项目二开自 ccch1mneyyy/dsh-Go。上游的品牌标识与桌宠形象（上游品牌图形、Deepy 小鲸鱼、小粉鱼、鲸娘等）**不在 AGPL-3.0 授权范围内**，版权归上游作者所有。yusea-GO 的处理：

- 应用名、更新源、官方渠道入口已全部换成 yusea-GO 自己的；
- 构建跳过上游授权伙伴包（`--no-companion`）与求星贴纸（`--no-star`）；
- 仓库文档配图（上游首图、桌宠动图、社群二维码等）已删除；
- App 内仍残留的上游品牌图形与桌宠包（`app/assets/brand/`、`app/assets/pets/`、启动图标）正在替换为 yusea-GO 自有素材，正式版前全部换完；基线测试包中的残留仅作过渡，不代表授权。

鲸鱼尾巴图形（`app/assets/whale/`）中包含 DeepSeek 的官方图标，商标归 DeepSeek 所有，仅用于表明本应用连接 DeepSeek 服务；其余为基于它的二创。相关鲸鱼形象是上游的非官方形象，与 DeepSeek 无关。

## yusea-GO 自有素材

yusea-GO 新增的图标、吉祥物与界面素材由本项目原创，随源码以 AGPL-3.0 发布（另有说明的除外）。

## 第三方素材

- 伙伴小屋的 Live2D 素材不随仓库与 APK 分发：Cubism Core（Live2D 专有许可）、Cubism Web Framework（Live2D Open Software License）与角色模型以单独素材包形式在使用时下载，作者与授权写在素材包的 `character.json` 里并在 App 内显示。
- 代码、字体、图标与运行时组件的第三方声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 端上语音模型

语音通话的判停模型放在 `app/android/app/src/main/assets/speech/`，随 APK 打包，按各自许可证使用。重新下载并校验：`python3 app/tool/fetch_speech_models.py`。

| 文件 / 版本 | 固定来源 | SHA256 | 许可 |
|---|---|---|---|
| `silero_vad.onnx` / Silero VAD v6.2 | [snakers4/silero-vad, be95df9](https://raw.githubusercontent.com/snakers4/silero-vad/be95df9152c0d7618fa1edfeb296fc3dae32376f/src/silero_vad/data/silero_vad.onnx) | `1a153a22f4509e292a94e67d6f9b85e8deb25b4988682b7e174c65279d8788e3` | MIT；同目录 `silero-LICENSE.txt` |
| `smart-turn-v3.2-cpu.onnx` / smart-turn v3.2 int8 | [pipecat-ai/smart-turn-v3, f766f81](https://huggingface.co/pipecat-ai/smart-turn-v3/resolve/f766f81d3cfdf7737ac64aad813d91bbfd56bf93/smart-turn-v3.2-cpu.onnx) | `2bb026316b14a660486a75b1733cd3fbab8c2fd0314dc9af7be49f8cca967e4f` | BSD-2-Clause；同目录 `smart-turn-LICENSE.txt` |

前端按 [smart-turn 官方推理示例](https://github.com/pipecat-ai/smart-turn/blob/main/inference.py) 使用 Whisper 8 秒特征（含补齐后的波形标准化 `do_normalize=True`）。Android / JVM 的 ONNX Runtime 固定 1.27.0（MIT）。
