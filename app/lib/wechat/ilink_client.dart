import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

class WechatCredentials {
  const WechatCredentials({required this.botToken, required this.botId, required this.userId, required this.baseUrl});

  final String botToken;
  final String botId;
  final String userId;
  final String baseUrl;

  Map<String, Object?> toJson() => {
    'bot_token': botToken,
    'ilink_bot_id': botId,
    'ilink_user_id': userId,
    'baseurl': baseUrl,
  };

  factory WechatCredentials.fromJson(Map<String, Object?> json) => WechatCredentials(
    botToken: json['bot_token']?.toString() ?? '',
    botId: json['ilink_bot_id']?.toString() ?? '',
    userId: json['ilink_user_id']?.toString() ?? '',
    baseUrl: json['baseurl']?.toString() ?? IlinkClient.defaultBaseUrl,
  );

  bool get isValid => botToken.isNotEmpty && botId.isNotEmpty && userId.isNotEmpty;
}

enum WechatQrStatus {
  wait,
  scanned,
  confirmed,
  expired,
  redirect,
  alreadyBound,
  needVerifyCode,
  verifyBlocked,
  unknown,
}

class WechatQrCode {
  const WechatQrCode({required this.qrcode, required this.content});

  final String qrcode;
  final String content;
}

class WechatQrPoll {
  const WechatQrPoll({required this.status, this.credentials, this.redirectHost, this.rawStatus = ''});

  final WechatQrStatus status;
  final WechatCredentials? credentials;
  final String? redirectHost;
  final String rawStatus;
}

class WechatIncomingMessage {
  const WechatIncomingMessage({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.text,
    required this.createdAt,
    this.contextToken,
    this.kind = 'text',
  });

  final String id;
  final String fromUserId;
  final String toUserId;
  final String text;
  final DateTime createdAt;
  final String? contextToken;
  final String kind;

  Map<String, Object?> toJson() => {
    'id': id,
    'from': fromUserId,
    'to': toUserId,
    'text': text,
    'at': createdAt.toIso8601String(),
    'kind': kind,
  };

  factory WechatIncomingMessage.fromStoredJson(Map<String, Object?> json) => WechatIncomingMessage(
    id: json['id']?.toString() ?? '',
    fromUserId: json['from']?.toString() ?? '',
    toUserId: json['to']?.toString() ?? '',
    text: json['text']?.toString() ?? '',
    createdAt: DateTime.tryParse(json['at']?.toString() ?? '') ?? DateTime.now(),
    kind: json['kind']?.toString() ?? 'text',
  );
}

class WechatUpdates {
  const WechatUpdates({required this.messages, required this.cursor, this.ret = 0, this.errcode});

  final List<WechatIncomingMessage> messages;
  final String cursor;
  final int ret;
  final int? errcode;

  bool get sessionTimedOut => ret == -14 || errcode == -14;
}

class IlinkException implements Exception {
  const IlinkException(this.message, {this.statusCode, this.ret});

  final String message;
  final int? statusCode;
  final int? ret;

  @override
  String toString() => statusCode == null ? message : 'HTTP $statusCode: $message';
}

