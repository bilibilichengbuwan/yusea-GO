import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'provider_catalog.dart';

class ProviderChatMessage {
  const ProviderChatMessage({required this.role, required this.content});

  final String role;
  final String content;

  Map<String, Object?> toJson() => {'role': role, 'content': content};
}

class ProviderDirectRequest {
  const ProviderDirectRequest({
    required this.protocol,
    required this.baseUrl,
    required this.model,
    required this.messages,
    this.apiKey = '',
    this.headers = const {},
    this.temperature,
    this.maxTokens,
  });

  final YuseaProviderProtocol protocol;
  final String baseUrl;
  final String model;
  final List<ProviderChatMessage> messages;
  final String apiKey;
  final Map<String, String> headers;
  final double? temperature;
  final int? maxTokens;
}

class ProviderDirectException implements Exception {
  const ProviderDirectException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null ? message : 'HTTP $statusCode: $message';
}

/// Direct model-provider client used for connection tests and WeChat replies.
///
/// The main chat still goes through the DSH engine. This client exists so a
/// provider can be verified before it is saved, and so Gemini's native
/// `generateContent` protocol is available even though the engine registers
/// Gemini through its OpenAI-compatible endpoint.
class ProviderDirectClient {
  ProviderDirectClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<String> complete(ProviderDirectRequest request) async {
    final buffer = StringBuffer();
    await for (final delta in stream(request)) {
      buffer.write(delta);
    }
    return buffer.toString().trim();
  }

