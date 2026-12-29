import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'desk_jobs.dart';

/// Phần "Máy tính" trong Mini Chat: việc gần nhất, bước đang chờ duyệt, kết quả và nút dừng.
class DeskJobPane extends StatelessWidget {
  const DeskJobPane({super.key, required this.controller, this.onAssistants});

  final DeskJobController controller;
  final VoidCallback? onAssistants;

  @override
  Widget build(BuildContext context) {
    final palette = MiniChatPalette.of(context);
    final tokens = PetServeTokens.of(context);
    final job = controller.job;
    final notice = controller.notice;
    final children = <Widget>[
      if (onAssistants != null)
        Align(alignment: Alignment.centerLeft, child: TextButton(
          onPressed: onAssistants, child: const Text('Trợ lý Z Desk · Báo cáo'),
        )),
    ];

    if (notice != null) {
      children.add(_Note(text: notice, color: tokens.danger, key: const Key('desk_job_notice')));
    }

    if (job == null) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Text(
          'Nhắn việc cho ${controller.deskName ?? 'máy tính'}, ví dụ "xem ghi chú tuần này rồi cho máy ngủ".\n'
          'Bước ghi hay tắt máy sẽ chờ bạn bấm Cho chạy.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textSecondary, fontSize: 13, height: 1.45),
        ),
      ));
      return ListView(padding: const EdgeInsets.all(12), children: children);
    }

    children.add(Text(
      job.text,
      key: const Key('desk_job_text'),
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: palette.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
    ));
    children.add(const SizedBox(height: 6));
    children.add(Row(
      children: <Widget>[
        if (!job.isFinished)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8)),
          ),
        Expanded(
          child: Text(
            [job.stateLabel, if (job.model != null) job.model!, if (job.isPrivate) 'riêng tư'].join(' · '),
            key: const Key('desk_job_state'),
            style: TextStyle(color: palette.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        if (!job.isFinished)
          TextButton(
            key: const Key('desk_job_cancel'),
            onPressed: controller.busy ? null : () => unawaited(controller.cancel()),
            child: const Text('Dừng việc'),
          ),
      ],
    ));

    final approval = job.approval;
    if (job.isWaiting && approval != null) {
      children.add(_ApprovalCard(
        approval: approval,
        busy: controller.busy,
        onDecide: (approve) => unawaited(controller.decide(approve: approve)),
      ));
    }

    for (final note in job.ownerNotes) {
      children.add(_Note(text: note, color: tokens.success));
    }
    if (job.result != null) {
      children.add(Container(
        key: const Key('desk_job_result'),
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.petBubbleBg,
          border: Border.all(color: palette.petBubbleBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        child: SelectableText(job.result!, style: TextStyle(color: palette.petBubbleText, fontSize: 13.5, height: 1.4)),
      ));
    }
    if (job.error != null) {
      children.add(_Note(text: job.error!, color: tokens.danger, key: const Key('desk_job_error')));
    }

    if (job.steps.isNotEmpty) {
      final shown = job.steps.length > 8 ? job.steps.sublist(job.steps.length - 8) : job.steps;
      children.add(Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text('Các bước', style: TextStyle(color: palette.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
      ));
      for (final step in shown) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            '• ${step.text}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: step.tone == 'error' ? tokens.danger : palette.textSecondary,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ));
      }
    }

    return ListView(key: const Key('desk_job_pane'), padding: const EdgeInsets.all(12), children: children);
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({required this.approval, required this.busy, required this.onDecide});

  final DeskJobApproval approval;
  final bool busy;
  final void Function(bool approve) onDecide;

  @override
  Widget build(BuildContext context) {
    final palette = MiniChatPalette.of(context);
    final tokens = PetServeTokens.of(context);
    return Container(
      key: const Key('desk_job_approval'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        border: Border.all(color: tokens.accent),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            approval.kind == 'power' ? 'Máy muốn: ${approval.title}' : 'Máy muốn chạy: ${approval.title}',
            style: TextStyle(color: palette.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          if (approval.detail.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                approval.detail,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.textSecondary, fontSize: 12, height: 1.35),
              ),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: <Widget>[
              OutlinedButton(
                key: const Key('desk_job_deny'),
                onPressed: busy ? null : () => onDecide(false),
                child: const Text('Từ chối'),
              ),
              FilledButton(
                key: const Key('desk_job_approve'),
                onPressed: busy ? null : () => onDecide(true),
                child: const Text('Cho chạy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: TextStyle(color: color, fontSize: 12.5, height: 1.35)),
      );
}
