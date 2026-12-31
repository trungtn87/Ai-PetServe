import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'rides.dart';
import 'drive/health_drive.dart';
import 'drive/rows.dart';
import 'sleep.dart';
import 'steps.dart';

class _Overlap implements Exception {
  const _Overlap();
}

String sleepNote(Sleep sleep) => [
  '${formatTime(sleep.start)} đến ${formatTime(sleep.end)}',
  if (sleep.wrongGuess)
    'Có vẻ đoán sai, chạm để sửa'
  else ...[
    if (sleep.manual) 'bạn đã sửa' else 'ước đoán',
    if (sleep.partial) 'có đoạn thiếu số liệu',
  ],
].join(' · ');

/// 30 đêm gần nhất. Chạm một đêm để sửa, xóa hoặc thêm giờ.
class SleepScreen extends StatefulWidget {
  const SleepScreen({
    super.key,
    this.drive,
    this.store = const SleepStore(),
    this.now = DateTime.now,
  });

  final SleepStore store;
  final DateTime Function() now;

  final HealthDrive? drive;

  @override
  State<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends State<SleepScreen> {
  Map<DateTime, Night>? _nights;
  List<Sleep> _wrong = const [];
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.store.read();
      if (mounted) {
        setState(() {
          _nights = groupNights(data.sleeps);
          _wrong = [
            for (final sleep in data.sleeps)
              if (sleep.wrongGuess) sleep,
          ];
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit(DateTime day, Sleep? sleep) async {
    if (_busy) return;
    _busy = true;
    try {
      final result = await showDialog<_Edit>(
        context: context,
        builder: (_) => _SleepDialog(day: day, sleep: sleep, now: widget.now),
      );
      if (result == null) return;
      final span = result.span;
      final drive = widget.drive ?? HealthDrive.shared;
      if (span == null) {
        await drive.change(
          'delete${serial(day)}',
          () => widget.store.delete(sleep!.id),
        );
      } else {
        await drive.change('edit${serial(day)}', () async {
          if (!await widget.store.save(
            span.start,
            span.end,
            result.offset,
            id: sleep?.id,
          )) {
            throw const _Overlap();
          }
        });
      }
    } on _Overlap {
      _say('Trùng giờ với một giấc khác, chưa lưu.');
    } catch (_) {
      _say('Chưa lưu được, bạn thử lại nhé.');
    } finally {
      _busy = false;
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final nights = _nights;
    return Scaffold(
      appBar: AppBar(title: const Text('Giờ ngủ 30 đêm')),
      body: SafeArea(
        child: nights == null
            ? Center(
                child: _failed
                    ? OutlinedButton(
                        key: const Key('sleep-retry'),
                        onPressed: () => unawaited(_load()),
                        child: const Text('Chưa đọc được. Thử lại'),
                      )
                    : const CircularProgressIndicator(),
              )
            : ListView(
                padding: const EdgeInsets.all(PetServeSpace.lg),
                children: [
                  Text(
                    'Ngày ghi là ngày thức dậy. Chạm một đêm để sửa hoặc thêm giờ.',
                    style: TextStyle(
                      color: PetServeTokens.of(context).textSecondary,
                    ),
                  ),
                  const SizedBox(height: PetServeSpace.md),
                  for (final day in lastDays(widget.now(), 30).reversed)
                    _dayCard(day, nights[day], [
                      for (final sleep in _wrong)
                        if (sleep.day == day) sleep,
                    ]),
                ],
              ),
      ),
    );
  }

  Widget _dayCard(DateTime day, Night? night, List<Sleep> wrong) {
    // Đêm chỉ có giấc đoán sai thì chạm vào là sửa chính giấc đó.
    final first = night?.main ?? wrong.firstOrNull;
    return Card(
      margin: const EdgeInsets.only(bottom: PetServeSpace.sm),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            key: Key('sleep-day-${day.month}-${day.day}'),
            title: Text(
              night == null
                  ? formatDay(day)
                  : '${formatDay(day)} · ${formatDuration(night.main.duration)}',
            ),
            subtitle: Text(
              first == null ? 'Không có số liệu' : sleepNote(first),
            ),
            trailing: Icon(
              first == null ? Icons.add_rounded : Icons.edit_rounded,
            ),
            onTap: () => unawaited(_edit(day, first)),
          ),
          for (final nap in night?.naps ?? const <Sleep>[])
            ListTile(
              key: Key('sleep-nap-${nap.id}'),
              title: Text('Giấc phụ · ${formatDuration(nap.duration)}'),
              subtitle: Text(sleepNote(nap)),
              trailing: const Icon(Icons.edit_rounded),
              onTap: () => unawaited(_edit(day, nap)),
            ),
          for (final sleep in wrong)
            if (sleep != first)
              ListTile(
                key: Key('sleep-wrong-${sleep.id}'),
                title: const Text('Giấc máy đoán'),
                subtitle: Text(sleepNote(sleep)),
                trailing: const Icon(Icons.edit_rounded),
                onTap: () => unawaited(_edit(day, sleep)),
              ),
        ],
      ),
    );
  }
}

/// span null nghĩa là xóa.
typedef _Edit = ({({DateTime start, DateTime end})? span, Duration offset});

class _SleepDialog extends StatefulWidget {
  const _SleepDialog({required this.day, required this.now, this.sleep});

  final DateTime day;
  final Sleep? sleep;
  final DateTime Function() now;

  @override
  State<_SleepDialog> createState() => _SleepDialogState();
}

class _SleepDialogState extends State<_SleepDialog> {
  late TimeOfDay _from = widget.sleep == null
      ? const TimeOfDay(hour: 23, minute: 0)
      : TimeOfDay.fromDateTime(widget.sleep!.start);
  late TimeOfDay _to = widget.sleep == null
      ? const TimeOfDay(hour: 6, minute: 30)
      : TimeOfDay.fromDateTime(widget.sleep!.end);

  Future<void> _pick(bool start) async {
    final time = await showTimePicker(
      context: context,
      initialTime: start ? _from : _to,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null || !mounted) return;
    setState(() => start ? _from = time : _to = time);
  }

  @override
  Widget build(BuildContext context) {
    final span = sleepSpan(
      widget.day,
      from: (hour: _from.hour, minute: _from.minute),
      to: (hour: _to.hour, minute: _to.minute),
    );
    final day = widget.day;
    final offset =
        widget.sleep?.offset ??
        DateTime(
          day.year,
          day.month,
          day.day,
          _to.hour,
          _to.minute,
        ).timeZoneOffset;
    final error = _from == _to
        ? 'Giờ ngủ và giờ dậy đang trùng nhau.'
        : span.end.subtract(offset).isAfter(widget.now())
        ? 'Giờ dậy này chưa tới.'
        : null;
    Widget time(String label, DateTime at, bool start) => ListTile(
      key: Key(start ? 'sleep-from' : 'sleep-to'),
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(formatDay(at)),
      trailing: Text(
        formatTime(at),
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      onTap: () => unawaited(_pick(start)),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(widget.sleep == null ? 'Thêm giờ ngủ' : 'Sửa giờ ngủ'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          time('Ngủ lúc', span.start, true),
          time('Dậy lúc', span.end, false),
          Text(
            error ?? formatDuration(span.end.difference(span.start)),
            key: const Key('sleep-length'),
            style: error == null
                ? null
                : TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ),
      actions: [
        if (widget.sleep != null)
          TextButton(
            key: const Key('sleep-delete'),
            onPressed: () =>
                Navigator.pop<_Edit>(context, (span: null, offset: offset)),
            child: const Text('Xóa'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Thôi'),
        ),
        FilledButton(
          key: const Key('sleep-save'),
          onPressed: error != null
              ? null
              : () =>
                    Navigator.pop<_Edit>(context, (span: span, offset: offset)),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