  Stream<String> stream(ProviderDirectRequest request) async* {
    final prepared = _prepare(request);
    final httpRequest = http.Request('POST', prepared.uri)
      ..headers.addAll(prepared.headers)
      ..body = jsonEncode(prepared.body);
    final response = await _client.send(httpRequest).timeout(const Duration(seconds: 90));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      throw ProviderDirectException(_errorText(body), statusCode: response.statusCode);
    }
    final contentType = response.headers['content-type'] ?? '';
    if (!contentType.contains('text/event-stream')) {
      final body = await response.stream.bytesToString();
      final text = _textFromJson(request.protocol, _decodeObject(body));
      if (text.isNotEmpty) yield text;
      return;
    }
    await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final data = trimmed.substring(5).trim();
      if (data.isEmpty || data == '[DONE]') continue;
      final decoded = _tryDecodeObject(data);
      if (decoded == null) continue;
      final delta = _deltaFromJson(request.protocol, decoded);
      if (delta.isNotEmpty) yield delta;
    }
  }

  ({Uri uri, Map<String, String> headers, Map<String, Object?> body}) _prepare(ProviderDirectRequest request) {
    final base = request.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final headers = <String, String>{
      'content-type': 'application/json',
      'accept': 'text/event-stream',
      ...request.headers,
    };
    final key = request.apiKey.trim();
    switch (request.protocol) {
      case YuseaProviderProtocol.openai:
        if (key.isNotEmpty) headers['authorization'] = 'Bearer $key';
        return (
          uri: Uri.parse(_join(base, '/chat/completions')),
          headers: headers,
          body: {
            'model': request.model,
            'messages': [for (final message in request.messages) message.toJson()],
            'stream': true,
            if (request.temperature != null) 'temperature': request.temperature,
            if (request.maxTokens != null) 'max_tokens': request.maxTokens,
          },
        );
      case YuseaProviderProtocol.responses:
        if (key.isNotEmpty) headers['authorization'] = 'Bearer $key';
        return (
          uri: Uri.parse(_join(base, '/responses')),
          headers: headers,
          body: {
            'model': request.model,
            'input': [for (final message in request.messages) message.toJson()],
            'stream': true,
            if (request.temperature != null) 'temperature': request.temperature,
            if (request.maxTokens != null) 'max_output_tokens': request.maxTokens,
          },
        );
      case YuseaProviderProtocol.anthropic:
        if (key.isNotEmpty) headers['x-api-key'] = key;
        headers['anthropic-version'] = '2023-06-01';
        final system = request.messages.where((m) => m.role == 'system').map((m) => m.content).join('\n\n');
        final messages = [
          for (final message in request.messages)
            if (message.role != 'system')
              {'role': message.role == 'assistant' ? 'assistant' : 'user', 'content': message.content},
        ];
        return (
          uri: Uri.parse(_join(base, base.endsWith('/v1') ? '/messages' : '/v1/messages')),
          headers: headers,
          body: {
            'model': request.model,
            'messages': messages,
            if (system.isNotEmpty) 'system': system,
            'max_tokens': request.maxTokens ?? 1024,
            'stream': true,
            if (request.temperature != null) 'temperature': request.temperature,
          },
        );
      case YuseaProviderProtocol.gemini:
        if (key.isNotEmpty) headers['x-goog-api-key'] = key;
        final root = base.replaceFirst(RegExp(r'/openai/?$'), '');
        final system = request.messages.where((m) => m.role == 'system').map((m) => m.content).join('\n\n');
        final contents = [
          for (final message in request.messages)
            if (message.role != 'system')
              {
                'role': message.role == 'assistant' ? 'model' : 'user',
                'parts': [
                  {'text': message.content},
                ],
              },
        ];
        return (
          uri: Uri.parse(_join(root, '/models/${Uri.encodeComponent(request.model)}:streamGenerateContent'))
              .replace(queryParameters: {'alt': 'sse'}),
          headers: headers,
          body: {
            'contents': contents,
            if (system.isNotEmpty)
              'systemInstruction': {
                'parts': [
                  {'text': system},
                ],
              },
            'generationConfig': {
              if (request.temperature != null) 'temperature': request.temperature,
              if (request.maxTokens != null) 'maxOutputTokens': request.maxTokens,
            },
          },
        );
    }
  }

  String _join(String base, String path) => base.endsWith(path) ? base : '$base$path';

  Map<String, Object?> _decodeObject(String body) {
    final decoded = _tryDecodeObject(body);
    if (decoded == null) throw const ProviderDirectException('响应不是 JSON');
    return decoded;
  }

  Map<String, Object?>? _tryDecodeObject(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      return null;
    }
    return null;
  }

  String _textFromJson(YuseaProviderProtocol protocol, Map<String, Object?> json) => switch (protocol) {
    YuseaProviderProtocol.openai => _openAiText(json, streaming: false),
    YuseaProviderProtocol.responses => _responsesText(json),
    YuseaProviderProtocol.anthropic => _anthropicText(json, streaming: false),
    YuseaProviderProtocol.gemini => _geminiText(json),
  };

  String _deltaFromJson(YuseaProviderProtocol protocol, Map<String, Object?> json) => switch (protocol) {
    YuseaProviderProtocol.openai => _openAiText(json, streaming: true),
    YuseaProviderProtocol.responses => json['type'] == 'response.output_text.delta' ? _string(json['delta']) : '',
    YuseaProviderProtocol.anthropic => _anthropicText(json, streaming: true),
    YuseaProviderProtocol.gemini => _geminiText(json),
  };

  String _openAiText(Map<String, Object?> json, {required bool streaming}) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return '';
    final choice = (choices.first as Map).cast<String, Object?>();
    final container = streaming ? choice['delta'] : choice['message'];
    if (container is! Map) return _string(choice['text']);
    final map = container.cast<String, Object?>();
    return _contentText(map['content']);
  }

  String _responsesText(Map<String, Object?> json) {
    final direct = _string(json['output_text']);
    if (direct.isNotEmpty) return direct;
    final output = json['output'];
    if (output is! List) return '';
    final buffer = StringBuffer();
    for (final item in output) {
      if (item is! Map) continue;
      final content = item['content'];
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map) buffer.write(_string(part['text']));
      }
    }
    return buffer.toString();
  }

  String _anthropicText(Map<String, Object?> json, {required bool streaming}) {
    if (streaming) {
      final delta = json['delta'];
      if (delta is Map) return _string(delta['text']);
      return '';
    }
    final content = json['content'];
    if (content is! List) return '';
    final buffer = StringBuffer();
    for (final part in content) {
      if (part is Map) buffer.write(_string(part['text']));
    }
    return buffer.toString();
  }

  String _geminiText(Map<String, Object?> json) {
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty || candidates.first is! Map) return '';
    final candidate = (candidates.first as Map).cast<String, Object?>();
    final content = candidate['content'];
    if (content is! Map) return '';
    final parts = content['parts'];
    if (parts is! List) return '';
    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map) buffer.write(_string(part['text']));
    }
    return buffer.toString();
  }

  String _contentText(Object? content) {
    if (content is String) return content;
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map) buffer.write(_string(part['text'] ?? part['content']));
      }
      return buffer.toString();
    }
    return '';
  }

  String _string(Object? value) => value is String ? value : '';

  String _errorText(String body) {
    final decoded = _tryDecodeObject(body);
    if (decoded != null) {
      final error = decoded['error'];
      if (error is Map && error['message'] is String) return error['message'] as String;
      if (decoded['message'] is String) return decoded['message'] as String;
    }
    final compact = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    return compact.length <= 240 ? compact : '${compact.substring(0, 240)}…';
  }
}
