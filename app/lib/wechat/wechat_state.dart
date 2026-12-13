import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local_models/local_model_state.dart';
import '../secrets/secure_storage.dart';
import '../state/provider_catalog.dart';
import '../state/provider_direct_client.dart';
import '../state/provider_keys.dart';
import '../state/providers_state.dart';
import '../state/settings_state.dart';
import 'ilink_client.dart';

enum WechatLoginPhase { idle, fetchingQr, waiting, scanned, needPin, connected, expired, failed }

class WechatState {
  const WechatState({
    this.loaded = false,
    this.credentials,
    this.phase = WechatLoginPhase.idle,
    this.qrContent,
    this.error,
    this.messages = const [],
    this.autoReply = true,
    this.foreground = false,
    this.polling = false,
    this.pausedUntil,
    this.sending = false,
  });

  final bool loaded;
  final WechatCredentials? credentials;
  final WechatLoginPhase phase;
  final String? qrContent;
  final String? error;
  final List<WechatIncomingMessage> messages;
  final bool autoReply;
  final bool foreground;
  final bool polling;
  final DateTime? pausedUntil;
  final bool sending;

  bool get connected => credentials?.isValid == true;

  WechatState copyWith({
    bool? loaded,
    WechatCredentials? credentials,
    bool clearCredentials = false,
    WechatLoginPhase? phase,
    String? qrContent,
    bool clearQr = false,
    String? error,
    bool clearError = false,
    List<WechatIncomingMessage>? messages,
    bool? autoReply,
    bool? foreground,
    bool? polling,
    DateTime? pausedUntil,
    bool clearPaused = false,
    bool? sending,
  }) => WechatState(
    loaded: loaded ?? this.loaded,
    credentials: clearCredentials ? null : credentials ?? this.credentials,
    phase: phase ?? this.phase,
    qrContent: clearQr ? null : qrContent ?? this.qrContent,
    error: clearError ? null : error ?? this.error,
    messages: messages ?? this.messages,
    autoReply: autoReply ?? this.autoReply,
    foreground: foreground ?? this.foreground,
    polling: polling ?? this.polling,
    pausedUntil: clearPaused ? null : pausedUntil ?? this.pausedUntil,
    sending: sending ?? this.sending,
  );
}

class WechatController extends Notifier<WechatState> {
  static const _credentialsKey = 'yusea_wechat_credentials_v1';
  static const _localTokensKey = 'yusea_wechat_local_tokens_v1';
  static const _syncKey = 'yusea_wechat_sync_v1';
  static const _prefsKey = 'yusea_wechat_prefs_v1';
  static const _foregroundChannel = MethodChannel('io.github.bilibilichengbuwan.yusea_go/wechat_background');

  final _client = IlinkClient();
  final _secure = const AppSecureStorage();
  int _loginEpoch = 0;
  int _pollEpoch = 0;
  String _cursor = '';
  final _contextTokens = <String, String>{};
  final _seenIds = <String>[];
  String? _pendingPin;
  String? _typingTicket;
  DateTime? _typingTicketAt;

  @override
  WechatState build() {
    ref.onDispose(() {
      _loginEpoch++;
      _pollEpoch++;
      unawaited(_setForeground(false));
    });
    Future<void>.microtask(_init);
    return const WechatState();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final prefsJson = _decodeMap(prefs.getString(_prefsKey));
    final sync = _decodeMap(prefs.getString(_syncKey));
    _cursor = sync['cursor']?.toString() ?? '';
    final contexts = sync['contextTokens'];
    if (contexts is Map) {
      for (final entry in contexts.entries) {
        if (entry.key is String && entry.value is String) _contextTokens[entry.key as String] = entry.value as String;
      }
    }
    final seen = sync['seenIds'];
    if (seen is List) _seenIds.addAll(seen.map((e) => e.toString()));
    final messages = <WechatIncomingMessage>[];
    final rawMessages = sync['messages'];
    if (rawMessages is List) {
      for (final item in rawMessages) {
        if (item is Map) messages.add(WechatIncomingMessage.fromStoredJson(item.cast<String, Object?>()));
      }
    }
    final credentials = await _readCredentials();
    if (!ref.mounted) return;
    state = state.copyWith(
      loaded: true,
      credentials: credentials,
      phase: credentials == null ? WechatLoginPhase.idle : WechatLoginPhase.connected,
      messages: messages,
      autoReply: prefsJson['autoReply'] != false,
      foreground: prefsJson['foreground'] == true,
    );
    if (credentials != null) {
      _client.useBaseUrl(credentials.baseUrl);
      if (state.foreground) await _setForeground(true);
      unawaited(_client.notifyStart(credentials));
      _startPolling();
    }
  }

