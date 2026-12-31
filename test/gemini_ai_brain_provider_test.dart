import 'package:petserve/features/ai_brain/ai_brain_provider.dart';
import 'package:petserve/features/ai_brain/models/ai_response.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/features/shared_memory/select.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/pet_overlay/state/pet_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const defaultConfig = AiConfig(
    primaryModel: 'gemini-3.6-flash',
    fallbackModel: 'gemini-3.5-flash-lite',
    systemPrompt: 'Bạn là Z.',
  );

  test('interpreting omits tools and refuses unexpected calls on primary and fallback', () async {
    for (final fallback in [false, true]) {
      var count = 0;
      final provider = GeminiAiBrainProvider(
        apiKeyLoader: () async => 'test',
        configLoader: () async => defaultConfig,
        httpClient: MockClient((request) async {
          count++;
          final body = jsonDecode(request.body);
          expect(body.containsKey('tools'), false);
          expect(body['systemInstruction'].toString(), contains('Việt–Anh'));
          if (fallback && count == 1) return http.Response('', 503);
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'functionCall': {
                          'name': 'manage_alarm',
                          'args': {'action': 'delete'},
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final reply = await provider.generateReply(
        prompt: 'Cancel my alarm',
        actions: ChatActionContext(
          current: () async => true,
          confirm: (_) async => fail('unexpected action'),
          interpreter: 'Việt–Anh',
        ),
      );
      expect(reply.isError, true);
      expect(count, fallback ? 2 : 1);
      provider.dispose();
    }
  });

  test('implicit music request exposes history and playback then executes the model decision', () async {
    const prompt = 'Cho qua cái này đi';
    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'test',
      configLoader: () async => defaultConfig,
      recall: (_) async => const MemorySelection([], 'Tôi thích phát ngẫu nhiên.'),
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body);
        expect(body['tools'].toString(), contains('control_music'));
        expect(body['systemInstruction'].toString(), contains('đang phát'));
        expect(body['contents'].toString(), contains('Đang nghe nhạc'));
        expect(body['systemInstruction'].toString(), contains('Tôi thích phát ngẫu nhiên.'));
        return http.Response(jsonEncode({'candidates': [{'content': {'parts': [
          {'functionCall': {'name':'control_music','args':{'action':'next'}}}
        ]}}]}), 200);
      }),
    );
    var count = 0;
    final reply = await provider.generateReply(prompt: prompt,
      contextMemories: const ['user: Đang nghe nhạc'],
      actions: ChatActionContext(current: () async => true,
        confirm: (_) async => false, playbackContext: () async => 'đang phát',
        music: (action, _) async {
          expect(action,'next'); count++;
          return const AiResponse(text:'Đã chuyển bài.');
        }),
    );
    expect(count, 1);
    expect(reply.text,'Đã chuyển bài.');
    provider.dispose();
  });

  const configuredHub = DriveHubConfig(
    webhookUrl: 'https://script.google.com/macros/s/test-deploy/exec',
    secretToken: 'secret-token',
  );

  test('200 OK sends x-goog-api-key header, systemInstruction and <=10 history turns', () async {
    late Uri capturedUri;
    late Map<String, String> capturedHeaders;
    late Map<String, dynamic> capturedBody;

    final client = MockClient((request) async {
      capturedUri = request.url;
      capturedHeaders = request.headers;
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, String>>[
                  <String, String>{'text': 'Chào bạn, mình là Z!'},
                ],
              },
            },
          ],
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaTestSecretKey1234',
      configLoader: () async => defaultConfig,
      httpClient: client,
    );

    final history = List<String>.generate(
      12,
      (i) => i.isEven ? 'user: u$i' : 'model: m$i',
    );

    final reply = await provider.generateReply(
      prompt: 'Hôm nay thế nào?',
      contextMemories: history,
    );

    expect(reply.isError, isFalse);
    expect(reply.isFallbackUsed, isFalse);
    expect(reply.modelUsed, 'gemini-3.6-flash');
    expect(reply.suggestedMood, PetMood.happy);
    expect(reply.text, 'Chào bạn, mình là Z!');

    expect(
      capturedUri.toString(),
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.6-flash:generateContent',
    );
    expect(capturedUri.queryParameters.containsKey('key'), isFalse);
    expect(capturedHeaders['x-goog-api-key'], 'AIzaTestSecretKey1234');
    expect(capturedBody.containsKey('tools'), isFalse);

    final contents = capturedBody['contents'] as List<dynamic>;
    expect(contents.length, 11);
    expect((contents.first as Map)['parts'][0]['text'], 'u2');
    expect((contents.last as Map)['role'], 'user');
    expect((contents.last as Map)['parts'][0]['text'], 'Hôm nay thế nào?');
    expect(
      capturedBody['systemInstruction']['parts'][0]['text'],
      startsWith('Bạn là Z.'),
    );
  });

  test('429 on primaryModel automatically falls back once to fallbackModel', () async {
    final calledModels = <String>[];
    final logged = <String>[];

    final client = MockClient((request) async {
      calledModels.add(request.url.path);
      if (calledModels.length == 1) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'error': <String, dynamic>{'message': 'Rate limit exceeded'},
          }),
          429,
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, String>>[
                  <String, String>{'text': 'Trả lời từ bản Lite nè!'},
                ],
              },
            },
          ],
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      httpClient: client,
      onErrorLog: (code, detail) => logged.add('$code:$detail'),
    );

    final reply = await provider.generateReply(prompt: 'Test 429');

    expect(calledModels.length, 2);
    expect(calledModels[0], contains('gemini-3.6-flash:generateContent'));
    expect(calledModels[1], contains('gemini-3.5-flash-lite:generateContent'));
    expect(reply.isError, isFalse);
    expect(reply.isFallbackUsed, isTrue);
    expect(reply.modelUsed, 'gemini-3.5-flash-lite');
    expect(reply.text, 'Trả lời từ bản Lite nè!');
    expect(logged.single, startsWith('HTTP_429_FALLBACK:'));
  });

  test('503 on primaryModel automatically falls back once to fallbackModel', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) {
        return http.Response('Service Unavailable', 503);
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, String>>[
                  <String, String>{'text': 'OK từ fallback'},
                ],
              },
            },
          ],
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      httpClient: client,
    );

    final reply = await provider.generateReply(prompt: 'Test 503');

    expect(calls, 2);
    expect(reply.isError, isFalse);
    expect(reply.isFallbackUsed, isTrue);
    expect(reply.modelUsed, 'gemini-3.5-flash-lite');
  });

  for (final status in [501, 529, 599, 600]) {
    test('HTTP $status respects the 5xx fallback boundary', () async {
      final paths = <String>[];
      final provider = GeminiAiBrainProvider(
        apiKeyLoader: () async => 'test-key',
        configLoader: () async => defaultConfig,
        httpClient: MockClient((request) async {
          paths.add(request.url.path);
          if (paths.length == 1) return http.Response('', status);
          return http.Response(
            '{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}',
            200,
          );
        }),
      );
      final reply = await provider.generateReply(prompt: 'a');
      expect(paths, [
        contains(defaultConfig.primaryModel),
        if (status < 600) contains(defaultConfig.fallbackModel),
      ]);
      expect(reply.isFallbackUsed, status < 600);
      expect(reply.errorCode, status < 600 ? isNull : 'HTTP_600');
    });
  }

  test(
    'mergeAndSaveRemote keeps local picks until each Sheet model changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = AiConfigStore();
      final sheet = await store.mergeAndSaveRemote(
        primaryModel: 'sheet-main',
        fallbackModel: 'sheet-backup',
        syncedAtMs: 1,
      );
      expect(sheet.primaryModel, 'sheet-main');
      expect(sheet.fallbackModel, 'sheet-backup');
      await store.save(
        sheet.copyWith(
          primaryModel: 'local-main',
          fallbackModel: 'local-backup',
        ),
      );
      final refreshed = await store.mergeAndSaveRemote(
        primaryModel: ' sheet-main ',
        fallbackModel: 'sheet-backup',
        systemPrompt: 'new prompt',
        memoryCore: 'new memory',
        syncedAtMs: 1800001,
      );
      expect(refreshed.primaryModel, 'local-main');
      expect(refreshed.fallbackModel, 'local-backup');
      expect(refreshed.systemPrompt, 'new prompt');
      expect(refreshed.memoryCore, 'new memory');
      expect(refreshed.lastSyncedAt, 1800001);

      final changed = await store.mergeAndSaveRemote(
        primaryModel: 'sheet-new',
        fallbackModel: ' ',
      );
      expect(changed.primaryModel, 'sheet-new');
      expect(changed.fallbackModel, 'local-backup');
      await store.save(changed.copyWith(primaryModel: 'local-again'));
      await store.mergeAndSaveRemote(
        primaryModel: 'sheet-new',
        fallbackModel: 'sheet-new-backup',
      );
      final reopened = await store.load(reload: true);
      expect(reopened.primaryModel, 'local-again');
      expect(reopened.fallbackModel, 'sheet-new-backup');
    },
  );

  test('mergeAndSaveRemote preserves models chosen before first sync', () async {
    SharedPreferences.setMockInitialValues({});
    const store = AiConfigStore();
    await store.save(const AiConfig(primaryModel: 'local-main'));
    for (var i = 0; i < 2; i++) {
      final merged = await store.mergeAndSaveRemote(
        primaryModel: 'old-sheet-main',
        fallbackModel: 'sheet-backup',
      );
      expect(merged.primaryModel, 'local-main');
      expect(merged.fallbackModel, 'sheet-backup');
    }
  });

  test('missing API key returns friendly Z reply without HTTP call', () async {
    var httpCalled = false;
    final logged = <String>[];
    final client = MockClient((request) async {
      httpCalled = true;
      return http.Response('', 200);
    });

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => null,
      configLoader: () async => defaultConfig,
      httpClient: client,
      onErrorLog: (code, detail) => logged.add(code),
    );

    final reply = await provider.generateReply(prompt: 'Xin chào');

    expect(httpCalled, isFalse);
    expect(reply.isError, isTrue);
    expect(reply.errorCode, 'MISSING_API_KEY');
    expect(reply.suggestedMood, PetMood.idle);
    expect(reply.text, contains('Z'));
    expect(logged, <String>['MISSING_API_KEY']);
  });

  test('401/403 invalid API key does not fallback and logs error code', () async {
    var calls = 0;
    final logged = <String>[];
    final client = MockClient((request) async {
      calls++;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'error': <String, dynamic>{'message': 'API key not valid'},
        }),
        403,
      );
    });

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'bad-key',
      configLoader: () async => defaultConfig,
      httpClient: client,
      onErrorLog: (code, detail) => logged.add(code),
    );

    final reply = await provider.generateReply(prompt: 'Hello');

    expect(calls, 1);
    expect(reply.isError, isTrue);
    expect(reply.errorCode, 'HTTP_403');
    expect(reply.text, contains('HTTP_403'));
    expect(logged, <String>['HTTP_403']);
  });

  test('network error and timeout fail safely without throwing', () async {
    final logged = <String>[];
    final offlineClient = MockClient(
      (request) async => throw const SocketException('No Internet'),
    );

    final offlineProvider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      httpClient: offlineClient,
      onErrorLog: (code, detail) => logged.add(code),
    );

    final offlineReply = await offlineProvider.generateReply(prompt: 'Ping');
    expect(offlineReply.isError, isTrue);
    expect(offlineReply.errorCode, 'NETWORK_ERROR');

    final slowClient = MockClient(
      (request) async => throw TimeoutException('Timed out'),
    );
    String? timeoutDetail;
    final timeoutProvider = GeminiAiBrainProvider(
      timeout: const Duration(seconds: 7),
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      httpClient: slowClient,
      onErrorLog: (code, detail) {
        logged.add(code);
        if (code == 'TIMEOUT') timeoutDetail = detail;
      },
    );

    final timeoutReply = await timeoutProvider.generateReply(prompt: 'Ping');
    expect(timeoutReply.isError, isTrue);
    expect(timeoutReply.errorCode, 'TIMEOUT');
    expect(timeoutDetail, contains('chờ 7 giây'));
    // C1: a timeout now tries the fallback model once before giving up.
    expect(timeoutReply.isFallbackUsed, isTrue);
    expect(logged, <String>['NETWORK_ERROR', 'TIMEOUT_FALLBACK', 'TIMEOUT']);
  });

  test('configured Drive Hub attaches tools and executes add_drive_task functionCall', () async {
    late Map<String, dynamic> geminiRequestBody;
    late Map<String, dynamic> hubPayload;

    final geminiClient = MockClient((request) async {
      geminiRequestBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'functionCall': <String, dynamic>{
                      'name': 'add_drive_task',
                      'args': <String, dynamic>{
                        'content': 'Viết kế hoạch sprint mới',
                        'ai': '@claude',
                      },
                    },
                  },
                ],
              },
            },
          ],
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final hubClient = MockClient((request) async {
      hubPayload = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{'ok': true, 'message': 'Queued'}),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final hubService = DriveHubService(
      configLoader: () async => configuredHub,
      httpClient: hubClient,
    );

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      driveHubService: hubService,
      httpClient: geminiClient,
    );

    final reply = await provider.generateReply(
      actions: ChatActionContext(current: () async => true, confirm: (_) async => true),
      prompt: 'Giao @claude: Viết kế hoạch sprint mới',
    );

    final tools = geminiRequestBody['tools'] as List<dynamic>;
    final declarations =
        (tools.first as Map<String, dynamic>)['functionDeclarations']
            as List<dynamic>;
    expect(
      declarations.map((d) => (d as Map)['name']),
      containsAll(<String>['add_drive_task', 'save_drive_memory']),
    );

    expect(hubPayload['action'], 'add_task');
    expect(hubPayload['ai'], '@claude');
    expect(hubPayload['content'], 'Viết kế hoạch sprint mới');

    expect(reply.isError, isFalse);
    expect(reply.suggestedMood, PetMood.happy);
    expect(reply.text, contains('Z đã giao việc cho @claude'));
    expect(reply.text, contains('Viết kế hoạch sprint mới'));
    expect(reply.metadata['toolOk'], isTrue);
  });

  test('configured Drive Hub executes save_drive_memory functionCall and handles errors safely', () async {
    late Map<String, dynamic> hubPayload;
    var shouldFail = false;
    final logged = <String>[];

    final geminiClient = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'functionCall': <String, dynamic>{
                      'name': 'save_drive_memory',
                      'args': <String, dynamic>{
                        'content': 'Sinh nhật mẹ ngày 15/10',
                      },
                    },
                  },
                ],
              },
            },
          ],
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final hubClient = MockClient((request) async {
      hubPayload = jsonDecode(request.body) as Map<String, dynamic>;
      if (shouldFail) {
        return http.Response(
          jsonEncode(<String, dynamic>{'ok': false, 'error': 'Invalid token'}),
          200,
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{'ok': true}),
        200,
      );
    });

    final hubService = DriveHubService(
      configLoader: () async => configuredHub,
      httpClient: hubClient,
    );

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      driveHubService: hubService,
      httpClient: geminiClient,
      onErrorLog: (code, detail) => logged.add(code),
    );

    final okReply = await provider.generateReply(
      actions: ChatActionContext(current: () async => true, confirm: (_) async => true),
      prompt: 'Nhớ giúp mình: Sinh nhật mẹ ngày 15/10',
    );
    expect(hubPayload['action'], 'add_memory');
    expect(hubPayload['content'], 'Sinh nhật mẹ ngày 15/10');
    expect(okReply.isError, isFalse);
    expect(okReply.text, contains('Z đã lưu vào bộ nhớ chung'));

    shouldFail = true;
    final errReply = await provider.generateReply(
      actions: ChatActionContext(current: () async => true, confirm: (_) async => true),
      prompt: 'Nhớ giúp mình: Sinh nhật mẹ ngày 15/10',
    );
    expect(errReply.isError, isTrue);
    expect(errReply.errorCode, 'DRIVE_HUB_ERROR');
    expect(errReply.text, contains('Invalid token'));
    expect(logged, <String>['DRIVE_HUB_ERROR']);
  });

  test('unconfigured Drive Hub prompts user politely on task/memory commands without calling Gemini', () async {
    var geminiCalled = false;
    final geminiClient = MockClient((request) async {
      geminiCalled = true;
      return http.Response('', 200);
    });

    final hubService = DriveHubService(
      configLoader: () async => const DriveHubConfig(),
    );

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => defaultConfig,
      driveHubService: hubService,
      httpClient: geminiClient,
    );

    final taskReply = await provider.generateReply(
      prompt: 'Giao @gemini: Tạo dàn ý bài thuyết trình',
    );
    final memoryReply = await provider.generateReply(
      prompt: 'Nhớ giúp mình: Tôi dị ứng hải sản',
    );

    expect(geminiCalled, isFalse);
    expect(taskReply.isError, isFalse);
    expect(taskReply.text, contains('Đăng nhập Google'));
    expect(memoryReply.isError, isFalse);
    expect(memoryReply.text, contains('Đăng nhập Google'));
  });

  test('gắn phần Điều Z nhớ vào lời nhắc khi có mục khớp, không đọc MemoryCore cũ', () async {
    late Map<String, dynamic> capturedWithMemory;
    late Map<String, dynamic> capturedWithoutMemory;
    var callIndex = 0;

    final client = MockClient((request) async {
      callIndex++;
      final decoded = jsonDecode(request.body) as Map<String, dynamic>;
      if (callIndex == 1) {
        capturedWithMemory = decoded;
      } else {
        capturedWithoutMemory = decoded;
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, String>>[
                  <String, String>{'text': 'OK'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    const currentConfig = AiConfig(
      primaryModel: 'gemini-3.6-flash',
      fallbackModel: 'gemini-3.5-flash-lite',
      systemPrompt: 'Bạn là Z.',
      memoryCore: 'Ghi nhớ cũ trong Sheet',
    );
    final asked = <String>[];

    final provider = GeminiAiBrainProvider(
      apiKeyLoader: () async => 'AIzaValidKey',
      configLoader: () async => currentConfig,
      httpClient: client,
      recall: (prompt) async {
        asked.add(prompt);
        return prompt == 'Ping'
            ? MemorySelection.none
            : const MemorySelection([], '--- ĐIỀU Z NHỚ ---\n- Mốc 5');
      },
    );

    await provider.generateReply(prompt: 'Trạng thái dự án?');
    final sysWithMem =
        capturedWithMemory['systemInstruction']['parts'][0]['text'] as String;
    expect(
      sysWithMem,
      contains('\n\n--- ĐIỀU Z NHỚ ---\n- Mốc 5'),
    );
    expect(sysWithMem, isNot(contains('Ghi nhớ cũ trong Sheet')));

    await provider.generateReply(prompt: 'Ping');
    final sysWithoutMem =
        capturedWithoutMemory['systemInstruction']['parts'][0]['text']
            as String;
    expect(sysWithoutMem, isNot(contains('ĐIỀU Z NHỚ')));
    expect(asked, ['Trạng thái dự án?', 'Ping']);
  });
}
