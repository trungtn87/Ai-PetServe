import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'remote_desktop_store.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

typedef DeskData = Map<String, dynamic>;
typedef AssistantCall = Future<DeskData> Function(
  String action,
  DeskData params,
);

/// Không hạ cấp yêu cầu soạn thảo sang job.submit trên Z Desk đời cũ.
AssistantCall assistantCall(ZDeskClient client, PairedPeer peer) {
  return (action, params) async {
    final r = await client.command(peer, action, extra: {'params': params});
    if (r.code == 'UNKNOWN_ACTION' || r.code == 'JOBS_OFF') {
      throw const FormatException('Cập nhật Z Desk và bật Trợ lý trên PC.');
    }
    if (!r.ok || r.result is! Map) {
      throw FormatException(r.message ?? unreachableMessage);
    }
    return (r.result as Map).cast<String, dynamic>();
  };
}

/// Giữ riêng nháp của từng cửa sổ khi quay về Chat. Không chia sẻ qua lịch sử chat.
class DeskDraft {
  String text = '';
  DeskData? pending;
  String? agentId;
}

/// Cùng giao diện cho Máy tính trong app và lối tắt trong Z nổi.
/// Không dùng bộ nhớ chat hoặc ô gửi lệnh có công cụ.
class DeskAssistants extends StatefulWidget {
  const DeskAssistants({
    super.key,
    required this.call,
    this.onBack,
    this.draft,
  });
  final AssistantCall call;
  final VoidCallback? onBack;
  final DeskDraft? draft;

  @override
  State<DeskAssistants> createState() => _DeskAssistantsState();
}

class _DeskAssistantsState extends State<DeskAssistants> {
  final _source = TextEditingController();
  final _feedback = TextEditingController();
  final _name = TextEditingController();
  final _rules = TextEditingController();
  final _scroll = ScrollController();
  List<DeskData> _profiles = [], _jobs = [], _proposals = [];
  DeskData? _agent, _view, _preview, _proposal;
  int? _revision;
  String? _error;
  bool _busy = false, _active = false, _recruit = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _source.text = widget.draft?.text ?? '';
    _source.addListener(() {
      widget.draft?.text = _source.text;
      widget.draft?.pending = null;
    });
    unawaited(_act(_load));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    for (final c in [_source, _feedback, _name, _rules]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _act(Future<void> Function() run) async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await run();
    } on FormatException catch (e) {
      _error = e.message;
    } on Object {
      _error = unreachableMessage;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _load() async {
    _timer?.cancel();
    _view = _preview = _proposal = null;
    _recruit = false;
    _active = false;
    final caps = await widget.call('assistant.capabilities', {});
    if (!mounted) return;
    if (caps['enabled'] != true || caps['version'] != 1) {
      throw const FormatException('Bật Trợ lý trong Việc → Kết nối trên PC.');
    }
    final list = await widget.call('assistant.list', {});
    if (!mounted) return;
    final recent = await widget.call('draft.list', {});
    if (!mounted) return;
    _revision = list['revision'] as int;
    _profiles = (list['profiles'] as List)
        .whereType<DeskData>()
        .where((p) => p['available'] == true)
        .toList();
    _proposals = (list['proposals'] as List).whereType<DeskData>().toList();
    _jobs = (recent['drafts'] as List).whereType<DeskData>().toList();
    _agent =
        _profiles
            .where((a) => a['id'] == (_agent?['id'] ?? widget.draft?.agentId))
            .firstOrNull ??
        _profiles.firstOrNull;
    _active = true;
    _top();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _open(String id) async {
    _timer?.cancel();
    final data = await widget.call('draft.get', {'id': id});
    if (!mounted) return;
    _view = data['draft'] as DeskData;
    if (['running', 'queued'].contains(_view!['state'])) {
      _timer = Timer(const Duration(seconds: 2), () => _act(() => _open(id)));
    }
  }

  String _ai(DeskData a) => a['provider'] == 'codex'
      ? 'Codex · ChatGPT'
      : 'Antigravity · ${a['model']}';
  String _status(DeskData d) =>
      const {
        'queued': 'Đã xếp hàng',
        'running': 'Đang làm',
        'done': 'Xong',
        'failed': 'Lỗi',
        'cancelled': 'Đã dừng',
        'interrupted': 'Gián đoạn',
        'pending': 'Chờ xem',
        'approved': 'Đã duyệt',
        'discarded': 'Đã bỏ',
        'replaced': 'Có bản mới',
      }[d['review'] ?? d['state']] ??
      'Cần kiểm tra';

  Widget _button(
    String title,
    Future<void> Function() action, {
    bool primary = false,
  }) {
    final run = _busy ? null : () => unawaited(_act(action));
    return primary
        ? FilledButton(onPressed: run, child: Text(title))
        : TextButton(onPressed: run, child: Text(title));
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int max = 2000,
  }) => TextField(
    controller: controller,
    enabled: !_busy,
    minLines: 1,
    maxLines: 4,
    maxLength: max,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: label),
  );

