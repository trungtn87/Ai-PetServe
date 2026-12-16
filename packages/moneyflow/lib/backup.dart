import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:csv/csv.dart';
import 'package:material_ui/material_ui.dart';

import 'device.dart';
import 'finance.dart';
import 'main.dart';
import 'planning.dart';
import 'store.dart';

const backupVersion = 1;
const maximumBackupBytes = 15 * 1024 * 1024;
const _backupHeader = 'MoneyFlow/v1/AES-256-GCM/PBKDF2-SHA256/600000';

class BackupCodec {
  const BackupCodec();

  Future<Uint8List> encode(
    List<DataRowMap> events, {
    String? passphrase,
  }) async {
    final data = utf8.encode(
      jsonEncode({'version': backupVersion, 'events': events}),
    );
    final checksum = (await Sha256().hash(data)).bytes;
    final payload = utf8.encode(
      jsonEncode({
        'data': base64Encode(data),
        'sha256': base64Encode(checksum),
      }),
    );
    if (passphrase == null) return Uint8List.fromList(payload);
    final salt = secureBytes(16);
    final algorithm = AesGcm.with256bits();
    final box = await algorithm.encrypt(
      payload,
      secretKey: await deriveKey(passphrase, salt),
      aad: utf8.encode(_backupHeader),
    );
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': _backupHeader,
          'salt': base64Encode(salt),
          'nonce': base64Encode(box.nonce),
          'ciphertext': base64Encode(box.cipherText),
          'mac': base64Encode(box.mac.bytes),
        }),
      ),
    );
  }

  bool encrypted(List<int> bytes) =>
      (jsonDecode(utf8.decode(bytes)) as DataRowMap).containsKey('ciphertext');

  Future<List<DataRowMap>> decode(List<int> bytes, {String? passphrase}) async {
    if (bytes.length > maximumBackupBytes) {
      throw const FormatException('File sao lưu quá lớn.');
    }
    var wrapper = jsonDecode(utf8.decode(bytes)) as DataRowMap;
    if (wrapper.containsKey('ciphertext')) {
      if (wrapper['format'] != _backupHeader || passphrase == null) {
        throw const FormatException('Cần mật khẩu sao lưu.');
      }
      final salt = base64Decode(wrapper['salt'] as String);
      final nonce = base64Decode(wrapper['nonce'] as String);
      final mac = base64Decode(wrapper['mac'] as String);
      if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
        throw const FormatException('File mã hóa không hợp lệ.');
      }
      final plain = await AesGcm.with256bits().decrypt(
        SecretBox(
          base64Decode(wrapper['ciphertext'] as String),
          nonce: nonce,
          mac: Mac(mac),
        ),
        secretKey: await deriveKey(passphrase, salt),
        aad: utf8.encode(_backupHeader),
      );
      wrapper = jsonDecode(utf8.decode(plain)) as DataRowMap;
    }
    final data = base64Decode(wrapper['data'] as String);
    if (base64Encode((await Sha256().hash(data)).bytes) != wrapper['sha256']) {
      throw const FormatException('Checksum không khớp.');
    }
    final content = jsonDecode(utf8.decode(data)) as DataRowMap;
    if (content['version'] != backupVersion) {
      throw const FormatException('Phiên bản sao lưu chưa được hỗ trợ.');
    }
    return (content['events'] as List).cast<DataRowMap>();
  }
}

const headers = [
  'date',
  'operation',
  'amount',
  'account_id',
  'category',
  'note',
  'id',
];

List<List<Object?>> exportRecords(List<DataRowMap> rows) => [
  headers,
  for (final r in rows)
    [
      r['business_date'],
      r['operation'],
      r['amount'],
      r['source_id'],
      r['category'],
      r['note'],
      r['id'],
    ],
];

String spreadsheetSafe(Object? value) {
  final text = value?.toString() ?? '';
  return RegExp(r'^[\s]*[=+@-]|^[\t\r\n]').hasMatch(text) ? "'$text" : text;
}

class ImportResult {
  const ImportResult(this.valid, this.duplicates, this.invalid);
  final List<DataRowMap> valid;
  final int duplicates, invalid;
}

ImportResult previewCsv(
  String text,
  List<DataRowMap> accounts,
  List<DataRowMap> previous,
) {
  final rows = csv.decode(text.replaceFirst('\ufeff', ''));
  if (rows.isEmpty ||
      rows.first.map((v) => v.toString()).join(',') != headers.join(',')) {
    throw const FormatException(
      'CSV cần cột date,operation,amount,account_id,category,note,id.',
    );
  }
  final knownIds = previous.map((r) => r['id']).toSet();
  final known = previous
      .map(
        (r) => jsonEncode([
          r['business_date'],
          r['operation'],
          r['amount'],
          r['source_id'],
          r['category'],
          r['note'],
        ]),
      )
      .toSet();
  final sources = {
    for (final row in accounts.where((r) => r['archived'] == 0))
      rowId(row): kind(row),
  };
  final valid = <DataRowMap>[];
  var duplicates = 0, invalid = 0;
  for (final row in rows.skip(1)) {
    if (row.length != headers.length) {
      invalid++;
      continue;
    }
    final date = row[0].toString(),
        operation = row[1].toString(),
        account = row[3].toString();
    final amount = int.tryParse(row[2].toString());
    final category = row[4].toString(),
        note = row[5].toString(),
        id = row[6].toString();
    final dedupe = jsonEncode([
      date,
      operation,
      amount,
      account,
      category,
      note,
    ]);
    if (knownIds.contains(id) || known.contains(dedupe)) {
      duplicates++;
      continue;
    }
    if (amount == null ||
        amount <= 0 ||
        amount > maxPosting ||
        !validDate(date) ||
        !['income', 'expense'].contains(operation) ||
        sources[account] == null ||
        !sourceMatches(Operation.values.byName(operation), sources[account]!)) {
      invalid++;
      continue;
    }
    valid.add({
      'date': date,
      'operation': operation,
      'amount': amount,
      'source': account,
      'category': category,
      'note': note,
      'dedupe': dedupe,
    });
    known.add(dedupe);
    if (id.isNotEmpty) knownIds.add(id);
  }
  return ImportResult(valid, duplicates, invalid);
}

Future<bool> confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    ) ??
    false;
