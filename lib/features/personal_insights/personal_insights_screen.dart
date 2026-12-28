import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import 'insight.dart';
import 'source.dart';
import 'spending.dart';

/// Push from the unlocked main application only. No load on construction
/// other than local display preferences.
class PersonalInsightsScreen extends StatefulWidget {
  const PersonalInsightsScreen({
    super.key,
    this.source = const InsightsSource(),
    this.now = DateTime.now,
  });
  final InsightsSource source;
  final DateTime Function() now;

  @override
  State<PersonalInsightsScreen> createState() => _PersonalInsightsScreenState();
}

class _PersonalInsightsScreenState extends State<PersonalInsightsScreen>
    with WidgetsBindingObserver {
  static const _key = 'personal_insights.hidden_rules';
  static const _limit = 3;
  final _hidden = <String>{};
  final _expanded = <String>{};
  bool _ready = false, _settingsError = false;
  bool _health = false, _open = false, _busy = false, _failed = false;
  int _generation = 0, _offset = 0;
  LedgerSummary? _ledger;
  List<Insight> _cards = const [];
  String? _bookId;
  String _date = '';

  Iterable<InsightRule> get _rules =>
      InsightRule.values.where((r) => r.health == _health);
  bool _visible(InsightRule rule) => !_hidden.contains(rule.name);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_preferences());
  }

  Future<void> _preferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _hidden.addAll(prefs.getStringList(_key) ?? const []);
    } catch (_) {
      _settingsError = true;
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _open) setState(_hide);
  }

  void _hide() {
    _generation++;
    _ledger = null;
    _bookId = null;
    _cards = const [];
    _date = '';
    _expanded.clear();
    _offset = 0;
    _open = _busy = _failed = false;
  }

  Future<void> _load({String? bookId}) async {
    final now = widget.now();
    setState(() {
      _hide();
      _open = _busy = true;
      _bookId = bookId;
    });
    final token = _generation;
    try {
      LedgerSummary? ledger;
      final List<Insight> cards;
      if (_health) {
        cards = await Future.wait(
          _rules.where(_visible).map((rule) => widget.source.health(rule, now)),
        );
      } else {
        ledger = await widget.source.ledger(now, bookId);
        cards = ledger.cards.where((card) => _visible(card.rule)).toList();
      }
      if (!mounted || token != _generation) return;
      final ids = <String>{};
      setState(() {
        _busy = false;
        _ledger = ledger;
        _bookId = ledger?.selected?.id;
        _date = fullDate(DateTime.parse(businessDate(now)));
        _cards = [
          for (final card in cards)
            if (ids.add(card.id)) card,
        ];
      });
    } catch (_) {
      if (mounted && token == _generation) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  void _select(Set<bool> selection) {
    setState(() {
      _hide();
      _health = selection.single;
    });
    if (_health) unawaited(_load());
  }

  Future<void> _settings() async {
    final hidden = {..._hidden};
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(PetServeSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Nhận xét hiển thị',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: PetServeSpace.sm),
                const Text('Bật các mục bạn muốn xem trên máy này.'),
                for (final rule in _rules)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(rule.title),
                    value: !hidden.contains(rule.name),
                    onChanged: (value) => update(() {
                      if (value) {
                        hidden.remove(rule.name);
                      } else {
                        hidden.add(rule.name);
                      }
                    }),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Áp dụng'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() {
      _hidden
        ..clear()
        ..addAll(hidden);
      _settingsError = false;
    });
    if (_open) unawaited(_load(bookId: _bookId));
    try {
      final prefs = await SharedPreferences.getInstance();
      if (await prefs.setStringList(_key, hidden.toList())) return;
    } catch (_) {
      // Keep the selection in memory for the current session.
    }
    if (mounted) setState(() => _settingsError = true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phân tích cá nhân'),
        actions: [
          if (_open) ...[
            IconButton(
              tooltip: 'Làm mới',
              onPressed: () => _load(bookId: _bookId),
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: _health ? 'Ẩn sức khỏe' : 'Ẩn số tiền',
              onPressed: () => setState(_hide),
              icon: const Icon(Icons.visibility_off_outlined),
            ),
          ],
          IconButton(
            tooltip: 'Chọn nhận xét',
            onPressed: _ready ? _settings : null,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    key: ValueKey((_health, _offset)),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      SegmentedButton<bool>(
                        selected: {_health},
                        onSelectionChanged: _select,
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: false, label: Text('Tài chính')),
                          ButtonSegment(value: true, label: Text('Sức khỏe')),
                        ],
                      ),
                      const SizedBox(height: PetServeSpace.lg),
                      if (_settingsError)
                        Text(
                          'Chưa lưu được tùy chọn trên máy. Hãy kiểm tra lại khi mở lần sau.',
                          style: TextStyle(color: tokens.danger),
                        ),
                      if (!_open)
                        _cover(context)
                      else if (_busy)
                        const LinearProgressIndicator()
                      else if (_failed) ...[
                        Text(
                          _health ? 'Chưa đọc được dữ liệu sức khỏe.' : 'Chưa đọc được sổ. Hãy mở MoneyFlow để kiểm tra.',
                        ),
                        TextButton(
                          onPressed: () => _load(bookId: _bookId),
                          child: const Text('Thử lại'),
                        ),
                      ] else ...[
                        if (_ledger case final ledger?)
                          ..._money(ledger, tokens)
                        else
                          Text(
                            '7 ngày trọn vẹn đến hết hôm qua',
                            style: TextStyle(color: tokens.textSecondary),
                          ),
                        if (!_rules.any(_visible))
                          const Text(
                            'Bạn đã ẩn mọi nhận xét ở mục này. Vào “Chọn nhận xét” để bật lại.',
                          ),
                        for (final card in _cards.skip(_offset).take(_limit))
                          _InsightTile(
                            key: ValueKey(card.id),
                            card: card,
                            expanded: _expanded.contains(card.id),
                            onToggle: () => setState(() {
                              if (!_expanded.remove(card.id)) {
                                _expanded.add(card.id);
                              }
                            }),
                          ),
                        if (_offset > 0 || _offset + _limit < _cards.length)
                          OutlinedButton(
                            onPressed: () => setState(
                              () => _offset = _offset > 0 ? 0 : _limit,
                            ),
                            child: Text(
                              _offset > 0
                                  ? 'Về nhận xét đầu'
                                  : 'Xem nhận xét tiếp theo',
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _cover(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.xxl),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: tokens.accentSoft,
              foregroundColor: tokens.accentText,
              child: const Icon(Icons.visibility_off_outlined),
            ),
            const SizedBox(height: PetServeSpace.lg),
            Text(
              _health ? 'Đang ẩn sức khỏe' : 'Đang ẩn số tiền',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: PetServeSpace.sm),
            Text(
              _health ? 'Xem lại bước chân, giấc ngủ và chuyến đạp đã lưu.' : 'Xem chi tiêu và ngân sách theo từng sổ MoneyFlow. Số tiền sẽ được ẩn khi bạn rời màn hình.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.textSecondary),
            ),
            const SizedBox(height: PetServeSpace.xl),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.visibility_outlined),
              label: Text(_health ? 'Xem sức khỏe' : 'Hiện số tiền'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _money(LedgerSummary ledger, PetServeTokens tokens) => [
    if (ledger.books.isEmpty)
      const Text('Chưa tìm thấy sổ. Hãy mở MoneyFlow để kiểm tra.')
    else ...[
      if (ledger.books.length > 1 || ledger.selected == null) ...[
        const Text('Chọn sổ MoneyFlow'),
        Wrap(
          spacing: PetServeSpace.sm,
          children: [
            for (final book in ledger.books)
              ChoiceChip(
                label: Text(book.name),
                selected: ledger.selected == book,
                onSelected: (value) {
                  if (value) _load(bookId: book.id);
                },
              ),
          ],
        ),
      ],
      if (ledger.selected case final selected?) ...[
        if (ledger.spentToday case final total?) ...[
          Text(
            '${selected.name} · Hôm nay $_date (UTC+7)',
            style: TextStyle(color: tokens.textSecondary),
          ),
          Text(
            'Chi ròng ${dong(total)}',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ] else
          const Text('Sổ này chưa có giao dịch đến hôm nay.'),
      ],
    ],
  ];
}

class _InsightTile extends StatelessWidget {
  const _InsightTile({
    super.key,
    required this.card,
    required this.expanded,
    required this.onToggle,
  });
  final Insight card;
  final bool expanded;
  final VoidCallback onToggle;

  IconData get _icon => switch (card.rule) {
    InsightRule.week => Icons.date_range_outlined,
    InsightRule.month => Icons.calendar_month_outlined,
    InsightRule.budget => Icons.savings_outlined,
    InsightRule.unusual => Icons.receipt_long_outlined,
    InsightRule.steps => Icons.directions_walk_rounded,
    InsightRule.sleep => Icons.bedtime_outlined,
    InsightRule.rides => Icons.directions_bike_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final style = Theme.of(context).textTheme;
    final small = style.bodySmall?.copyWith(color: tokens.textSecondary);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: PetServeSpace.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: card.attention
                      ? tokens.dangerSoft
                      : tokens.accentSoft,
                  foregroundColor: card.attention
                      ? tokens.danger
                      : tokens.accentText,
                  child: Icon(_icon, size: 22),
                ),
                const SizedBox(width: PetServeSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.rule.title,
                        style: style.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(card.period.label, style: small),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.md),
            Text(
              card.value,
              style: style.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: PetServeSpace.xs),
            Text(card.summary),
            const SizedBox(height: PetServeSpace.sm),
            Text(card.sample, style: small),
            if (expanded) ...[
              const Divider(height: PetServeSpace.xxl),
              Text(card.explanation),
              for (final row in card.details)
                Padding(
                  padding: const EdgeInsets.only(top: PetServeSpace.sm),
                  child: Text(
                    row,
                    style: style.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
            ],
            TextButton.icon(
              onPressed: onToggle,
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(expanded ? 'Thu gọn' : 'Vì sao?'),
            ),
          ],
        ),
      ),
    );
  }
}
