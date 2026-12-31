# Bộ nhớ chung của Z · Đợt 2

**01/01/2027 · 2.54.0+4098, Z Desk 0.10.0 · PR nháp, chờ thử máy và duyệt**

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Đợt 1](BO-NHO-CHUNG.md) · [Chia việc ba ngả](BA-NGA.md) · [Z Desk](../../desktop/README.md#trò-chuyện)

Z tự lưu điều đáng nhớ khi trò chuyện, và chuyện đang nói ở máy này nói tiếp được ở máy kia. Cần cập nhật cả app và Z Desk.

## Z tự nhớ

- **Lưu và báo.** Khi trả lời, AI được đề xuất tối đa một điều ngay trong câu trả lời đó. Z xét lại trên máy, lưu rồi báo dưới câu trả lời: **Đã nhớ: … · Hoàn tác**. Nói bằng giọng thì Z nói thêm “Z đã nhớ thêm một điều”, nút Hoàn tác nằm trong Chat.
- **Hỏi trước.** Chuyện tiền bạc, sức khỏe, chuyện của người khác và nội dung bạn dán vào thì Z hỏi **Z nhớ điều này nhé?** với hai nút **Nhớ** và **Thôi**. Không bấm thì Z không lưu. Khi nói bằng giọng, các điều này bị bỏ qua.
- **Không bao giờ tự nhớ.** Mật khẩu, mã, khóa, số thẻ, số giấy tờ, số tài khoản, khoản tiền, số đo sức khỏe. Câu hỏi có những thứ này thì AI còn không được nhờ đề xuất.
- **Không tự nhớ lại.** Điều vừa Hoàn tác hoặc Quên thì trong 7 ngày Z không tự lưu lại. Muốn lưu, gõ `Nhớ giúp mình: …`.
- **Dặn Z được nhớ gì.** Sửa `rules/memory.md` trong thư mục PetServe Z trên Google Drive, mỗi điều một dòng, tổng dưới 1.000 ký tự. Ví dụ `- Không nhớ chuyện công ty`. Tệp đã có sẵn từ trước còn ghi “hiện Z chưa đọc”, bạn xóa dòng đó được. Điện thoại tải lại trong khoảng 30 phút khi mở app.

## Tiếp chuyện

- **Từ điện thoại sang PC.** Trong Chat, bấm ba chấm → **Tiếp chuyện trên PC**. Trên PC, mở trang **Trò chuyện** và bấm **Tiếp tục**.
- **Từ PC sang điện thoại.** Trong trang **Trò chuyện**, bấm **Tiếp chuyện trên điện thoại**. Trên điện thoại, mở Chat và bấm **Tiếp tục**.
- **Phần được chuyển.** Tối đa 3 lượt hỏi AI gần nhất trong 12 giờ, tối đa 1.500 ký tự. Tin sức khỏe, chuyện tiền bạc, câu có mật khẩu và lệnh Z tự làm trên máy không đi theo.
- **Khi máy kia tắt.** Chuyện chờ trên Google Drive tối đa 12 giờ rồi tự xóa khỏi tệp. Lịch sử phiên bản của Drive có thể còn giữ khoảng 30 ngày.
- **Trang Trò chuyện** là trang mới của Z Desk để hỏi AI trên PC, vì trước đây trên PC chưa có chỗ nói chuyện với Z. Cần bật nhận lệnh, bật Trợ lý và mở khóa AI ở trang Việc. Nội dung chỉ nằm trong bộ nhớ tạm 12 giờ, mất khi tắt nhận lệnh. Câu có chuyện tiền bạc hoặc mật khẩu thì Z không gửi cho AI.

## Phí AI và phần gửi đi

- Không thêm lượt gọi AI nào. Mỗi câu hỏi dài thêm khoảng 200 đến 300 token hướng dẫn ghi nhớ (ước tính), cộng phần bạn viết trong `rules/memory.md`. Khi có điều đáng nhớ, câu trả lời dài thêm một dòng.
- Chuyển chuyện giữa hai máy không gọi AI. Sau khi bấm **Tiếp tục**, các lượt đó đi kèm câu hỏi sau như tin chat thường.
- AI nhận thêm hai thứ: lời dặn trong `rules/memory.md`, và câu bạn gõ ở trang Trò chuyện trên PC. Câu hỏi sức khỏe trong Chat không có phần ghi nhớ.
- Không thêm quyền Android, thư viện hay dịch vụ.

## Kỹ thuật

- Đề xuất là một dòng cuối câu trả lời, `[[NHỚ nhóm]] …` hoặc `[[HỎI nhóm]] …`. Máy tách dòng này trước khi hiện chữ, dòng sai dạng cũng bị bỏ.
- Phần xét lại nằm ở [điện thoại](../../lib/features/shared_memory/remember.dart) và [PC](../../desktop/src/memory/remember.ts), chạy chung [bộ bài thử](../../test/fixtures/auto_memory_vectors.json). Ít nhất nửa số chữ của điều được lưu phải có trong câu bạn vừa nói, và không được có con số mới.
- Câu hỏi từ điện thoại do AI trên PC trả lời: PC gửi đề xuất về, điện thoại tự xét và lưu.
- Lịch sử chat chỉ giữ mã của điều đã nhớ.
- Chuyện chuyển đi nằm trong kho Điều Z nhớ và đi cùng đường đồng bộ của Đợt 1: thêm bước `talk` trong `memory.sync` và mục `talk` trong hai tệp Drive. Bản cũ bỏ qua phần này.

## Nghiệm thu

Đã đạt với dữ liệu giả trên máy ảo Linux. Các dòng dưới chờ thử trên điện thoại và PC thật.

- [ ] **T1.** Nói một điều về mình, ví dụ “Từ giờ gọi mình là …”. Dưới câu trả lời có “Đã nhớ”, mở Z Desk thấy đúng điều đó.
- [ ] **T2.** Bấm **Hoàn tác**. Điều đó mất ở cả hai máy, hỏi lại câu cũ Z không tự lưu nữa.
- [ ] **T3.** Hỏi một câu có chuyện sức khỏe hoặc người nhà. Z hỏi trước, bấm **Thôi** thì không lưu.
- [ ] **T4.** Gõ một mật khẩu giả trong câu hỏi. Z không nhớ gì từ câu đó.
- [ ] **T5.** Chuyển chuyện từ điện thoại sang PC, bấm **Tiếp tục**, hỏi tiếp và AI hiểu chuyện trước.
- [ ] **T6.** Làm ngược lại, từ PC sang điện thoại.
- [ ] **T7.** Thêm một dòng vào `rules/memory.md`, chờ app tải lại, Z làm theo.

**Bài thử tự động:** 20 cuộc chat mẫu cài bí mật giả chạy qua cả ba ngả, không chuỗi nào vào kho, tệp Drive hay phần tiếp chuyện.

**Chưa kiểm chứng:** AI thật có đề xuất đúng lúc và đúng ý hay không, vì mọi bài thử dùng AI giả. Bộ lọc nhận theo cách viết, nên một bí mật viết khác hẳn các mẫu vẫn có thể lọt. Trang Trò chuyện mới chạy qua trình duyệt giả, chưa xem trên Windows. Đường Drive còn phụ thuộc phần chưa kiểm chứng của [Đợt 1](BO-NHO-CHUNG.md#nghiệm-thu).

**Quay lại:** cài bản cũ thì các điều đã nhớ vẫn còn, chỉ mất nút Hoàn tác dưới câu trả lời và phần tiếp chuyện.
