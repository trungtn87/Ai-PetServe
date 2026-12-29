import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'local.dart';

/// A portable password is needed on a second phone. Only the derived key is
/// retained in the OS secure store and it is never included in any archive.
class NotesKey {
  NotesKey(this.salt, this._bytes);
  final String salt;
  final List<int> _bytes;
  static const _storage = FlutterSecureStorage();
  static const _id = 'z.memory.private.v1';
  static const wrong = MemoryIssue('Sai mật khẩu hoặc bản ghi chú bị hỏng.');
  static String newSalt() {
    final rng = Random.secure();
    return base64Encode(List.generate(16, (_) => rng.nextInt(256)));
  }

  static Future<NotesKey> fromPassword(String password, String salt) async {
    if (password.trim().length < 10 || password.length > 512) {
      throw const MemoryIssue('Dùng mật khẩu từ 10 đến 512 ký tự.');
    }
    final nonce = base64Decode(salt);
    if (nonce.length != 16) throw wrong;
    final bytes = await Isolate.run(() async {
      final key = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 600000,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: nonce);
      return key.extractBytes();
    });
    return NotesKey(salt, bytes);
  }

  static Future<NotesKey?> load(String owner) async {
    final value = await _storage.read(key: _id);
    if (value == null) return null;
    final data = jsonDecode(value) as Map;
    if (data['owner'] != owner) {
      throw const MemoryIssue('Khóa ghi chú thuộc tài khoản khác.');
    }
    return NotesKey(data['salt'], base64Decode(data['key']));
  }

  Future<void> remember(String owner) => _storage.write(
    key: _id,
    value: jsonEncode({
      'owner': owner,
      'salt': salt,
      'key': base64Encode(_bytes),
    }),
  );

  static Future<void> forget() => _storage.delete(key: _id);

  Future<Payload> seal(String plain, String owner) async {
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(plain),
      secretKey: SecretKey(_bytes),
      aad: utf8.encode('notes-v1:$owner:$salt'),
    );
    return {'salt': salt, 'box': base64Encode(box.concatenation())};
  }

  Future<Payload> open(Payload encrypted, String owner) async {
    if (encrypted['salt'] != salt) throw wrong;
    try {
      final box = SecretBox.fromConcatenation(
        base64Decode(encrypted['box']),
        nonceLength: 12,
        macLength: 16,
      );
      final plain = await AesGcm.with256bits().decrypt(
        box,
        secretKey: SecretKey(_bytes),
        aad: utf8.encode('notes-v1:$owner:$salt'),
      );
      return jsonDecode(utf8.decode(plain)) as Payload;
    } catch (_) {
      throw wrong;
    }
  }
}
