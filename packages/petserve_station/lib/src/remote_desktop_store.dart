import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'zdesk_protocol.dart';

/// Mặc định coi app tự gửi SMS là "im lặng quá lâu" sau 1 ngày.
const int defaultWatchSilent = 1440;

/// Một máy đã ghép cặp: máy tính chạy Z Desk, hoặc điện thoại phụ làm trạm ở nhà.
class PairedPeer {
  const PairedPeer({
    required this.name,
    required this.host,
    required this.port,
    required this.peerKey,
    this.wakeMac,
    this.wakeBroadcast,
  });

  final String name;
  final String host;
  final int port;
  final String peerKey;
  final String? wakeMac;
  final String? wakeBroadcast;

  Uri get baseUri => Uri(scheme: 'http', host: host, port: port);

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'host': host,
        'port': port,
        'peerKey': peerKey,
        if (wakeMac != null) 'wakeMac': wakeMac,
        if (wakeBroadcast != null) 'wakeBroadcast': wakeBroadcast,
      };

  static PairedPeer? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final host = json['host'];
    final port = json['port'];
    final key = json['peerKey'];
    if (name is! String || host is! String || port is! int || key is! String) return null;
    return PairedPeer(
      name: name,
      host: host,
      port: port,
      peerKey: key,
      wakeMac: json['wakeMac'] as String?,
      wakeBroadcast: json['wakeBroadcast'] as String?,
    );
  }
}

/// Điện thoại chính đã ghép với trạm (chỉ giữ khóa công khai).
class StationClient {
  const StationClient({required this.id, required this.name, required this.signKey});

  final String id;
  final String name;
  final String signKey;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'name': name, 'signKey': signKey};

  static StationClient? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final key = json['signKey'];
    if (id is! String || name is! String || key is! String) return null;
    return StationClient(id: id, name: name, signKey: key);
  }
}

enum RemoteRole { main, station }

class RemoteDesktopState {
  RemoteDesktopState({
    required this.deviceId,
    required this.keys,
    this.role = RemoteRole.main,
    this.desk,
    this.station,
    List<StationClient>? stationClients,
    this.stationToken,
    this.stationTokenExpiresAt,
    this.watchPackage,
    this.watchLabel,
    this.watchSilentMinutes = defaultWatchSilent,
    this.lastRemoteId,
    this.lastRemoteProvider,
    this.lastRemoteAt,
  }) : stationClients = stationClients ?? <StationClient>[];

  final String deviceId;
  final DeviceKeys keys;
  RemoteRole role;

  /// Máy tính mà điện thoại chính điều khiển.
  PairedPeer? desk;

  /// Trạm ở nhà mà điện thoại chính gửi lệnh bật máy.
  PairedPeer? station;

  /// Ở chế độ trạm: các điện thoại được phép gửi lệnh bật máy.
  List<StationClient> stationClients;
  String? stationToken;
  int? stationTokenExpiresAt;

  /// Ở chế độ trạm: app tự gửi SMS cần theo dõi, và sau bao nhiêu phút im lặng thì báo.
  String? watchPackage;
  String? watchLabel;
  int watchSilentMinutes;

  /// ID UltraViewer (hoặc RustDesk) của lần đọc được gần nhất, để dùng khi máy còn ở màn hình
  /// đăng nhập Windows. Chỉ nhớ ID, không bao giờ nhớ mật khẩu.
  String? lastRemoteId;
  String? lastRemoteProvider;
  int? lastRemoteAt;

  void rememberRemoteId(String provider, String id, int at) {
    lastRemoteProvider = provider;
    lastRemoteId = id;
    lastRemoteAt = at;
  }

  void forgetRemoteId() {
    lastRemoteProvider = null;
    lastRemoteId = null;
    lastRemoteAt = null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'v': 1,
        'deviceId': deviceId,
        'signSeed': b64url(keys.signSeed),
        'agreeSeed': b64url(keys.agreeSeed),
        'role': role.name,
        if (desk != null) 'desk': desk!.toJson(),
        if (station != null) 'station': station!.toJson(),
        'stationClients': stationClients.map((c) => c.toJson()).toList(),
        if (stationToken != null) 'stationToken': stationToken,
        if (stationTokenExpiresAt != null) 'stationTokenExpiresAt': stationTokenExpiresAt,
        if (watchPackage != null) 'watchPackage': watchPackage,
        if (watchLabel != null) 'watchLabel': watchLabel,
        'watchSilentMinutes': watchSilentMinutes,
        if (lastRemoteId != null) 'lastRemoteId': lastRemoteId,
        if (lastRemoteProvider != null) 'lastRemoteProvider': lastRemoteProvider,
        if (lastRemoteAt != null) 'lastRemoteAt': lastRemoteAt,
      };