/// Tencent iLink client for the official WeChat ClawBot channel.
///
/// This is a clean-room Dart implementation of the public protocol shape:
/// QR binding, long polling, text send, typing tickets, and lifecycle notices.
/// It never asks for a WeChat password and only supports the owner binding
/// their own ClawBot for 1:1 chat.
class IlinkClient {
  IlinkClient({http.Client? client, String baseUrl = defaultBaseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = _trimBase(baseUrl);

  static const defaultBaseUrl = 'https://ilinkai.weixin.qq.com';
  static const channelVersion = '3.0.1/yusea-go-1.0.0';
  static const botAgent = 'yusea-GO/1.0.0 (io.github.bilibilichengbuwan.yusea_go)';
  static const clientVersion = '196609'; // 3.0.1 as 0x00MMNNPP.

  final http.Client _client;
  String _baseUrl;
  final _random = Random.secure();

  String get baseUrl => _baseUrl;

  void useBaseUrl(String baseUrl) {
    if (baseUrl.trim().isNotEmpty) _baseUrl = _trimBase(baseUrl);
  }

  Future<WechatQrCode> getBotQrCode({List<String> localTokens = const []}) async {
    final json = await _post(
      '/ilink/bot/get_bot_qrcode',
      query: {'bot_type': '3'},
      body: {'local_token_list': localTokens.take(10).toList()},
      auth: false,
      timeout: const Duration(seconds: 15),
    );
    final qrcode = _string(json['qrcode'] ?? json['qr_code'] ?? json['qrcode_id']);
    final content = _string(json['qrcode_img_content'] ?? json['qrcodeImgContent'] ?? json['qr_content'] ?? qrcode);
    if (qrcode.isEmpty || content.isEmpty) throw const IlinkException('二维码响应缺少 qrcode');
    return WechatQrCode(qrcode: qrcode, content: content);
  }

  Future<WechatQrPoll> pollQrStatus(String qrcode, {String? verifyCode}) async {
    final json = await _get(
      '/ilink/bot/get_qrcode_status',
      query: {'qrcode': qrcode, if (verifyCode != null && verifyCode.isNotEmpty) 'verify_code': verifyCode},
      timeout: const Duration(seconds: 40),
    );
    final raw = _statusText(json);
    final status = _parseQrStatus(raw, json);
    final credentials = _credentialsFrom(json);
    return WechatQrPoll(
      status: status,
      credentials: credentials,
      redirectHost: _string(json['redirect_host'] ?? json['redirectHost']).isEmpty
          ? null
          : _string(json['redirect_host'] ?? json['redirectHost']),
      rawStatus: raw,
    );
  }

  Future<WechatUpdates> getUpdates(WechatCredentials credentials, String cursor) async {
    useBaseUrl(credentials.baseUrl);
    final json = await _post(
      '/ilink/bot/getupdates',
      body: {'get_updates_buf': cursor, 'base_info': _baseInfo()},
      credentials: credentials,
      timeout: const Duration(seconds: 45),
      allowBusinessError: true,
    );
    final ret = _int(json['ret']);
    final errcode = json['errcode'] == null ? null : _int(json['errcode']);
    if (ret != 0 && ret != -14 && errcode != -14) {
      throw IlinkException(_errorMessage(json), ret: ret);
    }
    final rawMessages = json['msgs'];
    final messages = <WechatIncomingMessage>[];
    if (rawMessages is List) {
      for (final item in rawMessages) {
        if (item is Map) {
          final parsed = _parseMessage(item.cast<String, Object?>());
          if (parsed != null) messages.add(parsed);
        }
      }
    }
    return WechatUpdates(
      messages: messages,
      cursor: _string(json['get_updates_buf'] ?? json['getUpdatesBuf'] ?? cursor),
      ret: ret,
      errcode: errcode,
    );
  }

  Future<void> sendText(
    WechatCredentials credentials, {
    required String toUserId,
    required String text,
    String? contextToken,
  }) async {
    useBaseUrl(credentials.baseUrl);
    final chunks = _chunks(text, 2000);
    for (final chunk in chunks) {
      final json = await _post(
        '/ilink/bot/sendmessage',
        body: {
          'msg': {
            'from_user_id': '',
            'to_user_id': toUserId,
            'client_id': _clientId(),
            'message_type': 2,
            'message_state': 2,
            if (contextToken != null && contextToken.isNotEmpty) 'context_token': contextToken,
            'item_list': [
              {
                'type': 1,
                'text_item': {'text': chunk},
              },
            ],
          },
          'base_info': _baseInfo(),
        },
        credentials: credentials,
        timeout: const Duration(seconds: 15),
        allowBusinessError: true,
      );
      final ret = _int(json['ret']);
      if (ret != 0) {
        if (ret == -2) throw const IlinkException('微信暂时不接受主动发送，请先在微信里给 ClawBot 发一条消息', ret: -2);
        throw IlinkException(_errorMessage(json), ret: ret);
      }
    }
  }

  Future<String?> getTypingTicket(WechatCredentials credentials, String userId) async {
    useBaseUrl(credentials.baseUrl);
    final json = await _post(
      '/ilink/bot/getconfig',
      body: {'ilink_user_id': userId, 'base_info': _baseInfo()},
      credentials: credentials,
      timeout: const Duration(seconds: 10),
      allowBusinessError: true,
    );
    if (_int(json['ret']) != 0) return null;
    final ticket = _string(json['typing_ticket'] ?? json['typingTicket']);
    return ticket.isEmpty ? null : ticket;
  }

  Future<void> sendTyping(
    WechatCredentials credentials, {
    required String userId,
    required String ticket,
    required bool typing,
  }) async {
    useBaseUrl(credentials.baseUrl);
    await _post(
      '/ilink/bot/sendtyping',
      body: {'ilink_user_id': userId, 'typing_ticket': ticket, 'status': typing ? 1 : 2, 'base_info': _baseInfo()},
      credentials: credentials,
      timeout: const Duration(seconds: 10),
      allowBusinessError: true,
    );
  }

  Future<void> notifyStart(WechatCredentials credentials) => _notify(credentials, '/ilink/bot/msg/notifystart');
  Future<void> notifyStop(WechatCredentials credentials) => _notify(credentials, '/ilink/bot/msg/notifystop');

  Future<void> _notify(WechatCredentials credentials, String path) async {
    useBaseUrl(credentials.baseUrl);
    try {
      await _post(
        path,
        body: {'base_info': _baseInfo()},
        credentials: credentials,
        timeout: const Duration(seconds: 10),
        allowBusinessError: true,
      );
    } catch (_) {
      // Lifecycle notices are best effort; message flow does not depend on them.
    }
  }

  Map<String, Object?> _baseInfo() => {'channel_version': channelVersion, 'bot_agent': botAgent};

  Map<String, String> _headers({WechatCredentials? credentials, bool json = true}) {
    final headers = <String, String>{
      if (json) 'content-type': 'application/json',
      'accept': 'application/json',
      'iLink-App-Id': 'bot',
      'iLink-App-ClientVersion': clientVersion,
    };
    if (credentials != null) {
      headers['AuthorizationType'] = 'ilink_bot_token';
      headers['Authorization'] = 'Bearer ${credentials.botToken}';
      headers['X-WECHAT-UIN'] = base64Encode(utf8.encode(_random.nextInt(0x100000000).toString()));
    }
    return headers;
  }

  Future<Map<String, Object?>> _get(
    String path, {
    Map<String, String> query = const {},
    required Duration timeout,
  }) async {
    final uri = Uri.parse('$_baseUrl$path').replace(queryParameters: query.isEmpty ? null : query);
    final response = await _client.get(uri, headers: _headers(json: false)).timeout(timeout);
    return _decode(response);
  }

  Future<Map<String, Object?>> _post(
    String path, {
    Map<String, String> query = const {},
    required Map<String, Object?> body,
    WechatCredentials? credentials,
    bool auth = true,
    required Duration timeout,
    bool allowBusinessError = false,
  }) async {
    final uri = Uri.parse('$_baseUrl$path').replace(queryParameters: query.isEmpty ? null : query);
    final response = await _client
        .post(
          uri,
          headers: _headers(credentials: auth ? credentials : null),
          body: jsonEncode(body),
        )
        .timeout(timeout);
    final json = _decode(response);
    if (!allowBusinessError) {
      final ret = json['ret'];
      if (ret is num && ret.toInt() != 0) throw IlinkException(_errorMessage(json), ret: ret.toInt());
    }
    return json;
  }

  Map<String, Object?> _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw IlinkException(_compact(response.body), statusCode: response.statusCode);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is Map) return decoded.cast<String, Object?>();
    throw const IlinkException('iLink 响应不是 JSON 对象');
  }

