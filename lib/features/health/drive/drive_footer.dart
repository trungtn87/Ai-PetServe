import 'package:material_ui/material_ui.dart';

import 'health_drive.dart';

class DriveFooter extends StatelessWidget {
  const DriveFooter({
    super.key,
    required this.drive,
    required this.signIn,
    required this.onRefresh,
  });
  final HealthDrive drive;
  final VoidCallback signIn, onRefresh;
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
        ],
      );
    },
  );
}
