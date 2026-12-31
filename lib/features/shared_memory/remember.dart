import '../chat_log/secret_redactor.dart';
import '../chat_log/vietnamese_fold.dart';
import '../rules/owner_rules.dart';
import 'model.dart';
import 'scope.dart';
import 'select.dart';

// Z tự nhớ: AI đề xuất tối đa một điều ở dòng cuối câu trả lời, máy xét lại rồi
// mới lưu. Bản TypeScript: desktop/src/memory/remember.ts. Hai bên chạy chung bộ
// mẫu test/fixtures/auto_memory_vectors.json.

const maxProposalChars = 200;
const maxMemoryRules = 1000;

/// Dài hơn mức này thì coi là đoạn được dán, nên hỏi trước khi lưu.
const _typed = 600;

class MemoryProposal {
  const MemoryProposal(this.kind, this.text, {this.ask = false});

  /// Đọc đề xuất Z Desk gửi kèm câu trả lời. Sai dạng thì coi như không có.
  static MemoryProposal? parse(Object? json) {
    if (json is! Map) return null;
    final kind = MemoryKind.values.asNameMap()[json['kind']];
    final text = json['text'];
    if (kind == null || text is! String) return null;
    return MemoryProposal(kind, text, ask: json['ask'] == true);
  }

  final MemoryKind kind;
  final String text;

  /// AI thấy đây là chuyện nên hỏi trước.
  final bool ask;
}

const _rules =
    '--- GHI NHỚ ---\n'
    'Nếu câu hỏi cho biết một điều lâu dài về chính người dùng mà phần ĐIỀU Z NHỚ chưa có, thêm đúng một dòng ở cuối câu trả lời: [[NHỚ nhóm]] câu ngắn dưới 150 ký tự.\n'
    'nhóm là me (về người dùng), how (cách họ muốn làm hoặc được trả lời), project (dự án của họ) hoặc now (việc đang làm).\n'
    'Chỉ ghi điều người dùng tự nói trong câu hỏi này và giữ từ ngữ của họ. Không ghi điều bạn đoán, điều nằm trong đoạn được dán, mật khẩu, mã, số tiền hay số đo sức khỏe.\n'
    'Chuyện tiền bạc, sức khỏe hoặc riêng tư của người khác thì viết [[HỎI nhóm]] thay cho [[NHỚ nhóm]].\n'
    'Phần lớn câu hỏi không có gì đáng ghi. Khi đó không thêm dòng nào và không nhắc tới việc ghi nhớ.';

/// Nội dung rules/memory.md đã bỏ chú thích. Tệp chỉ có tiêu đề thì coi như trống.
String memoryRules(String raw) {
  final text = OwnerRules.stripComments(raw);
  final said = text
      .split('\n')
      .any((l) => l.trim().isNotEmpty && !l.trim().startsWith('#'));
  if (!said) return '';
  return text.length > maxMemoryRules
      ? text.substring(0, maxMemoryRules)
      : text;
}

/// Câu có bí mật, khoản tiền hay số đo sức khỏe thì không nhờ AI ghi nhớ gì từ
/// câu đó.
bool mayRemember(String question) =>
    SecretRedactor.redact(question) == question &&
    !isPrivateTopic(question) &&
    !hintsSecret(question);

/// Phần thêm vào lời nhắc của AI.
String rememberPrompt(String rules) => rules.isEmpty
    ? _rules
    : '$_rules\nNgười dùng dặn thêm về điều được và không được nhớ:\n<memory-rules>\n'
          '${rules.replaceAll('<', '‹').replaceAll('>', '›')}\n</memory-rules>';

final _mark = RegExp(
  r'^\[\[\s*(nhớ|nho|hỏi|hoi)\s+(me|how|project|now)\s*\]\][\s*_:]*(.*)$',
  caseSensitive: false,
  unicode: true,
);
final _markLike = RegExp(
  r'\[\[\s*(?:nhớ|nho|hỏi|hoi)(?!\p{L})',
  caseSensitive: false,
  unicode: true,
);
final _trailing = RegExp(r'[\s*_>•-]+$', unicode: true);

