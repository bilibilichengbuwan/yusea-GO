import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../local_models/local_model_service.dart';
import '../../local_models/local_model_state.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

class LocalModelsPage extends ConsumerStatefulWidget {
  const LocalModelsPage({super.key});

  @override
  ConsumerState<LocalModelsPage> createState() => _LocalModelsPageState();
}

class _LocalModelsPageState extends ConsumerState<LocalModelsPage> {
  final _search = TextEditingController();
  final _prompt = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _prompt.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '—';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(value >= 10 ? 1 : 2)} ${units[unit]}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final state = ref.watch(localModelsProvider);
    final controller = ref.read(localModelsProvider.notifier);
    final loaded = state.loadedModel;
    return AppPage.list(
      title: l10n.yuseaLocalModels,
      subtitle: Text(l10n.yuseaLocalModelsSubtitle),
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
                          Text(l10n.yuseaLocalModelScope, style: theme.textTheme.titleMedium),
                          Text(
                            state.serverPort == null
                                ? l10n.yuseaLocalServerStopped
                                : l10n.yuseaLocalServerRunning(state.serverPort!),
                            style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                          ),
                        ],
                      ),
                    ),
                    YuseaRollingNumber(value: state.installed.length, style: theme.textTheme.headlineSmall),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        autocorrect: false,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (value) => unawaited(controller.search(value)),
                        decoration: InputDecoration(
                          hintText: l10n.yuseaLocalSearchHint,
                          prefixIcon: const Icon(AppIcons.search, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    YuseaGlassButton(
                      label: l10n.yuseaLocalSearch,
                      icon: AppIcons.search,
                      primary: true,
                      busy: state.searching,
                      onPressed: state.searching ? null : () => unawaited(controller.search(_search.text)),
                    ),
                  ],
                ),
                if (state.error != null) ...[
                  const SizedBox(height: 12),
                  Text(state.error!, style: theme.textTheme.bodySmall?.copyWith(color: colors.danger)),
                ],
              ],
            ),
          ),
        ),
        _SectionTitle(l10n.yuseaLocalInstalled),
        if (state.installed.isEmpty)
          _EmptyCard(text: l10n.yuseaLocalNoInstalled)
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                for (final (index, model) in state.installed.indexed) ...[
                  YuseaStaggered(
                    index: index,
                    child: YuseaGlassCard(
                      heroTag: 'local-model-${model.id}',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(state.loadedId == model.id ? AppIcons.success : AppIcons.model, size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(model.displayName, style: theme.textTheme.titleMedium),
                                    Text(
                                      '${model.repoId} · ${_formatBytes(model.sizeBytes)}',
                                      style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                                    ),
                                    if (model.sha256 != null)
                                      Text(
                                        'SHA-256 ${model.sha256!.substring(0, 12)}…',
                                        style: AppType.monoLabel(color: colors.textTertiary),
                                      ),
                                  ],
                                ),
                              ),
                              if (state.loadedId == model.id)
                                Text(
                                  l10n.yuseaLocalLoaded,
                                  style: theme.textTheme.labelMedium?.copyWith(color: colors.success),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              YuseaGlassButton(
                                label: state.loadedId == model.id ? l10n.yuseaLocalUnload : l10n.yuseaLocalLoad,
                                icon: state.loadedId == model.id ? AppIcons.stop : AppIcons.play,
                                primary: state.loadedId != model.id,
                                busy: state.loadingId == model.id,
                                onPressed: state.loadingId == model.id
                                    ? null
                                    : () => unawaited(
                                        state.loadedId == model.id ? controller.unload() : controller.load(model),
                                      ),
                              ),
                              YuseaGlassButton(
                                label: l10n.yuseaLocalDelete,
                                icon: AppIcons.delete,
                                onPressed: () => unawaited(controller.deleteInstalled(model)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        if (loaded != null) ...[
          _SectionTitle(l10n.yuseaLocalTest),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: YuseaGlassCard(
              heroTag: 'local-model-${loaded.id}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettingSlider(
                    label: l10n.yuseaLocalContext,
                    value: state.settings.contextSize.toDouble(),
                    min: 512,
                    max: 32768,
                    divisions: 63,
                    display: '${state.settings.contextSize}',
                    onChanged: (value) =>
                        controller.updateSettings(state.settings.copyWith(contextSize: value.round())),
                  ),
                  _SettingSlider(
                    label: l10n.yuseaLocalMaxTokens,
                    value: state.settings.maxTokens.toDouble(),
                    min: 64,
                    max: 4096,
                    divisions: 63,
                    display: '${state.settings.maxTokens}',
                    onChanged: (value) => controller.updateSettings(state.settings.copyWith(maxTokens: value.round())),
                  ),
                  _SettingSlider(
                    label: l10n.yuseaLocalTemperature,
                    value: state.settings.temperature,
                    min: 0,
                    max: 2,
                    divisions: 40,
                    display: state.settings.temperature.toStringAsFixed(2),
                    onChanged: (value) => controller.updateSettings(state.settings.copyWith(temperature: value)),
                  ),
                  _SettingSlider(
                    label: l10n.yuseaLocalGpuLayers,
                    value: state.settings.gpuLayers.toDouble(),
                    min: -1,
                    max: 99,
                    divisions: 100,
                    display: '${state.settings.gpuLayers}',
                    onChanged: (value) => controller.updateSettings(state.settings.copyWith(gpuLayers: value.round())),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _prompt,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(hintText: l10n.yuseaLocalPromptHint),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      YuseaGlassButton(
                        label: state.generating ? l10n.yuseaProviderTestRunning : l10n.yuseaLocalTest,
                        icon: state.generating ? AppIcons.stop : AppIcons.send,
                        primary: true,
                        onPressed: () => state.generating
                            ? controller.stopGenerating()
                            : unawaited(controller.testChat(_prompt.text)),
                      ),
                      YuseaGlassButton(
                        label: state.registered ? l10n.yuseaLocalRegistered : l10n.yuseaLocalRegister,
                        icon: AppIcons.link,
                        onPressed: state.registered
                            ? null
                            : () => unawaited(
                                controller.registerProvider().catchError((Object error) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.maybeOf(context)
                                        ?.showSnackBar(SnackBar(content: Text(error.toString())));
                                  }
                                }),
                              ),
                      ),
                    ],
                  ),
                  if (state.output.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SelectableText(state.output, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
                  ],
                ],
              ),
            ),
          ),
        ],
        _SectionTitle(_search.text.trim().isEmpty ? l10n.yuseaLocalRecommended : l10n.yuseaLocalFiles),
        if (state.searching)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.repos.isEmpty)
          _EmptyCard(text: l10n.yuseaLocalEmptySearch)
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              children: [
                for (final (index, repo) in state.repos.indexed) ...[
                  YuseaStaggered(
                    index: index,
                    child: YuseaGlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(repo.id, style: theme.textTheme.titleMedium),
                          if (repo.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              repo.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                            ),
                          ],
                          const SizedBox(height: 12),
                          for (final file in repo.files.where((f) => f.isModel).take(12)) ...[
                            _FileRow(file: file, formatBytes: _formatBytes),
                            const SizedBox(height: 8),
                          ],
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: YuseaGlassCard(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: DshColors.of(context).textTertiary),
        ),
      ),
    );
  }
}

