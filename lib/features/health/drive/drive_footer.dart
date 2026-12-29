import 'package:material_ui/material_ui.dart';

import 'health_drive.dart';
import 'rows.dart';

class DriveFooter extends StatelessWidget {
  const DriveFooter({
    super.key,
    required this.drive,
    required this.signIn,
    required this.onRefresh,
  });
  final HealthDrive drive;
  final VoidCallback signIn, onRefresh;
  Future<void> _restore(BuildContext context) async {
    final plan = await drive.preview();
    if (!context.mounted || plan == null) return;
    final dates = plan.dates.toList()..sort();
    String date(int serial) {
      final d = fromSerial(serial);
      return '${d.day}/${d.month}/${d.year}';
    }

    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Lấy lại từ Drive'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (dates.isEmpty)
              const Text('Chưa có dữ liệu để chép.')
            else ...[
              Text('Từ ${date(dates.first)} đến ${date(dates.last)}'),
              const SizedBox(height: 12),
              Text('${dates.length} ngày · ${plan.rides.length} chuyến'),
              Text('${plan.routes} đường đi'),
            ],
            if (plan.firstProblem case final problem?) ...[
              Text(
                '${plan.skipped} dòng có dữ liệu hỏng. Z vẫn chép phần đọc được.',
              ),
              Text(problem),
            ] else
              const Text('Bỏ qua 0 dòng hỏng'),
            const SizedBox(height: 12),
            const Text(
              'Z đọc bước chân từ Google Sheets. '
              'Với giấc ngủ và chuyến đạp, Z chỉ chép phần còn thiếu.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Để sau'),
          ),
          if (dates.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Chép về'),
            ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final success = await drive.restore(plan);
    if (!context.mounted) return;
    onRefresh();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Đã chép dữ liệu về máy.'
              : 'Chép chưa xong. Bạn có thể thử lại.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: drive,
    builder: (context, _) {
      if (!drive.signedIn) {
        return TextButton.icon(
          onPressed: signIn,
          icon: const Icon(Icons.cloud_outlined),
          label: const Text('Trên Drive · Đăng nhập Google'),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Trên Drive · ${drive.status}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton(
                onPressed: drive.sheet == null ? null : drive.openSheet,
                child: const Text('Mở bảng'),
              ),
              if (drive.lastError.isNotEmpty)
                TextButton(
                  onPressed: drive.busy ? null : () => drive.sync(),
                  child: const Text('Thử lại'),
                ),
            ],
          ),
          if (drive.suggest)
            const Text(
              'Drive có lịch sử cũ. Bạn có thể lấy lại trước để xem đủ hơn.',
            ),
          TextButton.icon(
            onPressed: drive.busy ? null : () => _restore(context),
            icon: const Icon(Icons.cloud_download_outlined),
            label: const Text('Lấy lại từ Drive'),
          ),
        ],
      );
    },
  );
}
