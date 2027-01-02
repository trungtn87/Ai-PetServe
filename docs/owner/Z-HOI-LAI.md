# Z hỏi lại khi chưa hiểu câu

**01/01/2027 · 2.56.0+4100, Z Desk 0.11.0 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Chia việc ba ngả](BA-NGA.md) · [Câu nói thường ngày](CAU-NOI-THUONG-NGAY.md)

Owner muốn khỏi phải nhớ câu lệnh. Câu nào Z hiểu sẵn vẫn chạy ngay trên máy. Câu lạ thì AI đọc giúp, Z đưa ra thẻ và chờ bạn bấm.

## Khi sử dụng

| Lúc | Z làm gì |
|---|---|
| AI hiểu trọn câu | Hiện thẻ **Mình hiểu là…** với đúng việc, giờ và số lượt. Bấm **Làm** mới chạy |
| Thiếu hoặc có nhiều cách hiểu | Hỏi một câu ngắn kèm tối đa 3 nút. Gõ hoặc nói câu trả lời cũng được |
| Bấm **Làm** xong | Nhớ cách nói đó. Lần sau Z hiểu ngay mà không hỏi AI, kể cả khi đổi số hoặc tên việc |
| Mất mạng, AI lỗi hoặc AI cũng chưa hiểu | Gợi ý vài việc gần giống để bấm |
| Có chuyện tiền bạc hoặc ghi chú riêng | Không gửi AI. Z tự hỏi lại bằng mẫu trên máy |

- Nói câu khác khi thẻ đang hiện nghĩa là Z hiểu sai, nên Z bỏ thẻ và hiểu lại từ đầu.
- Khi nói chuyện bằng giọng, Z đọc “Mình hiểu là… Bạn đồng ý hay hủy?”. Nói **đồng ý** mới chạy. Khi Z đọc các lựa chọn thì nói “số một”, “số hai”.
- Xem và bỏ cách nói đã học ở **Cài đặt → Nhiều việc trong một câu → Cách nói Z đã học**. Danh sách tối đa 100 câu, chỉ nằm trên điện thoại.
- Tắt **Tách lệnh trong Mini Chat** thì phần này cũng tắt.

## Dán link YouTube

Từ bản AI chỉ viết chữ ngày 28/12, link trơn không còn được tải vì trước đó Gemini hiểu giúp. Nay máy tự nhận link, không cần AI. Cách dùng ở [Chuyển tệp và tải nhạc](DESK-TRANSFER.md#tải-nhạc). Khi phần Z Desk trong Chat đang mở, kết quả hiện ngay dưới ô nhập. Nói bằng giọng mà bản chép có link thì Z để vào ô nhập cho bạn xem rồi gửi.

Những việc khác trước đây nhờ Gemini gọi công cụ:

| Việc | Nay |
|---|---|
| Nhạc, đếm ngược nói vòng | Z tự nhận hoặc AI đọc giúp rồi chờ bấm **Làm** |
| Nhớ một điều | Dùng [Điều Z nhớ](BO-NHO-CHUNG.md) |
| Đặt báo thức | Z mở màn hình chọn giờ |
| Bật, tắt, xóa báo thức bằng câu chat | Có từ 2.57.0, xem [Sửa cho ổn định](Z-ON-DINH.md) |
| Giao việc cho AI lên Google Drive | Chưa có trong Chat |

## AI được chọn những việc nào

Đếm ngược, nhắc việc, hoãn, xong hoặc hủy nhắc, xem việc hôm nay, xem báo thức và điều khiển nhạc. AI chỉ viết lại thành một câu lệnh mẫu. Máy đọc câu đó bằng phần nhận lệnh sẵn có. Câu sai dạng, hoặc gọi việc ngoài danh sách như ghi tiền, gửi tin, điều khiển máy tính, đều bị bỏ.

Câu hỏi bình thường vẫn được trả lời bình thường. AI tự phân biệt câu hỏi với việc cần làm, nên đôi khi có thể nhầm.

## Phí

Câu lạ vẫn chỉ tốn một lượt AI như trước, vì AI trả lời và đoán việc trong cùng một lượt. Trả lời câu hỏi lại tốn thêm một lượt. Mỗi câu hỏi AI dài thêm khoảng 600 token cho bảng việc. Với Gemini 3.6 Flash trả phí, bảng giá trong [Chia việc ba ngả](BA-NGA.md#phí-và-hạn-mức), một câu lạ tốn khoảng 0,01 USD. Câu đã học không tốn gì.

## Kỹ thuật

- [`guess.dart`](../../lib/features/actions/guess.dart) giữ bảng việc và đọc ba dòng `[[VIỆC]]`, `[[CHƯA RÕ]]`, `[[CHỌN]]`. Bảng việc trên PC nằm ở [`chat.ts`](../../desktop/src/assistants/chat.ts), hai bên so với `test/fixtures/command_guide.txt`.
- Thẻ dùng chung thẻ xác nhận sẵn có, hết hạn sau 10 phút. [`phrase_book.dart`](../../lib/features/actions/phrase_book.dart) lưu cách nói, chừa chỗ cho số và tên việc. Câu có ngày cụ thể thì không học.
- [`ideas.dart`](../../lib/features/actions/ideas.dart) gợi ý trên máy.
- Z Desk 0.11.0 nhận thêm mục `commands` trong lệnh `chat.ask`. Z Desk bản cũ bỏ qua mục này, nên câu lạ hỏi qua PC chỉ được trả lời bằng chữ.
- Không thêm quyền, thư viện hay thay đổi cấu trúc kho lưu.

## Nghiệm thu trên máy thật

- [ ] “Canh cho mình 1 phút làm hai hiệp”: hiện thẻ, bấm **Làm** thì đếm. Nói lại với số khác thì chạy ngay.
- [ ] “Vụ nhập thu chi cứ 23 là nhắc nha” và “mình còn nợ ai”: không có dòng đang hỏi AI.
- [ ] “Tưới cây cứ 23 là réo nha”: Z hỏi lại hoặc hiện thẻ 23:00.
- [ ] Bật chế độ máy bay rồi nói “Canh giờ giúp 3 phút làm ba hiệp”: Z gợi ý việc gần giống.
- [ ] “Thủ đô nước Pháp ở đâu?” vẫn được trả lời thường.
- [ ] Làm lại câu “Tưới cây” khi PC đã cài Z Desk 0.11.0 và mở khóa AI: dưới câu trả lời ghi **AI trên PC**.

- [ ] Dán một link YouTube rồi gửi, PC đang mở Z Desk: bài vào **Máy tính → Chuyển tệp** rồi hiện trong Nhạc.

Kiểm tra tự động dùng AI giả, chưa thử với AI thật nên chưa biết AI đoán đúng bao nhiêu phần trăm câu lạ.

**Quay lại:** hoàn nguyên PR rồi dựng bản có số cao hơn. Các cách nói đã học không ảnh hưởng dữ liệu khác.
