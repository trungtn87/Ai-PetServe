import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:petserve/features/ai_brain/ai_brain_provider.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/features/control_panel/widgets/drive_hub_card.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/drive_hub_storage.dart';
import 'package:petserve/features/ai_brain/ai_config.dart';
import 'package:petserve/features/ai_brain/gemini_ai_brain_provider.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/features/drive_hub/drive_hub_service.dart';
import 'package:petserve/features/shared_memory/controller.dart';
import 'package:petserve/features/shared_memory/store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

class _Connection implements DriveHubStorage {
  DriveHubConfig config = _config;
  bool failSave = false;
  @override
  Future<DriveHubConfig> readConfig() async => config;
  @override
  Future<bool> isConfigured() async => config.isConfigured;
  @override
  Future<void> deleteConfig() async =>
      config = const DriveHubConfig(revision: 'off');
  @override
  Future<void> saveConfig({
    required String webhookUrl,
    required String secretToken,
  }) async {
    if (failSave) throw StateError('simulated write failure');
    config = DriveHubConfig(
      webhookUrl: webhookUrl,
      secretToken: secretToken,
      revision: DriveHubConfig.newId(),
    );
  }
}

const _config = DriveHubConfig(
  webhookUrl: 'https://script.google.com/exec',
  secretToken: 'mock-secret',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('disconnect and reconnect discard Hub context in both engines and ignore late sync', () async {
    SharedPreferences.setMockInitialValues({});
    final connection = _Connection();
    final store = AiConfigStore(connection: connection);
    final old = await store.scope();
    await store.save(const AiConfig(systemPrompt: 'owner-only'));
    await store.mergeAndSaveRemote(
      systemPrompt: 'hub-private',
      memoryCore: 'old-memory',
      quickChips: ['remote'],
      expectedScope: old,
    );
    final payloads = <String>[];
    Future<void> reply() async {
      final brain = GeminiAiBrainProvider.withStores(
        keyStorage: _KeyStorage(),
        configStore: AiConfigStore(connection: connection),
        reloadConfig: true,
        httpClient: MockClient((r) async {
          payloads.add(r.body);
          return http.Response(
            '{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}',
            200,
          );
        }),
      );
      await brain.generateReply(prompt: 'hi');
      brain.dispose();
    }

    await reply();
    expect(payloads.single, contains('hub-private'));
    // Từ 2.52.0 bộ nhớ lấy từ Điều Z nhớ, không từ trang MemoryCore.
    expect(payloads.single, isNot(contains('old-memory')));
    await connection.deleteConfig();
    await expectLater(
      store.mergeAndSaveRemote(memoryCore: 'late', expectedScope: old),
      throwsStateError,
    );
    await reply();
    await connection.saveConfig(
      webhookUrl: 'https://new.invalid',
      secretToken: 'new',
    );
    await reply();
    for (final body in payloads.skip(1)) {
      expect(body, contains('owner-only'));
      expect(body, isNot(contains('old-memory')));
      expect(body, isNot(contains('hub-private')));
    }
    expect((await store.load()).quickChips, AiConfig.defaultQuickChips);
  });

  for (final supportsRetry in [false, true]) {
    testWidgets(
      'new Hub requires its own token and failed saves stop sync and writes',
      (tester) async {
        final connection = _Connection();
        var writes = 0, syncs = 0;
        final hub = DriveHubService(
          configLoader: connection.readConfig,
          httpClient: MockClient((_) async {
            writes++;
            return http.Response('{"ok":true}', 200);
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: DriveHubCard(
                  storage: connection,
                  driveHubService: hub,
                  onLog: (_) {},
                  onSyncFromDrive: () async {
                    syncs++;
                    return (ok: true, message: 'ok');
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          'https://new.invalid/hub',
        );
        Future<void> press(String label) async {
          final button = find.text(label);
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await press('Đồng bộ từ Drive');
        expect(connection.config.webhookUrl, _config.webhookUrl);
        expect(syncs, 0);
        await tester.enterText(find.byType(TextField).last, 'sample-new');
        connection.failSave = true;
        await press('Test đẩy 1 task mẫu');
        await press('Đồng bộ từ Drive');
        expect(writes, 0);
        expect(syncs, 0);
        expect(connection.config.webhookUrl, _config.webhookUrl);
        hub.dispose();
      },
    );
    test(
      'lost Hub acknowledgement reuses ID only with advertised support $supportsRetry',
      () async {
        final ids = <String>[];
        final hub = DriveHubService(
          configLoader: () async => _config,
          httpClient: MockClient((r) async {
            final data = jsonDecode(r.body) as Map;
            if (data['action'] == 'get_config') {
              return http.Response(
                jsonEncode({'ok': true, 'requestIdSupported': supportsRetry}),
                200,
              );
            }
            ids.add(data['requestId'] as String);
            if (ids.length == 1) throw const SocketException('lost response');
            return http.Response(
              jsonEncode({'ok': true, 'requestId': ids.last}),
              200,
            );
          }),
        );
        await hub.fetchConfig();
        expect((await hub.addTask(content: 'sample')).ok, supportsRetry);
        expect(ids.toSet().length, 1);
        expect(ids.length, supportsRetry ? 2 : 1);
      },
    );
  }

  test('empty Hub acknowledgement remains unknown', () async {
    final hub = DriveHubService(
      configLoader: () async => _config,
      httpClient: MockClient((_) async => http.Response('', 200)),
    );
    expect((await hub.addMemory(content: 'sample')).ok, isFalse);
  });

  for (final fallback in [false, true]) {
    test(
      'late tool result cannot start an action after clear (fallback $fallback)',
      () async {
        final started = Completer<void>(), release = Completer<void>();
        var valid = true, models = 0, writes = 0, confirmations = 0;
        final hub = DriveHubService(
          configLoader: () async => _config,
          httpClient: MockClient((_) async {
            writes++;
            return http.Response('{"ok":true}', 200);
          }),
        );
        final brain = GeminiAiBrainProvider(
          apiKeyLoader: () async => 'test',
          configLoader: () async => const AiConfig(),
          driveHubService: hub,
          httpClient: MockClient((_) async {
            if (fallback && models++ == 0) return http.Response('', 503);
            started.complete();
            await release.future;
            return http.Response(
              jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'functionCall': {
                            'name': 'add_drive_task',
                            'args': {'content': 'sample'},
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            );
          }),
        );
        final request = brain.generateReply(
          prompt: 'Giao việc',
          actions: ChatActionContext(
            current: () async => valid,
            confirm: (_) async {
              confirmations++;
              return true;
            },
          ),
        );
        await started.future;
        valid = false;
        release.complete();
        expect((await request).isError, true);
        expect(writes, 0);
        expect(confirmations, 0);
      },
    );
  }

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

  test('app and overlay read the same Điều Z nhớ and omit forgotten items', () async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final dir = await Directory.systemTemp.createTemp('memory-both');
    final path = '${dir.path}/memory.db';
    SharedMemory memory() => SharedMemory(
      store: SharedMemoryStore(path: path),
      debounce: const Duration(days: 1),
    );
    final first = memory(), second = memory();
    const store = AiConfigStore();
    await store.save(const AiConfig(memoryCore: 'stale sheet memory'));
    final payloads = <String>[];
    GeminiAiBrainProvider provider(SharedMemory m) => GeminiAiBrainProvider(
      apiKeyLoader: () async => 'mock-key',
      configLoader: store.load,
      recall: m.recall,
      httpClient: MockClient((r) async {
        payloads.add(r.body);
        return http.Response(
          '{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}',
          200,
        );
      }),
    );
    final app = provider(first), overlay = provider(second);
    final item = await first.add('Báo cáo mẫu viết ngắn');
    final reply = await app.generateReply(prompt: 'viết báo cáo');
    expect(reply.metadata['memories'], [item.id]);
    await overlay.generateReply(prompt: 'viết báo cáo');
    expect(payloads.every((p) => p.contains('Báo cáo mẫu viết ngắn')), isTrue);
    await second.forget(item.id);
    payloads.clear();
    await app.generateReply(prompt: 'viết báo cáo');
    await overlay.generateReply(prompt: 'viết báo cáo');
    expect(payloads, hasLength(2));
    expect(payloads.any((p) => p.contains('Báo cáo mẫu')), isFalse);
    expect(payloads.any((p) => p.contains('stale sheet memory')), isFalse);
    for (final m in [first, second]) {
      m.dispose();
      await m.store.close();
    }
    await dir.delete(recursive: true);
  });
}