  String _statusText(Map<String, Object?> json) {
    for (final key in ['status', 'state', 'qrcode_status', 'qr_status', 'result']) {
      final value = _string(json[key]);
      if (value.isNotEmpty) return value;
    }
    if (json['need_verifycode'] == true || json['needVerifyCode'] == true) return 'need_verifycode';
    return '';
  }

  WechatQrStatus _parseQrStatus(String raw, Map<String, Object?> json) {
    final value = raw.toLowerCase();
    if (value.contains('need_verifycode') || json['need_verifycode'] == true || json['needVerifyCode'] == true) {
      return WechatQrStatus.needVerifyCode;
    }
    if (value.contains('verify_code_blocked') || value.contains('verifycode_blocked')) {
      return WechatQrStatus.verifyBlocked;
    }
    if (value.contains('scaned_but_redirect') || value.contains('scanned_but_redirect')) return WechatQrStatus.redirect;
    if (value.contains('binded_redirect') || value.contains('bound_redirect')) return WechatQrStatus.alreadyBound;
    if (value.contains('confirmed') || value.contains('success') || value.contains('done')) {
      return WechatQrStatus.confirmed;
    }
    if (value.contains('expired') || value.contains('timeout')) return WechatQrStatus.expired;
    if (value.contains('scaned') || value.contains('scanned')) return WechatQrStatus.scanned;
    if (value.contains('wait') || value.contains('pending') || value.isEmpty) return WechatQrStatus.wait;
    return WechatQrStatus.unknown;
  }

