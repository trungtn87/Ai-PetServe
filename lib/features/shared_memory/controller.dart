import 'dart:async';

import 'package:flutter/foundation.dart';

import '../google_drive/google_drive_backend.dart';
import '../remote_desktop/remote_desktop_store.dart';
import 'commands.dart';
import 'drive.dart';
import 'link.dart';
import 'model.dart';
import 'select.dart';
import 'remember.dart';
import 'store.dart';
import 'talk.dart';

/// Điều Z nhớ trên điện thoại: kho trên máy, ghép với PC qua Tailscale và Drive.
/// App và Z nổi mỗi bên có một bản, dùng chung một tệp và một quyền đồng bộ.
class SharedMemory extends ChangeNotifier {
  SharedMemory({
    required this.store,
    this.drive,
    this.link,
    int Function()? now,
    this.debounce = const Duration(seconds: 2),
  }) : now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  factory SharedMemory._device() {
    final google = GoogleDriveBackend.forDevice();
    return SharedMemory(
      store: SharedMemoryStore(),
      drive: MemoryDrive(google.api, google.storage),
      link: MemoryLink(peers: const SecureRemoteDesktopStore()),
    );
  }

  static SharedMemory? _instance;
  static SharedMemory get instance => _instance ??= SharedMemory._device();
  @visibleForTesting
  static set instance(SharedMemory? value) => _instance = value;

  final SharedMemoryStore store;
  final MemoryDrive? drive;
  final MemoryLink? link;
  final int Function() now;
  final Duration debounce;

  /// Trước khi gọi AI chỉ chờ PC chừng này, quá thì dùng bản trên máy.
  static const promptWait = Duration(seconds: 1);

  MemoryBook book = const MemoryBook();
  bool loaded = false, busy = false;

  String? _storeProblem, _driveProblem, _linkProblem;

  /// Lý do cần người dùng biết: tệp hỏng, tài khoản đổi, mất mạng.
  String? get problem => _storeProblem ?? _driveProblem ?? _linkProblem;

  /// Tài khoản Google khác với kho: cần người dùng quyết định.
  bool other = false;
  bool driveOff = false, outdated = false;
  bool _live = true;
  Timer? _soon, _poll;
  DateTime _lastDrive = DateTime.fromMillisecondsSinceEpoch(0);

  List<MemoryItem> get items =>
      tidyMemories(book.items, now()).where((i) => i.live).toList()..sort(
        (a, b) => a.pin != b.pin ? (a.pin ? -1 : 1) : b.at.compareTo(a.at),
      );
  List<MemoryItem> get forgotten =>
      tidyMemories(
        book.items,
        now(),
      ).where((i) => !i.live && i.text.isNotEmpty).toList()
        ..sort((a, b) => b.at.compareTo(a.at));
  List<MemoryItem> get review {
    final texts = {for (final i in book.items) if (i.live) i.text};
    return [
      for (final i in book.review)
        if (!texts.contains(i.text)) i,
    ];
  }

  int get matchedAt => book.linkAt > book.driveAt ? book.linkAt : book.driveAt;

  void _notify() {
    if (_live) notifyListeners();
  }

  Future<void> load() async {
    try {
      book = await store.read();
      loaded = true;
      _storeProblem = null;
    } on SharedMemoryIssue catch (e) {
      _storeProblem = e.message;
    } catch (_) {
      _storeProblem = 'Chưa mở được Điều Z nhớ. Hãy thử lại.';
    }
    _notify();
  }

  Future<MemoryItem> _edit(MemoryEdit Function(MemoryEdits) run) async {
    late MemoryItem item;
    try {
      book = await store.update((b) {
        final next = run(MemoryEdits(b.items, now()));
        item = next.item;
        return b.copyWith(items: next.items);
      });
    } on SharedMemoryIssue {
      rethrow;
    } catch (_) {
      throw const SharedMemoryIssue('Chưa lưu được trên máy. Hãy thử lại.');
    }
    loaded = true;
    _notify();
    syncSoon();
    return item;
  }

