import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/provider_catalog.dart';
import '../state/providers_state.dart';
import 'local_model_service.dart';

enum LocalDownloadStatus { downloading, paused, verifying, failed, done }

class LocalDownloadState {
  const LocalDownloadState({
    required this.file,
    this.received = 0,
    this.total = 0,
    this.status = LocalDownloadStatus.downloading,
    this.error,
    this.history = const [],
  });

  final LocalModelFile file;
  final int received;
  final int total;
  final LocalDownloadStatus status;
  final String? error;
  final List<double> history;

  double get progress => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);

  LocalDownloadState copyWith({
    int? received,
    int? total,
    LocalDownloadStatus? status,
    String? error,
    List<double>? history,
  }) => LocalDownloadState(
    file: file,
    received: received ?? this.received,
    total: total ?? this.total,
    status: status ?? this.status,
    error: error,
    history: history ?? this.history,
  );
}

class LocalModelsState {
  const LocalModelsState({
    this.loaded = false,
    this.searching = false,
    this.repos = const [],
    this.installed = const [],
    this.downloads = const {},
    this.error,
    this.settings = const LocalInferenceSettings(),
    this.loadedId,
    this.loadingId,
    this.generating = false,
    this.output = '',
    this.serverPort,
    this.registered = false,
  });

  final bool loaded;
  final bool searching;
  final List<LocalModelRepo> repos;
  final List<InstalledLocalModel> installed;
  final Map<String, LocalDownloadState> downloads;
  final String? error;
  final LocalInferenceSettings settings;
  final String? loadedId;
  final String? loadingId;
  final bool generating;
  final String output;
  final int? serverPort;
  final bool registered;

  InstalledLocalModel? get loadedModel {
    for (final model in installed) {
      if (model.id == loadedId) return model;
    }
    return null;
  }

  LocalModelsState copyWith({
    bool? loaded,
    bool? searching,
    List<LocalModelRepo>? repos,
    List<InstalledLocalModel>? installed,
    Map<String, LocalDownloadState>? downloads,
    String? error,
    bool clearError = false,
    LocalInferenceSettings? settings,
    String? loadedId,
    bool clearLoaded = false,
    String? loadingId,
    bool clearLoading = false,
    bool? generating,
    String? output,
    int? serverPort,
    bool clearServer = false,
    bool? registered,
  }) => LocalModelsState(
    loaded: loaded ?? this.loaded,
    searching: searching ?? this.searching,
    repos: repos ?? this.repos,
    installed: installed ?? this.installed,
    downloads: downloads ?? this.downloads,
    error: clearError ? null : error ?? this.error,
    settings: settings ?? this.settings,
    loadedId: clearLoaded ? null : loadedId ?? this.loadedId,
    loadingId: clearLoading ? null : loadingId ?? this.loadingId,
    generating: generating ?? this.generating,
    output: output ?? this.output,
    serverPort: clearServer ? null : serverPort ?? this.serverPort,
    registered: registered ?? this.registered,
  );
}

class LocalModelsController extends Notifier<LocalModelsState> {
  final _store = LocalModelStore();
  final _engine = LocalInferenceEngine();
  final _cancelled = <String>{};
  LocalModelServer? _server;

  @override
  LocalModelsState build() {
    ref.onDispose(() {
      _engine.cancel();
      unawaited(_server?.stop());
    });
    Future<void>.microtask(_init);
    return const LocalModelsState();
  }

  Future<void> _init() async {
    final installed = await _store.loadRegistry();
    if (!ref.mounted) return;
    state = state.copyWith(loaded: true, installed: installed);
    await loadRecommended();
  }

  Future<void> loadRecommended() async {
    state = state.copyWith(searching: true, clearError: true);
    try {
      final repos = await _store.modelScope.recommended();
      if (ref.mounted) state = state.copyWith(searching: false, repos: repos);
    } catch (error) {
      if (ref.mounted) state = state.copyWith(searching: false, error: error.toString());
    }
  }

  Future<void> search(String query) async {
    state = state.copyWith(searching: true, clearError: true);
    try {
      final repos = await _store.modelScope.search(query);
      if (ref.mounted) state = state.copyWith(searching: false, repos: repos);
    } catch (error) {
      if (ref.mounted) state = state.copyWith(searching: false, error: error.toString());
    }
  }

  String _downloadKey(LocalModelFile file) => '${file.repoId}:${file.path}';

