# Z chia việc ba ngả

**31/12/2026 · 2.53.0+4097, Z Desk 0.9.0 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Mở khóa AI trên PC](../../desktop/TRO-LY.md#mở-khóa-ai-trên-pc) · [Điều Z nhớ](BO-NHO-CHUNG.md)

Z xét từng câu trong Chat, Z nổi và giọng nói theo thứ tự dưới, dừng ở ngả đầu tiên hợp. Dưới mỗi câu trả lời ghi rõ ngả đã dùng.

| Ngả | Khi nào | AI nhận gì |
|---|---|---|
| **Tại máy** | Lệnh Z tự làm được, thu chi, ghi chú riêng | Không có gì |
| **AI trên PC** | Câu cần AI, Z Desk đã ghép đang bật và AI trên đó đã mở khóa | Câu hỏi, tối đa 10 tin gần nhất, tối đa 2.000 ký tự Điều Z nhớ |
| **AI trên điện thoại** | Câu cần AI mà PC tắt, chưa ghép, đang bận hoặc còn khóa AI | Như trên, cộng lời dặn và quy tắc trong Cấu hình AI |

Đợt này thay quyết định “không tự gọi AI” ngày 28/12 ở phần Chat và giọng nói. MoneyFlow, báo thức và việc có công cụ trên PC vẫn không gọi AI.

## Khi sử dụng

- **Câu cần AI** gồm câu hỏi thường, dịch, viết, tóm tắt, giải thích, và đoạn chữ dài có xuống dòng. Trong lúc chờ có nút **Dừng**, bấm thì câu trở lại ô nhập.
- **AI không tự làm việc nào.** Z không gửi công cụ nào cho AI và bỏ câu trả lời nếu AI đòi gọi công cụ. AI không đặt lịch, ghi tiền, mở nhạc hay tắt máy được. Từ 2.56.0, gặp câu lệnh Z chưa hiểu thì AI được viết lại thành một câu lệnh mẫu hoặc hỏi lại. Z hiện thẻ **Mình hiểu là…** và chỉ chạy khi bạn bấm **Làm**. Xem [Z hỏi lại khi chưa hiểu câu](Z-HOI-LAI.md).
- **PC đã nhận câu hỏi mà không trả lời** thì Z không tự hỏi AI khác. Câu trở lại ô nhập, có nút **Hỏi AI trên điện thoại**.
- **Mất mạng hoặc lỗi** thì Z nói lý do, giữ nguyên câu trong ô nhập, không lưu gì vào Chat.
- **Giọng nói.** Z đọc câu ngắn. Câu dài đọc phần đầu, phần còn lại xem trong Chat. Quá 25 giây thì Z ngừng chờ bằng giọng, câu trả lời vẫn hiện trong Chat.
- **Dùng N điều Z nhớ** dưới câu trả lời mở đúng những điều đã gửi kèm. Chat chỉ lưu mã của chúng, nên điều đã quên không còn chữ ở đây.
- **Hỏi mua đồ có kèm giá**, ví dụ “Nên mua xe máy nào tầm 40 triệu”, là câu cho AI, không phải khoản chi. Khoản tiền thật của bạn vẫn ở lại máy, kể cả khi nằm trong đoạn nhờ dịch hay tóm tắt.
- **Phiên dịch liên tục** vẫn tắt. Dịch từng câu thì được.

## Câu hỏi sức khỏe

Theo quyết định 26/12 và “Bỏ công tắc” 27/12: Z gửi số tổng cho Gemini, Gemini lỗi thì Claude. Câu này không qua PC, không kèm Điều Z nhớ và tin chat thường. Không có mạng hoặc AI lỗi thì Z hiện số ngay tại máy. Tin sức khỏe trong Chat chỉ lưu trên điện thoại, dưới câu trả lời có dòng **Đã gửi** để xem lại.

## Phí và hạn mức

- **AI trên PC** dùng lượt của tài khoản Google hoặc ChatGPT đã đăng nhập trong CLI, không dùng khóa API.
- **Gemini** dùng khóa trong Cài đặt → Cấu hình AI. Khóa ở gói miễn phí thì tính vào lượt miễn phí, khóa có bật thanh toán thì tính theo giá của Google.
- **Claude** chỉ được hỏi khi Gemini lỗi, đã bật **Dùng Claude khi Gemini lỗi** và có khóa Claude. Mặc định tối đa 30 lượt mỗi ngày. Công tắc này mặc định tắt.
- Z không tự hỏi AI khi bạn chưa gửi câu nào.
- Từ 2.54.0, mỗi câu trong Chat và giọng nói kèm thêm khoảng 200 đến 300 token hướng dẫn ghi nhớ và lời dặn trong `rules/memory.md`. Không thêm lượt gọi nào. Xem [Bộ nhớ chung · Đợt 2](BO-NHO-CHUNG-2.md).
- Từ 2.56.0, mỗi câu kèm thêm khoảng 600 token bảng việc Z làm được, trừ câu sức khỏe và câu nhờ dịch, viết. Câu lạ vẫn một lượt gọi, trả lời câu hỏi lại thêm một lượt.
- **Ước tính một câu** với khoảng 3.500 token gửi đi, gồm 1.000 token Điều Z nhớ, và 1.000 token nhận về: Gemini 3.6 Flash trả phí khoảng 0,013 USD theo giá từ 1/1/2027, Claude Haiku 5.5 khoảng 0,001 USD. Theo bảng giá của [Google](https://ai.google.dev/gemini-api/docs/pricing) và [Anthropic](https://platform.claude.com/docs/en/about-claude/pricing).

## Kỹ thuật

- Điện thoại: [`ai_routes.dart`](../../lib/features/ai_brain/ai_routes.dart) chọn ngả, [`chat_question.dart`](../../lib/features/ai_brain/chat_question.dart) dùng chung cho Chat và giọng nói, [`desk_chat.dart`](../../lib/features/remote_desktop/desk_chat.dart) hỏi PC. Cột `model_used` lưu `petserve.local`, `petserve.pc` hoặc tên mô hình.
- PC: [`chat.ts`](../../desktop/src/assistants/chat.ts) thêm bốn lệnh ký `chat.ready`, `chat.ask`, `chat.get`, `chat.cancel`. Câu hỏi và trả lời chỉ nằm trong RAM của Z Desk, giữ tối đa 10 phút.
- Điện thoại chờ PC báo sẵn sàng tối đa 3 giây. Gửi lại dùng cùng một mã nên PC không chạy AI hai lần. Chờ câu trả lời tối đa 150 giây.
- Z Desk bản cũ không có các lệnh này, điện thoại dùng ngả thứ ba.
- Không thêm quyền Android, thư viện hay thay đổi cấu trúc kho lưu.

## Nghiệm thu

Kiểm tra tự động dùng máy chủ giả, không dùng khóa thật. Các dòng dưới chờ thử trên điện thoại và PC thật.

- [ ] PC bật và đã mở khóa AI: hỏi “Thủ đô nước Pháp ở đâu?”, dưới câu trả lời ghi **AI trên PC**.
- [ ] Tắt Z Desk rồi hỏi lại: ghi **AI trên điện thoại**.
- [ ] “Chi 50k ăn sáng” và một câu ghi chú riêng không hỏi AI.
- [ ] Hỏi số bước chân: có dòng **Đã gửi** kèm đúng số tổng.
- [ ] Bật chế độ máy bay rồi hỏi: Z báo mất mạng, câu còn nguyên trong ô nhập.
- [ ] Hỏi bằng giọng nói: Z đọc câu ngắn, câu dài có phần còn lại trong Chat.
- [ ] “Đếm ngược 2 phút” khi mất mạng vẫn chạy.

**Quay lại:** hoàn nguyên PR rồi dựng bản có số cao hơn. Lịch sử chat giữ nguyên, chỉ mất dòng ghi ngả.
