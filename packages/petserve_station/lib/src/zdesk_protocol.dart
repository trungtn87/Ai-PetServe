import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'station_platform.dart';

/// Giao thức R1 phiên bản 1, khớp với Z Desk (desktop/README.md, phần Giao thức).
///
/// Mỗi gói là `{payload, sig}`: payload là JSON UTF-8 mã base64url, sig là chữ ký
/// Ed25519 trên đúng các byte của payload. Khóa công khai là 32 byte thô, base64url
/// không đệm.
const int zdeskProtocolVersion = 1;
const String sealInfo = 'petserve-r1-seal-v1';
const int stationDefaultPort = 47232;

String b64url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Uint8List fromB64url(String text) {
  if (!RegExp(r'^[A-Za-z0-9_-]*$').hasMatch(text)) {
    throw const FormatException('không phải base64url');
  }
  return base64Url.decode(base64Url.normalize(text));
}

String newRequestId([Random? random]) {
  final rng = random ?? Random.secure();
  return b64url(List<int>.generate(12, (_) => rng.nextInt(256)));
}

List<int> randomSeed([Random? random]) {
  final rng = random ?? Random.secure();
  return List<int>.generate(32, (_) => rng.nextInt(256));
}

/// Khóa của điện thoại: một cặp Ed25519 để ký và một cặp X25519 để mở gói kín.
/// Chỉ giữ hạt giống 32 byte, khóa công khai tính lại khi cần.
class DeviceKeys {
  DeviceKeys({required this.signSeed, required this.agreeSeed});

  factory DeviceKeys.generate([Random? random]) =>
      DeviceKeys(signSeed: randomSeed(random), agreeSeed: randomSeed(random));

  final List<int> signSeed;
  final List<int> agreeSeed;

  static final Ed25519 _ed25519 = Ed25519();
  static final X25519 _x25519 = X25519();

  Future<SimpleKeyPair> signPair() => _ed25519.newKeyPairFromSeed(signSeed);
  Future<SimpleKeyPair> agreePair() => _x25519.newKeyPairFromSeed(agreeSeed);

  Future<String> signPublicKey() async =>
      b64url((await (await signPair()).extractPublicKey()).bytes);

  Future<String> agreePublicKey() async =>
      b64url((await (await agreePair()).extractPublicKey()).bytes);
}

class Envelope {
  const Envelope({required this.payload, required this.sig});

  final String payload;
  final String sig;

  Map<String, Object?> toJson() => <String, Object?>{'payload': payload, 'sig': sig};

  static Envelope? tryParse(Object? json) {
    if (json is! Map) return null;
    final payload = json['payload'];
    final sig = json['sig'];
    if (payload is! String || sig is! String) return null;
    return Envelope(payload: payload, sig: sig);
  }
}

Future<Envelope> signEnvelope(DeviceKeys keys, Map<String, Object?> payload) async {
  final bytes = utf8.encode(jsonEncode(payload));
  final signature = await Ed25519().sign(bytes, keyPair: await keys.signPair());
  return Envelope(payload: b64url(bytes), sig: b64url(signature.bytes));
}

/// Kiểm tra chữ ký rồi đọc payload. Trả về null nếu chữ ký sai hoặc gói hỏng.
Future<Map<String, Object?>?> openEnvelope(Envelope envelope, String publicKey) async {
  try {
    final bytes = fromB64url(envelope.payload);
    final sig = fromB64url(envelope.sig);
    final key = fromB64url(publicKey);
    if (sig.length != 64 || key.length != 32) return null;
    final ok = await Ed25519().verify(
      bytes,
      signature: Signature(sig, publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)),
    );
    if (!ok) return null;
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map || data['v'] != zdeskProtocolVersion) return null;
    return data.cast<String, Object?>();
  } on Object {
    return null;
  }
}

/// Đọc payload khi chưa biết khóa của người gửi (ghép cặp: khóa nằm ngay trong gói).
Map<String, Object?>? peekPayload(Envelope envelope) {
  try {
    final data = jsonDecode(utf8.decode(fromB64url(envelope.payload)));
    return data is Map ? data.cast<String, Object?>() : null;
  } on Object {
    return null;
  }
}

