import 'dart:async';

import 'package:flutter/foundation.dart';

import 'remote_desktop_store.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

/// Giai đoạn D4: Mini Chat giao việc cho AI trên máy tính (Z Desk, mốc D2).
///
/// Điện thoại chỉ gửi việc khi Owner bật nút "Máy tính" trong Mini Chat, và chỉ hỏi
/// tình trạng việc (2 giây một lần) khi khung chat đang mở. Không có việc chạy nền.

/// Một bước đã làm, đúng như Z Desk gửi về.
class DeskJobStep {
  const DeskJobStep({required this.at, required this.kind, required this.text, this.tone});

  final int at;
  final String kind;
  final String text;
  final String? tone;
}

/// Bước đang chờ Owner duyệt (công cụ ghi hoặc lệnh nguồn).
class DeskJobApproval {
  const DeskJobApproval({
    required this.id,
    required this.title,
    required this.detail,
    required this.kind,
    required this.expiresAt,
  });

  final String id;
  final String title;
  final String detail;
  final String kind;
  final int expiresAt;
}

/// Một việc trên máy tính, đọc từ câu trả lời `{ job }` của Z Desk.
class DeskJob {
  const DeskJob({
    required this.id,
    required this.state,
    required this.text,
    required this.updatedAt,
    this.steps = const <DeskJobStep>[],
    this.approval,
    this.result,
    this.error,
    this.ownerNotes = const <String>[],
    this.model,
    this.isPrivate = false,
  });

  final String id;
  final String state;
  final String text;
  final int updatedAt;
  final List<DeskJobStep> steps;
  final DeskJobApproval? approval;
  final String? result;
  final String? error;
  final List<String> ownerNotes;
  final String? model;
  final bool isPrivate;

  static const Set<String> _finished = <String>{'done', 'failed', 'cancelled', 'interrupted'};

  bool get isFinished => _finished.contains(state);
  bool get isWaiting => state == 'waiting' && approval != null;

  String get stateLabel => switch (state) {
        'queued' => 'Đang xếp hàng',
        'running' => 'Máy đang làm',
        'waiting' => 'Chờ bạn duyệt',
        'done' => 'Xong',
        'failed' => 'Không làm được',
        'cancelled' => 'Đã dừng',
        'interrupted' => 'Bị dừng do máy khởi động lại',
        _ => 'Không rõ',
      };

  static DeskJob? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final state = json['state'];
    if (id is! String || state is! String) return null;
    final steps = <DeskJobStep>[];
    final rawSteps = json['steps'];
    if (rawSteps is List) {
      for (final s in rawSteps) {
        if (s is Map && s['text'] is String) {
          steps.add(DeskJobStep(
            at: (s['at'] as num?)?.toInt() ?? 0,
            kind: s['kind'] as String? ?? 'note',
            text: s['text'] as String,
            tone: s['tone'] as String?,
          ));
        }
      }
    }
    DeskJobApproval? approval;
    final a = json['approval'];
    if (a is Map && a['id'] is String) {
      approval = DeskJobApproval(
        id: a['id'] as String,
        title: a['title'] as String? ?? 'Bước cần duyệt',
        detail: a['detail'] as String? ?? '',
        kind: a['kind'] as String? ?? 'write',
        expiresAt: (a['expiresAt'] as num?)?.toInt() ?? 0,
      );
    }
    final notes = json['ownerNotes'];
    return DeskJob(
      id: id,
      state: state,
      text: json['text'] as String? ?? '',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      steps: steps,
      approval: approval,
      result: json['result'] as String?,
      error: json['error'] as String?,
      ownerNotes: notes is List ? notes.whereType<String>().toList() : const <String>[],
      model: json['model'] as String?,
      isPrivate: json['private'] == true,
    );
  }
}

/// Câu trả lời một lệnh việc: có `job` khi thành công, `message` khi lỗi.
class DeskJobReply {
  const DeskJobReply({this.job, this.code, this.message});

  final DeskJob? job;
  final String? code;
  final String? message;

  bool get ok => message == null;
}

/// Bốn lệnh việc, tham số nằm trong `params` của payload có chữ ký.
class DeskJobsApi {
  DeskJobsApi(this.client);

  final ZDeskClient client;

  Future<DeskJobReply> submit(PairedPeer desk, String text, String requestId) =>
      _run(desk, 'job.submit', <String, Object?>{'text': text, 'requestId': requestId});

  Future<DeskJobReply> status(PairedPeer desk, {String? jobId}) =>
      _run(desk, 'job.status', <String, Object?>{'jobId': ?jobId});

  Future<DeskJobReply> decide(PairedPeer desk, String jobId, String approvalId, {required bool approve}) =>
      _run(desk, 'job.decide', <String, Object?>{'jobId': jobId, 'approvalId': approvalId, 'approve': approve});

  Future<DeskJobReply> cancel(PairedPeer desk, String jobId) =>
      _run(desk, 'job.cancel', <String, Object?>{'jobId': jobId});

