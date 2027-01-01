// Only these local navigation targets can arrive from a Z task card.
enum MoneyPage {
  debts('/debts'),
  recurring('/planning/recurring'),
  reminders('/settings?reminders=1');

  const MoneyPage(this.path);
  final String path;
}

// Parsed locally before chat persistence, desktop forwarding or AI requests.
class MoneyCommand {
  const MoneyCommand(
    this.action, {
    this.amount,
    this.note = '',
    this.category,
    this.day,
  });
  final String action;
  final int? amount, day;
  final String note;
  final String? category;

  // Speech services may write 35.000 without a unit. Only an amount which ends
  // the phrase counts, never a quantity such as "2.000 viên" or a year.
  static final _bare = RegExp(
    r'(?:^| )(?:\d{1,3}(?:\.\d{3})+|(?<!năm )[1-9]\d*000)'
    r'(?=$|[?!,]| (?:hôm|sáng|trưa|chiều|tối|ngày|tiền)(?: |$))',
  );
  static bool bareAmount(String line) => _bare.hasMatch(line);

  static final _asking = RegExp(
    r'(?:^| )(?:nên|nào|gì|sao|đâu|ai|mấy|bao nhiêu|bao lâu|gợi ý|tư vấn|so sánh|cách)(?= |$|[?!.,])|không$|\?$',
  );
  static final _own = RegExp(
    r'moneyflow|tài chính|thu chi|sổ chi|chi tiêu|số dư|trong ví|công nợ|tiền mặt|ngân sách tháng|sao lưu|'
    r'(?:^| )(?:trả|còn|đang|mắc) (?:nợ|thẻ)|(?:^| )(?:cho|đi|khoản) vay|cho .+ vay|(?:^| )mượn |chuyển khoản|'
    r'(?:^| )(?:(?<!mục )tiêu|chi(?! phí| tiết))(?= |$|[?!.,])|^(?:thu|ghi) |'
    r'nhận lương|lương (?:tháng|của|mình|tôi|anh|em)|thu nhập (?:tháng|của|mình|tôi|anh|em)|'
    r'còn (?:lại )?(?:bao nhiêu |ít |nhiều )?tiền|tiền (?:của )?(?:mình|tôi|anh|em)(?= |$|[?!.,])|'
    r'(?:^| )(?:đã|vừa|mới) (?:mua|trả|nộp|đổ|ăn|uống|nhận)|'
    r'(?:^| )(?:mình|tôi|anh|em) (?:đã |còn |có )?(?:tiết kiệm|để dành|góp)|tiết kiệm (?:được|của|tháng)',
  );
  static final _spent = RegExp(
    r'(?:^| )hết \d|hôm (?:nay|qua)|(?:sáng|trưa|chiều|tối) (?:nay|qua)|(?:tuần|tháng) (?:này|trước)',
  );
  static final _price = RegExp(
    r'\d *(?:đồng|vnd|₫|đ|nghìn|ngàn|triệu|tr|k)(?=$|[ ?!.,])',
  );

  static const _sum =
      r' \d+(?:[.,]\d+)* ?(?:triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)'
      r'(?: (?:hôm (?:nay|qua)|(?:sáng|trưa|chiều|tối) (?:nay|qua)))?$';
  // "Cà phê 30k", "tiền điện 500k": chỉ có tên khoản và số tiền. Chữ có thể là
  // vay mượn, giá cả, lời nhắc hay câu hỏi thì vẫn mở trang chính để tự chọn.
  static final _bought = RegExp(
    r'^(?!.*(?<!\p{L})(?:giá|vàng|lãi|vay|nợ|mượn|chuyển|còn|dư|được|thưởng|bán|thu|lương|gửi|nhận|rút|nạp|trả|cho|góp|ngân|tiết|đầu|khoảng|tầm|dưới|trên|hơn|nhắc|nhớ|quên|gọi|hẹn|lịch|hạn|đóng|đón|họp|mục|nên|không|thì|là|xem|báo|mở|ghi|số)(?!\p{L}))'
    r'\p{L}[\p{L} ]{1,30}'
    '$_sum',
    unicode: true,
  );
  static final _earned = RegExp(
    '^(?:tiền )?(?:lương|thưởng)(?: (?:tháng này|tháng trước|tháng|tết))?$_sum',
  );

  // "Nên mua xe máy nào tầm 40 triệu" asks for advice. It names a price, but
  // it is not a record of the owner's money.
  static bool general(String input) {
    final line = input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return _asking.hasMatch(line) &&
        !_own.hasMatch(line) &&
        (!_spent.hasMatch(line) ||
            !_price.hasMatch(line) && !bareAmount(line));
  }