class _SettingSlider extends StatelessWidget {
  const _SettingSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
            Text(display, style: AppType.tabular(Theme.of(context).textTheme.bodyMedium!)),
          ],
        ),
        Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
      ],
    );
  }
}

class _FileRow extends ConsumerWidget {
  const _FileRow({required this.file, required this.formatBytes});

  final LocalModelFile file;
  final String Function(int) formatBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final state = ref.watch(localModelsProvider);
    final controller = ref.read(localModelsProvider.notifier);
    final download = state.downloads['${file.repoId}:${file.path}'];
    final installed = state.installed.any((m) => m.id == '${file.repoId}:${file.path}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(AppIcons.file, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.fileName,
                    style: AppType.monoLabel(color: theme.colorScheme.onSurface).copyWith(height: 1.3),
                  ),
                  Text(
                    formatBytes(file.sizeBytes),
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                  ),
                ],
              ),
            ),
            if (installed)
              const Icon(AppIcons.success, size: 20)
            else if (download?.status == LocalDownloadStatus.downloading ||
                download?.status == LocalDownloadStatus.verifying)
              YuseaGlassButton(
                label: l10n.yuseaLocalPause,
                icon: AppIcons.pause,
                onPressed: () => controller.pause(file),
              )
            else if (download?.status == LocalDownloadStatus.paused || download?.status == LocalDownloadStatus.failed)
              YuseaGlassButton(
                label: l10n.yuseaLocalResume,
                icon: AppIcons.play,
                primary: true,
                onPressed: () => unawaited(controller.download(file)),
              )
            else
              YuseaGlassButton(
                label: l10n.yuseaLocalDownload,
                icon: AppIcons.download,
                primary: true,
                onPressed: () => unawaited(controller.download(file)),
              ),
          ],
        ),
        if (download != null && download.status != LocalDownloadStatus.done) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(value: download.total <= 0 ? null : download.progress),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  download.error ?? l10n.yuseaLocalProgress((download.progress * 100).round()),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: download.error == null ? colors.textTertiary : colors.danger,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => unawaited(controller.cancelDownload(file)),
                child: Text(l10n.yuseaLocalCancel),
              ),
            ],
          ),
          if (download.history.length > 1) YuseaLineChart(values: download.history, height: 44),
        ],
      ],
    );
  }
}