  Future<void> _previewText({DeskData? draft}) async {
    final a = _agent;
    final text = (draft == null ? _source : _feedback).text.trim();
    if (text.isEmpty || text.length > 2000) {
      throw const FormatException('Nhập từ 1 đến 2.000 ký tự.');
    }
    final last = widget.draft?.pending;
    if (draft == null &&
        last != null &&
        last['agentId'] == a?['id'] &&
        last['revision'] == _revision &&
        last['agentVersion'] == a?['version'] &&
        last['source'] == text) {
      _preview = last;
      _top();
      return;
    }
    _preview = {
      'agentId': draft?['agentId'] ?? a?['id'],
      'agentVersion': draft?['agentVersion'] ?? a?['version'],
      'provider': draft?['provider'] ?? a?['provider'],
      'revision': _revision,
      'requestId': newRequestId(),
      if (draft == null)
        'source': text
      else ...{
        'id': draft['id'],
        'version': draft['version'],
        'feedback': text,
      },
    };
    _top();
  }

  Future<void> _submit() async {
    final p = _preview!;
    final edit = p.containsKey('feedback');
    if (!edit) {
      widget.draft?.pending = p;
      widget.draft?.agentId = p['agentId'] as String;
    }
    final result = await widget.call(edit ? 'draft.revise' : 'draft.submit', p);
    if (!mounted) return;
    _preview = null;
    (edit ? _feedback : _source).clear();
    _view = result['draft'] as DeskData;
    await _open(_view!['id'] as String);
  }

  Future<void> _propose(DeskData params) async {
    final result = await widget.call('assistant.propose', params);
    if (!mounted) return;
    _proposal = result['proposal'] as DeskData;
    _top();
  }

