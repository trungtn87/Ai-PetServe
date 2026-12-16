import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/command.dart';
import 'package:moneyflow/assistant.dart';

void main() {
  testWidgets('Gemini requires per-request consent and only gets a trend', (
    tester,
  ) async {
    final sent = <CashTrend>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdviceButton(
            trend: CashTrend.fromNet(-1234567),
            ask: (trend) async {
              sent.add(trend);
              return 'Gợi ý thử';
            },
          ),
        ),
      ),
    );
    for (final choice in ['Hủy', 'Tiếp tục']) {
      await tester.tap(find.text('Gợi ý từ Gemini'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
    }
    expect(sent, [CashTrend.deficit]);
  });

  test('Lệnh nhập tay và lời đọc chỉ tạo bản nháp', () {
    final food = MoneyCommand.parse('Sáng nay ăn phở 45k')!;
    expect(food.action, 'expense');
    expect(food.amount, 45000);
    expect(food.category, 'Ăn uống');
    expect(MoneyCommand.parse('Vừa nhận lương 20 triệu')!.amount, 20000000);
    expect(MoneyCommand.parse('Cho Nam vay 2,5 triệu')!.amount, 2500000);
    expect(MoneyCommand.parse('chi 50.000 đ')!.amount, 50000);
    expect(MoneyCommand.parse('chi 50k và 70k')!.amount, isNull);
  });
  test('Tra cứu cục bộ và tránh gửi lệnh chưa hiểu', () {
    expect(
      MoneyCommand.parse('Tháng này tiêu bao nhiêu rồi?')!.action,
      'summary',
    );
    expect(
      MoneyCommand.parse('Còn bao nhiêu tiền trong ví?')!.action,
      'accounts',
    );
    expect(MoneyCommand.parse('/moneyflow nội dung riêng')!.action, 'home');
    expect(MoneyCommand.parse('Z ơi mở nhạc'), isNull);
    expect(MoneyCommand.parse('nhắc uống 2 ly nước'), isNull);
    expect(MoneyCommand.parse('chuyển 500k')!.action, 'home');
    expect(MoneyCommand.parse('/moneyflow chi năm nghìn')!.amount, isNull);
  });
  test('Nhắc nợ cuối tháng bỏ qua ngày không tồn tại', () {
    expect(MoneyCommand.parse('Nhắc anh trả thẻ ngày 20')!.day, 20);
    expect(nextDue(DateTime(2026, 2, 1), 31), DateTime.utc(2026, 3, 31, 9));
  });
}