  Future<MemoryItem> add(String text, {MemoryKind? kind}) =>
      _edit((e) => e.add(text, kind ?? MemoryCommand.guess(text)));
  Future<MemoryItem> edit(String id, {String? text, MemoryKind? kind}) =>
      _edit((e) => e.edit(id, text: text, kind: kind));
  Future<MemoryItem> pin(String id, bool value) =>
      _edit((e) => e.pin(id, value));
  Future<MemoryItem> enable(String id, bool value) =>
      _edit((e) => e.enable(id, value));
  Future<MemoryItem> pick(String id, int index) =>
      _edit((e) => e.pick(id, index));
  Future<MemoryItem> extend(String id) => _edit((e) => e.extend(id));
  Future<MemoryItem> forget(String id) => _edit((e) => e.forget(id));
  Future<MemoryItem> restore(String id) => _edit((e) => e.restore(id));

  /// Giữ hoặc bỏ một điều cũ sau khi máy này vắng quá lâu.
  Future<void> settleReview(MemoryItem item, {required bool keep}) async {
    if (keep) await add(item.text, kind: item.kind);
    book = await store.update(
      (b) => b.copyWith(
        review: [
          for (final i in b.review)
            if (i.id != item.id) i,
        ],
      ),
    );
    _notify();
  }

  /// Lưu các dòng MemoryCore đã xem lại. Từ đó app thôi đọc trang này.
  Future<int> importLegacy(
    Iterable<({String text, MemoryKind kind})> chosen,
  ) async {
    final before = book.items.where((i) => i.live).length;
    book = await store.update((b) {
      var items = b.items;
      for (final c in chosen) {
        items = MemoryEdits(items, now()).add(c.text, c.kind).items;
      }
      return b.copyWith(items: items, legacyDone: true);
    });
    loaded = true;
    _notify();
    syncSoon();
    return book.items.where((i) => i.live).length - before;
  }

  Future<List<MemoryItem>> search(String query) async {
    final b = await store.read();
    return searchMemories(b.items, query, now(), all: true);
  }

  /// Điều gửi kèm một câu hỏi AI. Lỗi kho không được chặn câu trả lời.
  Future<MemorySelection> recall(String query) async {
    try {
      await sync(drive: false).timeout(promptWait);
    } catch (_) {
      // Dùng bản trên máy.
    }
    try {
      return selectMemories((await store.read()).items, query, now());
    } catch (_) {
      return MemorySelection.none;
    }
  }

  // ---- Z tự nhớ ----

  /// Xét đề xuất của AI theo kho hiện có. Lưu luôn khi được, còn chuyện nhạy cảm
  /// thì trả về để hỏi. Lỗi kho không được chặn câu trả lời.
  Future<({MemoryItem? saved, JudgedMemory? ask})> consider(
    MemoryProposal proposal,
    String question,
  ) async {
    try {
      final items = tidyMemories((await store.read()).items, now());
      final judged = judgeProposal(proposal, question, items);
      switch (judged.verdict) {
        case MemoryVerdict.save:
          return (saved: await add(judged.text, kind: judged.kind), ask: null);
        case MemoryVerdict.ask:
          return (saved: null, ask: judged);
        case MemoryVerdict.drop:
          break;
      }
    } catch (_) {
      // Kho đầy hoặc chưa mở được.
    }
    return (saved: null, ask: null);
  }

  // ---- Tiếp chuyện ----

  /// Chuyện PC gửi sang, chờ người dùng bấm.
  Talk? get inbox {
    final talk = book.inbox;
    return talk?.aliveAt(now()) == true ? talk : null;
  }

  /// Để sẵn chuyện cho PC lấy, qua Tailscale hoặc Drive.
  Future<void> sendTalk(List<TalkTurn> turns) async {
    book = await store.update(
      (b) => b.withTalks(
        talk: Talk(
          id: newMemoryId(),
          from: MemorySide.phone,
          at: now(),
          turns: turns,
        ),
        inbox: b.inbox,
      ),
    );
    _notify();
    syncSoon();
  }

