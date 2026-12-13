import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../l10n/l10n.dart';
import '../../wechat/wechat_state.dart';
import '../chat/widgets/image_actions.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

class WechatPage extends ConsumerStatefulWidget {
  const WechatPage({super.key});

  @override
  ConsumerState<WechatPage> createState() => _WechatPageState();
}

class _WechatPageState extends ConsumerState<WechatPage> {
  final _qrKey = GlobalKey();
  final _pin = TextEditingController();
  final _test = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    _test.dispose();
    super.dispose();
  }

  Future<Uint8List> _qrPng() async {
    final boundary = _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('二维码还没有准备好');
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('二维码图片生成失败');
    return data.buffer.asUint8List();
  }

  String _phaseText(WechatState state) {
    final l10n = context.l10n;
    return switch (state.phase) {
      WechatLoginPhase.fetchingQr => l10n.yuseaProviderTestRunning,
      WechatLoginPhase.waiting => l10n.yuseaWechatWaiting,
      WechatLoginPhase.scanned => l10n.yuseaWechatScanned,
      WechatLoginPhase.needPin => l10n.yuseaWechatPinHint,
      WechatLoginPhase.connected => l10n.yuseaWechatConnected,
      WechatLoginPhase.expired => l10n.yuseaWechatRefreshQr,
      WechatLoginPhase.failed => state.error ?? l10n.commonFailedTryAgain,
      WechatLoginPhase.idle => l10n.yuseaWechatDisconnected,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final state = ref.watch(wechatProvider);
    final controller = ref.read(wechatProvider.notifier);
    final credentials = state.credentials;
    return AppPage.list(
      title: l10n.yuseaWechat,
      subtitle: Text(l10n.yuseaWechatSubtitle),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: YuseaGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const YuseaMark(size: 44, compact: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.connected ? l10n.yuseaWechatConnected : l10n.yuseaWechatDisconnected,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            _phaseText(state),
                            style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                          ),
                        ],
                      ),
                    ),
                    Icon(state.connected ? AppIcons.success : AppIcons.wechat, size: 24),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.yuseaWechatRisk,
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary, height: 1.45),
                ),
                if (state.error != null) ...[
                  const SizedBox(height: 12),
                  Text(state.error!, style: theme.textTheme.bodySmall?.copyWith(color: colors.danger)),
                ],
                if (state.pausedUntil != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.yuseaWechatSessionPaused,
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.warning),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (!state.connected) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: YuseaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.yuseaWechatLogin, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    l10n.yuseaWechatScanHint,
                    style: theme.textTheme.bodyMedium?.copyWith(color: colors.textTertiary, height: 1.45),
                  ),
                  const SizedBox(height: 16),
                  if (state.qrContent != null) ...[
                    Center(
                      child: RepaintBoundary(
                        key: _qrKey,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                          child: QrImageView(data: state.qrContent!, size: 232, backgroundColor: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        YuseaGlassButton(
                          label: l10n.yuseaWechatSaveQr,
                          icon: AppIcons.save,
                          primary: true,
                          onPressed: () => unawaited(saveImageToGallery(context, _qrPng, name: 'yusea-GO-wechat-qr')),
                        ),
                        YuseaGlassButton(
                          label: l10n.yuseaWechatShareQr,
                          icon: AppIcons.share,
                          onPressed: () => unawaited(shareImageFile(context, _qrPng, name: 'yusea-GO-wechat-qr')),
                        ),
                        YuseaGlassButton(
                          label: l10n.yuseaWechatRefreshQr,
                          icon: AppIcons.refresh,
                          onPressed: () => unawaited(controller.startLogin()),
                        ),
                      ],
                    ),
                  ] else
                    YuseaGlassButton(
                      label: l10n.yuseaWechatLogin,
                      icon: AppIcons.qrCode,
                      primary: true,
                      busy: state.phase == WechatLoginPhase.fetchingQr,
                      onPressed: state.phase == WechatLoginPhase.fetchingQr
                          ? null
                          : () => unawaited(controller.startLogin()),
                    ),
                  if (state.phase == WechatLoginPhase.needPin) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _pin,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: l10n.yuseaWechatPin, hintText: l10n.yuseaWechatPinHint),
                    ),
                    const SizedBox(height: 12),
                    YuseaGlassButton(
                      label: l10n.yuseaWechatConfirmPin,
                      icon: AppIcons.done,
                      primary: true,
                      onPressed: () => controller.submitPin(_pin.text),
                    ),
                  ],
                  if (state.qrContent != null) ...[
                    const SizedBox(height: 12),
                    TextButton(onPressed: controller.cancelLogin, child: Text(l10n.commonCancel)),
                  ],
                ],
              ),
            ),
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: YuseaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _InfoLine(label: l10n.yuseaWechatBotId, value: credentials!.botId),
                  _InfoLine(label: l10n.yuseaWechatUserId, value: credentials.userId),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.yuseaWechatAutoReply),
                    subtitle: Text(l10n.yuseaWechatAutoReplyHint),
                    value: state.autoReply,
                    onChanged: (value) => unawaited(controller.setAutoReply(value)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.yuseaWechatForeground),
                    subtitle: Text(l10n.yuseaWechatForegroundHint),
                    value: state.foreground,
                    onChanged: (value) => unawaited(controller.setForeground(value)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _test,
                    decoration: InputDecoration(labelText: l10n.yuseaWechatTest, hintText: l10n.yuseaWechatTestHint),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      YuseaGlassButton(
                        label: l10n.yuseaWechatSend,
                        icon: AppIcons.send,
                        primary: true,
                        busy: state.sending,
                        onPressed: state.sending ? null : () => unawaited(controller.sendTest(_test.text)),
                      ),
                      YuseaGlassButton(
                        label: l10n.yuseaWechatLogout,
                        icon: AppIcons.logout,
                        onPressed: () => unawaited(controller.logout()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Text(
            l10n.yuseaWechatRecent,
            style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        if (state.messages.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: YuseaGlassCard(child: Text(l10n.yuseaWechatNoMessages, textAlign: TextAlign.center)),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              children: [
                for (final (index, message) in state.messages.reversed.indexed) ...[
                  YuseaStaggered(
                    index: index,
                    child: YuseaGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(message.kind == 'voice' ? AppIcons.voice : AppIcons.chat, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  message.fromUserId,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.monoLabel(color: colors.textTertiary),
                                ),
                              ),
                              Text(
                                '${message.createdAt.hour.toString().padLeft(2, '0')}:${message.createdAt.minute.toString().padLeft(2, '0')}',
                                style: AppType.tabular(theme.textTheme.bodySmall!),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SelectableText(message.text, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 104, child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          Expanded(
            child: SelectableText(value, style: AppType.monoLabel(color: DshColors.of(context).textTertiary)),
          ),
        ],
      ),
    );
  }
}
