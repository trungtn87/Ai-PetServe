import '../actions/plan.dart';
import '../chat_log/vietnamese_fold.dart';

/// AI trong Chat chỉ viết chữ, không chạy được lệnh nào. Câu "Đã bắt đầu đếm
/// ngược" của nó là lời nhận vơ: máy chưa làm gì, người dùng lại tưởng xong.
abstract final class ActionClaim {
  static const notDone =
      'Z chưa làm việc này vì chưa hiểu câu lệnh. Bạn thử nói “Đếm ngược 15 phút 8 lượt” hoặc “Nhắc uống nước lúc 9 giờ sáng hằng ngày”.';

  static const _things =
      r'(?:dem nguoc|dem gio|bo dem|hen gio|timer|bao thuc|nhac)(?![a-z])';
  static final _asked = RegExp('(?:^| )$_things');
  static final _question = RegExp(
    r'\?\s*$|(?:^| )(?:the nao|nhu nao|lam sao|tai sao|vi sao|sao|cach|la gi|gi|nao|khi nao|bao gio|bao nhieu|may|ai|khong|chua)(?= |$|[.,!])',
  );
  // Lời nhận nằm ở đầu câu và nói về chính Z: "Đã bắt đầu…", "Ok, mình đã đặt…",
  // "Z sẽ nhắc bạn…".
  static final _claim = RegExp(
    r'(?:^|[.!?:;\n,]\s*)(?:(?:ok|oke|vang|da|duoc|roi|xong|nhe|z|minh|toi|em)[ ,!.]+)*'
    r'(?:(?:da|dang|vua|se) )(?:(?:giup|cho) (?:ban|anh|em) )?'
    r'(?:(?:dem|nhac|bao) |(?:bat dau|khoi dong|dat|tao|hen|len|cai|thiet lap|bat|mo|phat|chay|lap|them|luu) '
    '[^.!?\\n]{0,60}?(?:$_things|\\d ?(?:gio|phut|h)(?![a-z])))',
  );

  static bool made(String question, String answer) {
    final asked = foldVietnamese(question.trim());
    return _asked.hasMatch(asked) &&
        !_question.hasMatch(asked) &&
        !Planner.forAi(question) &&
        _claim.hasMatch(foldVietnamese(answer.trim()));
  }
}
