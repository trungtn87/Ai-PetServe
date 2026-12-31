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

/** Câu hỏi về thu chi hay sức khỏe thì không kèm bộ nhớ chung. */
export function isPrivateTopic(query: string): boolean {
  const t = fold(query);
  return MONEY_TOPIC.test(t) || HEALTH_TOPIC.test(t) || refusal(query) !== undefined;
}
