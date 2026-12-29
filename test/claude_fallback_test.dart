import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/claude_fallback_store.dart';
import 'package:petserve/features/ai_brain/claude_transport.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/model_catalog.dart';
import 'package:petserve/features/control_panel/widgets/ai_settings_card.dart';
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
    expect(body['system'], contains('vào thẻ Google Drive và bấm Đăng nhập Google'));
    expect(body['system'], isNot(contains('Webhook URL')));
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

  test(
    'clearGeminiCooldown retries Gemini immediately and preserves usage',
    () async {
      const store = ClaudeFallbackStore();
      final fake = _Fake(
        gemini: (_) => _geminiOk('ok'),
        claude: (_) => fail('Claude must not be called'),
      );
      await store.recordClaudeCall();
      await store.startGeminiCooldown();
      expect(await store.geminiCoolingDown(), isTrue);
      await store.clearGeminiCooldown();
      final reply = await _provider(fake).generateReply(prompt: 'a');
      expect(reply.modelUsed, _config.primaryModel);
      expect(fake.geminiCalls, hasLength(1));
      expect(await store.usedToday(), 1);
    },
  );

  testWidgets(
    '02.3 saved keys survive settings reload and lifecycle, probes stay disabled',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      await const FlutterSecureKeyStorage().saveApiKey(_geminiKey);
      await const FlutterClaudeKeyStorage().saveClaudeKey(_claudeKey);
      final fake = _Fake(
        gemini: (_) => http.Response('', 429),
        claude: (_) => http.Response('', 500),
      );
      final catalog = ModelCatalog(httpClient: fake.client);
      addTearDown(catalog.dispose);
      SharedPreferences.setMockInitialValues({
        'claude_fallback_enabled': true,
        'ai_model_catalog_gemini': '{"models":[{"id":"gemini-test"}]}',
      });
      const store = ClaudeFallbackStore();
      const config = AiConfigStore();
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget settings(int revision) => MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiSettingsCard(
              keyStorage: const FlutterSecureKeyStorage(),
              configStore: config,
              aiBrain: _provider(fake),
              modelCatalog: catalog,
              configRevision: revision,
              onOpenQuickChat: () {},
              onClearChatHistory: () async {},
              onLog: (_) {},
              chatMessageCount: 0,
            ),
          ),
        ),
      );
      for (final revision in [0, 1, 2]) {
        if (revision == 2) await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(settings(revision));
        await tester.pumpAndSettle();
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        final button = find.ancestor(
          of: find.text('Test kết nối AI'),
          matching: find.byWidgetPredicate((e) => e is FilledButton),
        );
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        final disabled = tester
            .widgetList<TextField>(find.byType(TextField))
            .where((e) => e.enabled == false);
        expect(
          disabled.map((e) => e.decoration?.labelText),
          containsAll(['Model chính', 'Model dự phòng', 'Model Claude']),
        );
        expect(find.textContaining('AI đang tạm tắt'), findsOneWidget);
        expect(await const FlutterSecureKeyStorage().readApiKey(), _geminiKey);
        expect(
          await const FlutterClaudeKeyStorage().readClaudeKey(),
          _claudeKey,
        );
        expect((await store.load()).enabled, isTrue);
        expect(fake.geminiCalls, isEmpty);
        expect(fake.claudeRequests, isEmpty);
      }
      await store.startGeminiCooldown();
      await tester.enterText(find.byType(TextField).first, _geminiKey);
      await tester.tap(find.text('Lưu Key').first);
      await tester.pumpAndSettle();
      expect(await store.geminiCoolingDown(), isFalse);

      await store.startGeminiCooldown();
      await tester.tap(find.text('Lưu cấu hình'));
      await tester.pumpAndSettle();
      expect(await store.geminiCoolingDown(), isTrue);
      final fallback = find.text(AiConfig.defaultFallbackModel);
      await tester.ensureVisible(fallback);
      await tester.pumpAndSettle();
      expect(fallback.hitTestable(), findsNothing);
      // Tap the physical location to catch any active parent handler.
      await tester.tapAt(tester.getCenter(fallback));
      await tester.pumpAndSettle();
      expect(find.text('gemini-test'), findsNothing);
      expect(
        (await config.load()).fallbackModel,
        AiConfig.defaultFallbackModel,
      );
      expect(await store.geminiCoolingDown(), isTrue);
      expect(fake.geminiCalls, isEmpty);
      expect(fake.claudeRequests, isEmpty);
      await tester.tap(find.byTooltip('Xóa API Key'));
      await tester.pumpAndSettle();
      expect(await store.geminiCoolingDown(), isFalse);
    },
  );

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

  test(
    '529 on both Gemini models falls back to Claude without a pause',
    () async {
      final fake = _Fake(
        gemini: (_) => http.Response('', 529),
        claude: (_) => _claudeOk('ok'),
      );
      final reply = await _provider(fake).generateReply(prompt: 'a');
      expect(fake.geminiCalls, hasLength(2));
      expect(fake.claudeRequests, hasLength(1));
      expect(reply.metadata['provider'], 'claude');
      expect(await const ClaudeFallbackStore().geminiCoolingDown(), isFalse);
    },
  );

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

  test('TIMEOUT still tries the second Gemini when Claude is at cap', () async {
    const store = ClaudeFallbackStore();
    await store.save(const ClaudeFallbackSettings(enabled: true, dailyCap: 1));
    await store.recordClaudeCall();
    var calls = 0;
    final fake = _Fake(
      gemini: (_) =>
          ++calls == 1 ? throw TimeoutException('slow') : _geminiOk('lite'),
      claude: (_) => fail('Claude must not be called'),
    );
    final reply = await _provider(fake).generateReply(prompt: 'a');
    expect(fake.geminiCalls, [
      contains(_config.primaryModel),
      contains(_config.fallbackModel),
    ]);
    expect(fake.claudeRequests, isEmpty);
    expect(reply.text, 'lite');
    expect(reply.isFallbackUsed, isTrue);
    expect(await store.usedToday(), 1);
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
    expect(fake.geminiCalls, hasLength(1));
    expect(fake.claudeRequests, isEmpty);
  });

  test(
    'Claude NETWORK_ERROR refunds the call, HTTP errors still count',
    () async {
      const store = ClaudeFallbackStore();
      expect((await store.load()).dailyCap, 30);
      await store.recordClaudeCall();
      var offline = true;
      final fake = _Fake(
        gemini: (_) => http.Response('', 503),
        claude: (_) {
          if (offline) throw http.ClientException('offline');
          return http.Response('', 529);
        },
      );
      final provider = _provider(fake);
      expect(
        (await provider.generateReply(prompt: 'a')).errorCode,
        'NETWORK_ERROR',
      );
      expect(await store.usedToday(), 1);
      offline = false;
      expect(
        (await provider.generateReply(prompt: 'b')).errorCode,
        'CLAUDE_HTTP_529',
      );
      expect(await store.usedToday(), 2);
    },
  );

  test('one JSON counter carries legacy usage and protects the new day', () async {
    SharedPreferences.setMockInitialValues({
      'claude_fallback_usage_day': '2026-12-13',
      'claude_fallback_usage_count': 7,
    });
    var now = DateTime(2026, 12, 13, 23, 59);
    final app = ClaudeFallbackStore(clock: () => now);
    final overlay = ClaudeFallbackStore(clock: () => now);
    final day = await app.recordClaudeCall();
    expect(await overlay.usedToday(), 8);
    now = now.add(const Duration(minutes: 1));
    expect(await overlay.usedToday(), 0);
    await overlay.recordClaudeCall();
    await app.refundClaudeCall(day);
    expect(await app.usedToday(), 1);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('claude_fallback_usage')!), {
      'day': '2026-12-14',
      'count': 1,
    });
    expect(prefs.getInt('claude_fallback_usage_count'), 7);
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

  test('CLAUDE_DAILY_CAP explains both failures without calling Claude', () async {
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
    expect(reply.errorCode, 'CLAUDE_DAILY_CAP');
    expect(reply.text, contains('Gemini gặp lỗi (HTTP_503)'));
    expect(reply.text, contains('hết lượt Claude hôm nay'));
    expect(fake.geminiCalls, hasLength(2));
    expect(fake.claudeRequests, isEmpty);
    expect(_codes(log), ['HTTP_503_FALLBACK', 'CLAUDE_DAILY_CAP']);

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

  test('unsupported tool logs the model that requested it', () async {
    final log = <String>[];
    final fake = _Fake(
      gemini: (_) => http.Response('', 429),
      claude: (_) => http.Response(
        jsonEncode({
          'content': [
            {'type': 'tool_use', 'name': 'control_music', 'input': {}},
          ],
          'stop_reason': 'tool_use',
        }),
        200,
      ),
    );
    final reply = await _provider(fake, log: log).generateReply(
      prompt: 'a',
      actions: ChatActionContext(current: () async => true, confirm: (_) async => false),
    );
    expect(reply.errorCode, 'UNKNOWN_TOOL_CALL');
    expect(log.last, startsWith('UNKNOWN_TOOL_CALL|Claude '));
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
