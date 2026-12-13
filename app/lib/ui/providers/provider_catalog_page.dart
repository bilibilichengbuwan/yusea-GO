import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../state/provider_catalog.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'provider_form_page.dart';
import 'provider_widgets.dart';

class ProviderCatalogPage extends StatefulWidget {
  const ProviderCatalogPage({super.key});

  @override
  State<ProviderCatalogPage> createState() => _ProviderCatalogPageState();
}

class _ProviderCatalogPageState extends State<ProviderCatalogPage> {
  String _query = '';

  void _openPreset(ProviderPreset preset) {
    Navigator.of(context).push(
      yuseaCardRoute<void>(
        builder: (_) => ProviderFormPage(preset: preset),
        settings: RouteSettings(name: 'provider-preset-${preset.id}'),
      ),
    );
  }

  void _openCustom() {
    Navigator.of(context).push(yuseaCardRoute<void>(builder: (_) => const ProviderFormPage()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final results = searchProviderPresets(_query);
    return AppPage.list(
      title: l10n.yuseaProviderCatalog,
      subtitle: Text(l10n.yuseaProviderCatalogSubtitle),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: YuseaGlassCard(
            padding: const EdgeInsets.all(16),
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
                            l10n.yuseaProviderPresetCount(providerPresets.length),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${providerPresets.where((p) => p.local).length} ${l10n.yuseaProviderLocal} · ${providerPresets.where((p) => !p.requiresKey).length} ${l10n.yuseaProviderNoKey}',
                            style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                          ),
                        ],
                      ),
                    ),
                    YuseaRollingNumber(value: providerPresets.length, style: theme.textTheme.headlineSmall),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  autocorrect: false,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: l10n.yuseaProviderSearch,
                    prefixIcon: const Icon(AppIcons.search, size: 20),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.commonClear,
                            onPressed: () => setState(() => _query = ''),
                            icon: const Icon(AppIcons.close, size: 18),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                YuseaLineChart(
                  values: [
                    providerPresets.length * 0.35,
                    providerPresets.length * 0.52,
                    providerPresets.length * 0.68,
                    providerPresets.length.toDouble(),
                  ],
                  height: 56,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: YuseaGlassCard(
            heroTag: 'provider-custom',
            onTap: _openCustom,
            child: Row(
              children: [
                const Icon(AppIcons.add, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.yuseaProviderCustom, style: theme.textTheme.titleMedium),
                      Text(
                        'OpenAI · Anthropic · Gemini · Responses',
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                      ),
                    ],
                  ),
                ),
                const Icon(AppIcons.forward, size: 18),
              ],
            ),
          ),
        ),
        if (results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              l10n.yuseaProviderNoResults,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.textTertiary),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              children: [
                for (final (index, preset) in results.indexed) ...[
                  YuseaStaggered(
                    index: index,
                    child: YuseaGlassCard(
                      heroTag: 'provider-preset-${preset.id}',
                      onTap: () => _openPreset(preset),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Monogram(preset.name, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(preset.name, style: theme.textTheme.titleMedium),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    preset.protocol.label,
                                    preset.host,
                                    preset.local
                                        ? l10n.yuseaProviderLocal
                                        : (preset.requiresKey ? l10n.yuseaProviderNeedsKey : l10n.yuseaProviderNoKey),
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${l10n.yuseaProviderModelsLabel}: ${preset.models.take(3).join(', ')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.monoLabel(color: colors.textTertiary).copyWith(height: 1.35),
                                ),
                                if (preset.note != null) ...[
                                  const SizedBox(height: 4),
                                  Text(preset.note!, style: theme.textTheme.bodySmall?.copyWith(color: colors.warning)),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(AppIcons.forward, size: 18),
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