  Future<DeskJobReply> _run(PairedPeer desk, String action, Map<String, Object?> params) async {
    final reply = await client.command(desk, action, extra: <String, Object?>{'params': params});
    if (!reply.ok) {
      final message = reply.code == 'JOBS_OFF' || reply.code == 'UNKNOWN_ACTION'
          ? 'Z Desk trên máy chưa có phần giao việc. Cập nhật Z Desk rồi thử lại.'
          : reply.message ?? 'Máy báo lỗi.';
      return DeskJobReply(code: reply.code, message: message);
    }
    final result = reply.result;
    if (result is Map && result.containsKey('job')) {
      final raw = result['job'];
      if (raw == null) return const DeskJobReply();
      final job = DeskJob.fromJson(raw);
      if (job != null) return DeskJobReply(job: job);
    }
    return const DeskJobReply(code: 'BAD_REPLY', message: 'Máy trả lời thiếu phần việc.');
  }
}

/// Giữ việc đang xem trong Mini Chat và hỏi máy tính khi khung chat mở.
class DeskJobController extends ChangeNotifier {
  DeskJobController({
    required this.store,
    DeskJobsApi? api,
    this.pollInterval = const Duration(seconds: 2),
    String Function()? newRequest,
  })  : api = api ?? DeskJobsApi(ZDeskClient(store: store)),
        _newRequest = newRequest ?? (() => 'req-${newRequestId()}');

  final RemoteDesktopStore store;
  final DeskJobsApi api;
  final Duration pollInterval;
  final String Function() _newRequest;

  PairedPeer? _desk;
  bool _loaded = false;
  bool _enabled = false;
  bool _busy = false;
  bool _polling = false;
  bool _disposed = false;
  bool _attached = false;
  DeskJob? _job;
  String? _notice;
  Timer? _timer;

  /// Đã đọc xong máy đã ghép cặp hay chưa.
  bool get loaded => _loaded;

  /// Có máy tính đã ghép cặp, nên hiện nút "Máy tính".
  bool get available => _desk != null;
  PairedPeer? get peer => _desk;
  String? get deskName => _desk?.name;

  /// Nút "Máy tính" đang bật: tin nhắn gửi sang máy tính thay vì AI trên điện thoại.
  bool get enabled => _enabled && _desk != null;
  bool get busy => _busy;
  DeskJob? get job => _job;
  String? get notice => _notice;

  /// Khung chat vừa mở: đọc máy đã ghép cặp. Chưa hỏi máy tính cho tới khi bật nút.
  Future<void> attach() async {
    _attached = true;
    final state = await store.load();
    _desk = state.desk;
    _loaded = true;
    _notify();
    if (enabled) await refresh();
  }

  /// Khung chat đóng: dừng hỏi máy tính.
  void detach() {
    _attached = false;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> setEnabled(bool value) async {
    if (value && _desk == null) return;
    _enabled = value;
    _notice = null;
    if (!value) {
      _timer?.cancel();
      _timer = null;
      _notify();
      return;
    }
    _notify();
    await refresh();
  }

  /// Lấy việc mới nhất (khi mở lại) hoặc việc đang xem.
  Future<void> refresh() async {
    final desk = _desk;
    if (desk == null || _polling) return;
    _polling = true;
    try {
      final reply = await api.status(desk, jobId: _job?.id);
      if (_disposed) return;
      if (reply.ok) {
        _job = reply.job;
        _notice = null;
      } else if (reply.code == 'JOB_NOT_FOUND') {
        _job = null;
      } else {
        _notice = reply.message;
      }
      _notify();
    } finally {
      _polling = false;
      _schedule();
    }
  }

  Future<bool> submit(String text) async {
    final desk = _desk;
    final trimmed = text.trim();
    if (desk == null || trimmed.isEmpty || _busy) return false;
    if (trimmed.length > 2000) {
      _notice = 'Việc dài quá 2000 ký tự. Rút gọn rồi gửi lại.';
      _notify();
      return false;
    }
    _busy = true;
    _notice = null;
    _notify();
    final requestId = _newRequest();
    try {
      var reply = await api.submit(desk, trimmed, requestId);
      // Mất mạng giữa chừng thì gửi lại đúng mã yêu cầu cũ: máy không tạo việc thứ hai.
      if (!reply.ok && reply.code == 'UNREACHABLE') {
        reply = await api.submit(desk, trimmed, requestId);
      }
      if (_disposed) return false;
      if (reply.ok && reply.job != null) {
        _job = reply.job;
        return true;
      }
      _notice = reply.message;
      return false;
    } finally {
      _busy = false;
      _notify();
      _schedule();
    }
  }

  Future<void> decide({required bool approve}) async {
    final desk = _desk;
    final job = _job;
    final approval = job?.approval;
    if (desk == null || job == null || approval == null || _busy) return;
    await _act(() => api.decide(desk, job.id, approval.id, approve: approve));
  }

  Future<void> cancel() async {
    final desk = _desk;
    final job = _job;
    if (desk == null || job == null || job.isFinished || _busy) return;
    await _act(() => api.cancel(desk, job.id));
  }

  Future<void> _act(Future<DeskJobReply> Function() run) async {
    _busy = true;
    _notice = null;
    _notify();
    try {
      final reply = await run();
      if (_disposed) return;
      if (reply.ok && reply.job != null) {
        _job = reply.job;
      } else {
        _notice = reply.message;
        if (reply.code == 'JOB_STATE') unawaited(refresh());
      }
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final job = _job;
    if (_disposed || !_attached || !enabled || job == null || job.isFinished) return;
    _timer = Timer(pollInterval, () => unawaited(refresh()));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    detach();
    super.dispose();
  }
}