  WechatCredentials? _credentialsFrom(Map<String, Object?> json) {
    final source = json['data'] is Map ? (json['data'] as Map).cast<String, Object?>() : json;
    final token = _string(source['bot_token'] ?? source['botToken'] ?? source['token']);
    final botId = _string(source['ilink_bot_id'] ?? source['ilinkBotId'] ?? source['bot_id']);
    final userId = _string(source['ilink_user_id'] ?? source['ilinkUserId'] ?? source['user_id']);
    final baseUrl = _string(source['baseurl'] ?? source['base_url'] ?? source['baseUrl'] ?? _baseUrl);
    if (token.isEmpty || botId.isEmpty || userId.isEmpty) return null;
    return WechatCredentials(botToken: token, botId: botId, userId: userId, baseUrl: _trimBase(baseUrl));
  }

  WechatIncomingMessage? _parseMessage(Map<String, Object?> json) {
    final type = _int(json['message_type'] ?? json['messageType']);
    if (type == 2) return null; // Our own bot messages echo back in some clients.
    final id = _string(json['message_id'] ?? json['messageId'] ?? json['id']);
    final from = _string(json['from_user_id'] ?? json['fromUserId']);
    final to = _string(json['to_user_id'] ?? json['toUserId']);
    final items = json['item_list'] ?? json['itemList'];
    final buffer = StringBuffer();
    var kind = 'text';
    if (items is List) {
      for (final item in items) {
        if (item is! Map) continue;
        final map = item.cast<String, Object?>();
        final itemType = _int(map['type']);
        switch (itemType) {
          case 1:
            final textItem = map['text_item'];
            if (textItem is Map) buffer.write(_string(textItem['text']));
          case 3:
            kind = 'voice';
            final voiceItem = map['voice_item'];
            if (voiceItem is Map) buffer.write(_string(voiceItem['text']));
          case 2:
            kind = 'image';
            buffer.write('[图片]');
          case 4:
            kind = 'file';
            buffer.write('[文件]');
          case 5:
            kind = 'video';
            buffer.write('[视频]');
          default:
            final text = _string(map['text']);
            if (text.isNotEmpty) buffer.write(text);
        }
      }
    }
    final text = buffer.toString().trim();
    if (text.isEmpty) return null;
    final createdMs = _int(json['create_time_ms'] ?? json['createTimeMs']);
    return WechatIncomingMessage(
      id: id.isEmpty ? '${from}_${createdMs}_${text.hashCode}' : id,
      fromUserId: from,
      toUserId: to,
      text: text,
      createdAt: createdMs > 0 ? DateTime.fromMillisecondsSinceEpoch(createdMs) : DateTime.now(),
      contextToken: _string(json['context_token'] ?? json['contextToken']).isEmpty
          ? null
          : _string(json['context_token'] ?? json['contextToken']),
      kind: kind,
    );
  }

  List<String> _chunks(String text, int maxChars) {
    final trimmed = text.trim();
    if (trimmed.length <= maxChars) return [trimmed];
    final chunks = <String>[];
    var start = 0;
    while (start < trimmed.length) {
      var end = min(start + maxChars, trimmed.length);
      if (end < trimmed.length) {
        final split = trimmed.lastIndexOf('\n', end);
        if (split > start + maxChars ~/ 2) end = split;
      }
      chunks.add(trimmed.substring(start, end).trim());
      start = end;
    }
    return chunks.where((c) => c.isNotEmpty).toList();
  }

  String _clientId() => 'yusea-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';

  String _errorMessage(Map<String, Object?> json) {
    for (final key in ['errmsg', 'err_msg', 'message', 'msg', 'error']) {
      final value = _string(json[key]);
      if (value.isNotEmpty) return value;
    }
    return 'iLink 请求失败';
  }

  String _compact(String body) {
    final compact = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    return compact.length <= 240 ? compact : '${compact.substring(0, 240)}…';
  }

  static String _trimBase(String base) => base.trim().replaceFirst(RegExp(r'/+$'), '');
  String _string(Object? value) => value is String ? value : value?.toString() ?? '';
  int _int(Object? value) => value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
}
