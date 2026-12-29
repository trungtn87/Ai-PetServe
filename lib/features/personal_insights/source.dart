import '../health/drive/health_drive.dart';
import '../health/rides.dart';
import '../health/sleep.dart';
import '../health/steps.dart';
import 'activity.dart';
import 'insight.dart';
import 'ledger.dart';
import 'spending.dart';

class InsightsSource {
  const InsightsSource();

  Future<LedgerSummary> ledger(DateTime now, String? bookId) =>
      readLedger(now, bookId);

  Future<Insight> health(InsightRule rule, DateTime now) async {
    final yesterday = dayOnly(now).subtract(const Duration(days: 1));
    final week = Period.weekEnding(yesterday);
    if (!rule.health) throw ArgumentError.value(rule);
    try {
      switch (rule) {
        case InsightRule.steps:
          const steps = StepsStore();
          final data = await HealthDrive.shared.readSteps();
          return stepInsight(
            week,
            data,
            data.state == 'ok' ? await steps.goal() : null,
          );
        case InsightRule.sleep:
          return sleepInsight(week, await const SleepStore().read());
        case InsightRule.rides:
          return rideInsight(week, await const RideStore().list());
        default:
          throw ArgumentError.value(rule);
      }
    } catch (_) {
      return unavailable(rule, week, 'error');
    }
  }
}
