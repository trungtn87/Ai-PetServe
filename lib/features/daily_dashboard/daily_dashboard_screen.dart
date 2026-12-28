import 'package:material_ui/material_ui.dart';

import 'daily_board.dart';
import 'daily_data.dart';
import 'daily_gate.dart';

class DailyDashboardScreen extends StatelessWidget {
  const DailyDashboardScreen({
    super.key,
    this.memoryBuilder,
    this.insightsBuilder,
  });

  final WidgetBuilder? memoryBuilder, insightsBuilder;

  @override
  Widget build(BuildContext context) {
    final source = DailySource();
    return Scaffold(
      body: DailyGate(
        source: source,
        child: DailyBoard(
          source: source,
          memoryBuilder: memoryBuilder,
          insightsBuilder: insightsBuilder,
        ),
      ),
    );
  }
}
