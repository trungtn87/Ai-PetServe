/** Chữ không dấu, chữ thường, để tìm và nhận câu gõ có dấu hay không dấu như nhau. */
export function fold(text: string): string {
  return text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase();
}

const AMOUNT = String.raw`\d[\d.,]*\s*(?:k|nghin|ngan|trieu|tr|ty|dong|vnd|d)`;
const MONEY = new RegExp(String.raw`\b(?:chi|tieu|mua|tra|nop|thu|nhan|luong|thuong|no|vay|chuyen khoan|so du|tiet kiem)\b.*\b${AMOUNT}\b`);
const HEALTH = /\b(?:nhip tim|huyet ap|duong huyet|can nang|nang|calo|ngu|di bo|dap xe)\b.*\d|\b\d[\d.,]*\s*(?:buoc|calo|kcal|bpm|mmhg)\b|\b(?:nhip tim|huyet ap|duong huyet|buoc chan|giac ngu|ngu it|ngu nhieu)\b/;
const MONEY_TOPIC = /\b(?:thu chi|chi tieu|so du|moneyflow|tieu bao nhieu|chi bao nhieu)\b/;
const HEALTH_TOPIC = /\b(?:suc khoe|nhip tim|huyet ap|duong huyet|can nang|buoc chan|giac ngu|calo|may buoc|bao nhieu buoc|ngu may|ngu bao nhieu|ngu duoc)\b/;

/** Lý do một câu không thuộc bộ nhớ chung: số tiền và số đo sức khỏe ở lại phần riêng của chúng. */
export function refusal(text: string): string | undefined {
  const t = fold(text);
  if (MONEY.test(t)) return 'Khoản tiền thuộc MoneyFlow nên không đưa vào Điều Z nhớ.';
  if (HEALTH.test(t)) return 'Số đo sức khỏe ở phần Sức khỏe nên không đưa vào Điều Z nhớ.';
  return undefined;
}

const LABEL = '(?:mat khau|mat ma|passcode|password|passwd|pass|mk|otp|ma (?:pin|mo|cua|khoa|bao ve|bao mat|xac nhan|xac minh|dang nhap|ghep|so)|pin (?:the|dien thoai|sim)|wifi|cccd|cmnd|can cuoc|ho chieu|stk|so tai khoan|so the|token|api key|khoa api|secret|dang nhap|ultraviewer)';
const LONG_NUMBER = /\d(?:[ .-]?\d){5,}/;
const SECRET_HINT = new RegExp(`\\b${LABEL}\\b`);
const SECRET_VALUE = new RegExp(`\\b${LABEL}\\b.{0,40}?\\d`);

/** Câu nói tới mật khẩu, giấy tờ, số thẻ hoặc có dãy số dài: Z không tự nhớ gì từ câu đó. */
export function hintsSecret(text: string): boolean {
  return LONG_NUMBER.test(text) || SECRET_HINT.test(fold(text));
}

/** Câu có vẻ mang cả giá trị bí mật mà bộ lọc che không nhận ra. */
export function carriesSecret(text: string): boolean {
  return LONG_NUMBER.test(text) || SECRET_VALUE.test(fold(text));
}

/** Câu có chuyện thu chi của người dùng: không gửi cho AI. */
export function isMoneyTalk(text: string): boolean {
  const t = fold(text);
  return MONEY.test(t) || MONEY_TOPIC.test(t);
}

/** Câu hỏi về thu chi hay sức khỏe thì không kèm bộ nhớ chung. */
export function isPrivateTopic(query: string): boolean {
  const t = fold(query);
  return MONEY_TOPIC.test(t) || HEALTH_TOPIC.test(t) || refusal(query) !== undefined;
}
