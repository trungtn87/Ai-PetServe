import 'package:flutter/services.dart';

import 'remote_desktop_store.dart';

/// Một app cài trên trạm, để Owner chọn app tự gửi SMS cần theo dõi.
class InstalledApp {
  const InstalledApp({required this.package, required this.label});

  final String package;
  final String label;
}

/// App có đang chạy không, đọc từ Usage access của Android.
class AppActivity {
  const AppActivity({required this.installed, this.stopped = false, this.lastActiveAt, this.serviceRunning});

  final bool installed;

  /// App bị buộc dừng (Force stop): Android không cho nó tự chạy lại cho tới khi mở app.
  final bool stopped;
  final int? lastActiveAt;

  /// Dịch vụ nền của app đang chạy. Null khi Android không cho biết.
  final bool? serviceRunning;
}

/// Tin đã gửi gần đây. Chỉ có số đếm và giờ, không có nội dung hay số điện thoại.
class SentSmsSummary {
  const SentSmsSummary({required this.count, this.lastSentAt, required this.fromAppOnly});

  final int count;
  final int? lastSentAt;

  /// True khi đếm được riêng tin do app đó gửi. False khi chỉ đếm được mọi tin đã gửi trên trạm.
  final bool fromAppOnly;
}

/// Phần Android đọc app và SMS trên trạm. Test thay bằng bản giả.
abstract interface class AppWatchPlatform {
  Future<List<InstalledApp>> installedApps();
  Future<bool> hasUsageAccess();
  Future<void> openUsageAccessSettings();
  Future<bool> hasSmsAccess();
  Future<void> requestSmsAccess();
  Future<AppActivity> appActivity(String package);
  Future<SentSmsSummary> sentSms(String package, int sinceMs);
}

class AndroidAppWatchPlatform implements AppWatchPlatform {
  const AndroidAppWatchPlatform();

  static const MethodChannel _channel = MethodChannel('petserve/station');

  @override
  Future<List<InstalledApp>> installedApps() async {
    final list = await _channel.invokeListMethod<Object?>('installedApps') ?? <Object?>[];
    return <InstalledApp>[
      for (final item in list)
        if (item is Map && item['package'] is String)
          InstalledApp(package: item['package'] as String, label: item['label'] as String? ?? item['package'] as String),
    ];
  }

  @override
  Future<bool> hasUsageAccess() async => await _channel.invokeMethod<bool>('hasUsageAccess') ?? false;

  @override
  Future<void> openUsageAccessSettings() => _channel.invokeMethod<bool>('openUsageAccessSettings');

  @override
  Future<bool> hasSmsAccess() async => await _channel.invokeMethod<bool>('hasSmsAccess') ?? false;

  @override
  Future<void> requestSmsAccess() => _channel.invokeMethod<bool>('requestSmsAccess');

  @override
  Future<AppActivity> appActivity(String package) async {
    final map = await _channel.invokeMapMethod<String, Object?>('appActivity', <String, Object?>{'package': package}) ??
        const <String, Object?>{};
    return AppActivity(
      installed: map['installed'] == true,
      stopped: map['stopped'] == true,
      lastActiveAt: (map['lastActiveAt'] as num?)?.toInt(),
      serviceRunning: map['serviceRunning'] as bool?,
    );
  }

  @override
  Future<SentSmsSummary> sentSms(String package, int sinceMs) async {
    final map = await _channel.invokeMapMethod<String, Object?>('sentSms', <String, Object?>{'package': package, 'since': sinceMs}) ??
        const <String, Object?>{};
    return SentSmsSummary(
      count: (map['count'] as num?)?.toInt() ?? 0,
      lastSentAt: (map['lastSentAt'] as num?)?.toInt(),
      fromAppOnly: map['fromAppOnly'] == true,
    );
  }
}

/// Các mốc "im lặng quá lâu" Owner chọn được, tính bằng phút.
const List<int> watchSilentChoices = <int>[60, 180, 360, 720, 1440, 2880];
const int defaultWatchSilentMinutes = defaultWatchSilent;

/// Trạm báo cho điện thoại chính về app tự gửi SMS.
class WatchReport {
  const WatchReport({
    required this.configured,
    required this.checkedAt,
    this.package,
    this.label,
    this.silentMinutes = defaultWatchSilentMinutes,
    this.usageAccess = false,
    this.smsAccess = false,
    this.installed = true,
    this.stopped = false,
    this.lastActiveAt,
    this.serviceRunning,
    this.smsCount,
    this.smsWindowMinutes,
    this.lastSmsAt,
    this.smsFromAppOnly = false,
  });

  final bool configured;
  final int checkedAt;
  final String? package;
  final String? label;
  final int silentMinutes;
  final bool usageAccess;
  final bool smsAccess;
  final bool installed;
  final bool stopped;
  final int? lastActiveAt;
  final bool? serviceRunning;

  /// Số tin đã gửi trong `smsWindowMinutes` phút vừa qua.
  final int? smsCount;
  final int? smsWindowMinutes;
  final int? lastSmsAt;
  final bool smsFromAppOnly;

  Map<String, Object?> toJson() => <String, Object?>{
        'configured': configured,
        'checkedAt': checkedAt,
        if (package != null) 'package': package,
        if (label != null) 'label': label,
        'silentMinutes': silentMinutes,
        'usageAccess': usageAccess,
        'smsAccess': smsAccess,
        'installed': installed,
        'stopped': stopped,
        if (lastActiveAt != null) 'lastActiveAt': lastActiveAt,
        if (serviceRunning != null) 'serviceRunning': serviceRunning,
        if (smsCount != null) 'smsCount': smsCount,
        if (smsWindowMinutes != null) 'smsWindowMinutes': smsWindowMinutes,
        if (lastSmsAt != null) 'lastSmsAt': lastSmsAt,
        'smsFromAppOnly': smsFromAppOnly,
      };

