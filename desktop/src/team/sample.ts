import { mkdir, stat, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import path from 'node:path';

/** Dự án mẫu để thử ngay. Mọi tên và số đều là giả. */
export const SAMPLE_NAME = 'Cửa hàng mẫu';
export const SAMPLE_FILES: Record<string, string> = {
  'AGENTS.md': `# Cửa hàng mẫu

Bạn là trợ lý của Cửa hàng mẫu, một cửa hàng không có thật dùng để thử.

## Việc chính

- Tổng hợp bán hàng trong thư mục so-sach.
- Soạn câu trả lời cho khách trong thư mục khach.

## Cách làm

- Trả lời ngắn bằng tiếng Việt. Thiếu số liệu thì hỏi, không tự đoán.
- Kết quả để trong thư mục ket-qua.
`,
  '.agents/rules/bo-nho.md': `---
trigger: always_on
description: Bộ nhớ riêng của dự án
---

# Bộ nhớ dự án

- Giá báo theo kg, không theo con
- Xưng "bên em" với khách sỉ
- Tuần bắt đầu từ thứ Hai
`,
  '.agents/skills/bao-cao-tuan/SKILL.md': `---
name: bao-cao-tuan
description: "Dùng khi cần báo cáo bán hàng của một tuần."
---

1. Đọc so-sach/ban-hang.csv, chỉ lấy các ngày trong tuần được hỏi.
2. Cộng số kg và tiền theo từng mặt hàng.
3. Ghi ket-qua/bao-cao-tuan-<ngày đầu tuần>.md gồm một bảng và ba dòng nhận xét.
4. Trả lời tổng tiền và mặt hàng bán chạy nhất.
`,
  '.agents/skills/tra-loi-khach/SKILL.md': `---
name: tra-loi-khach
description: "Dùng khi cần soạn câu trả lời cho khách hỏi giá hoặc góp ý."
---

1. Đọc câu hỏi trong khach/gop-y.md và giá trong so-sach/bang-gia.csv.
2. Soạn từng câu trả lời, tối đa ba câu, không hứa điều chưa có trong tài liệu.
3. Ghi vào ket-qua/tra-loi-khach.md.
`,
  'so-sach/ban-hang.csv': `ngay,mat_hang,kg,thanh_tien
2027-01-04,Mực ống,12,3120000
2027-01-04,Tôm sú,8,2960000
2027-01-05,Mực ống,9,2340000
2027-01-06,Cá thu,15,3300000
2027-01-07,Tôm sú,11,4070000
2027-01-09,Cá thu,7,1540000
2027-01-10,Mực ống,14,3640000
`,
  'so-sach/bang-gia.csv': `mat_hang,gia_kg
Mực ống,260000
Tôm sú,370000
Cá thu,220000
`,
  'khach/gop-y.md': `# Góp ý của khách (dữ liệu giả)

- Khách A: Mực ống hôm nay bao nhiêu một kg?
- Khách B: Lần trước tôm giao hơi trễ.
`,
};

export async function makeSample(base?: string) {
  const docs = path.join(homedir(), 'Documents');
  const root = base ?? ((await stat(docs).then((s) => s.isDirectory(), () => false)) ? docs : homedir());
  const folder = path.join(root, 'Z Desk', 'cua-hang-mau');
  for (const [rel, body] of Object.entries(SAMPLE_FILES)) {
    const file = path.join(folder, ...rel.split('/'));
    await mkdir(path.dirname(file), { recursive: true });
    // Chạy lại thì giữ nguyên tệp đang có.
    await writeFile(file, body, { flag: 'wx' }).catch((e) => {
      if (e?.code !== 'EEXIST') throw e;
    });
  }
  return folder;
}
