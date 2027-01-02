import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/command.dart';

import '../money.dart';
import '../alarm/domain/countdown_tool.dart';
import '../alarm/presentation/countdown_screen.dart';
import '../tasks/task_schedule.dart';
import '../tasks/task_editor.dart';
import 'coordinator.dart';
import 'plan.dart';

String _day(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
String _alarm(Object? row) =>
    AlarmCommands.describe(Map<String, dynamic>.from(row as Map));
String _localDate(String iso) => iso.split('-').reversed.join('/');

/// A text editor also fits the floating window where a calendar often won't.
Future<bool> editDraft(BuildContext context, StepDraft step) async {
  if (step.reminderTime) return editTaskDraft(context, step);
  if (step.kind == Kind.music || step.kind == Kind.countdown) {
    final countdown = step.kind == Kind.countdown;
    var text = countdown ? step.data['seconds'].toString() : step.label;
    String? issue;
    return await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, refresh) => AlertDialog(
              insetPadding: const EdgeInsets.all(8),
              scrollable: true,
              content: TextFormField(
                initialValue: text,
                onChanged: (v) => text = v.trim(),
                decoration: InputDecoration(
                  labelText: countdown ? 'Thời lượng (giây)' : 'Lệnh nhạc',
                  errorText: issue,
                  errorMaxLines: 3,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: () {
                    if (countdown) {
                      final seconds = int.tryParse(text) ?? 0;
                      if (seconds < 1 || seconds > 2147483647) {
                        refresh(() => issue = 'Nhập số giây hợp lệ.');
                        return;
                      }
                      step.data['seconds'] = seconds;
                      final rounds = step.data['rounds'] as int? ?? 1;
                      step.label =
                          'Đếm ngược ${CountdownTool.durationText(seconds)}'
                          '${rounds > 1 ? ' $rounds lượt' : ''}';
                    } else {
                      final command = OfflineCommands.read(text);
                      if (command == null ||
                          command.kind != Kind.music ||
                          Planner.sensitive(Planner.normalize(text))) {
                        refresh(
                          () => issue = 'Ví dụ “Bật nhạc” hoặc “Bài sau”.',
                        );
                        return;
                      }
                      step.data.addAll(command.data);
                      step.label = text;
                    }
                    step.result = '';
                    Navigator.pop(context, true);
                  },
                  child: const Text('Cập nhật'),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }
  final values = step.data;
  final money = step.financial;
  var label = step.label;
  var day = money ? _localDate(values['date']) : _day(step.day);
  var value = money
      ? (values['amount']?.toString() ?? '')
      : step.at == null
      ? ''
      : stamp(step.at!).substring(0, 5);
  var category = values['category'] as String? ?? 'Khác';
  String? error;
  return await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) {
            Widget field(
              String name,
              String initial,
              ValueChanged<String> update,
            ) => TextFormField(
              initialValue: initial,
              decoration: InputDecoration(labelText: name),
              onChanged: update,
            );
            void save() {
              final iso = day.split('/').reversed.join('-');
              final date = DateTime.tryParse(iso);
              final amount = int.tryParse(value) ?? Planner.amount(value);
              final time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$')
                  .firstMatch(value);
              if (!validBusinessDate(iso) ||
                  date == null ||
                  label.trim().isEmpty ||
                  label.length > 200 ||
                  (money
                      ? (amount == null ||
                            amount < 1 ||
                            amount > maxPosting ||
                            category.trim().isEmpty ||
                            category.length > 120)
                      : time == null)) {
                refresh(
                  () => error =
                      'Kiểm tra nội dung, ngày và ${money ? "số tiền" : "giờ"}.',
                );
                return;
              }
              if (money) {
                values['amount'] = amount;
                values['category'] = category.trim();
                values['date'] = iso;
              } else {
                final at = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  int.parse(time![1]!),
                  int.parse(time[2]!),
                );
                if (!at.isAfter(DateTime.now())) {
                  refresh(() => error = 'Chọn giờ trong tương lai.');
                  return;
                }
                step.setTime(at);
              }
              step.label = label.trim();
              step.result = '';
              Navigator.pop(context, true);
            }

            return Dialog(
              insetPadding: const EdgeInsets.all(8),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    field(
                      money ? 'Ghi chú' : 'Nội dung nhắc',
                      label,
                      (v) => label = v,
                    ),
                    field(
                      money ? 'Số tiền (₫)' : 'Giờ (HH:mm)',
                      value,
                      (v) => value = v.trim(),
                    ),
                    field('Ngày (DD/MM/YYYY)', day, (v) => day = v.trim()),
                    if (money) field('Danh mục', category, (v) => category = v),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Hủy'),
                        ),
                        FilledButton(
                          onPressed: save,
                          child: const Text('Cập nhật'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ) ??
      false;
}

class ActionCard extends StatelessWidget {
  const ActionCard({
    super.key,
    required this.plan,
    required this.runner,
    required this.onEdit,
    required this.onRun,
    required this.onClose,
    required this.onMemory,
    required this.locked,
  });
  final Plan plan;
  final ActionRunner runner;
  final ValueChanged<Plan> onEdit;
  final VoidCallback onRun, onClose;
  final ValueChanged<StepDraft> onMemory;
  final bool locked;

  Future<void> _sources(BuildContext context, int i) async {
    final next = plan.copy();
    final s = next.steps[i];
    List<Json>? choices;
    try {
      choices = await runner.sources(s);
    } catch (_) {}
    if (!context.mounted) return;
    final selected = await showDialog<Json>(
      context: context,
      builder: (context) => SimpleDialog(
        insetPadding: const EdgeInsets.all(10),
        title: const Text('Chọn sổ và nguồn tiền'),
        children: [
          if (choices == null || choices.isEmpty)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(context);
                openMoney();
              },
              child: Text(
                choices == null
                    ? 'Kiểm tra sổ trong MoneyFlow'
                    : 'Mở MoneyFlow để tạo nguồn tiền',
              ),
            ),
          for (final row in choices ?? <Json>[])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, row),
              child: Text(row['sourceLabel']),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
    if (selected == null || !context.mounted) return;
    s.data.addAll(selected);
    s.result = '';
    s.checked = true;
    onEdit(next);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = plan.chosen;
    final canRun = !locked && chosen.isNotEmpty && chosen.every((s) => s.ready);
    final retry = chosen.any((s) => s.stage == Stage.retry);
    final hasChoices = plan.steps.any((s) => s.editable && !s.separate);
    final heard = plan.guess?['heard'] as String?;
    final action = heard != null && !retry
        ? (chosen.length > 1 ? 'Làm ${chosen.length} việc' : 'Làm')
        : retry
        ? 'Thử lại ${chosen.length} việc'
        : 'Xác nhận ${chosen.length} việc';
    return LayoutBuilder(
      builder: (context, bounds) {
        final buttons = Row(
          children: [
            TextButton(
              onPressed: locked ? null : onClose,
              child: Text(hasChoices ? 'Hủy' : 'Xong'),
            ),
            if (hasChoices)
              Expanded(
                child: FilledButton(
                  key: const Key('confirm-actions'),
                  onPressed: canRun ? onRun : null,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(action)),
                ),
              ),
          ],
        );
        final tiny = bounds.maxHeight < 135;
        final body = ListView(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: [
            if (heard != null && hasChoices)
              Padding(
                key: const Key('guess-heard'),
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bạn nói: “$heard”',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const Text('Mình hiểu là…', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            for (var i = 0; i < plan.steps.length; i++) _item(context, i),
            if (tiny) buttons,
          ],
        );
        if (tiny) return body;
        return Column(
          children: [
            Expanded(child: body),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: buttons,
            ),
          ],
        );
      },
    );
  }

  Widget _item(BuildContext context, int i) {
    final s = plan.steps[i], d = s.data;
    final next = plan.copy();
    final edit = next.steps[i];
    final color = Theme.of(context).colorScheme;
    final title = s.financial
        ? '${s.kind == Kind.expense ? "Chi" : "Thu"} · ${d["amount"] == null ? "Thiếu số tiền" : dong(d["amount"])}'
        : s.kind == Kind.remind
        ? 'Nhắc · ${s.label}'
        : s.kind == Kind.alarmChange && d['targets'] is List
        ? '${s.label} · ${(d['targets'] as List).map(_alarm).join(', ')}'
        : s.taskChange
        ? switch (s.kind) {
            Kind.taskDone => 'Xong · ${s.label}',
            Kind.taskSnooze => "Hoãn ${d['minutes']} phút · ${s.label}",
            Kind.taskEdit => "Sửa · ${s.label}",
            _ => 'Hủy nhắc · ${s.label}',
          }
        : s.label;
    final subtitle = s.financial
        ? '${s.label} · ${_localDate(d["date"])} · ${d["category"]}'
        : s.reminderTime
        ? (s.at == null
              ? 'Chọn ngày và giờ'
              : d['ambiguous'] == true
              ? 'Sáng hay tối?'
              : [
                  if (d['newTitle'] != null) d['newTitle'] as String,
                  stamp(s.at!),
                  if (d['ring'] == true) 'Có chuông',
                  if (s.repeating) repeatLabel(d),
                  if (advanceLabel(
                        s.at!,
                        d,
                        DateTime.fromMillisecondsSinceEpoch(plan.created),
                      )
                      case final label when label.isNotEmpty)
                    label,
                ].join(' · '))
        : null;
    final moneyAction = s.kind == Kind.money
        ? MoneyCommand.parse(s.label)?.action
        : null;
    final openLabel = switch (moneyAction) {
      'z-restore' || 'z-yesterday' => 'Chọn bản khôi phục',
      'z-save' => 'Sao lưu ngay lên Drive',
      'z-status' => 'Kiểm tra bản sao lưu',
      'z-on' => 'Bật tự động sao lưu',
      'z-off' => 'Tắt tự động sao lưu',
      _ => 'Mở MoneyFlow để xử lý riêng',
    };
    final canEdit = !locked && s.editable && !s.separate;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (s.editable && !s.separate)
                  Checkbox(
                    visualDensity: VisualDensity.compact,
                    value: s.checked,
                    onChanged: !canEdit
                        ? null
                        : (value) {
                            edit.checked = value!;
                            onEdit(next);
                          },
                  ),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (canEdit &&
                    !s.readOnly &&
                    s.kind != Kind.alarmChange &&
                    (!s.taskChange ||
                        s.kind == Kind.taskEdit && d['target'] != null))
                  TextButton(
                    onPressed: () async {
                      if (await editDraft(context, edit) && context.mounted) {
                        edit.checked = true;
                        onEdit(next);
                      }
                    },
                    child: const Text('Sửa'),
                  ),
              ],
            ),
            if (subtitle != null)
              Text(subtitle, style: const TextStyle(fontSize: 12)),
            if (canEdit && s.financial)
              TextButton(
                onPressed: () => _sources(context, i),
                child: Text(d['sourceLabel'] ?? 'Chọn nguồn tiền'),
              ),
            if (canEdit && d['target'] == null && d['matches'] is List)
              for (final item in d['matches'] as List)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      runner.selectTask(
                        edit,
                        Map<String, dynamic>.from(item as Map),
                      );
                      onEdit(next);
                    },
                    child: Text(
                      "${item['title']} · ${stamp(DateTime.fromMillisecondsSinceEpoch(item['at'] as int))}",
                    ),
                  ),
                ),
            if (canEdit && s.kind == Kind.alarmChange && d['targets'] == null)
              for (final item in d['matches'] as List? ?? const [])
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      edit.data['targets'] = [item];
                      onEdit(next);
                    },
                    child: Text(_alarm(item)),
                  ),
                ),
            if (s.taskChange && d['target'] is Map)
              Text(
                'Lịch đang chọn · ${stamp(DateTime.fromMillisecondsSinceEpoch(d['target']['at'] as int))}',
              ),
            if (canEdit && d['ambiguous'] == true)
              Wrap(
                children: [
                  for (final hour in [s.at!.hour % 12, s.at!.hour % 12 + 12])
                    TextButton(
                      onPressed: () {
                        final t = s.at!;
                        final local = DateTime(
                          t.year,
                          t.month,
                          t.day,
                          hour,
                          t.minute,
                        );
                        edit.setTime(
                          s.repeating
                              ? nextTaskPreview(DateTime.now(), local, d)
                              : Planner.upcoming(local, DateTime.now(), d),
                        );
                        edit.data['localTime'] =
                            '${two(hour)}:${two(t.minute)}';
                        onEdit(next);
                      },
                      child: Text('${two(hour)}:${two(s.at!.minute)}'),
                    ),
                ],
              ),
            if (canEdit &&
                s.repeating &&
                d['rule'] == 'yearly' &&
                d['calendar'] != 'lunar' &&
                d['ruleDay'] == 29 &&
                d['ruleMonth'] == 2 &&
                !d.containsKey('leapMarch'))
              Wrap(
                children: [
                  const Text('Năm không nhuận'),
                  for (final march in [false, true])
                    TextButton(
                      onPressed: () {
                        edit.data['leapMarch'] = march;
                        if (s.at != null) {
                          final previous = edit.data['ambiguous'];
                          edit.setTime(
                            nextTaskPreview(DateTime.now(), s.at!, edit.data),
                          );
                          edit.data['ambiguous'] = previous;
                        }
                        onEdit(next);
                      },
                      child: Text(march ? '1/3' : '28/2'),
                    ),
                ],
              ),
            if (s.kind == Kind.remind && s.stage == Stage.done)
              const Text(
                'Sửa hoặc hủy trong màn Việc',
                style: TextStyle(fontSize: 11),
              ),
            if (s.kind == Kind.countdown &&
                s.stage == Stage.done &&
                d['countdownId'] is String)
              CountdownCard(platform: runner.platform, id: d['countdownId']),
            if (s.result.isNotEmpty)
              Text(
                s.result,
                style: TextStyle(
                  fontSize: 13,
                  color: s.stage == Stage.done ? color.primary : color.error,
                ),
              ),
            if (s.kind == Kind.tasksToday && s.stage == Stage.done)
              for (final due in d['moneyDues'] as List? ?? const [])
                TextButton(
                  onPressed: () => openMoney(due['page'] as String),
                  child: Text(
                    "MoneyFlow · ${due['name']} · ${_localDate(due['date'])}",
                  ),
                ),
            if (s.stage == Stage.done && d['registration'] == 'blocked')
              TextButton(
                onPressed: () =>
                    runner.platform.invoke<void>('reminderSettings'),
                child: const Text('Mở cài đặt thông báo'),
              ),
            if (s.kind == Kind.money)
              TextButton(
                onPressed: locked ? null : () => openMoney(s.label),
                child: Text(openLabel),
              ),
            if (s.kind == Kind.desk && s.editable)
              const Text('Giao việc AI cho Z Desk đang tạm tắt.'),
            if (s.kind == Kind.memory)
              TextButton(
                onPressed: locked || plan.chosen.isNotEmpty
                    ? null
                    : () => onMemory(s),
                child: const Text('Soạn riêng yêu cầu ghi nhớ'),
              ),
            if (s.kind == Kind.unknown && !plan.immediate)
              const Text(
                'Chưa thực hiện. Hãy gửi riêng sau khi đóng thẻ.',
                style: TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}
