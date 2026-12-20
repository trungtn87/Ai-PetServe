import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const configured = DriveHubConfig(
    webhookUrl: 'https://script.google.com/macros/s/test-deploy/exec',
    secretToken: 'secret-xyz-123',
  );

  test('addTask sends expected JSON payload and returns ok on 200', () async {
    late Map<String, dynamic> capturedBody;
    late Uri capturedUri;

    final client = MockClient((request) async {
      capturedUri = request.url;
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ok': true,
          'message': 'Đã thêm vào AI_Task_Queue',
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final service = DriveHubService(
      configLoader: () async => configured,
      httpClient: client,
    );

    final result = await service.addTask(
      content: 'Tổng hợp báo cáo tuần',
      ai: 'claude',
    );

    expect(result.ok, isTrue);
    expect(result.message, 'Đã thêm vào AI_Task_Queue');
    expect(capturedUri.toString(), configured.webhookUrl);
    expect(capturedBody['token'], 'secret-xyz-123');
    expect(capturedBody['action'], 'add_task');
    expect(capturedBody['ai'], '@claude');
    expect(capturedBody['content'], 'Tổng hợp báo cáo tuần');
  });

  test('addTask defaults unknown ai target to @gemini and handles 302 redirect via GET', () async {
    final methodsAndUrls = <String>[];
    late Map<String, dynamic> postBody;

    final client = MockClient((request) async {
      methodsAndUrls.add('${request.method} ${request.url}');
      if (request.method == 'POST') {
        postBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          '',
          302,
          headers: <String, String>{
            'location':
                'https://script.googleusercontent.com/macros/echo?user_content_key=abc',
          },
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ok': true,
          'message': 'Redirect OK',
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final service = DriveHubService(
      configLoader: () async => configured,
      httpClient: client,
    );

    final result = await service.addTask(
      content: 'Kiểm tra redirect',
      ai: 'unknown-bot',
    );

    expect(result.ok, isTrue);
    expect(result.message, 'Redirect OK');
    expect(postBody['ai'], '@gemini');
    expect(methodsAndUrls.length, 2);
    expect(methodsAndUrls[0], startsWith('POST https://script.google.com/'));
    expect(
      methodsAndUrls[1],
      'GET https://script.googleusercontent.com/macros/echo?user_content_key=abc',
    );
  });

  test('addMemory sends action add_memory with content and token', () async {
    late Map<String, dynamic> capturedBody;

    final client = MockClient((request) async {
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{'ok': true, 'message': 'Memory saved'}),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final service = DriveHubService(
      configLoader: () async => configured,
      httpClient: client,
    );

    final result = await service.addMemory(content: 'Tôi thích uống trà đá');

    expect(result.ok, isTrue);
    expect(capturedBody['token'], 'secret-xyz-123');
    expect(capturedBody['action'], 'add_memory');
    expect(capturedBody['content'], 'Tôi thích uống trà đá');
    expect(capturedBody.containsKey('ai'), isFalse);
  });

  test('unconfigured hub returns NOT_CONFIGURED without HTTP call', () async {
    var called = false;
    final client = MockClient((request) async {
      called = true;
      return http.Response('', 200);
    });

    final service = DriveHubService(
      configLoader: () async => const DriveHubConfig(),
      httpClient: client,
    );

    final result = await service.addTask(content: 'Test');
    expect(called, isFalse);
    expect(result.ok, isFalse);
    expect(result.error, 'NOT_CONFIGURED');
  });

  test('HTML response and SocketException return ok: false safely', () async {
    final htmlClient = MockClient(
      (request) async => http.Response('<html><body>Sign in</body></html>', 200),
    );
    final htmlService = DriveHubService(
      configLoader: () async => configured,
      httpClient: htmlClient,
    );

    final htmlResult = await htmlService.addMemory(content: 'Test');
    expect(htmlResult.ok, isFalse);
    expect(htmlResult.error, contains('HTML'));

    final offlineClient = MockClient(
      (request) async => throw const SocketException('No route to host'),
    );
    final offlineService = DriveHubService(
      configLoader: () async => configured,
      httpClient: offlineClient,
    );

    final offlineResult = await offlineService.addTask(content: 'Test');
    expect(offlineResult.ok, isFalse);
    expect(offlineResult.error, contains('Mất kết nối'));
  });

  test('fetchConfig sends get_config and parses config fields, quickChips and memoryCore', () async {
    late Map<String, dynamic> capturedBody;

    final client = MockClient((request) async {
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ok': true,
          'config': <String, dynamic>{
            'primaryModel': 'gemini-3.6-flash',
            'fallbackModel': 'gemini-3.5-flash-lite',
            'systemPrompt': 'Prompt từ Drive cho Z.',
            'quickChips': 'Giao @claude:, Nhớ gấp:, Dịch Anh-Việt: , ',
          },
          'memoryCore': 'Dự án Petserve đang ở Mốc 5.\nChủ nhân thích trả lời ngắn.',
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final service = DriveHubService(
      configLoader: () async => configured,
      httpClient: client,
    );

    final res = await service.fetchConfig();

    expect(capturedBody['token'], 'secret-xyz-123');
    expect(capturedBody['action'], 'get_config');
    expect(res.ok, isTrue);
    expect(res.primaryModel, 'gemini-3.6-flash');
    expect(res.fallbackModel, 'gemini-3.5-flash-lite');
    expect(res.systemPrompt, 'Prompt từ Drive cho Z.');
    expect(res.quickChips, <String>[
      'Giao @claude:',
      'Nhớ gấp:',
      'Dịch Anh-Việt:',
    ]);
    expect(
      res.memoryCore,
      'Dự án Petserve đang ở Mốc 5.\nChủ nhân thích trả lời ngắn.',
    );
  });

  test('fetchConfig handles 302 redirect via GET and preserves non-empty merge rules', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = const AiConfigStore();
    await store.save(
      const AiConfig(
        primaryModel: 'custom-primary',
        fallbackModel: 'custom-fallback',
        systemPrompt: 'Local prompt',
        quickChips: <String>['Chip cũ:'],
        memoryCore: 'Bộ nhớ cũ',
      ),
    );

    final methods = <String>[];
    final client = MockClient((request) async {
      methods.add(request.method);
      if (request.method == 'POST') {
        return http.Response(
          '',
          302,
          headers: <String, String>{
            'location': 'https://script.googleusercontent.com/macros/echo?k=1',
          },
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ok': true,
          'config': <String, dynamic>{
            'primaryModel': '',
            'fallbackModel': 'gemini-3.5-flash-lite',
            'systemPrompt': '   ',
            'quickChips': '',
          },
          'memoryCore': 'Bộ nhớ mới từ Drive',
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final service = DriveHubService(
      configLoader: () async => configured,
      httpClient: client,
    );

    final fetched = await service.fetchConfig();
    expect(methods, <String>['POST', 'GET']);
    expect(fetched.ok, isTrue);
    expect(fetched.primaryModel, isNull);
    expect(fetched.fallbackModel, 'gemini-3.5-flash-lite');
    expect(fetched.systemPrompt, isNull);
    expect(fetched.quickChips, isNull);
    expect(fetched.memoryCore, 'Bộ nhớ mới từ Drive');

    final merged = await store.mergeAndSaveRemote(
      primaryModel: fetched.primaryModel,
      fallbackModel: fetched.fallbackModel,
      systemPrompt: fetched.systemPrompt,
      quickChips: fetched.quickChips,
      memoryCore: fetched.memoryCore,
      syncedAtMs: 1700000000000,
    );

    expect(merged.primaryModel, 'custom-primary');
    // Reading a Sheet for the first time does not date its model selection.
    expect(merged.fallbackModel, 'custom-fallback');
    expect(merged.systemPrompt, 'Local prompt');
    expect(merged.quickChips, <String>['Chip cũ:']);
    expect(merged.memoryCore, 'Bộ nhớ mới từ Drive');
    expect(merged.lastSyncedAt, 1700000000000);
  });

  test('fetchConfig returns NOT_CONFIGURED without HTTP call when hub missing', () async {
    var called = false;
    final client = MockClient((request) async {
      called = true;
      return http.Response('', 200);
    });

    final service = DriveHubService(
      configLoader: () async => const DriveHubConfig(),
      httpClient: client,
    );

    final res = await service.fetchConfig();
    expect(called, isFalse);
    expect(res.ok, isFalse);
    expect(res.error, 'NOT_CONFIGURED');
  });
}