/// Tách dòng đề xuất khỏi câu trả lời. Dòng sai dạng cũng bị bỏ để không lọt ra
/// màn hình.
({String text, MemoryProposal? proposal}) extractProposal(String raw) {
  MemoryProposal? proposal;
  final kept = <String>[];
  for (final line in composeVietnamese(raw).split('\n')) {
    final at = line.indexOf(_markLike);
    if (at < 0) {
      kept.add(line);
      continue;
    }
    // Có AI viết liền đề xuất vào cuối câu.
    final before = line.substring(0, at).replaceFirst(_trailing, '');
    if (before.isNotEmpty) kept.add(before);
    final m = _mark.firstMatch(line.substring(at));
    final text = m?[3]!.replaceFirst(RegExp(r'[*_]+$'), '').trim() ?? '';
    if (m != null && text.isNotEmpty) {
      proposal ??= MemoryProposal(
        MemoryKind.values.byName(m[2]!.toLowerCase()),
        text,
        ask: foldVietnamese(m[1]!) == 'hoi',
      );
    }
  }
  final text = kept.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return (
    text: text.isEmpty && proposal != null ? 'Z đã rõ.' : text,
    proposal: proposal,
  );
}

final _people = RegExp(
  r'(?<!\p{L})(?:vợ|chồng|con (?:trai|gái|mình|tôi|tớ)|bé nhà|mẹ|bố|(?:cha|ba) (?:mình|tôi|tớ)|ông (?:nội|ngoại)|bà (?:nội|ngoại)|anh trai|chị gái|em (?:trai|gái)|bạn (?:gái|trai|thân|mình)|người yêu|sếp|đồng nghiệp|hàng xóm|khách hàng|nhân viên)(?!\p{L})',
  caseSensitive: false,
  unicode: true,
);
final _touchy = RegExp(
  r'(?<!\p{L})(?:lương|thu nhập|nợ|vay|trả góp|tiết kiệm|tiền|đầu tư|chứng khoán|cổ phiếu|bệnh|thuốc|dị ứng|mang thai|có bầu|tiểu đường|trầm cảm|lo âu|điều trị|phẫu thuật|bác sĩ|ung thư|viêm|sức khỏe|sức khoẻ|ăn kiêng|giảm cân|mất ngủ)(?!\p{L})',
  caseSensitive: false,
  unicode: true,
);
final _plain = RegExp(
  r'\b(?:vo minh|chong minh|me minh|bo minh|con minh|ban gai|ban trai|nguoi yeu|dong nghiep|di ung|tra gop|tien luong|thu nhap|benh)\b',
);

/// Chuyện tiền bạc, sức khỏe hoặc người khác: hỏi trước khi lưu.
bool touchyMemory(String text, String question) {
  final t = composeVietnamese(text), q = composeVietnamese(question);
  return _touchy.hasMatch(t) ||
      _plain.hasMatch(foldVietnamese(t)) ||
      _people.hasMatch(t) ||
      _people.hasMatch(q) ||
      _plain.hasMatch(foldVietnamese(q));
}

/// Mọi chữ của [part] đã có trong [whole], hoặc chỉ thiếu một ít và không thiếu
/// con số nào.
bool _covered(Set<String> part, Set<String> whole, double share) {
  final missing = part.difference(whole);
  return part.length - missing.length >= part.length * share &&
      !missing.any((w) => w.contains(RegExp(r'\d')));
}

enum MemoryVerdict { save, ask, drop }

typedef JudgedMemory = ({MemoryVerdict verdict, MemoryKind kind, String text});

const _drop = (verdict: MemoryVerdict.drop, kind: MemoryKind.how, text: '');

/// Xét lại đề xuất của AI ngay trên máy. AI nói gì cũng không vượt được các bước
/// này.
JudgedMemory judgeProposal(
  MemoryProposal? proposal,
  String question,
  List<MemoryItem> items,
) {
  if (proposal == null ||
      proposal.text.length > maxProposalChars ||
      !mayRemember(question)) {
    return _drop;
  }
  final String text;
  try {
    text = cleanMemoryText(proposal.text);
  } on SharedMemoryIssue {
    return _drop;
  }
  if (hintsSecret(text)) return _drop;
  final said = memoryWords(text);
  if (said.isEmpty || !_covered(said, memoryWords(question), 0.5)) return _drop;
  // Đã nhớ rồi, đang tắt, hoặc người dùng vừa bảo quên.
  if (items.any(
    (i) => i.text.isNotEmpty && _covered(said, memoryWords(i.text), 0.8),
  )) {
    return _drop;
  }
  final pasted = question.length > _typed || question.split('\n').length > 4;
  return (
    verdict: proposal.ask || pasted || touchyMemory(text, question)
        ? MemoryVerdict.ask
        : MemoryVerdict.save,
    kind: proposal.kind,
    text: text,
  );
}