  List<Widget> _content() {
    if (!_active) {
      return [
        if (_source.text.isNotEmpty) _field(_source, 'Ghi chú chưa gửi'),
        _button('Thử lại', _load),
      ];
    }
    final proposal = _proposal;
    if (proposal != null) {
      final p = proposal['profile'] as DeskData;
      return [
        Text("Xác nhận · ${p['name']} · v${p['version']}"),
        Text("${p['role']} · ${p['format']}"),
        Text(
          "Kênh nhận việc · PC${p['phone'] == true ? ' · Máy tính' : ''}${p['telegram'] == true ? ' · Telegram' : ''}",
        ),
        SelectableText(p['instructions'] as String),
        Wrap(
          children: [
            for (final accept in [true, false])
              _button(accept ? 'Lưu cho lần sau' : 'Bỏ đề nghị', () async {
                await widget.call('assistant.confirm', {
                  'id': proposal['id'],
                  'accept': accept,
                });
                if (!mounted) return;
                if (accept) {
                  _name.clear();
                  _rules.clear();
                  _feedback.clear();
                }
                await _load();
              }, primary: accept),
          ],
        ),
      ];
    }
    final d = _view;
    final a = _agent;
    final preview = _preview;
    if (preview != null) {
      return [
        Text(
          "Gửi tới ${d?['name'] ?? a?['name']} · v${preview['agentVersion']}",
        ),
        Text("${_ai(d ?? a!)} · Nhận tại Máy tính và PC"),
        if (d == null) Text(a!['instructions'] as String),
        SelectableText((preview['source'] ?? preview['feedback']) as String),
        Wrap(
          children: [
            _button('Sửa', () async {
              _preview = null;
            }),
            _button(
              d == null ? 'Giao việc' : 'Chỉ sửa bản này',
              _submit,
              primary: true,
            ),
          ],
        ),
      ];
    }
    if (d != null) {
      final params = {'id': d['id'], 'version': d['version']};
      Future<void> update(String action, [String? decision]) async {
        await widget.call(action, {...params, 'decision': ?decision});
        if (mounted) await _open(d['id'] as String);
      }

      return [
        Text("${d['id']} · ${d['name']} · Bản ${d['version']} · ${_status(d)}"),
        Text(_ai(d)),
        if (d['error'] != null) Text(d['error'] as String),
        if (d['result'] != null) SelectableText(d['result'] as String),
        ExpansionTile(
          title: const Text('Ghi chú gốc'),
          children: [
            SelectableText(
              (d['source'] as String)
                  .split('\n')
                  .indexed
                  .map((v) => '${v.$1 + 1}. ${v.$2}')
                  .join('\n'),
            ),
          ],
        ),
        if (['running', 'queued'].contains(d['state']))
          Wrap(
            children: [
              _button('Dừng việc', () => update('draft.cancel')),
              if (_error != null)
                _button('Thử lại', () => _open(d['id'] as String)),
            ],
          ),
        if (d['review'] == 'pending')
          Wrap(
            children: [
              _button(
                'Duyệt bản này',
                () => update('draft.review', 'approved'),
                primary: true,
              ),
              _button('Bỏ bản này', () => update('draft.review', 'discarded')),
            ],
          ),
        if (['pending', 'approved'].contains(d['review'])) ...[
          _field(_feedback, 'Góp ý hoặc lời dặn', max: 1000),
          Wrap(
            children: [
              if (d['version'] < 5)
                _button('Góp ý', () => _previewText(draft: d)),
              _button(
                "Dạy ${d['name']}",
                () => _propose({
                  'id': d['agentId'],
                  'version': d['agentVersion'],
                  'teach': _feedback.text,
                }),
              ),
            ],
          ),
        ],
        _button('Việc gần đây', _load),
      ];
    }
    if (_recruit) {
      return [
        _field(_name, 'Tên trợ lý', max: 40),
        _field(_rules, 'Lời dặn'),
        _button(
          'Xem trước hồ sơ',
          () => _propose({'name': _name.text, 'instructions': _rules.text}),
          primary: true,
        ),
        _button('Quay lại', _load),
      ];
    }
    return [
      if (a != null) ...[
        DropdownButton<DeskData>(
          isExpanded: true,
          value: a,
          items: [
            for (final p in _profiles)
              DropdownMenuItem(
                value: p,
                child: Text(
                  "${p['name']} · ${_ai(p)}",
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _busy
              ? null
              : (p) => setState(() {
                  _agent = p;
                  widget.draft?.agentId = p?['id'] as String?;
                }),
        ),
        _field(_source, 'Ghi chú gửi tới Z Desk'),
        _button('Xem trước', () => _previewText(), primary: true),
      ] else
        const Text('Chưa có trợ lý sẵn sàng cho Máy tính.'),
      Wrap(
        children: [
          _button('Tuyển trợ lý', () async {
            _recruit = true;
          }),
          _button('Làm mới', _load),
        ],
      ),
      for (final item in _proposals)
        _button("Xem đề nghị · ${item['profile']['name']}", () async {
          _proposal = item;
          _top();
        }),
      const Divider(),
      const Text('Việc gần đây'),
      for (final job in _jobs)
        _button(
          "${job['id']} · ${job['name']} · Bản ${job['version']} · ${_status(job)}",
          () async {
            _feedback.clear();
            _top();
            await _open(job['id'] as String);
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(12),
      children: [
        if (widget.onBack != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.onBack,
              child: const Text('‹ Việc có công cụ'),
            ),
          ),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ..._content(),
      ],
    );
  }
}