  static WatchReport? fromJson(Object? json) {
    if (json is! Map || json['configured'] is! bool || json['checkedAt'] is! int) return null;
    int? asInt(Object? v) => v is int ? v : null;
    String? asText(Object? v) => v is String ? (v.length > 120 ? v.substring(0, 120) : v) : null;
    return WatchReport(
      configured: json['configured'] as bool,
      checkedAt: json['checkedAt'] as int,
      package: asText(json['package']),
      label: asText(json['label']),
      silentMinutes: asInt(json['silentMinutes']) ?? defaultWatchSilentMinutes,
      usageAccess: json['usageAccess'] == true,
      smsAccess: json['smsAccess'] == true,
      installed: json['installed'] != false,
      stopped: json['stopped'] == true,
      lastActiveAt: asInt(json['lastActiveAt']),
      serviceRunning: json['serviceRunning'] is bool ? json['serviceRunning'] as bool : null,
      smsCount: asInt(json['smsCount']),
      smsWindowMinutes: asInt(json['smsWindowMinutes']),
      lastSmsAt: asInt(json['lastSmsAt']),
      smsFromAppOnly: json['smsFromAppOnly'] == true,
    );
  }
}

/// Trạm tự đọc tình trạng app đang theo dõi. Lỗi đọc một phần thì phần đó coi như chưa có quyền.
Future<WatchReport> buildWatchReport(RemoteDesktopState state, AppWatchPlatform platform, int now) async {
  final package = state.watchPackage;
  if (package == null) return WatchReport(configured: false, checkedAt: now);
  final silent = state.watchSilentMinutes;
  final window = silent > 1440 ? silent : 1440;
  var usage = false;
  var sms = false;
  AppActivity? activity;
  SentSmsSummary? sent;
  try {
    usage = await platform.hasUsageAccess();
  } on Object {
    usage = false;
  }
  try {
    sms = await platform.hasSmsAccess();
  } on Object {
    sms = false;
  }
  try {
    activity = await platform.appActivity(package);
  } on Object {
    activity = null;
  }
  if (sms) {
    try {
      sent = await platform.sentSms(package, now - window * 60 * 1000);
    } on Object {
      sms = false;
    }
  }
  return WatchReport(
    configured: true,
    checkedAt: now,
    package: package,
    label: state.watchLabel ?? package,
    silentMinutes: silent,
    usageAccess: usage,
    smsAccess: sms,
    installed: activity?.installed ?? true,
    stopped: activity?.stopped ?? false,
    lastActiveAt: usage ? activity?.lastActiveAt : null,
    serviceRunning: usage ? activity?.serviceRunning : null,
    smsCount: sent?.count,
    smsWindowMinutes: sent == null ? null : window,
    lastSmsAt: sent?.lastSentAt,
    smsFromAppOnly: sent?.fromAppOnly ?? false,
  );
}

enum WatchLevel { ok, warn, unknown }

class WatchHealth {
  const WatchHealth(this.level, this.reasons);

  final WatchLevel level;
  final List<String> reasons;

  String get summary => reasons.isEmpty ? 'Đang chạy bình thường.' : reasons.join(' ');
}

/// "35 phút", "3 giờ", "2 ngày".
String describeDuration(int ms) {
  final minutes = (ms / 60000).floor();
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes} phút';
  final hours = (minutes / 60).floor();
  if (hours < 48) return '$hours giờ';
  return '${(hours / 24).floor()} ngày';
}

/// Xét báo cáo: app còn chạy và còn gửi tin trong mốc Owner chọn không.
WatchHealth evaluateWatch(WatchReport r, int now) {
  if (!r.configured) return const WatchHealth(WatchLevel.unknown, <String>['Trạm chưa chọn app để theo dõi.']);
  final name = r.label ?? r.package ?? 'App';
  if (!r.installed) return WatchHealth(WatchLevel.warn, <String>['$name không còn trên trạm.']);
  final reasons = <String>[];
  final limit = r.silentMinutes * 60 * 1000;
  if (r.stopped) reasons.add('$name đã bị buộc dừng, phải mở lại app trên trạm.');
  if (r.smsAccess) {
    final last = r.lastSmsAt;
    if (last == null) {
      reasons.add('Chưa gửi tin nào trong ${describeDuration((r.smsWindowMinutes ?? r.silentMinutes) * 60000)} qua.');
    } else if (now - last > limit) {
      reasons.add('Tin cuối gửi cách đây ${describeDuration(now - last)}.');
    }
  }
  if (r.usageAccess && r.serviceRunning != true) {
    final last = r.lastActiveAt;
    if (last == null || now - last > limit) {
      reasons.add(last == null ? '$name không chạy trong 1 ngày qua.' : '$name không chạy từ ${describeDuration(now - last)} trước.');
    }
  }
  if (reasons.isNotEmpty) return WatchHealth(WatchLevel.warn, reasons);
  if (!r.smsAccess && !r.usageAccess) {
    return const WatchHealth(WatchLevel.unknown, <String>['Trạm chưa được cấp quyền xem app và tin đã gửi.']);
  }
  return const WatchHealth(WatchLevel.ok, <String>[]);
}