  Future<void> startLogin() async {
    final epoch = ++_loginEpoch;
    _pendingPin = null;
    state = state.copyWith(phase: WechatLoginPhase.fetchingQr, clearError: true, clearQr: true);
    var refreshes = 0;
    try {
      while (epoch == _loginEpoch && refreshes <= 3) {
        final tokens = await _readLocalTokens();
        final qr = await _client.getBotQrCode(localTokens: tokens);
        if (epoch != _loginEpoch || !ref.mounted) return;
        state = state.copyWith(phase: WechatLoginPhase.waiting, qrContent: qr.content, clearError: true);
        final deadline = DateTime.now().add(const Duration(minutes: 8));
        var refresh = false;
        while (epoch == _loginEpoch && DateTime.now().isBefore(deadline)) {
          final pin = _pendingPin;
          _pendingPin = null;
          final poll = await _client.pollQrStatus(qr.qrcode, verifyCode: pin);
          if (epoch != _loginEpoch || !ref.mounted) return;
          switch (poll.status) {
            case WechatQrStatus.wait:
              state = state.copyWith(phase: WechatLoginPhase.waiting);
            case WechatQrStatus.scanned:
              state = state.copyWith(phase: WechatLoginPhase.scanned, clearError: true);
            case WechatQrStatus.needVerifyCode:
              state = state.copyWith(phase: WechatLoginPhase.needPin, clearError: true);
            case WechatQrStatus.verifyBlocked:
              state = state.copyWith(phase: WechatLoginPhase.expired, error: '验证码错误次数过多，正在换一张二维码');
              refresh = true;
            case WechatQrStatus.redirect:
              if (poll.redirectHost != null) _client.useBaseUrl('https://${poll.redirectHost}');
              state = state.copyWith(phase: WechatLoginPhase.scanned);
            case WechatQrStatus.alreadyBound:
              final existing = poll.credentials ?? await _readCredentials();
              if (existing == null) {
                throw const IlinkException('这个 ClawBot 已绑定，但本机没有可用凭证，请退出后重新扫码');
              }
              await _finishLogin(existing);
              return;
            case WechatQrStatus.confirmed:
              final credentials = poll.credentials;
              if (credentials == null) throw const IlinkException('微信已确认，但响应缺少 Bot 凭证');
              await _finishLogin(credentials);
              return;
            case WechatQrStatus.expired:
              state = state.copyWith(phase: WechatLoginPhase.expired, error: '二维码已过期，正在刷新');
              refresh = true;
            case WechatQrStatus.unknown:
              state = state.copyWith(phase: WechatLoginPhase.waiting);
          }
          if (refresh) break;
        }
        refreshes++;
      }
      if (epoch == _loginEpoch && ref.mounted) {
        state = state.copyWith(phase: WechatLoginPhase.failed, error: '二维码多次过期，请重新开始');
      }
    } catch (error) {
      if (epoch == _loginEpoch && ref.mounted) {
        state = state.copyWith(phase: WechatLoginPhase.failed, error: error.toString());
      }
    }
  }

