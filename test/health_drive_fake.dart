import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/google_drive/drive_api_client.dart';
import 'package:petserve/features/google_drive/google_auth.dart';
import 'package:petserve/features/health/drive/grid.dart';
import 'package:petserve/features/health/drive/health_drive.dart';
import 'package:petserve/features/health/drive/rows.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:petserve/features/health/steps.dart';

const account = GoogleDriveAccount(
  email: 'test@example.invalid',
  folderId: 'parent',
);
final day = DateTime(2026, 2, 28);
Ride trip(int minute, {int second = 0}) => Ride(
  id: minute,
  start: DateTime.utc(2026, 2, 28, 23, minute, second),
  end: DateTime.utc(2026, 2, 28, 23, minute + 50, second),
  offset: const Duration(hours: 7),
  duration: const Duration(minutes: 45),
  meters: 4200,
  segments: 2,
);
final night = Sleep(
  id: 1,
  start: DateTime.utc(2026, 2, 27, 22),
  end: DateTime.utc(2026, 2, 28, 6),
  manual: false,
  partial: true,
  offset: const Duration(hours: 7),
);
final nap = Sleep(
  id: 2,
  start: DateTime.utc(2026, 2, 28, 12),
  end: DateTime.utc(2026, 2, 28, 13),
  manual: true,
  partial: false,
  offset: const Duration(hours: 7),
);

class FakeSteps extends StepsStore {
  final days = {day: 1234};
  final old = <DateTime, int>{};
  int legacyReads = 0;
  bool failLegacy = false;
  @override
  Future<Map<DateTime, int>> legacyDays() async {
    legacyReads++;
    if (failLegacy) throw Exception("legacy");
    return old;
  }

  @override
  Future<StepsResult> read() async => StepsResult('ok', {...days});
}

class FakeSleep extends SleepStore {
  final data = [night, nap];
  @override
  Future<SleepData> read() async => SleepData('off', data);
}

class FakeRides extends RideStore {
  @override
  Future<RideStatus> status() async => const RideStatus();
  final data = [trip(40)];
  @override
  Future<List<Ride>> list() async => data;
  @override
  Future<List<RidePoint>> points(int id) async => const [
    RidePoint(0.123, 0.321, 0),
    RidePoint(0.1, 0.32, 0),
    RidePoint(0.12, 0.3, 1),
  ];
}

class FakeDrive implements GoogleTokenSource {
  final storage = MemoryGoogleDriveStorage(account);
  final steps = FakeSteps(), sleep = FakeSleep(), rides = FakeRides();
  late final drive = HealthDrive(
    storage: storage,
    steps: steps,
    sleep: sleep,
    rides: rides,
    tokens: this,
    httpClient: () => MockClient(request),
    clock: () => DateTime(2026, 3, 1, 9, 5),
  );
  final files = <String, Json>{
    'parent': {
      'id': 'parent',
      'name': 'PetServe Z',
      'parents': ['root'],
      'mimeType': DriveApiClient.folderMime,
      'trashed': false,
    },
  };
  final media = <String, String>{};
  final names = ['Sheet1'];
  final capacity = [1000, 1000];
  final tables = [<Cells>[], <Cells>[]];
  List<Cells> get days => tables.first;
  List<Cells> get trips => tables.last;
  int calls = 0, writes = 0, lose = -1, fail = -1;
  String email = account.email!;
  bool offline = false, loseUpload = false;
  Future<void> Function()? beforeBatch;
  void Function()? afterRead;
  final formats = <(int, int, int), String>{};
  final queries = <String>[];
  @override
  Future<String> token({String? email, bool interactive = false}) async =>
      'fake';
  @override
  Future<void> invalidate(String token) async {}

