// yusea-GO second-stage features: provider catalog + direct client, local
// model registry, and the WeChat iLink protocol client. Network is faked with
// MockClient; native inference and real WeChat binding stay device checks.

import 'dart:convert';

import 'package:dsh_app/local_models/local_model_service.dart';
import 'package:dsh_app/state/provider_catalog.dart';
import 'package:dsh_app/state/provider_direct_client.dart';
import 'package:dsh_app/wechat/ilink_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('provider catalog', () {
    test('ships at least 50 presets with unique ids', () {
      expect(providerPresets.length, greaterThanOrEqualTo(50));
      final ids = providerPresets.map((p) => p.id).toSet();
      expect(ids.length, providerPresets.length);
      for (final preset in providerPresets) {
        expect(preset.name, isNotEmpty, reason: preset.id);
        expect(preset.baseUrl, startsWith('http'), reason: preset.id);
        expect(preset.models, isNotEmpty, reason: preset.id);
      }
    });

    test('covers the four protocols and keyless local providers', () {
      final protocols = providerPresets.map((p) => p.protocol).toSet();
      expect(protocols, containsAll(YuseaProviderProtocol.values));
      expect(providerPresets.where((p) => p.local && !p.requiresKey), isNotEmpty);
      expect(providerPresetById('yusea-local'), isNotNull);
    });

    test('search matches name, model, and host', () {
      expect(searchProviderPresets('deepseek').map((p) => p.id), contains('deepseek'));
      expect(searchProviderPresets('gpt-4o'), isNotEmpty);
      expect(searchProviderPresets('127.0.0.1').every((p) => p.local), isTrue);
      expect(searchProviderPresets('127.0.0.1'), isNotEmpty);
      expect(searchProviderPresets('definitely-not-a-provider-xyz'), isEmpty);
    });

    test('gemini registers with the engine through the OpenAI-compatible API', () {
      final gemini = providerPresetById('google-gemini')!;
      expect(gemini.protocol, YuseaProviderProtocol.gemini);
      expect(gemini.protocol.engineApi.name, 'openaiCompletions');
    });
  });

  group('provider direct client', () {
    ProviderDirectRequest request(YuseaProviderProtocol protocol) => ProviderDirectRequest(
      protocol: protocol,
      baseUrl: 'https://example.invalid/v1',
      model: 'test-model',
      apiKey: 'sk-test',
      messages: const [ProviderChatMessage(role: 'user', content: 'hi')],
    );

    test('parses OpenAI-compatible SSE deltas', () async {
      final client = ProviderDirectClient(
        client: MockClient((req) async {
          expect(req.url.path, '/v1/chat/completions');
          expect(req.headers['authorization'], 'Bearer sk-test');
          return http.Response(
            'data: {"choices":[{"delta":{"content":"he"}}]}\n\ndata: {"choices":[{"delta":{"content":"llo"}}]}\n\ndata: [DONE]\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      expect(await client.complete(request(YuseaProviderProtocol.openai)), 'hello');
    });

    test('parses Anthropic SSE deltas and sends the version header', () async {
      final client = ProviderDirectClient(
        client: MockClient((req) async {
          expect(req.url.path, '/v1/messages');
          expect(req.headers['x-api-key'], 'sk-test');
          expect(req.headers['anthropic-version'], isNotEmpty);
          return http.Response(
            'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"ok"}}\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      expect(await client.complete(request(YuseaProviderProtocol.anthropic)), 'ok');
    });

    test('parses a non-streaming Gemini response', () async {
      final client = ProviderDirectClient(
        client: MockClient((req) async {
          expect(req.url.path, contains('streamGenerateContent'));
          expect(req.headers['x-goog-api-key'], 'sk-test');
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'gemini says hi'},
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final geminiRequest = ProviderDirectRequest(
        protocol: YuseaProviderProtocol.gemini,
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
        model: 'gemini-2.5-flash',
        apiKey: 'sk-test',
        messages: const [ProviderChatMessage(role: 'user', content: 'hi')],
      );
      expect(await client.complete(geminiRequest), 'gemini says hi');
    });

    test('surfaces HTTP errors without leaking the key', () async {
      final client = ProviderDirectClient(
        client: MockClient((req) async => http.Response('{"error":{"message":"bad key"}}', 401)),
      );
      await expectLater(
        client.complete(request(YuseaProviderProtocol.openai)),
        throwsA(isA<ProviderDirectException>().having((e) => e.toString(), 'text', isNot(contains('sk-test')))),
      );
    });
  });

  group('local model registry', () {
    test('InstalledLocalModel round-trips through JSON', () {
      final model = InstalledLocalModel(
        id: 'Qwen/Qwen3-0.6B-GGUF::qwen3-0.6b-q4.gguf',
        repoId: 'Qwen/Qwen3-0.6B-GGUF',
        fileName: 'qwen3-0.6b-q4.gguf',
        localPath: '/tmp/qwen3-0.6b-q4.gguf',
        sizeBytes: 12345,
        sha256: 'abc',
        downloadedAt: DateTime.utc(2026, 12, 13),
      );
      final restored = InstalledLocalModel.fromJson(model.toJson());
      expect(restored.id, model.id);
      expect(restored.repoId, model.repoId);
      expect(restored.sizeBytes, 12345);
      expect(restored.modelId, isNotEmpty);
    });
  });

  group('wechat ilink client', () {
    const credentials = WechatCredentials(
      botToken: 'token-123',
      botId: 'bot@im.bot',
      userId: 'owner@im.wechat',
      baseUrl: IlinkClient.defaultBaseUrl,
    );

    test('QR login fetches a code and parses a confirmed poll', () async {
      final client = IlinkClient(
        client: MockClient((req) async {
          if (req.url.path.endsWith('get_bot_qrcode')) {
            expect(req.url.queryParameters['bot_type'], '3');
            return http.Response(
              jsonEncode({'qrcode': 'qr-1', 'qrcode_img_content': 'https://example.invalid/qr'}),
              200,
            );
          }
          if (req.url.path.endsWith('get_qrcode_status')) {
            return http.Response(
              jsonEncode({
                'status': 'confirmed',
                'bot_token': 'token-123',
                'ilink_bot_id': 'bot@im.bot',
                'ilink_user_id': 'owner@im.wechat',
                'baseurl': IlinkClient.defaultBaseUrl,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );
      final qr = await client.getBotQrCode();
      expect(qr.qrcode, 'qr-1');
      final poll = await client.pollQrStatus(qr.qrcode);
      expect(poll.status, WechatQrStatus.confirmed);
      expect(poll.credentials?.isValid, isTrue);
    });

    test('QR poll maps PIN and redirect states', () async {
      var call = 0;
      final client = IlinkClient(
        client: MockClient((req) async {
          call++;
          return http.Response(
            jsonEncode(
              call == 1
                  ? {'status': 'need_verifycode'}
                  : {'status': 'scaned_but_redirect', 'redirect_host': 'ilinkai2.weixin.qq.com'},
            ),
            200,
          );
        }),
      );
      expect((await client.pollQrStatus('qr')).status, WechatQrStatus.needVerifyCode);
      final redirect = await client.pollQrStatus('qr');
      expect(redirect.status, WechatQrStatus.redirect);
      expect(redirect.redirectHost, 'ilinkai2.weixin.qq.com');
    });

    test('getupdates parses text and voice, skips bot echoes, keeps cursor', () async {
      final client = IlinkClient(
        client: MockClient((req) async {
          expect(req.headers['authorization'], 'Bearer token-123');
          expect(req.headers['x-wechat-uin'], isNotEmpty);
          final body = jsonDecode(req.body) as Map<String, Object?>;
          expect(body['get_updates_buf'], 'cursor-0');
          expect((body['base_info'] as Map)['channel_version'], IlinkClient.channelVersion);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'ret': 0,
                'get_updates_buf': 'cursor-1',
                'msgs': [
                  {
                    'message_id': 'm1',
                    'from_user_id': 'owner@im.wechat',
                    'to_user_id': 'bot@im.bot',
                    'message_type': 1,
                    'context_token': 'ctx-1',
                    'create_time_ms': 1765620000000,
                    'item_list': [
                      {
                        'type': 1,
                        'text_item': {'text': '你好'},
                      },
                    ],
                  },
                  {
                    'message_id': 'm2',
                    'from_user_id': 'bot@im.bot',
                    'to_user_id': 'owner@im.wechat',
                    'message_type': 2,
                    'item_list': [
                      {
                        'type': 1,
                        'text_item': {'text': 'echo'},
                      },
                    ],
                  },
                  {
                    'message_id': 'm3',
                    'from_user_id': 'owner@im.wechat',
                    'to_user_id': 'bot@im.bot',
                    'message_type': 1,
                    'item_list': [
                      {
                        'type': 3,
                        'voice_item': {'text': '语音转写'},
                      },
                    ],
                  },
                ],
              }),
            ),
            200,
          );
        }),
      );
      final updates = await client.getUpdates(credentials, 'cursor-0');
      expect(updates.cursor, 'cursor-1');
      expect(updates.messages.map((m) => m.id), ['m1', 'm3']);
      expect(updates.messages.first.contextToken, 'ctx-1');
      expect(updates.messages.last.kind, 'voice');
      expect(updates.sessionTimedOut, isFalse);
    });

    test('getupdates surfaces the -14 session timeout', () async {
      final client = IlinkClient(
        client: MockClient((req) async => http.Response(jsonEncode({'ret': -14, 'msgs': []}), 200)),
      );
      final updates = await client.getUpdates(credentials, '');
      expect(updates.sessionTimedOut, isTrue);
    });

    test('sendText echoes the context token and uses a unique client id', () async {
      final seenClientIds = <String>{};
      final client = IlinkClient(
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, Object?>;
          final msg = body['msg'] as Map<String, Object?>;
          expect(msg['context_token'], 'ctx-1');
          expect(msg['message_type'], 2);
          seenClientIds.add(msg['client_id'] as String);
          return http.Response(jsonEncode({'ret': 0}), 200);
        }),
      );
      await client.sendText(credentials, toUserId: credentials.userId, text: 'one', contextToken: 'ctx-1');
      await client.sendText(credentials, toUserId: credentials.userId, text: 'two', contextToken: 'ctx-1');
      expect(seenClientIds.length, 2);
    });

    test('sendText translates ret -2 into the proactive-send hint', () async {
      final client = IlinkClient(client: MockClient((req) async => http.Response(jsonEncode({'ret': -2}), 200)));
      await expectLater(
        client.sendText(credentials, toUserId: credentials.userId, text: 'hi'),
        throwsA(isA<IlinkException>().having((e) => e.ret, 'ret', -2)),
      );
    });
  });
}
