import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/claude_fallback_store.dart';
import 'package:petserve/features/ai_brain/claude_transport.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/model_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Fake keys only. They must never appear in any log line.
const _geminiKey = 'gemini-test-key-000';
const _claudeKey = 'claude-test-key-000';

const _config = AiConfig(
  primaryModel: 'gemini-3.6-flash',
  fallbackModel: 'gemini-3.5-flash-lite',
  systemPrompt: 'Bạn là Z.',
);

http.Response _geminiOk(String text) => http.Response(
  jsonEncode({
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': text},
          ],
        },
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _claudeOk(String text) => http.Response(
  jsonEncode({
    'content': [
      {'type': 'thinking', 'thinking': ''},
      {'type': 'text', 'text': text},
    ],
    'stop_reason': 'end_turn',
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Routes requests by host so each test says what Gemini and Claude answer.
class _Fake {
  _Fake({required this.gemini, required this.claude});

  final FutureOr<http.Response> Function(http.Request request) gemini;
  final FutureOr<http.Response> Function(http.Request request) claude;
  final geminiCalls = <String>[];
  final claudeRequests = <http.Request>[];

  late final client = MockClient((request) async {
    if (request.url.host == 'api.anthropic.com') {
      claudeRequests.add(request);
      return claude(request);
    }
    geminiCalls.add(request.url.path);
    return gemini(request);
  });
}

GeminiAiBrainProvider _provider(
  _Fake fake, {
  List<String>? log,
  DateTime Function()? clock,
  ModelNameCheck? modelNameCheck,
}) {
  return GeminiAiBrainProvider(
    apiKeyLoader: () async => _geminiKey,
    configLoader: () async => _config,
    httpClient: fake.client,
    onErrorLog: (code, detail) => log?.add('$code|$detail'),
    claudeKeyLoader: () async => _claudeKey,
    claudeStore: ClaudeFallbackStore(clock: clock),
    claudeTransport: ClaudeTransport(httpClient: fake.client),
    modelNameCheck: modelNameCheck,
  );
}

List<String> _codes(List<String> log) =>
    log.map((line) => line.split('|').first).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'claude_fallback_enabled': true,
    });
  });

  test('429 on both Gemini models falls back to Claude and pauses Gemini', () async {
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => http.Response('{"error":{"message":"quota"}}', 429),
      claude: (_) => _claudeOk('Chào từ Claude'),
    );
    final provider = _provider(fake, log: log);

    final reply = await provider.generateReply(prompt: 'Xin chào');

    expect(reply.isError, isFalse);
    expect(reply.text, 'Chào từ Claude');
    expect(reply.modelUsed, 'claude-haiku-5-5');
    expect(reply.isFallbackUsed, isTrue);
    expect(reply.metadata['provider'], 'claude');
    expect(fake.geminiCalls, hasLength(2));
    expect(_codes(log), <String>['HTTP_429_FALLBACK', 'HTTP_429_FALLBACK']);

    final request = fake.claudeRequests.single;
    expect(request.headers['x-api-key'], _claudeKey);
    expect(request.headers['anthropic-version'], '2023-06-01');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['model'], 'claude-haiku-5-5');
    expect(body['system'], contains('Bạn là Z.'));
    expect(body.containsKey('thinking'), isFalse);

    // Second message within 10 minutes skips Gemini.
    log.clear();
    final second = await provider.generateReply(prompt: 'Lần nữa');
    expect(second.modelUsed, 'claude-haiku-5-5');
    expect(fake.geminiCalls, hasLength(2));
    expect(_codes(log), <String>['GEMINI_COOLDOWN']);
    expect(await const ClaudeFallbackStore().usedToday(), 2);

    for (final line in log) {
      expect(line, isNot(contains(_claudeKey)));
      expect(line, isNot(contains(_geminiKey)));
    }
    provider.dispose();
  });

  test('Gemini pause ends after 10 minutes', () async {
    var now = DateTime(2026, 12, 13, 9);
    final fake = _Fake(
      gemini: (_) => http.Response('', 429),
      claude: (_) => _claudeOk('ok'),
    );
    final provider = _provider(fake, clock: () => now);
    await provider.generateReply(prompt: 'a');
    expect(fake.geminiCalls, hasLength(2));
    now = now.add(const Duration(minutes: 11));
    await provider.generateReply(prompt: 'b');
    expect(fake.geminiCalls, hasLength(4));
  });

  test('500 on both Gemini models falls back to Claude without pausing Gemini', () async {
    final fake = _Fake(
      gemini: (_) => http.Response('', 500),
      claude: (_) => _claudeOk('ok'),
    );
    final provider = _provider(fake);
    final reply = await provider.generateReply(prompt: 'a');
    expect(reply.modelUsed, 'claude-haiku-5-5');
    await provider.generateReply(prompt: 'b');
    expect(fake.geminiCalls, hasLength(4));
  });

  test('timeout on the primary model goes straight to Claude', () async {
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => throw TimeoutException('slow'),
      claude: (_) => _claudeOk('ok'),
    );
    final reply = await _provider(fake, log: log).generateReply(prompt: 'a');
    expect(reply.modelUsed, 'claude-haiku-5-5');
    expect(fake.geminiCalls, hasLength(1));
    expect(_codes(log), <String>['TIMEOUT_FALLBACK']);
  });

  test('second Gemini model answers before Claude is tried', () async {
    var calls = 0;
    final fake = _Fake(
      gemini: (_) => ++calls == 1 ? http.Response('', 404) : _geminiOk('lite'),
      claude: (_) => fail('Claude must not be called'),
    );
    final reply = await _provider(fake).generateReply(prompt: 'a');
    expect(reply.modelUsed, 'gemini-3.5-flash-lite');
    expect(reply.isFallbackUsed, isTrue);
    expect(reply.metadata['provider'], 'gemini');
  });

  for (final status in <int>[400, 401, 403]) {
    test('Gemini $status does not switch to Claude', () async {
      final fake = _Fake(
        gemini: (_) => http.Response('{"error":{"message":"bad"}}', status),
        claude: (_) => fail('Claude must not be called'),
      );
      final reply = await _provider(fake).generateReply(prompt: 'a');
      expect(reply.isError, isTrue);
      expect(reply.errorCode, 'HTTP_$status');
      expect(fake.geminiCalls, hasLength(1));
    });
  }

  test('no network does not switch to Claude', () async {
    final fake = _Fake(
      gemini: (_) => throw http.ClientException('offline'),
      claude: (_) => fail('Claude must not be called'),
    );
    final reply = await _provider(fake).generateReply(prompt: 'a');
    expect(reply.errorCode, 'NETWORK_ERROR');
  });

  test('Claude switched off or without a key is never called', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final fake = _Fake(
      gemini: (_) => http.Response('', 429),
      claude: (_) => fail('Claude must not be called'),
    );
    final off = await _provider(fake).generateReply(prompt: 'a');
    expect(off.errorCode, 'HTTP_429');

    SharedPreferences.setMockInitialValues(<String, Object>{
      'claude_fallback_enabled': true,
    });
    final noKey = GeminiAiBrainProvider(
      apiKeyLoader: () async => _geminiKey,
      configLoader: () async => _config,
      httpClient: fake.client,
      claudeKeyLoader: () async => null,
      claudeStore: const ClaudeFallbackStore(),
    );
    final reply = await noKey.generateReply(prompt: 'a');
    expect(reply.errorCode, 'HTTP_429');
  });

  test('daily cap stops Claude calls', () async {
    final now = DateTime(2026, 12, 13, 9);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'claude_fallback_enabled': true,
      'claude_fallback_daily_cap': 1,
      'claude_fallback_usage_day': '2026-12-13',
      'claude_fallback_usage_count': 1,
    });
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => http.Response('', 503),
      claude: (_) => fail('Claude must not be called'),
    );
    final reply = await _provider(
      fake,
      log: log,
      clock: () => now,
    ).generateReply(prompt: 'a');
    expect(reply.isError, isTrue);
    expect(_codes(log), contains('CLAUDE_DAILY_CAP'));

    // A new day resets the count.
    final tomorrow = _Fake(
      gemini: (_) => http.Response('', 503),
      claude: (_) => _claudeOk('ok'),
    );
    final next = await _provider(
      tomorrow,
      clock: () => now.add(const Duration(days: 1)),
    ).generateReply(prompt: 'a');
    expect(next.modelUsed, 'claude-haiku-5-5');
  });

  test('Claude errors name Claude and keep the key out of logs', () async {
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => http.Response('', 429),
      claude: (_) => http.Response(
        '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}',
        401,
      ),
    );
    final reply = await _provider(fake, log: log).generateReply(prompt: 'a');
    expect(reply.isError, isTrue);
    expect(reply.errorCode, 'CLAUDE_HTTP_401');
    expect(reply.text, contains('API Key Claude'));
    expect(reply.metadata['provider'], 'claude');
    for (final line in log) {
      expect(line, isNot(contains(_claudeKey)));
    }
  });

  test('Claude refusal is reported, not shown as an answer', () async {
    final fake = _Fake(
      gemini: (_) => http.Response('', 429),
      claude: (_) => http.Response(
        jsonEncode({'content': <Object>[], 'stop_reason': 'refusal'}),
        200,
      ),
    );
    final reply = await _provider(fake).generateReply(prompt: 'a');
    expect(reply.errorCode, 'CLAUDE_REFUSAL');
  });

  test('model name missing from the saved list falls back to the default', () async {
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => _geminiOk('ok'),
      claude: (_) => fail('Claude must not be called'),
    );
    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => _geminiKey,
      configLoader: () async => const AiConfig(
        primaryModel: 'gemini-typo-flash',
        fallbackModel: 'gemini-3.5-flash-lite',
      ),
      httpClient: fake.client,
      onErrorLog: (code, detail) => log.add(code),
      modelNameCheck: (vendor, id) async => id != 'gemini-typo-flash',
    );
    final reply = await provider.generateReply(prompt: 'a');
    expect(reply.modelUsed, AiConfig.defaultPrimaryModel);
    expect(fake.geminiCalls.single, contains(AiConfig.defaultPrimaryModel));
    expect(log, <String>['MODEL_NOT_IN_LIST']);
  });

  group('ClaudeTransport', () {
    test('builds Messages API body from a Gemini body', () {
      final request = ClaudeTransport.buildRequest(
        model: 'claude-haiku-5-5',
        geminiBody: {
          'systemInstruction': {
            'parts': [
              {'text': 'Quy tắc'},
            ],
          },
          'contents': [
            {
              'role': 'model',
              'parts': [
                {'text': 'mở đầu bị bỏ'},
              ],
            },
            {
              'role': 'user',
              'parts': [
                {'text': 'a'},
              ],
            },
            {
              'role': 'user',
              'parts': [
                {'text': 'b'},
              ],
            },
            {
              'role': 'model',
              'parts': [
                {'text': 'c'},
              ],
            },
          ],
          'tools': [
            {
              'functionDeclarations': [
                {
                  'name': 'save_drive_memory',
                  'description': 'Lưu',
                  'parameters': {
                    'type': 'OBJECT',
                    'properties': {
                      'content': {'type': 'STRING'},
                      'tags': {
                        'type': 'ARRAY',
                        'items': {'type': 'STRING'},
                      },
                    },
                    'required': ['content'],
                  },
                },
              ],
            },
          ],
        },
      );
      expect(request['system'], 'Quy tắc');
      expect(request['max_tokens'], ClaudeTransport.maxTokens);
      expect(request['messages'], [
        {'role': 'user', 'content': 'a\n\nb'},
        {'role': 'assistant', 'content': 'c'},
      ]);
      final tool = (request['tools'] as List).single as Map;
      expect(tool['name'], 'save_drive_memory');
      expect(tool['input_schema'], {
        'type': 'object',
        'properties': {
          'content': {'type': 'string'},
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
          },
        },
        'required': ['content'],
      });
    });

    test('reads text and tool_use blocks and ignores thinking', () {
      final result = ClaudeTransport.parseResponse(
        jsonEncode({
          'content': [
            {'type': 'thinking', 'thinking': 'x'},
            {'type': 'text', 'text': 'Đặt báo thức'},
            {
              'type': 'tool_use',
              'id': 'toolu_test',
              'name': 'manage_alarm',
              'input': {'action': 'list'},
            },
          ],
          'stop_reason': 'tool_use',
        }),
      );
      expect(result.isSuccess, isTrue);
      expect(result.text, 'Đặt báo thức');
      expect(result.toolCalls.single.name, 'manage_alarm');
      expect(result.toolCalls.single.args, {'action': 'list'});
    });
  });

  group('ModelCatalog', () {
    test('keeps Gemini chat models across pages and saves the list', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seen = <Uri>[];
      final catalog = ModelCatalog(
        httpClient: MockClient((request) async {
          seen.add(request.url);
          expect(request.headers['x-goog-api-key'], _geminiKey);
          final page = request.url.queryParameters['pageToken'];
          return http.Response(
            jsonEncode(
              page == null
                  ? {
                      'models': [
                        {
                          'name': 'models/gemini-3.6-flash',
                          'displayName': 'Gemini 3.6 Flash',
                          'supportedGenerationMethods': ['generateContent'],
                        },
                        {
                          'name': 'models/gemini-embedding-2',
                          'supportedGenerationMethods': ['embedContent'],
                        },
                        {
                          'name': 'models/gemini-3.5-flash-tts',
                          'supportedGenerationMethods': ['generateContent'],
                        },
                      ],
                      'nextPageToken': 'p2',
                    }
                  : {
                      'models': [
                        {
                          'name': 'models/gemini-3.5-flash-lite',
                          'supportedGenerationMethods': [
                            'generateContent',
                            'countTokens',
                          ],
                        },
                        {
                          'name': 'models/imagen-5',
                          'supportedGenerationMethods': ['predict'],
                        },
                      ],
                    },
            ),
            200,
          );
        }),
      );
      final result = await catalog.refresh(ModelVendor.gemini, _geminiKey);
      expect(result.ok, isTrue);
      expect(result.value!.map((m) => m.id), [
        'gemini-3.5-flash-lite',
        'gemini-3.6-flash',
      ]);
      expect(seen, hasLength(2));
      expect(
        (await ModelCatalog.saved(ModelVendor.gemini)).map((m) => m.id),
        ['gemini-3.5-flash-lite', 'gemini-3.6-flash'],
      );
      expect(
        await ModelCatalog.accepts(ModelVendor.gemini, 'gemini-3.6-flash'),
        isTrue,
      );
      expect(
        await ModelCatalog.accepts(ModelVendor.gemini, 'gemini-typo'),
        isFalse,
      );
      // With no saved Claude list every name is accepted.
      expect(
        await ModelCatalog.accepts(ModelVendor.claude, 'claude-haiku-5-5'),
        isTrue,
      );
    });

    test('pages through the Claude model list', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final catalog = ModelCatalog(
        httpClient: MockClient((request) async {
          expect(request.headers['x-api-key'], _claudeKey);
          expect(request.headers['anthropic-version'], '2023-06-01');
          final after = request.url.queryParameters['after_id'];
          return http.Response(
            jsonEncode(
              after == null
                  ? {
                      'data': [
                        {'id': 'claude-opus-5-5', 'display_name': 'Opus'},
                      ],
                      'has_more': true,
                      'last_id': 'claude-opus-5-5',
                    }
                  : {
                      'data': [
                        {'id': 'claude-haiku-5-5', 'display_name': 'Haiku'},
                      ],
                      'has_more': false,
                    },
            ),
            200,
          );
        }),
      );
      final result = await catalog.refresh(ModelVendor.claude, _claudeKey);
      expect(result.value!.map((m) => m.id), [
        'claude-opus-5-5',
        'claude-haiku-5-5',
      ]);
    });

    test('Thử marks a model usable or not and keeps marks on refresh', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final catalog = ModelCatalog(
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({
                'models': [
                  {
                    'name': 'models/gemini-3.6-flash',
                    'supportedGenerationMethods': ['generateContent'],
                  },
                  {
                    'name': 'models/gemini-3.6-pro',
                    'supportedGenerationMethods': ['generateContent'],
                  },
                ],
              }),
              200,
            );
          }
          final body = jsonDecode(request.body) as Map;
          expect(body['generationConfig'], {'maxOutputTokens': 8});
          return request.url.path.contains('pro')
              ? http.Response('', 429)
              : _geminiOk('pong');
        }),
      );
      await catalog.refresh(ModelVendor.gemini, _geminiKey);
      expect(
        (await catalog.tryModel(
          ModelVendor.gemini,
          _geminiKey,
          'gemini-3.6-flash',
        )).value,
        isTrue,
      );
      expect(
        (await catalog.tryModel(
          ModelVendor.gemini,
          _geminiKey,
          'gemini-3.6-pro',
        )).value,
        isFalse,
      );
      await catalog.refresh(ModelVendor.gemini, _geminiKey);
      final saved = {
        for (final m in await ModelCatalog.saved(ModelVendor.gemini))
          m.id: m.usable,
      };
      expect(saved, {'gemini-3.6-flash': true, 'gemini-3.6-pro': false});
    });

    test('filters non-chat Gemini variants', () {
      expect(ModelCatalog.isChatGemini('gemini-3.6-flash'), isTrue);
      expect(ModelCatalog.isChatGemini('gemini-3.6-flash-live'), isFalse);
      expect(ModelCatalog.isChatGemini('gemini-3.6-flash-image'), isFalse);
      expect(ModelCatalog.isChatGemini('gemma-4'), isFalse);
    });
  });
}
