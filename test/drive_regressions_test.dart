import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _KeyStorage implements SecureKeyStorage {
  @override
  Future<String?> readApiKey() async => 'mock-key';
  @override
  Future<bool> hasApiKey() async => true;
  @override
  Future<void> deleteApiKey() async {}
  @override
  Future<void> saveApiKey(String value) async {}
}

const _config = DriveHubConfig(
  webhookUrl: 'https://script.google.com/exec',
  secretToken: 'mock-secret',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final code in [301, 302, 303]) {
    test(
      '$code follows HTTPS with GET and no token/body, even after 307',
      () async {
        final requests = <http.Request>[];
        final service = DriveHubService(
          configLoader: () async => _config,
          httpClient: MockClient((request) async {
            requests.add(request);
            if (requests.length == 1) {
              return http.Response(
                '',
                code,
                headers: {
                  'location': 'https://script.googleusercontent.com/echo',
                },
              );
            }
            if (requests.length == 2) {
              return http.Response('', 307, headers: {'location': '/result'});
            }
            return http.Response('{"ok":true}', 200);
          }),
        );
        expect((await service.addMemory(content: '=1+1')).ok, isTrue);
        expect(requests.map((r) => r.method), ['POST', 'GET', 'GET']);
        for (final request in requests.skip(1)) {
          expect(request.body, isEmpty);
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.headers.containsKey('content-type'), isFalse);
          expect(request.url.toString(), isNot(contains('mock-secret')));
        }
      },
    );
  }

  for (final code in [307, 308]) {
    for (final target in [
      'https://evil.example/steal',
      'http://script.google.com/next',
      'https://script.google.com:444/next',
    ]) {
      test('$code blocks $target before sending a second request', () async {
        var calls = 0;
        final service = DriveHubService(
          configLoader: () async => _config,
          httpClient: MockClient((r) async {
            calls++;
            return http.Response('', code, headers: {'location': target});
          }),
        );
        expect((await service.addTask(content: 'private')).ok, isFalse);
        expect(calls, 1);
      });
    }
    test('$code resends POST only to same HTTPS origin', () async {
      final requests = <http.Request>[];
      final service = DriveHubService(
        configLoader: () async => _config,
        httpClient: MockClient((r) async {
          requests.add(r);
          return requests.length == 1
              ? http.Response('', code, headers: {'location': '/next'})
              : http.Response('{"ok":true}', 200);
        }),
      );
      expect((await service.addTask(content: 'task')).ok, isTrue);
      expect(requests.last.method, 'POST');
      expect(requests.last.body, requests.first.body);
    });
  }

  for (final code in [301, 302, 303]) {
    test('$code blocks HTTP downgrade', () async {
      var calls = 0;
      final service = DriveHubService(
        configLoader: () async => _config,
        httpClient: MockClient((r) async {
          calls++;
          return http.Response(
            '',
            code,
            headers: {'location': 'http://script.googleusercontent.com/echo'},
          );
        }),
      );
      expect((await service.fetchConfig()).ok, isFalse);
      expect(calls, 1);
    });
  }

  test(
    'rejects initial HTTP for every action without a network call',
    () async {
      var calls = 0;
      final service = DriveHubService(
        configLoader: () async => const DriveHubConfig(
          webhookUrl: 'http://example.com/exec',
          secretToken: 'secret',
        ),
        httpClient: MockClient((r) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      expect((await service.addTask(content: 'x')).ok, isFalse);
      expect((await service.addMemory(content: 'x')).ok, isFalse);
      expect((await service.fetchConfig()).ok, isFalse);
      expect(calls, 0);
    },
  );

  test('empty memory clears cache; missing/failed requests preserve it and other merge rules', () async {
    SharedPreferences.setMockInitialValues({});
    const store = AiConfigStore();
    await store.save(
      const AiConfig(
        memoryCore: 'old memory',
        primaryModel: 'local-primary',
        systemPrompt: 'local-prompt',
      ),
    );
    var body = '{"ok":true,"config":{"primaryModel":"","systemPrompt":""}}';
    var status = 200;
    final hub = DriveHubService(
      configLoader: () async => _config,
      httpClient: MockClient((_) async => http.Response(body, status)),
    );
    Future<void> sync() async {
      final fetched = await hub.fetchConfig();
      if (fetched.ok) {
        await store.mergeAndSaveRemote(
          memoryCore: fetched.memoryCore,
          primaryModel: fetched.primaryModel,
          systemPrompt: fetched.systemPrompt,
        );
      }
    }

    await sync();
    expect((await store.load()).memoryCore, 'old memory');
    body = '{"ok":true,"memoryCore":""}';
    status = 500;
    await sync();
    expect((await store.load()).memoryCore, 'old memory');
    status = 200;
    await sync();
    final current = await store.load();
    expect(current.memoryCore, '');
    expect(current.primaryModel, 'local-primary');
    expect(current.systemPrompt, 'local-prompt');
  });

  test(
    'next Gemini requests from both stores omit deleted Drive memory',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = AiConfigStore();
      await store.save(const AiConfig(memoryCore: 'stale shared memory'));
      final payloads = <Map<String, dynamic>>[];
      GeminiAiBrainProvider provider() => GeminiAiBrainProvider.withStores(
        keyStorage: _KeyStorage(),
        configStore: store,
        reloadConfig: true,
        httpClient: MockClient((r) async {
          payloads.add(jsonDecode(r.body) as Map<String, dynamic>);
          return http.Response(
            '{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}',
            200,
          );
        }),
      );
      final app = provider();
      final overlay = provider();
      await app.generateReply(prompt: 'before');
      await overlay.generateReply(prompt: 'before');
      expect(
        payloads.every((p) => jsonEncode(p).contains('stale shared memory')),
        isTrue,
      );
      final hub = DriveHubService(
        configLoader: () async => _config,
        httpClient: MockClient(
          (_) async => http.Response('{"ok":true,"memoryCore":""}', 200),
        ),
      );
      final fetched = await hub.fetchConfig();
      await store.mergeAndSaveRemote(memoryCore: fetched.memoryCore);
      payloads.clear();
      await app.generateReply(prompt: 'after');
      await overlay.generateReply(prompt: 'after');
      expect(payloads.length, 2);
      expect(
        payloads.every((p) => !jsonEncode(p).contains('stale shared memory')),
        isTrue,
      );
    },
  );
}
