import 'package:material_ui/material_ui.dart';
import 'package:petserve_station/petserve_station.dart';

import 'watch_monitor.dart';

export 'package:petserve_station/petserve_station.dart' show WatchReportView, WatchSetupCard, WatchSetupCardState, formatWhen, silentLabel;

/// Thẻ trên điện thoại chính: app tự gửi SMS ở trạm còn chạy không.
class WatchStatusCard extends StatelessWidget {
  const WatchStatusCard({super.key, required this.monitor, required this.onRefresh, this.enabled = true, this.onControl});

  final WatchMonitor monitor;
  final VoidCallback onRefresh;
  final bool enabled;

  /// R2: mở màn hình xem và chạm vào app trên trạm.
  final VoidCallback? onControl;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: ValueListenableBuilder<WatchSnapshot?>(
          valueListenable: monitor.latest,
          builder: (context, snapshot, _) {
            final report = snapshot?.report;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        report?.label == null ? 'App gửi SMS ở nhà' : 'App gửi SMS: ${report!.label}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(tooltip: 'Hỏi trạm', onPressed: enabled ? onRefresh : null, icon: const Icon(Icons.refresh_rounded)),
                  ],
                ),
                if (snapshot == null)
                  const Text('Chưa hỏi trạm. Bấm làm mới để xem.')
                else if (report == null)
                  Text(snapshot.health.summary)
                else
                  WatchReportView(report: report, health: snapshot.health, now: snapshot.at),
                if (snapshot != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Text('Hỏi lúc ${formatWhen(snapshot.at, snapshot.at)}. Z hỏi lại mỗi 15 phút khi app đang chạy.',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
                if (onControl != null) ...<Widget>[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onControl : null,
                    icon: const Icon(Icons.touch_app_rounded),
                    label: const Text('Xem và điều khiển app'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
