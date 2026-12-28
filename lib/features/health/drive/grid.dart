import '../../google_drive/drive_api_client.dart';
import 'rows.dart';

typedef Json = Map<String, dynamic>;

class HealthProblem implements Exception {
  const HealthProblem(this.message);
  final String message;
}

class HealthPaused implements Exception {
  const HealthPaused();
}

const differentAccount = HealthProblem(
  'Bạn đang dùng tài khoản Google khác tài khoản đã lưu trước đây.',
);
const missingRoot = HealthProblem('Thư mục PetServe Z không còn ở vị trí cũ.');
const changed = HealthProblem('Không xác nhận được liên kết với Drive.');
const invalid = HealthProblem('Không đọc được bảng PetServe Z sức khỏe.');
HealthProblem rowProblem(String tab, int index) =>
    HealthProblem('Dòng ${index + 1} ở trang $tab không đọc được.');

const titles = [dayTitle, tripTitle];

Json dimension(int id, String axis, int from, int to) => {
  'sheetId': id,
  'dimension': axis,
  'startIndex': from,
  'endIndex': to,
};

Json cell(Object? v) => {
  if (v != null)
    'userEnteredValue': {
      if (v is num)
        'numberValue': v
      else if (v is bool)
        'boolValue': v
      else
        'stringValue': v,
    },
};

Json update(int id, int row, int col, Cells cells) => {
  'updateCells': {
    'start': {'sheetId': id, 'rowIndex': row, 'columnIndex': col},
    'fields': 'userEnteredValue',
    'rows': [
      {'values': cells.map(cell).toList()},
    ],
  },
};

List<Json> initialize(int first) {
  final second = first == 1 ? 2 : 1;
  return [
    {
      'updateSheetProperties': {
        'properties': {'sheetId': first, 'title': dayTitle},
        'fields': 'title',
      },
    },
    {
      'addSheet': {
        'properties': {'sheetId': second, 'title': tripTitle},
      },
    },
    for (final (id, headers, visible) in [
      (first, dayHeaders, 10),
      (second, tripHeaders, 5),
    ]) ...[
      update(id, 0, 0, headers),
      {
        'updateDimensionProperties': {
          'range': dimension(id, 'COLUMNS', visible, headers.length),
          'properties': {'hiddenByUser': true},
          'fields': 'hiddenByUser',
        },
      },
      {
        'updateSheetProperties': {
          'properties': {
            'sheetId': id,
            'gridProperties': {'frozenRowCount': 1},
          },
          'fields': 'gridProperties.frozenRowCount',
        },
      },
    ],
  ];
}

/// Chỉ đụng giá trị ở các cột Z quản lý. Vị trí luôn lấy từ dòng đầu.
class Grid {
  Grid(this.id, this.capacity, this.headers, List<Cells> values)
    : length = values.length {
    for (final name in headers) {
      final first = values.firstOrNull ?? [];
      if (!first.contains(name)) throw HealthProblem('Thiếu cột “$name”.');
      if (first.indexOf(name) != first.lastIndexOf(name)) {
        throw HealthProblem('Trùng cột “$name”.');
      }
      columns.add(first.indexOf(name));
    }
    for (var i = 1; i < length; i++) {
      final raw = values[i];
      final row = [
        for (final col in columns)
          if (col >= raw.length || raw[col] == '') null else raw[col],
      ];
      if (row.any((v) => v != null)) rows[i] = row;
    }
  }
  final int id, capacity;
  final List<String> headers;
  final columns = <int>[];
  final rows = <int, Cells>{};
  final edits = <Json>[];
  final removed = <int>[];
  int length;

  void patch(int? index, Map<int, Object?> fields) {
    final line = index ?? length++;
    final old = rows[line];
    final changedFields =
        fields.keys.where((k) => old?[k] != fields[k]).toList()
          ..sort((a, b) => columns[a].compareTo(columns[b]));
    for (var i = 0; i < changedFields.length;) {
      final start = columns[changedFields[i]];
      final values = <Object?>[];
      while (i < changedFields.length &&
          columns[changedFields[i]] == start + values.length) {
        values.add(fields[changedFields[i++]]);
      }
      edits.add(update(id, line, start, values));
    }
  }

  Iterable<Json> requests({bool fresh = false}) sync* {
    if (length > capacity) {
      yield {
        'appendDimension': {
          'sheetId': id,
          'dimension': 'ROWS',
          'length': length - capacity,
        },
      };
    }
    if (fresh || length > capacity) {
      for (final (i, name) in headers.indexed) {
        final format = switch (name) {
          'Ngày' => ('DATE', 'dd/mm/yyyy'),
          'Đi ngủ' || 'Thức dậy' || 'Bắt đầu' => ('DATE_TIME', 'hh:mm'),
          'Km' || 'Km đạp' => ('NUMBER', '0.00'),
          'Ngủ (phút)' || 'Phút đạp' || 'Phút' => ('NUMBER', '0'),
          'Bước' => ('NUMBER', '#,##0'),
          _ => null,
        };
        if (format == null) continue;
        yield {
          'repeatCell': {
            'range': {
              'sheetId': id,
              'startColumnIndex': columns[i],
              'endColumnIndex': columns[i] + 1,
              'startRowIndex': fresh ? 1 : capacity,
            },
            'cell': {
              'userEnteredFormat': {
                'numberFormat': {'type': format.$1, 'pattern': format.$2},
              },
            },
            'fields': 'userEnteredFormat.numberFormat',
          },
        };
      }
    }
    yield* edits;
    removed.sort();
    for (final line in removed.reversed) {
      yield {
        'deleteDimension': {'range': dimension(id, 'ROWS', line, line + 1)},
      };
    }
  }
}

Future<(Grid, Grid)> readGrid(
  DriveApiClient api,
  String sheet, {
  required bool fresh,
}) async {
  Future<List<Json>> tabs() async {
    final result = await api.sendJson(
      'GET',
      Uri.https('sheets.googleapis.com', '/v4/spreadsheets/$sheet', {
        'fields': 'sheets.properties(sheetId,title,gridProperties(rowCount))',
      }),
    );
    return [for (final s in result['sheets'] as List) s['properties'] as Json];
  }

  var info = await tabs();
  if (fresh && info.length == 1 && !titles.contains(info.single['title'])) {
    await api.sheetsBatchUpdate(
      sheet,
      initialize(info.single['sheetId'] as int),
    );
    info = await tabs();
  }
  for (final title in titles) {
    if (!info.any((s) => s['title'] == title)) {
      throw HealthProblem('Bảng PetServe Z sức khỏe thiếu trang $title.');
    }
  }
  final values = await api.getValues(sheet, [for (final t in titles) "'$t'"]);
  Grid tab(int i, List<String> headers) {
    final props = info.singleWhere((s) => s['title'] == titles[i]);
    return Grid(
      props['sheetId'] as int,
      props['gridProperties']['rowCount'] as int,
      headers,
      values[i],
    );
  }

  final days = tab(0, dayHeaders), rides = tab(1, tripHeaders);
  if (fresh) {
    await api.sheetsBatchUpdate(sheet, [
      ...days.requests(fresh: true),
      ...rides.requests(fresh: true),
    ]);
  }
  return (days, rides);
}