  static RemoteDesktopState fresh() => RemoteDesktopState(
        deviceId: 'phone-${newRequestId()}',
        keys: DeviceKeys.generate(),
      );

  static RemoteDesktopState? fromJson(Object? json) {
    if (json is! Map || json['v'] != 1) return null;
    final deviceId = json['deviceId'];
    final signSeed = json['signSeed'];
    final agreeSeed = json['agreeSeed'];
    if (deviceId is! String || signSeed is! String || agreeSeed is! String) return null;
    final clients = json['stationClients'];
    return RemoteDesktopState(
      deviceId: deviceId,
      keys: DeviceKeys(signSeed: fromB64url(signSeed), agreeSeed: fromB64url(agreeSeed)),
      role: json['role'] == 'station' ? RemoteRole.station : RemoteRole.main,
      desk: PairedPeer.fromJson(json['desk']),
      station: PairedPeer.fromJson(json['station']),
      stationClients: clients is List
          ? clients.map(StationClient.fromJson).whereType<StationClient>().toList()
          : <StationClient>[],
      stationToken: json['stationToken'] as String?,
      stationTokenExpiresAt: json['stationTokenExpiresAt'] as int?,
      watchPackage: json['watchPackage'] as String?,
      watchLabel: json['watchLabel'] as String?,
      watchSilentMinutes: json['watchSilentMinutes'] as int? ?? defaultWatchSilent,
      lastRemoteId: json['lastRemoteId'] as String?,
      lastRemoteProvider: json['lastRemoteProvider'] as String?,
      lastRemoteAt: json['lastRemoteAt'] as int?,
    );
  }
}

/// Nơi giữ khóa và danh sách ghép cặp. Bản thật dùng kho an toàn của Android.
abstract interface class RemoteDesktopStore {
  /// Đổi sau khi lưu hoặc xóa trong cùng bộ máy Flutter của Z mini.
  int get revision;

  Future<RemoteDesktopState> load();

  Future<void> save(RemoteDesktopState state);

  /// Mốc cho phiên trạm kế tiếp, lưu riêng để thay đổi cấu hình không ghi lùi mốc.
  Future<int> readReplayNotBefore();
  Future<void> saveReplayNotBefore(int timestamp);

  /// Xóa khóa và mọi ghép cặp trên điện thoại này.
  Future<void> reset();
}

class SecureRemoteDesktopStore implements RemoteDesktopStore {
  const SecureRemoteDesktopStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'remote_desktop_v1';
  static const String _replayKey = 'station_replay_not_before';
  final FlutterSecureStorage _storage;
  static int _revision = 0;

  @override
  int get revision => _revision;

  @override
  Future<RemoteDesktopState> load() async {
    final text = await _storage.read(key: _key);
    if (text != null) {
      final state = RemoteDesktopState.fromJson(jsonDecode(text));
      if (state != null) return state;
    }
    final fresh = RemoteDesktopState.fresh();
    await save(fresh);
    return fresh;
  }

  @override
  Future<void> save(RemoteDesktopState state) async {
    await _storage.write(key: _key, value: jsonEncode(state.toJson()));
    _revision++;
  }

  @override
  Future<int> readReplayNotBefore() async => int.parse(await _storage.read(key: _replayKey) ?? '0');

  @override
  Future<void> saveReplayNotBefore(int timestamp) => _storage.write(key: _replayKey, value: timestamp.toString());

  @override
  Future<void> reset() async {
    await _storage.delete(key: _key);
    _revision++;
    await _storage.delete(key: _replayKey);
  }
}

class InMemoryRemoteDesktopStore implements RemoteDesktopStore {
  InMemoryRemoteDesktopStore([this._state]);

  RemoteDesktopState? _state;
  int _replayNotBefore = 0;

  @override
  int revision = 0;

  @override
  Future<RemoteDesktopState> load() async =>
      _state ??= RemoteDesktopState.fresh();

  @override
  Future<void> save(RemoteDesktopState state) async {
    _state = RemoteDesktopState.fromJson(jsonDecode(jsonEncode(state.toJson())));
    revision++;
  }

  @override
  Future<int> readReplayNotBefore() async => _replayNotBefore;

  @override
  Future<void> saveReplayNotBefore(int timestamp) async => _replayNotBefore = timestamp;

  @override
  Future<void> reset() async {
    _state = null;
    revision++;
    _replayNotBefore = 0;
  }
}