  /// Nhận hoặc bỏ qua chuyện từ PC. Chỉ lần bấm đầu trả về nội dung, kể cả khi
  /// app và Z nổi cùng hiện.
  Future<Talk?> takeTalk(String id) async {
    Talk? taken;
    book = await store.update((b) {
      final talk = b.inbox;
      if (talk == null || talk.id != id) return b;
      taken = talk;
      return b.withTalks(talk: b.talk, seen: (id: talk.id, at: talk.at));
    });
    _notify();
    syncSoon();
    return taken;
  }

  // ---- Đồng bộ ----

  /// Đang khớp dở thì hẹn lại, để điều vừa lưu không nằm chờ tới lần mở app.
  void syncSoon() {
    _soon?.cancel();
    if (!_live) return;
    _soon = Timer(debounce, () => busy ? syncSoon() : unawaited(sync()));
  }

  /// Khi app đang mở: hỏi PC mỗi [every], Drive mỗi 3 phút.
  void foreground(bool value, {Duration every = const Duration(seconds: 20)}) {
    _poll?.cancel();
    _poll = null;
    if (!value || !_live) return;
    unawaited(load().then((_) => sync()));
    _poll = Timer.periodic(every, (_) {
      final due =
          DateTime.now().difference(_lastDrive) > const Duration(minutes: 3);
      unawaited(sync(drive: due));
    });
  }

  /// Không ném lỗi. Lý do nằm ở [problem].
  Future<void> sync({bool drive = true}) async {
    if (busy || !_live) return;
    busy = true;
    if (drive) _lastDrive = DateTime.now();
    _notify();
    String? owner;
    try {
      owner = await store.lease();
      if (owner != null) {
        await _syncLink();
        if (drive && this.drive != null && await store.renew(owner)) {
          final before = (await store.read()).stamp;
          await _syncDrive(owner);
          // Điều vừa lấy từ Drive được gửi tiếp sang PC đang bật.
          if ((await store.read()).stamp != before) await _syncLink();
        }
      }
      _storeProblem = null;
    } on SharedMemoryIssue catch (e) {
      _storeProblem = e.message;
    } catch (_) {
      _storeProblem = 'Chưa khớp được. Z giữ bản trên máy và sẽ thử lại.';
    } finally {
      try {
        if (owner != null) await store.release(owner);
        book = await store.read();
        loaded = true;
      } catch (_) {
        // Quyền tự hết hạn. Lỗi mở kho đã ghi ở trên.
      }
      busy = false;
      _notify();
    }
  }

  Future<void> _syncLink() async {
    try {
      final result = await link?.sync(
        store,
        now,
        account: await drive?.space(),
      );
      outdated = result == LinkResult.outdated;
      _linkProblem = null;
    } on OtherMemorySpace catch (e) {
      _linkProblem = e.message;
    }
  }

  Future<void> _syncDrive(String owner) async {
    other = false;
    try {
      driveOff = !await drive!.sync(store, now, () => store.renew(owner));
      _driveProblem = null;
    } on OtherMemorySpace catch (e) {
      other = true;
      _driveProblem = e.message;
    } on SharedMemoryIssue catch (e) {
      _driveProblem = e.message;
    } catch (_) {
      _driveProblem = 'Chưa khớp được qua Drive. Z giữ bản trên máy và sẽ thử lại khi có mạng.';
    }
  }

  /// Ghép kho trên máy vào tài khoản Google đang đăng nhập.
  Future<void> adoptAccount() async {
    book = await store.update(
      (b) => b.copyWith(
        space: '',
        syncedAt: 0,
        phoneFile: '',
        deskFile: '',
        written: '',
      ),
    );
    await sync();
  }

  @override
  void dispose() {
    _live = false;
    _soon?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}