  Future<void> download(LocalModelFile file) async {
    final key = _downloadKey(file);
    _cancelled.remove(key);
    _setDownload(LocalDownloadState(file: file, total: file.sizeBytes));
    try {
      final installed = await _store.download(
        file,
        isCancelled: () => _cancelled.contains(key),
        onProgress: (received, total) {
          final current = state.downloads[key] ?? LocalDownloadState(file: file);
          final percent = total <= 0 ? 0.0 : received / total * 100;
          final history = [...current.history, percent];
          _setDownload(
            current.copyWith(
              received: received,
              total: total,
              status: received >= total && total > 0 ? LocalDownloadStatus.verifying : LocalDownloadStatus.downloading,
              history: history.length > 24 ? history.sublist(history.length - 24) : history,
            ),
          );
        },
      );
      final next = [...state.installed.where((m) => m.id != installed.id), installed];
      await _store.saveRegistry(next);
      _setDownload(
        (state.downloads[key] ?? LocalDownloadState(file: file)).copyWith(
          status: LocalDownloadStatus.done,
          received: installed.sizeBytes,
          total: installed.sizeBytes,
        ),
      );
      if (ref.mounted) state = state.copyWith(installed: next, clearError: true);
    } catch (error) {
      final current = state.downloads[key] ?? LocalDownloadState(file: file);
      _setDownload(
        current.copyWith(
          status: isDownloadPaused(error) ? LocalDownloadStatus.paused : LocalDownloadStatus.failed,
          error: isDownloadPaused(error) ? null : error.toString(),
        ),
      );
    }
  }

  void pause(LocalModelFile file) {
    _cancelled.add(_downloadKey(file));
  }

  Future<void> cancelDownload(LocalModelFile file) async {
    final key = _downloadKey(file);
    _cancelled.add(key);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await _store.deletePart(file);
    final next = {...state.downloads}..remove(key);
    state = state.copyWith(downloads: next);
  }

  Future<void> deleteInstalled(InstalledLocalModel model) async {
    if (state.loadedId == model.id) await unload();
    await _store.deleteInstalled(model);
    final next = state.installed.where((m) => m.id != model.id).toList();
    await _store.saveRegistry(next);
    state = state.copyWith(installed: next, registered: false);
  }

  Future<void> load(InstalledLocalModel model) async {
    state = state.copyWith(loadingId: model.id, clearError: true, output: '');
    try {
      await _engine.load(model);
      final port = await _ensureServer();
      state = state.copyWith(loadedId: model.id, clearLoading: true, serverPort: port, registered: false);
    } catch (error) {
      state = state.copyWith(clearLoading: true, error: error.toString());
    }
  }

  Future<void> unload() async {
    _engine.unload();
    await _server?.stop();
    _server = null;
    state = state.copyWith(clearLoaded: true, clearServer: true, generating: false, registered: false);
  }

  Future<int> _ensureServer() async {
    _server ??= LocalModelServer(
      engine: _engine,
      settings: () => state.settings,
      model: () => state.loadedModel ?? _engine.loaded,
    );
    return _server!.start();
  }

  Future<void> testChat(String prompt) async {
    final model = state.loadedModel;
    if (model == null || prompt.trim().isEmpty) return;
    state = state.copyWith(generating: true, output: '', clearError: true);
    final buffer = StringBuffer();
    try {
      await for (final event in _engine.generate(
        model: model,
        settings: state.settings,
        messages: [LocalChatMessage(role: 'user', content: prompt.trim())],
      )) {
        if (event.error != null) throw StateError(event.error!);
        buffer.write(event.delta);
        if (ref.mounted) state = state.copyWith(output: buffer.toString());
      }
    } catch (error) {
      if (ref.mounted) state = state.copyWith(error: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(generating: false);
    }
  }

  void stopGenerating() => _engine.cancel();

  void updateSettings(LocalInferenceSettings settings) {
    state = state.copyWith(settings: settings, registered: false);
  }

  Future<void> registerProvider() async {
    final model = state.loadedModel;
    if (model == null) return;
    final port = state.serverPort ?? await _ensureServer();
    final snapshot = ref.read(customProvidersProvider).value;
    CustomProvider? existing;
    for (final provider in snapshot?.providers ?? const <CustomProvider>[]) {
      if (provider.baseUrl.contains('127.0.0.1:$port') || provider.displayName == 'yusea-GO 本地模型') {
        existing = provider;
        break;
      }
    }
    final preset = providerPresetById('yusea-local')!;
    final draft = ProviderDraft(
      name: preset.name,
      api: ProviderApi.openaiCompletions,
      baseUrl: 'http://127.0.0.1:$port/v1',
      models: [
        ProviderModelSpec(
          id: model.modelId,
          name: model.displayName,
          contextWindow: state.settings.contextSize,
          maxTokens: state.settings.maxTokens,
          input: const ['text'],
        ),
      ],
    );
    await ref.read(providerActionsProvider).save(draft, existing: existing);
    state = state.copyWith(serverPort: port, registered: true, clearError: true);
  }

  void _setDownload(LocalDownloadState download) {
    if (!ref.mounted) return;
    state = state.copyWith(downloads: {...state.downloads, _downloadKey(download.file): download});
  }
}

final localModelsProvider = NotifierProvider<LocalModelsController, LocalModelsState>(LocalModelsController.new);