  void submitPin(String pin) {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) return;
    _pendingPin = trimmed;
    state = state.copyWith(phase: WechatLoginPhase.scanned, clearError: true);
  }

  void cancelLogin() {
    _loginEpoch++;
    state = state.copyWith(
      phase: state.connected ? WechatLoginPhase.connected : WechatLoginPhase.idle,
      clearQr: true,
      clearError: true,
    );
  }

  Future<void> logout() async {
    final credentials = state.credentials;
    _loginEpoch++;
    _pollEpoch++;
    if (credentials != null) await _client.notifyStop(credentials);
    await _setForeground(false);
    await _secure.delete(key: _credentialsKey);
    await _secure.delete(key: _localTokensKey);
    _cursor = '';
    _contextTokens.clear();
    _seenIds.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_syncKey);
    state = state.copyWith(
      clearCredentials: true,
      phase: WechatLoginPhase.idle,
      clearQr: true,
      messages: const [],
      polling: false,
      foreground: false,
      clearPaused: true,
      clearError: true,
    );
    await _savePrefs();
  }

  Future<void> setAutoReply(bool value) async {
    state = state.copyWith(autoReply: value);
    await _savePrefs();
  }

  Future<void> setForeground(bool value) async {
    state = state.copyWith(foreground: value);
    await _savePrefs();
    await _setForeground(value && state.connected);
  }

  Future<void> sendTest(String text) async {
    final credentials = state.credentials;
    if (credentials == null || text.trim().isEmpty) return;
    state = state.copyWith(sending: true, clearError: true);
    try {
      await _client.sendText(
        credentials,
        toUserId: credentials.userId,
        text: text.trim(),
        contextToken: _contextTokens[credentials.userId],
      );
    } catch (error) {
      if (ref.mounted) state = state.copyWith(error: error.toString());
    } finally {
      if (ref.mounted) state = state.copyWith(sending: false);
    }
  }

  Future<void> _finishLogin(WechatCredentials credentials) async {
    await _secure.write(key: _credentialsKey, value: jsonEncode(credentials.toJson()));
    final tokens = await _readLocalTokens();
    final nextTokens = [credentials.botToken, ...tokens.where((t) => t != credentials.botToken)].take(10).toList();
    await _secure.write(key: _localTokensKey, value: jsonEncode(nextTokens));
    _client.useBaseUrl(credentials.baseUrl);
    state = state.copyWith(
      credentials: credentials,
      phase: WechatLoginPhase.connected,
      clearQr: true,
      clearError: true,
    );
    if (state.foreground) await _setForeground(true);
    unawaited(_client.notifyStart(credentials));
    _startPolling();
  }

  void _startPolling() {
    final credentials = state.credentials;
    if (credentials == null) return;
    final epoch = ++_pollEpoch;
    state = state.copyWith(polling: true, clearPaused: true);
    unawaited(_pollLoop(epoch, credentials));
  }

  Future<void> _pollLoop(int epoch, WechatCredentials credentials) async {
    var failures = 0;
    while (epoch == _pollEpoch && ref.mounted) {
      final pausedUntil = state.pausedUntil;
      if (pausedUntil != null && DateTime.now().isBefore(pausedUntil)) {
        await _sleep(epoch, const Duration(seconds: 5));
        continue;
      }
      try {
        final updates = await _client.getUpdates(credentials, _cursor);
        if (epoch != _pollEpoch || !ref.mounted) return;
        failures = 0;
        if (updates.sessionTimedOut) {
          state = state.copyWith(
            pausedUntil: DateTime.now().add(const Duration(hours: 1)),
            error: '微信会话暂时不可用，1 小时后自动重试',
          );
          await _sleep(epoch, const Duration(seconds: 5));
          continue;
        }
        _cursor = updates.cursor;
        for (final message in updates.messages) {
          if (message.contextToken != null) _contextTokens[message.fromUserId] = message.contextToken!;
          if (_seenIds.contains(message.id)) continue;
          _seenIds.add(message.id);
          if (_seenIds.length > 10000) _seenIds.removeRange(0, _seenIds.length - 10000);
          final nextMessages = [...state.messages, message];
          state = state.copyWith(
            messages: nextMessages.length > 100 ? nextMessages.sublist(nextMessages.length - 100) : nextMessages,
            clearError: true,
          );
          await _saveSync();
          if (state.autoReply && message.fromUserId == credentials.userId) {
            unawaited(_autoReply(credentials, message));
          }
        }
        await _saveSync();
      } catch (error) {
        if (epoch != _pollEpoch || !ref.mounted) return;
        failures++;
        state = state.copyWith(error: error.toString());
        await _sleep(epoch, failures >= 3 ? const Duration(seconds: 30) : const Duration(seconds: 2));
      }
    }
    if (ref.mounted && epoch == _pollEpoch) state = state.copyWith(polling: false);
  }

  Future<void> _sleep(int epoch, Duration duration) async {
    final end = DateTime.now().add(duration);
    while (epoch == _pollEpoch && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _autoReply(WechatCredentials credentials, WechatIncomingMessage message) async {
    Timer? keepAlive;
    try {
      final ticket = await _typingTicketFor(credentials);
      if (ticket != null) {
        await _client.sendTyping(credentials, userId: message.fromUserId, ticket: ticket, typing: true);
        keepAlive = Timer.periodic(const Duration(seconds: 5), (_) {
          unawaited(_client.sendTyping(credentials, userId: message.fromUserId, ticket: ticket, typing: true));
        });
      }
      final reply = await _generateReply(message.text);
      keepAlive?.cancel();
      if (ticket != null) {
        await _client.sendTyping(credentials, userId: message.fromUserId, ticket: ticket, typing: false);
      }
      if (reply.trim().isEmpty) return;
      await _client.sendText(
        credentials,
        toUserId: message.fromUserId,
        text: reply.trim(),
        contextToken: message.contextToken ?? _contextTokens[message.fromUserId],
      );
    } catch (error) {
      keepAlive?.cancel();
      if (ref.mounted) state = state.copyWith(error: error.toString());
    }
  }

  Future<String?> _typingTicketFor(WechatCredentials credentials) async {
    final at = _typingTicketAt;
    if (_typingTicket != null && at != null && DateTime.now().difference(at) < const Duration(hours: 24)) {
      return _typingTicket;
    }
    _typingTicket = await _client.getTypingTicket(credentials, credentials.userId);
    _typingTicketAt = DateTime.now();
    return _typingTicket;
  }

  Future<String> _generateReply(String prompt) async {
    final local = ref.read(localModelsProvider);
    final localModel = local.loadedModel;
    if (localModel != null && local.serverPort != null) {
      return ProviderDirectClient().complete(
        ProviderDirectRequest(
          protocol: YuseaProviderProtocol.openai,
          baseUrl: 'http://127.0.0.1:${local.serverPort}/v1',
          model: localModel.modelId,
          maxTokens: local.settings.maxTokens,
          temperature: local.settings.temperature,
          messages: [ProviderChatMessage(role: 'user', content: prompt)],
        ),
      );
    }
    final settings = ref.read(settingsProvider);
    if (settings.hasApiKey) {
      final preset = providerPresetById('deepseek')!;
      return ProviderDirectClient().complete(
        ProviderDirectRequest(
          protocol: preset.protocol,
          baseUrl: preset.baseUrl,
          apiKey: settings.apiKey,
          model: preset.models.first,
          maxTokens: 512,
          messages: [ProviderChatMessage(role: 'user', content: prompt)],
        ),
      );
    }
    final snapshot = ref.read(customProvidersProvider).value;
    final keys = await ref.read(providerKeyVaultProvider).readAll();
    for (final provider in snapshot?.providers ?? const <CustomProvider>[]) {
      if (provider.models.isEmpty) continue;
      final key = keys[provider.id] ?? '';
      if (provider.apiKeyEnv != null && key.isEmpty) continue;
      final protocol = switch (provider.api) {
        ProviderApi.anthropicMessages => YuseaProviderProtocol.anthropic,
        ProviderApi.openaiResponses => YuseaProviderProtocol.responses,
        _ =>
          provider.baseUrl.contains('generativelanguage.googleapis.com')
              ? YuseaProviderProtocol.gemini
              : YuseaProviderProtocol.openai,
      };
      return ProviderDirectClient().complete(
        ProviderDirectRequest(
          protocol: protocol,
          baseUrl: provider.baseUrl,
          apiKey: key,
          model: provider.models.first.id,
          headers: provider.headers,
          maxTokens: 512,
          messages: [ProviderChatMessage(role: 'user', content: prompt)],
        ),
      );
    }
    throw StateError('没有可用于自动回复的模型：请先加载本地模型，或配置 DeepSeek / 自定义提供商');
  }

  Future<WechatCredentials?> _readCredentials() async {
    try {
      final raw = await _secure.read(key: _credentialsKey);
      if (raw == null || raw.isEmpty) return null;
      final credentials = WechatCredentials.fromJson(_decodeMap(raw));
      return credentials.isValid ? credentials : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> _readLocalTokens() async {
    try {
      final raw = await _secure.read(key: _localTokensKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).take(10).toList();
    } catch (_) {}
    return const [];
  }

  Future<void> _saveSync() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _syncKey,
      jsonEncode({
        'cursor': _cursor,
        'contextTokens': _contextTokens,
        'seenIds': _seenIds,
        'messages': [for (final message in state.messages) message.toJson()],
      }),
    );
  }

  Future<void> _savePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode({'autoReply': state.autoReply, 'foreground': state.foreground}));
  }

  Future<void> _setForeground(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _foregroundChannel.invokeMethod<void>(enabled ? 'start' : 'stop');
    } catch (_) {
      // The Dart poll loop still runs while the app process is alive.
    }
  }

  Map<String, Object?> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      return const {};
    }
    return const {};
  }
}

final wechatProvider = NotifierProvider<WechatController, WechatState>(WechatController.new);