  Future<http.Response> request(http.Request r) async {
    calls++;
    if (offline) throw Exception('offline');
    expect(r.headers['Authorization'], 'Bearer fake');
    final path = r.url.path;
    final q = r.url.queryParameters;
    final id = r.url.pathSegments.last;
    http.Response result(Object json) {
      if (calls == lose) throw Exception('response lost');
      return http.Response.bytes(utf8.encode(jsonEncode(json)), 200);
    }

    if (fail == calls) {
      return http.Response('{"error":{"message":"1234 0.123"}}', 403);
    }
    if (id == 'about') {
      return result({
        'user': {'emailAddress': email},
      });
    }
    if (r.url.host == 'sheets.googleapis.com') {
      if (path.endsWith('values:batchGet')) {
        expect(q['valueRenderOption'], 'UNFORMATTED_VALUE');
        afterRead?.call();
        return result({
          'valueRanges': [
            for (final t in tables)
              {
                'values': [
                  for (final row in t)
                    [
                      for (final v in row)
                        if (v is double && v == v.truncateToDouble())
                          v.toInt()
                        else
                          v,
                    ],
                ],
              },
          ],
        });
      }
      if (r.method == 'GET') {
        return result({
          'sheets': [
            for (final (i, name) in names.indexed)
              {
                'properties': {
                  'title': name,
                  'sheetId': i,
                  'gridProperties': {'rowCount': capacity[i]},
                },
              },
          ],
        });
      }
      await beforeBatch?.call();
      for (final item
          in jsonDecode(utf8.decode(r.bodyBytes))['requests'] as List) {
        final req = (item as Map).values.single;
        switch (item.keys.single) {
          case 'updateSheetProperties':
            if (req['fields'] == 'title') names[0] = req['properties']['title'];
          case 'addSheet':
            names.add(req['properties']['title']);
          case 'appendDimension':
            capacity[req['sheetId'] as int] += req['length'] as int;
          case 'deleteDimension':
            final range = req['range'];
            tables[range['sheetId']].removeAt(range['startIndex']);
            writes++;
          case 'updateCells':
            expect(req['fields'], 'userEnteredValue');
            final start = req['start'];
            final tab = start['sheetId'] as int;
            final rows = tables[tab];
            final n = start['rowIndex'] as int;
            expect(n, lessThan(capacity[tab]));
            while (rows.length <= n) {
              rows.add([]);
            }
            var col = start['columnIndex'] as int;
            for (final cell in req['rows'][0]['values']) {
              while (rows[n].length <= col) {
                rows[n].add(null);
              }
              rows[n][col++] =
                  (cell['userEnteredValue'] as Map?)?.values.single;
            }
            writes++;
          case 'repeatCell':
            expect(req['fields'], 'userEnteredFormat.numberFormat');
            final range = req['range'];
            final format = req['cell']['userEnteredFormat']['numberFormat'];
            if (format['type'] == 'NUMBER') {
              formats[(
                    range['sheetId'] as int,
                    range['startColumnIndex'] as int,
                    range['startRowIndex'] as int,
                  )] =
                  format['pattern'] as String;
            }
          case 'updateDimensionProperties':
            expect(req['properties']['hiddenByUser'], true);
          default:
            throw StateError('unexpected operation');
        }
      }
      return result({});
    }
    expect(r.url.host, 'www.googleapis.com');
    if (q['alt'] == 'media') return http.Response(media[id]!, 200);
    if (r.method == 'GET' && id == 'files') {
      final query = q['q']!;
      queries.add(query);
      return result({
        'files': [
          for (final f in files.values)
            if (query.contains("'${f['parents'][0]}' in parents") &&
                (!query.contains('trashed = false') || f['trashed'] == false) &&
                (query.contains("name = '${f['name']}'") ||
                    query.contains(
                      "value='${f['appProperties']?['petserveHealth']}'",
                    )))
              f,
        ],
      });
    }
    if (r.method == 'GET') {
      return files[id] == null ? http.Response('', 404) : result(files[id]!);
    }
    final text = utf8.decode(r.bodyBytes);
    if (r.method == 'PATCH') {
      final patch = jsonDecode(text);
      if (patch['trashed'] == true) files[id]!['trashed'] = true;
      if (patch['appProperties'] != null) {
        (files[id]!['appProperties'] ??= <String, dynamic>{}).addAll(
          patch['appProperties'],
        );
      }
      return result(files[id]!);
    }
    final key = 'f${files.length}';
    final upload = path.contains('/upload/');
    final data = jsonDecode(
      upload ? text.split('\r\n\r\n')[1].split('\r\n').first : text,
    );
    if (upload) media[key] = text.split('\r\n\r\n').last.split('\r\n--').first;
    files[key] = {
      'id': key,
      ...data as Json,
      'trashed': false,
      if (upload) 'size': media[key]!.length.toString(),
    };
    if (upload && loseUpload) {
      loseUpload = false;
      throw Exception('response lost');
    }
    return result(files[key]!);
  }
}