/// Gói kín `{epk, nonce, ct}` mà Z Desk gửi về: X25519, HKDF-SHA256, AES-256-GCM.
Future<List<int>> openSealed(DeviceKeys keys, Map<String, Object?> sealed) async {
  final epk = fromB64url(sealed['epk']! as String);
  final nonce = fromB64url(sealed['nonce']! as String);
  final body = fromB64url(sealed['ct']! as String);
  if (body.length < 16) throw const FormatException('bản mã quá ngắn');
  final pair = await keys.agreePair();
  final ownPublic = (await pair.extractPublicKey()).bytes;
  final shared = await X25519().sharedSecretKey(
    keyPair: pair,
    remotePublicKey: SimplePublicKey(epk, type: KeyPairType.x25519),
  );
  final aesKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: shared,
    nonce: <int>[...epk, ...ownPublic],
    info: utf8.encode(sealInfo),
  );
  return AesGcm.with256bits().decrypt(
    SecretBox(
      body.sublist(0, body.length - 16),
      nonce: nonce,
      mac: Mac(body.sublist(body.length - 16)),
    ),
    secretKey: aesKey,
  );
}

/// Gói kín theo đúng cách của Z Desk. Trạm ở nhà không cần, nhưng test dùng để đối chiếu.
Future<Map<String, String>> seal(String recipientPublicKey, List<int> plaintext, {List<int>? ephemeralSeed, List<int>? nonce}) async {
  final eph = await X25519().newKeyPairFromSeed(ephemeralSeed ?? randomSeed());
  final epk = (await eph.extractPublicKey()).bytes;
  final rpk = fromB64url(recipientPublicKey);
  final shared = await X25519().sharedSecretKey(
    keyPair: eph,
    remotePublicKey: SimplePublicKey(rpk, type: KeyPairType.x25519),
  );
  final aesKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: shared,
    nonce: <int>[...epk, ...rpk],
    info: utf8.encode(sealInfo),
  );
  final box = await AesGcm.with256bits().encrypt(
    plaintext,
    secretKey: aesKey,
    nonce: nonce ?? AesGcm.with256bits().newNonce(),
  );
  return <String, String>{
    'epk': b64url(epk),
    'nonce': b64url(box.nonce),
    'ct': b64url(<int>[...box.cipherText, ...box.mac.bytes]),
  };
}

/// Nội dung mã QR: của máy tính (`petserve-zdesk`) hoặc của trạm ở nhà (`petserve-station`).
class PairingCode {
  const PairingCode({
    required this.kind,
    required this.name,
    required this.host,
    required this.port,
    required this.token,
    required this.peerKey,
    this.wakeMac,
    this.wakeBroadcast,
  });

  static const String deskKind = 'petserve-zdesk';
  static const String stationKind = 'petserve-station';

  final String kind;
  final String name;
  final String host;
  final int port;
  final String token;
  final String peerKey;
  final String? wakeMac;
  final String? wakeBroadcast;

  bool get isDesk => kind == deskKind;

  Map<String, Object?> toJson() => <String, Object?>{
        'v': zdeskProtocolVersion,
        't': kind,
        'name': name,
        'host': host,
        'port': port,
        'token': token,
        'deskKey': peerKey,
        if (wakeMac != null) 'wake': <String, String>{'mac': wakeMac!, 'broadcast': wakeBroadcast ?? '255.255.255.255'},
      };

  static bool allowsHost(String host, {bool allowLoopbackForTesting = false}) =>
      isTailscaleAddress(host) || (allowLoopbackForTesting && host == '127.0.0.1');

  /// Đọc mã QR. Trả về null nếu không phải mã của PetServe Z.
  static PairingCode? tryParse(String text, {bool allowLoopbackForTesting = false}) {
    try {
      final data = jsonDecode(text);
      if (data is! Map || data['v'] != zdeskProtocolVersion) return null;
      final kind = data['t'];
      if (kind != deskKind && kind != stationKind) return null;
      final host = data['host'];
      final port = data['port'];
      final token = data['token'];
      final key = data['deskKey'];
      if (host is! String || port is! int || token is! String || key is! String) return null;
      if (!allowsHost(host, allowLoopbackForTesting: allowLoopbackForTesting)) return null;
      if (port < 1 || port > 65535 || fromB64url(key).length != 32) return null;
      final wake = data['wake'];
      String? mac;
      String? broadcast;
      if (wake is Map && wake['mac'] is String && isValidMac(wake['mac'] as String)) {
        mac = normalizeMac(wake['mac'] as String);
        broadcast = wake['broadcast'] is String ? wake['broadcast'] as String : '255.255.255.255';
      }
      final name = data['name'];
      return PairingCode(
        kind: kind as String,
        name: name is String && name.isNotEmpty ? name : 'Máy tính',
        host: host,
        port: port,
        token: token,
        peerKey: key,
        wakeMac: mac,
        wakeBroadcast: broadcast,
      );
    } on Object {
      return null;
    }
  }
}

bool isValidMac(String mac) => RegExp(r'^[0-9A-Fa-f]{2}([:-][0-9A-Fa-f]{2}){5}$').hasMatch(mac);

String normalizeMac(String mac) => mac.toUpperCase().replaceAll('-', ':');