  static MoneyCommand? parse(String input) {
    final text = input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final explicit = RegExp(r'^/?(?:moneyflow|tài chính)(?:\s|$|:)')
        .hasMatch(text);
    final line = text.replaceFirst(
      RegExp(r'^/?(?:moneyflow|tài chính)[: ]*'),
      '',
    );
    final finance =
        explicit ||
        RegExp(r'moneyflow|tài chính|thu chi|sổ chi tiêu').hasMatch(line);
    final backup = RegExp('sao lưu|backup').hasMatch(line);
    if (finance ||
        backup && RegExp('lần cuối|gần nhất|tự động').hasMatch(line) ||
        line == 'lấy lại dữ liệu hôm qua') {
      if (RegExp('khôi phục|lấy lại|phục hồi').hasMatch(line)) {
        return MoneyCommand(
          line.contains('hôm qua') ? 'z-yesterday' : 'z-restore',
        );
      }
      if (backup && line.contains('tự động')) {
        if (line.contains('tắt')) return const MoneyCommand('z-off');
        if (line.contains('bật')) return const MoneyCommand('z-on');
      }
      if (line.contains('kiểm tra') ||
          backup &&
              RegExp('lần cuối|gần nhất|khi nào|trạng thái').hasMatch(line)) {
        return const MoneyCommand('z-status');
      }
      if (backup) return const MoneyCommand('z-save');
    }
    if (line == 'income' || line == 'expense') return MoneyCommand(line);
    if (!explicit && general(line)) return null;
    if (line.contains('nhắc') && RegExp('trả thẻ|trả nợ').hasMatch(line)) {
      final match = RegExp(r'ngày (\d{1,2})(?:$|[ ?.])').firstMatch(line);
      final day = int.tryParse(match?.group(1) ?? '');
      return day != null && day >= 1 && day <= 31
          ? MoneyCommand('reminder', day: day)
          : const MoneyCommand('debts');
    }
    if (line.contains('ngân sách')) return const MoneyCommand('budget');
    if (line.contains('tiết kiệm')) return const MoneyCommand('saving');
    if (line.contains('định kỳ') &&
        (explicit || RegExp('thu |chi |tiền|giao dịch').hasMatch(line))) {
      return const MoneyCommand('recurring');
    }
    if (RegExp('số dư|còn bao nhiêu tiền|trong ví').hasMatch(line)) {
      return const MoneyCommand('accounts');
    }
    if (RegExp('phân tích|bao nhiêu|tổng hợp|báo cáo').hasMatch(line) &&
        (explicit ||
            RegExp('tiêu|chi|thu nhập|tài chính|tiền').hasMatch(line))) {
      return const MoneyCommand('summary');
    }
    final action = RegExp(r'cho .+ vay|cho vay').hasMatch(line)
        ? 'lend'
        : RegExp(r'nhận lương|thu nhập|^thu |được trả').hasMatch(line)
        ? 'income'
        : RegExp(r'(?:^| )(?:chi |mua |ăn |uống |trả tiền|đổ xăng|tiêu )')
                  .hasMatch(line) ||
              RegExp(r'(?:^| )hết \d').hasMatch(line) &&
                  !RegExp('trả nợ|trả thẻ|chuyển khoản|vay|mượn')
                      .hasMatch(line) ||
              _bought.hasMatch(line)
        ? 'expense'
        : _earned.hasMatch(line)
        ? 'income'
        : null;
    final amounts = RegExp(
      r'(?:^| )(\d+(?:[.,]\d+)*)(?: *(triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫))?(?=$|[ ?!])',
    ).allMatches(line);
    final currency = RegExp(
      r'\d *(?:đồng|vnd|₫|đ|nghìn|ngàn|triệu|tr|k)(?:$|[ ?!.,])',
    ).hasMatch(line);
    if (action != null &&
        (explicit ||
            currency ||
            bareAmount(line) ||
            line.startsWith('chi ') ||
            line.startsWith('thu ') ||
            action != 'expense')) {
      if (amounts.isEmpty) {
        return MoneyCommand(action, note: input.trim());
      }
      final first = amounts.first;
      final scale = switch (first[2]) {
        'triệu' || 'tr' => 1000000,
        'k' || 'nghìn' || 'ngàn' => 1000,
        _ => 1,
      };
      final raw = first[1]!;
      final digits = scale == 1 && RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(raw)
          ? raw.replaceAll('.', '')
          : raw;
      final parts = digits.split(RegExp('[.,]'));
      final precision = scale.toString().length - 1;
      final valid =
          amounts.length == 1 &&
          parts.length <= 2 &&
          (parts.length == 1 || parts.last.length <= precision);
      final amount = valid
          ? int.tryParse(
              parts.first +
                  (parts.length == 1 ? '' : parts.last).padRight(
                    precision,
                    '0',
                  ),
            )
          : null;
      return MoneyCommand(
        action,
        amount: amount,
        note: input.trim(),
        category: line.contains('lương')
            ? 'Lương'
            : RegExp('ăn |uống ').hasMatch(line)
            ? 'Ăn uống'
            : null,
      );
    }
    if (explicit ||
        currency ||
        RegExp(
          'moneyflow|tài chính|thu chi|công nợ|chi tiêu|tiền mặt|trả nợ|tiền lương',
        ).hasMatch(line)) {
      return const MoneyCommand('home');
    }
    return null;
  }
}
