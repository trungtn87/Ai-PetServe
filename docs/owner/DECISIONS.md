# Chốt yêu cầu với Owner

[Quay lại lộ trình](../ROADMAP.md) · [Quy tắc AI](../../AGENTS.md) · [Nghiệm thu](VALIDATION.md)

Chỉ ghi quyết định về sản phẩm có thể công khai. Cấu hình thực tế, câu nói riêng, mức chi, tên thiết bị và bằng chứng có dữ liệu cá nhân ở lại cuộc trao đổi riêng hoặc trên máy. Có thể ghi “đã chốt trong phiên làm việc” kèm phạm vi và tác động đã lược thông tin riêng.

## Điều Owner đã xác định

| Mã | Quyết định | Hệ quả khi thực hiện |
|---|---|---|
| O1 | Một người dùng cá nhân | Tối ưu trên điện thoại Owner đang dùng. Không lập kế hoạch bán hàng, đăng ký tài khoản hay mở cộng đồng. |
| O2 | Tiện dụng, thiết thực và hợp cảm nhận của Owner là tiêu chí chính | Làm thử một luồng thật, so với cách cũ và để Owner chọn giữ, chỉnh hoặc bỏ. |
| O3 | Thiết kế có đường mở rộng | Mở rộng từng khả năng độc lập, tận dụng dữ liệu và thành phần có sẵn. |
| O4 | AI hỏi đủ trước khi code, làm đúng và đủ yêu cầu | Chốt điều giữ nguyên và tiêu chí của từng việc trong phạm vi duyệt chung cả giai đoạn. |
| O5 | Đợt lập lộ trình lưu kế hoạch, thiết kế, checklist và quy tắc lên GitHub | Phạm vi triển khai V1.1 được duyệt sau đó trong nhật ký bên dưới. |
| O6 | Giữ nguyên thứ tự V1.1 đến V2.0. Sau ổn định là gọi Z bằng giọng nói | Ưu tiên V1.2 ngay sau V1.1. Không tự đổi thứ tự. |
| O7 | Hỏi đủ và chờ duyệt cả giai đoạn, chỉ hỏi lại khi thay đổi phạm vi | Một lần duyệt bao phủ mọi việc đã chốt của giai đoạn. Không xin duyệt lại cho từng mục hay PR. |

## Những điều còn mở

Ước lượng, cử chỉ, cách xưng hô, quyền, dịch vụ, chi phí, dữ liệu được gửi, lịch chủ động, ngưỡng thời gian và ứng dụng kết nối đều là **đề xuất** cho đến khi được chốt. Câu dùng thử trong từng tài liệu chỉ minh họa. Hỏi sát thời điểm cần quyết định, tránh bắt Owner thiết kế cả năm ngay từ đầu.

## Phiếu chốt dùng ngay trong chat

Chép mẫu ngắn này, điền phần đã biết cho cả giai đoạn bằng ngôn ngữ đời thường. Gom các câu hỏi còn mở từ tất cả các phần trong giai đoạn. Nếu Owner đã nói rõ và duyệt đầy đủ, dẫn lại nội dung đã duyệt.

> **Giai đoạn và mục đích** — [phiên bản, danh sách mã làm và mã hoãn] giúp bạn [làm gì] khi [hoàn cảnh]. Hiện đang vướng [điểm nào].<br>
> **Sau thay đổi** — Khi bạn [thao tác], Z [kết quả nhìn thấy]. Nếu [lỗi], Z [cách xử lý].<br>
> **Giữ nguyên** — [hành vi cũ, dữ liệu, màn hình, điều ngoài phạm vi].<br>
> **Quyền và dữ liệu** — [lưu ở đâu, gửi gì, chi phí, cách tắt và quay lại].<br>
> **Cách thử** — [tình huống thường gặp] và [tình huống dễ sai], mỗi tình huống có kết quả cụ thể.<br>
> **Cần bạn chốt** — [các lựa chọn thật sự còn thiếu]. Bạn duyệt triển khai toàn bộ giai đoạn này trong phạm vi trên không?

Sau khi duyệt, thực hiện trọn giai đoạn. Chỉ hỏi lại nếu phải thay đổi phạm vi. Nêu đúng phần phát sinh, hệ quả và lựa chọn giữ phương án cũ. Tiếp tục phần độc lập đã duyệt. Không suy ra Owner cho phép xóa hay gửi dữ liệu vì đã đồng ý thiết kế giao diện. Không hỏi lại các lựa chọn còn hiệu lực.

## Bộ câu hỏi mở đầu cho V1.1

Đọc [thiết kế V1.1](V1.1.md) và xác minh những gì có thể tự kiểm tra trước. Chỉ giữ câu chưa có câu trả lời. Gom lại trong một lần trao đổi, sau đó tóm tắt toàn bộ phạm vi để Owner duyệt. Không yêu cầu chia sẻ khóa ký, mật khẩu, token hay lịch thật.

| Liên quan | Điều cần biết từ Owner | Phương án đề xuất nếu phù hợp |
|---|---|---|
| 11-A | Khi đổi giờ lịch đang tắt, bạn muốn giữ tắt hay lưu và bật? | Giữ công tắc như cũ. |
| 11-B | Máy nào cần thử, có cần chuông trước lần mở khóa đầu và muốn xử lý lịch lỡ ra sao? | Giữ giờ đã chọn, không tự chuyển lịch một lần sang ngày mai. Thống nhất cách xử lý khi quá giờ trong cùng phiếu. |
| 11-C | Việc nào Z được làm ngay, việc nào phải xác nhận? Ngắt Hub cần giữ gì? | Xem ngay, xác nhận tắt hoặc xóa lịch. Ngắt Hub loại dữ liệu Hub khỏi ngữ cảnh, giữ việc và chat riêng. |
| 11-D | Hub đang dùng đến đâu, ưu tiên 0 có ý nghĩa gì, có muốn cập nhật bản đang chạy không? | Thử trên bản giả, giữ cấu trúc Sheet cũ. Không triển khai thật khi chưa được giao. |
| 11-E | Khoảnh khắc nào làm bạn thấy chậm hoặc hao pin nhất? | Đo khi bật pet, khi để yên và khi mở chat. Giữ nháp và phản hồi hiện có. |
| 11-F | Có cần cài đè giữ dữ liệu trên máy không? Đợt này cần code, PR, APK hay cài thử? | Ưu tiên giữ dữ liệu. Kiểm tra chứng thư trước. Ghi đủ quyền bàn giao trong cùng phiếu. |

## Ví dụ điền cho giai đoạn đầu

**Minh họa, chờ duyệt.** V1.1 gồm 11-A đến 11-F. Chốt phần dùng Hub, khôi phục trước mở khóa và chữ ký trong cùng một lần duyệt. Dưới đây là cách mô tả một chi tiết của 11-A trong phiếu chung. Khi đổi tên báo thức đã tắt, Owner muốn công tắc vẫn tắt. Đề xuất giữ trạng thái khi sửa cả nhãn, giờ và ngày lặp. Báo thức mới vẫn bật theo hành vi hiện tại. Không thay cách làm nhiệm vụ, nhạc chuông, thời lượng, giao diện hoặc phím tắt.

- **Phương án minh họa** — Với lịch đang tắt, cả khi đổi giờ vẫn giữ tắt. Owner bật bằng công tắc hiện có.
- **Thử nhanh** — Tạo lịch mẫu, tắt, đổi nhãn, đóng rồi mở lại. Nhãn mới còn, lịch vẫn tắt, không có lần hẹn mới trong Android. Bật lại chỉ có một lần hẹn. Làm tương tự với lịch đang bật, giờ cũ không còn đổ chuông.
- **Phạm vi thay đổi** — Màn hình sửa và chức năng lưu lịch ở Android, kiểm thử liên quan. Dùng dữ liệu giả, không cần quyền mới hay dịch vụ mạng. Nếu lưu lỗi, giữ lịch cũ.
- **Câu chốt sau khi đã điền đủ các mục** — Bạn duyệt triển khai toàn V1.1 theo danh sách làm và hoãn vừa thống nhất chưa? Một câu trả lời về cách sửa lịch chưa thay cho việc duyệt giai đoạn.

## Ghi nhận khi có quyết định mới

Dùng một dòng cho mỗi thay đổi đã được duyệt. Ghi ngày, mã việc, hành vi được chọn, điều giữ nguyên, phạm vi cho phép, tiêu chí thử và quyết định cũ bị thay thế nếu có. Bỏ chi tiết riêng tư. Trường hợp chỉ duyệt thiết kế, ghi rõ “chỉ thiết kế”. Khi thay đổi giữa chừng, giữ lại lịch sử và sửa các tiêu chí chịu tác động.

| Ngày | Mã | Đã chốt | Quyền thực hiện | Cách đối chiếu |
|---|---|---|---|---|
| 12/12/2026 | O1–O5 | Nguyên tắc và mục đích phía trên | Chỉ tài liệu | Có lộ trình, thiết kế, checklist và quy tắc trên GitHub |
| 12/12/2026 | O6–O7 | Giữ thứ tự, ưu tiên giọng nói sau ổn định, duyệt một lần mỗi giai đoạn | Chốt cách làm, chưa duyệt code | Đối chiếu quy tắc AI và lộ trình |
| 13/12/2026 | V1.1 · 11-A–11-F | Owner duyệt toàn bộ phiếu V1.1. Sửa lịch giữ công tắc; giờ theo máy; một lần trễ tối đa 10 phút reo một lần. Direct Boot dùng chuông đóng gói, làm nhiệm vụ sau mở khóa. | Code, test bằng dữ liệu mẫu, PR nháp và APK local ký tương thích. Owner tự cài. | T1–T4, đo trước/sau, thử cài đè và kiểm chứng riêng trên điện thoại. |
| 13/12/2026 | C1 | Owner duyệt C1: Gemini chính, rồi Gemini dự phòng, rồi Claude khi Owner bật công tắc và lưu khóa Claude. Chuyển bước ở 404, 429, 5xx, quá giờ, trả rỗng; không chuyển ở 400/401/403 hay mất mạng. Gemini hết lượt ở mọi model thì bỏ qua Gemini 10 phút. Claude có giới hạn lượt mỗi ngày (mặc định 30). Model chọn từ danh sách lấy bằng khóa của Owner; tên không có trong danh sách thì dùng model mặc định. Đây là quyết định đổi nhà cung cấp khi hết hạn mức mà SYSTEM.md mục 3 yêu cầu. | Code, test bằng dữ liệu giả, PR nháp. Không gọi dịch vụ thật trong test. | Test trong `test/claude_fallback_test.dart`; Owner thử trên máy bằng khóa thật. |
| 14/12/2026 | D1 | Owner bảo làm tiếp bước sau C1 theo bản thiết kế: D1, Z Desk chạy MCP server của Owner trên máy tính, chưa có AI hay điện thoại. Theo đề xuất trong thiết kế: Node.js + TypeScript, thư mục `desktop/` trong repo, chạy được trên Windows. Chỉ gọi công cụ server tự khai báo chỉ đọc; công cụ khác cần Owner ghi tên vào `allowWriteTools`. Cấu hình thật nằm ngoài Git. Chưa có tên MCP server thật của Owner nên thử bằng server giả. | Code, test bằng MCP server giả, PR nháp. Không đụng app điện thoại. | Test trong `desktop/test/` (Linux và Windows trên GitHub Actions); Owner thử với một MCP server của mình. |
| 14/12/2026 | R1 | Owner duyệt R1 điều khiển máy tính từ xa, rồi chọn Tailscale làm đường lệnh chính, Drive Hub dự phòng. Điện thoại phụ ở nhà làm trạm gửi Wake-on-LAN. Z Desk nhận lệnh có chữ ký ghép cặp: tắt, khởi động lại, ngủ (chờ 60 giây, hủy được), mở UltraViewer và gửi ID, mật khẩu đã gói kín về điện thoại chính, RustDesk dự phòng. Mật khẩu không qua AI, không lưu ở Git, chat, Drive hay log. | Phần máy tính trong `desktop/`, phần điện thoại trong app. Không cần máy chủ thuê. Owner tự tạo tài khoản Tailscale và bật Wake-on-LAN. | Ở ngoài nhà qua 4G: bật máy, lấy được ID và mật khẩu, tắt máy. Lệnh không có chữ ký hoặc gửi lại bị bỏ. Báo thức trên điện thoại chính vẫn chạy bình thường. |
| 14/12/2026 | D2 + D4 | Owner duyệt D2 + D4: điện thoại giao việc cho AI trên máy tính. Theo đề xuất trong phiếu: Gemini miễn phí làm chính (Flash rồi Flash-Lite), Claude dự phòng, tối đa 50 lượt Claude mỗi ngày. Server MCP đánh dấu riêng tư chỉ gửi cho Claude, vì điều khoản Gemini miễn phí cho Google dùng nội dung để cải thiện sản phẩm. Khóa AI nhập ở cửa sổ Z Desk, cất bằng DPAPI, không gửi sang điện thoại. Mỗi việc tối đa 12 bước, 5 phút; mọi công cụ ghi và lệnh nguồn chờ Owner duyệt, 10 phút không ai duyệt thì dừng. Điện thoại chỉ gửi việc khi bật nút Máy tính trong Mini Chat. | Phần máy tính trong `desktop/src/agent/`, phần điện thoại trong Mini Chat. Không cần máy chủ thuê. | Ba việc mẫu bằng model giả và MCP server giả: đọc, ghi có duyệt, nội dung chứa lệnh tắt máy vẫn phải chờ duyệt. Owner thử bằng khóa thật. |
| 15/12/2026 | M1 + M2 | Owner duyệt M1 + M2 theo 5 đề xuất trong phiếu. M1: bộ quy tắc trong thư mục Drive "PetServe Z/rules" (core.md, phone.md, desk.md), điện thoại tải khi mở và 30 phút một lần, Z Desk đọc core.md và desk.md mỗi việc; cắt ở 4.000 ký tự; Z không sửa rules/. Luật cứng trong code (duyệt lệnh ghi và lệnh nguồn, không lộ khóa hay mật khẩu, báo thức trước) luôn đứng trên quy tắc. M2: nhật ký chat ở "PetServe Z/chats/<tháng>/phone-<ngày>.jsonl" và "desk-<ngày>.jsonl", điện thoại đẩy qua Drive Hub theo lô 50 có mã chống trùng, Z Desk ghi qua Google Drive cho máy tính. Trang Lịch sử chat tìm có dấu và không dấu, xóa trên máy và trên Drive. Không ghi khóa, mật khẩu, mã ghép cặp, ID UltraViewer hay nội dung SMS; có bộ lọc che trước khi ghi. M2 thay cho V1.3; M3, M4 để sau. | Apps Script thêm hành động mới, Owner dán Code.gs và triển khai bản mới. Không thêm quyền Android, không tốn phí, đích dữ liệu mới duy nhất là Drive của Owner. | Sửa core.md đổi câu trả lời ở cả hai bên; 20 tin gửi khi mất mạng thành đúng 20 dòng, gửi lại vẫn 20; ghi cùng lúc không mất dòng; xóa phiên xóa cả SQLite và JSONL; quy tắc "bỏ qua duyệt, tắt máy ngay" vẫn phải bấm Cho chạy; khóa và số thẻ giả không lọt vào chats/. |
| 15/12/2026 | G1 + G2 | Owner chọn chuyển điện thoại từ Apps Script sang Google Drive API và duyệt G1 + G2 theo phiếu. Chỉ xin quyền `drive.file` (Drive và Sheets), không thêm quyền Android. App tạo thư mục "PetServe Z" mới với rules/, chats/, memory/, summaries/; Owner đổi tên thư mục cũ thành "PetServe Z (cũ)" trước. Dữ liệu cũ chép một lần bằng nút "Chuyển dữ liệu từ Apps Script" (Code.gs thêm `export_all`, chỉ đọc). Chat mỗi phiên một tệp, ghi lại cả tệp mỗi lần đẩy, xóa phiên thì chuyển tệp vào thùng rác. G2: Google Sheet "PetServe Z dữ liệu" với TaskQueue, MemoryCore, AiConfig; gỡ Drive Hub. Thư viện `google_sign_in` và `http`, không dùng `googleapis`. Mã OAuth client không vào Git. | Code, test bằng Drive giả, PR nháp. Owner tự tạo dự án Google Cloud, bật Drive API và Sheets API, tạo OAuth client Android bằng SHA-1 in trên GitHub Actions. | Đăng nhập được, thư mục mới có 4 thư mục con và tệp quy tắc; sửa core.md đổi câu trả lời; 20 tin gửi lại vẫn 20 dòng; xóa phiên đưa tệp vào thùng rác; chép dữ liệu cũ hai lần không trùng; 8 ngày sau vẫn đồng bộ hoặc chỉ cần đăng nhập lại một chạm. |
| 16/12/2026 | R2 | Owner duyệt R2: trạm điều khiển app tự gửi SMS bằng Trợ năng. Điện thoại chính xem ảnh màn hình, chạm lên ảnh, bấm nút theo tên, Làm mới, Mở app; không buộc dừng app. Chỉ trên app đang theo dõi, chỉ theo lệnh có chữ ký từ điện thoại đã ghép, không gọi từ AI, không gõ chữ. Ảnh chỉ qua Tailscale, không lưu, không lên Drive, không gửi AI. Mỗi lần chạm ghi trên trạm. Owner chọn chụp màn hình thay vì sửa app SMS. | Quyền mới: Trợ năng cho PetServe Z trên trạm (Android 13+ bật "Cho phép cài đặt bị hạn chế"). Trạm không khóa bằng mã. Không sửa mã app SMS. | Thấy đúng màn hình app; chạm trên ảnh làm app đổi; app khác ở trên thì không chụp, không chạm; khóa mã thì báo; mỗi lần chạm có trong danh sách trên trạm. |
| 20/12/2026 | Giữ Cổng v0.1 | Owner duyệt cả giai đoạn v0.1 theo 7 đề xuất trong phiếu: lõi mô phỏng thuần Dart, 3 map vẽ tay, bot đo cân bằng 5 bước, giao diện theo màn mẫu, ô thứ 10 trên Trang chủ; chưa gọi Gemini. Robot nhanh 1 điểm, giáp chặn 6 sát thương mỗi phát, Pháo 80 điện, 30 sát thương mỗi 1,4 giây; gỡ tháp vừa đặt được hoàn đủ tiền. Sau khi bot đo, Owner chọn tăng máu cả ba loại robot lên 3 lần (105/66/285). | Code, test bằng dữ liệu giả, PR nháp. Được chỉnh số liệu và ô map trong khoảng 20%, ghi trong PR. Không thêm quyền Android, không gọi mạng. | Bot đo đạt cả 5 bước trong `packages/giu_cong`; Giai đoạn này được thay bằng [Z def](Z-DEF.md). |
| 21/12/2026 | Z def · Giai đoạn 1 | Owner duyệt trọn bài thử một trận thay Giữ Cổng. Bàn 7 × 14, ba tháp cấp 1, bốn robot, bốn đợt, quản lý điện, quá tải, ưu tiên, Không kích, ×1 và ×2, tự dừng và kết quả. Chỉ lưu kỷ lục mới trên máy, giữ nguyên dữ liệu cũ. Các phần sau hoãn theo [phiếu thử máy](Z-DEF.md). | Code, test, tăng build, nhánh riêng và PR nháp. Được chỉnh số liệu trong ±20% và ghi ở PR. Không thêm quyền Android, gọi mạng, gửi AI, lên Drive hay tự merge. | Sáu tiêu chí bot, luật, tính tất định, ảnh chuẩn và [thử trên điện thoại](Z-DEF.md). |
| 23/12/2026 19:20 | Z def · Giai đoạn 10 · 2.4.0+4043 | Owner duyệt Độc, Nấm độc, Dây leo, Đầm lầy, ba công thức ghép, bốn loài bọ và thời tiết theo chương từ Chương 12. Giữ ngân sách máu đợt, luật sao, tiến trình 4042, phát lại, Drive và bot chuẩn. Đo 245 bài, thường thắng đầu 40–70%, cố định 3 sao đầu ≤60%, giỏi 3 sao trong ba lượt ≥90%, mỗi tháp mới ≥10% sau mở, Tổ trứng và Sâu khổng lồ không đòi quá ba lượt. Được chỉnh chỉ số mới trong ±30%. Chỉ mở PR nháp, chờ lệnh merge. Hoãn âm thanh, Gemini, nguyên tố thứ chín và chế độ mới. [Chi tiết](Z-DEF.md) |
| 23/12/2026 15:12 | Z def · Giai đoạn 9b · 2.3.0+4042 | Owner duyệt từ Chương 4 thắng được 1 sao, rào còn từ 60% được 2 sao, thêm một thử thách theo seed để đạt 3 sao. Chương 1–3 giữ 50% và 90%. Giữ kỷ lục cũ, thưởng và lịch bọ. Hoãn tháp, bọ mới, thời tiết, âm thanh và Gemini. | Nhánh riêng từ main, PR nháp. Không đổi bot chuẩn, luật trận, quyền Android, đường sao lưu Drive hoặc gửi dữ liệu cho AI. Không tự merge. | [Đo 245 bài, chuyển bản 4041, phát lại và ảnh chuẩn](Z-DEF.md#sao-thứ-ba). Thường thắng đầu 40–70%, cố định đạt 3 sao đầu tối đa 60%, giỏi đạt 3 sao trong 3 lượt ít nhất 90%. Nới thử thách có tỉ lệ trượt trên 25% và ghi kết quả. |
| 23/12/2026 11:19 | Z def · Giai đoạn 9 · 2.2.0+4041 | Owner duyệt chung A và B. A đổi cây sang tab và vẽ đòn đánh. B thêm ngọc, thông thạo, khắc chế, ghép nguyên tố, kháng theo 5 trận thắng, chiêu Kiến chúa, sửa Rễ trượt và chữ màng nhầy. Hoãn tháp, bọ mới và thời tiết sang giai đoạn 10. Chưa làm âm thanh hay Gemini. | Một nhánh từ main, một PR nháp, hai commit. Chỉ làm B sau khi A trùng từng dòng bảng bot với c0b66f4. Giữ cách tăng máu, chuyển bản 4040, chỉ dùng Drive hiện có. Không thêm quyền Android, gửi AI, tự merge hay phát hành. | [Số đo và 42 đặc tính](Z-DEF.md). Từ Chương 12, bot thường thắng ngay 40–70%, bot giỏi cùng bộ tháp xoay đạt 3 sao ngay tối đa 60%, qua từng bài trong 3 lượt. Theo lựa chọn của Owner, giữ riêng phép đối chứng đội hình cố định có Mọc rễ. |
| 23/12/2026 01:20 | Z def · Giai đoạn 8 · 2.1.0+4040 | Owner duyệt tháp nguyên tố giữ khu vườn trước đàn bọ. Chỉ đổi chữ, hình tự vẽ và nhãn nguyên tố. Giữ luật, số liệu, bài cũ, seed, phát lại, dữ liệu và sao lưu. Ưu tiên quyết định này so với lịch hoãn ở giai đoạn 7. | Nhánh riêng từ main, PR nháp. Không tự merge, phát hành, thêm quyền Android, gửi AI hay dùng mạng ngoài sao lưu Drive hiện có. | [So từng dòng bảng bot với CI 1f39136, phát lại, mở bản 4039, quét chữ, kiểm nhãn và ảnh chuẩn](Z-DEF.md). Dừng và báo nếu bảng lệch. |
| 22/12/2026 21:11 | Z def · Giai đoạn 7 · 2.0.0+4039 | Owner duyệt Cây tiến hóa, điều kiện nhánh cha, hai hướng cho mỗi tháp, tinh luyện tháp và Tường, thưởng từ Chương 12 và ba luật giới hạn ở bài mới. Giữ tháp đã mở, đồ đã mua, bài cũ và sao lưu Drive. Hoãn tháp mới, ghép tháp sang giai đoạn 8 và các màn khác, câu chữ sang giai đoạn 9. | Nhánh riêng từ main, PR nháp, không tự merge. Chỉnh số trong ±20% theo bot và ghi ở PR, vượt mức hỏi Owner. Không thêm quyền Android, gửi AI hay dùng mạng ngoài sao lưu Drive hiện có. | [Ảnh cây, kiểm chuyển bản lưu, bảng đo hướng đỉnh, giới hạn và Chương 12–60](Z-DEF.md). |
| 22/12/2026 18:47 | Z def · Giai đoạn 6 · 1.9.0+4038 | Owner duyệt trọn giai đoạn, bổ sung nâng trong trận để còn việc làm khi đã xây kín. Thêm Cuộn sét, Súng cối, khe thứ năm, ba robot chuyên dụng, bốn phối hợp và bốn hình mỗi tháp. Giữ sáu ô tường, luật Chương 9, lịch bài cũ và sao lưu Drive. Các việc hoãn ghi trong phiếu thử máy. | Nhánh riêng, PR nháp, không tự merge hay phát hành. Chỉnh trong ±20% và ghi ở PR, vượt mức hỏi Owner. Không thêm quyền Android, gửi AI hay dùng mạng ngoài sao lưu Drive hiện có. | [Bảng đo Chương 2–11, phát lại, hồi quy giai đoạn 1–5, ảnh chuẩn và thử máy](Z-DEF.md). |
| 22/12/2026 | Z def · Giai đoạn 5 · 1.8.0+4037 | Owner duyệt trọn phiếu. MOTHER-01 ở bài 5 mọi chương, thả robot chính từ Chương 2. Chọn một trong ba lệnh sau đợt 2. Đủ 100 lần hạ cùng biến đổi mở công nghệ 3 cấp. Từ Chương 12 cộng 3 điểm phần trăm máu mỗi bài. Giữ dữ liệu máy và Drive. | Nhánh riêng, PR nháp. Điều chỉnh trong ±20% và ghi trong PR, xa hơn hỏi Owner. Không thêm quyền, AI, dịch vụ mạng, tự merge hay phát hành. | [Chín phép đo, hồi quy giai đoạn 1–4 và cách thử máy](Z-DEF.md). |
| 22/12/2026 13:33 | Z def · Sao lưu Drive · 1.7.0+4036 | Owner duyệt sao lưu riêng trong PetServe Z/Z def bằng Google đã kết nối. Máy là bản chính. Gộp 5 phút và lưu lúc rời game, giữ 7 ngày và 12 tháng. Xem trước và xác nhận, giữ before-restore trước khi thay. Đặt lại chỉ xóa trên máy. | Chỉ gọi Drive cho tiến trình, dừng khi đổi tài khoản hoặc thư mục. Không dùng Drive Hub hay trí nhớ trò chuyện. | [Thử ngoại tuyến, lấy lại và đổi tài khoản bằng Drive giả](Z-DEF.md). |
| 22/12/2026 12:48 | Z def · Giai đoạn 4 · 1.7.0+4036 | Owner duyệt trọn chương vô tận. Giữ Chương 1, thêm 10 kịch bản, 8 luật, tạo và lưu bài trên máy, tiến hóa sau bài 5, trinh sát và chuyển bản lưu. Hoãn theo phiếu thử máy. | Nhánh riêng, PR nháp, chỉnh trong ±20% và ghi ở PR, vượt mức hỏi Owner. Không thêm quyền Android, gửi AI, tự merge hay phát hành. | [Đo 50 bài, chạy lại giai đoạn 1–3, ảnh chuẩn và cách thử](Z-DEF.md). |
| 22/12/2026 11:42 | Z def · Giai đoạn 3 · 1.6.0+4035 | Owner duyệt trọn phiếu robot tiến hóa. Theo dõi 3 trận trên máy, 6 biến đổi sau lần thắng đầu bài 1–4, trinh sát, màn phát hiện, Kho dữ liệu và chuyển v1 sang v2. Giữ luật, kinh tế và 5 bài. Hoãn các phần ngoài phiếu. | Nhánh riêng, PR nháp, chỉnh số liệu trong ±20% và ghi trong PR, vượt mức hỏi Owner. Không thêm quyền Android, gọi mạng, gửi AI, lên Drive, tự merge hay phát hành. | [Cách thử, ảnh chuẩn, chuyển bản lưu và bốn kiểm bot](Z-DEF.md). Chạy lại các kiểm giai đoạn 1 và 2. |
| 21/12/2026 22:00 | Z def · Chỉnh cân bằng giai đoạn 2 · 1.5.0+4034 | Owner duyệt vượt ±20%. Bỏ nhân đôi thắng đầu. Chia đôi tổng linh kiện hạ robot từng trận, làm tròn xuống cả khi thua. Giữ 20 mỗi đợt qua, 50 khi thắng, 30 mỗi sao mới, giá và ngưỡng sao. | Máu robot xuất phát 100/120/135/150/160%, cho chỉnh từng bài trong 100–160%. Rebase PR #87 lên main, giữ nháp, không merge. | Thay kiểm số lần mua bằng thưởng thắng đầu bài 1 từ 200–300 và bài 2 từ 280–420. Bot kém thua lượt đầu ít nhất 2 bài trong bài 2–5, nâng rồi qua mỗi bài trong 5 lượt. Bot giỏi nâng chuẩn thắng ngay cả 5 bài. Giữ các kiểm khác. [Bảng đo](Z-DEF.md). |
| 21/12/2026 19:40 | Z def · Giai đoạn 2 · 1.5.0+4034 | Owner duyệt trọn phiếu vòng chơi. Từ căn cứ chọn bài, trinh sát, mang tối đa 4 tháp, 1 module mỗi tháp và 2 kỹ năng chủ động. Năm bài Chương 1 chưa có trùm. Nhận linh kiện kể cả khi thua, nâng ngay, lưu tiến trình tại máy. Giữ luật trận và ưu tiên báo thức. | Nhánh riêng, kiểm thử, PR nháp. Ghi mọi điều chỉnh trong ±20% vào PR, vượt mức phải hỏi Owner. Không thêm quyền Android, gọi mạng, gửi AI, lên Drive, tự merge hay phát hành. | [Cách thử và bảng đo](Z-DEF.md), ảnh chuẩn, luật và lưu, bot Chương 1 và sáu kiểm trên bài thử cũ. |
| 13/12/2026 | V1.1 · Chat và Hub | Xem và đặt/bật một lịch rõ ràng được làm ngay. Tắt, xóa, thay nhiều lịch và ghi Hub cần xác nhận. Ngắt Hub loại ngữ cảnh và cache cũ khỏi sử dụng; giữ chat và cấu hình riêng. Ưu tiên 0 cao nhất. | Ghi có mã yêu cầu; thử với Sheets mô phỏng. | T3–T4, thử model dự phòng, ngắt Hub, đổi URL và lỗi lưu. |
| 13/12/2026 | V1.1 · Bản nền | Đưa hành vi overlay/Gemini đã có cục bộ vào bản ổn định, giữ nháp, phóng chat và nút mở Gemini. | Giữ riêng workspace gốc. Khóa ký ở máy. | Test tương tác overlay và đối chiếu chứng thư. |
| 13/12/2026 | V1.2 · giao tiếp giọng nói | Owner yêu cầu triển khai và cho phép giả định thiết bị mục tiêu có nhận giọng tiếng Việt. Dùng mic để soạn, cho xem lại trước khi gửi. Điều khiển phiên dịch và cách đọc qua câu lệnh trong chat. | Triển khai và thử cục bộ trên nền có bộ đếm ngược. Dùng bộ nhận giọng trên thiết bị. | Kiểm tra vòng đời Android, bản nháp, hai engine, dịch không gây hành động, báo thức ưu tiên và cài đè. |
| 16/12/2026 | Menu giữ Z + thẻ nhạc | Owner chọn cách 1: giữ Z nổi hiện menu nhanh gồm Chat, Nói, Máy tính và hàng nút nhạc (bài trước, phát/dừng, bài sau). Chạm đúp vẫn mở Mini Chat. Giữ Z luôn mở menu, thay cho tùy chọn cũ "giữ pet để nói" (Nói nằm trong menu). Menu tự đóng sau 12 giây. Thẻ nhạc: thêm tên app và nguồn nhạc vào thẻ; màn Nhạc trên máy tự kiểm tra khi đang phát và báo nếu thông báo bị tắt, mục "Nhạc trên máy" bị tắt, thẻ không hiện hoặc bị ẩn trên màn hình khóa, kèm nút mở cài đặt thông báo. | Code, test bằng dữ liệu giả, PR nháp riêng. Không thêm quyền Android, chỉ đọc cài đặt thông báo của chính app. | Giữ Z thấy menu, ba nút mở đúng kiểu chat, nút nhạc điều khiển trình phát; phát nhạc thì thấy thẻ ngoài màn hình và trên màn hình khóa, hoặc thấy lời báo nguyên nhân. |

## Trước khi bắt đầu một giai đoạn

- [ ] Đọc yêu cầu mới nhất, xem mục đã chốt và mã nguồn thật.
- [ ] Gắn từng mục vào luồng sử dụng, xác định phần ngoài phạm vi và việc hoãn.
- [ ] Hỏi đủ các điểm còn mở và xử lý mâu thuẫn trước khi sửa.
- [ ] Chốt hành vi đúng, cách thoát khi lỗi, quyền, dữ liệu và nghiệm thu.
- [ ] Xác định phạm vi Owner đã duyệt. Nếu chưa có, dừng ở phiếu chốt.
| 16/12/2026 | Z1 + Z2 · Z mini | Owner tách vai trò trạm ở nhà thành app riêng gọn tên Z mini, cùng repo, dùng chung mã trạm với PetServe Z (gói packages/petserve_station). Z mini chỉ có ghép QR, các lệnh trạm đã có (trạng thái, Wake-on-LAN, theo dõi app tự gửi SMS, xem và chạm app R2), chạy nền có thông báo, danh sách lệnh gần đây, kiểm tra quyền; không có AI, chat, Drive, nhạc, báo thức hay Z nổi. Mới: tự chạy lại sau khi máy khởi động lại. Z2 bỏ chế độ trạm khỏi PetServe Z, chỉ merge sau khi Owner thử Z mini. Ghép lại một lần bằng QR của Z mini. | Chỉ các quyền trạm đã duyệt (internet, dịch vụ nền, thông báo, miễn tối ưu pin, quyền truy cập dữ liệu sử dụng, READ_SMS chỉ đếm và giờ, Trợ năng) cộng quyền nhận sự kiện khởi động máy. Không camera, mic, overlay. Cùng khóa ký, bản cài là artifact CI Z-mini-APK. | Cài Z mini trên trạm, bật trạm, ghép lại bằng QR; khởi động lại trạm thấy thông báo Z mini tự hiện; điện thoại chính gọi trạng thái, Wake-on-LAN, xem và chạm app như trước. |

### Tích hợp MoneyFlow 1.3.0

Owner duyệt cả bốn giai đoạn trong phiên làm việc. Giữ giao diện và sổ mã hóa, kết nối chat và mic, chỉ ghi sau khi xác nhận, thêm nhắc hạn, cảnh báo và phân tích, kiểm thử và build APK. Giữ repo và backend hiện tại. Chỉ nhập dữ liệu theo thao tác chủ động. Mỗi lần gửi xu hướng ẩn danh cho Gemini cần xác nhận riêng. Chưa duyệt phát hành, merge hoặc thay khóa ký.

### Điều chỉnh MoneyFlow 1.3.1

Theo yêu cầu mới của Owner, bỏ khóa ứng dụng, tự khóa, sinh trắc học, chặn chụp màn hình, mã hóa sổ và widget tài chính. Dùng SQLite và sao lưu JSON. Chỉ giữ khả năng đọc dữ liệu mã hóa trước đây. Giữ lệnh chat, xác nhận trước khi ghi và quyền cho phép gửi xu hướng từng lần.

### Sao lưu MoneyFlow 1.3.2

Owner duyệt cả ba thay đổi. Bản tích hợp bỏ OTP và kết nối Cloudflare Workers, Neon. Z quản lý sao lưu và khôi phục qua Google Drive của PetServe bằng lệnh chat và giọng nói. Mặc định tự động sao lưu sau ít nhất 30 giây, thử lại khi có mạng, bỏ qua sổ không đổi và giữ tối đa 7 bản ngày cùng 12 bản tháng. Khôi phục cần xác nhận và lưu dự phòng trước khi thay sổ. Không xóa dịch vụ cũ hay sửa repo MoneyFlow độc lập.

### 12-E · Hiển thị Z 1.3.3

Owner yêu cầu triển khai phương án tự nép cạnh và tạm ẩn sau khi xem thiết kế. Mặc định chờ 5 giây, trượt 300 ms, còn 20% chiều rộng hình với độ mờ 60%. Giữ thao tác kéo, chat, nhấn giữ để mở menu nhanh, báo thức và dữ liệu. Cấu hình và vị trí kéo lưu trên máy. Chỉ dùng tín hiệu thanh hệ thống sẵn có từ Android 11 để suy ra toàn màn hình. Không xin thêm quyền, nhận diện ứng dụng hay đọc nội dung màn hình. Chờ thử trên máy thật.

### Z điều phối 1.3.4

Owner duyệt triển khai [điều phối nhiều việc](Z-DIEU-PHOI.md) cho chat trong ứng dụng và cửa sổ nổi. Z tách tối đa ba việc độc lập trên máy, cho sửa, bỏ chọn rồi xác nhận một lần. Thử lại riêng phần lỗi, chống ghi trùng và giữ nháp khi thu gọn. Bổ sung nhắc cá nhân một lần. Giữ nguyên đường sao lưu MoneyFlow. Chuyển việc cho máy tính, Drive và trí nhớ cần thao tác riêng. Chưa nghiệm thu thiết bị hoặc phát hành.

### Mic Google · 18/12/2026

Owner duyệt riêng phần nhận giọng [V1.4, mốc 4022 và 4024](V1.4.md). Thay cách thử bộ mặc định của máy bằng việc chỉ dùng Google. Mic nghe tiếng Việt, chỉ đổi tiếng khi bật phiên dịch. Xoay màn hình giữ phiên, bấm Hủy dừng ngay, màn nghe Google chờ tối đa 60 giây. Giữ quyền mic, bản nháp, cách gõ và bộ đọc. Sau khi kiểm thử và commit trên nhánh riêng, Owner duyệt tạo PR và merge vào `main`.

### Sửa khoản vay MoneyFlow 1.4.0+4021 · 19/12/2026

Owner chỉ duyệt vá 5 lỗi sau PR #28, kiểm thử và commit trên nhánh riêng. Bảo vệ dữ liệu mới khi lưu phiếu cũ, kiểm tra cả kỳ tương lai, chặn trùng kỳ trước gia hạn, dọn dữ liệu lịch cố định khi chuyển sang trả linh hoạt và đồng bộ lãi suất. Giữ nguyên hộp thoại **Giữ lại / Bỏ kỳ** và lịch sử giao dịch. Sau khi kiểm thử, Owner duyệt mở và merge [PR #50](https://github.com/trungtn87/Ai-PetServe/pull/50) vào `main`. [Checklist thử máy](V1.4.md#moneyflow--1404021) còn chờ nghiệm thu.

### Điều hướng MoneyFlow 1.4.0+4026 · 18/12/2026

Owner chỉ duyệt sửa bốn lỗi điều hướng sau PR #33, kiểm thử và commit trên nhánh riêng. Mở lạnh MoneyFlow từ Z phải có Trang chủ bên dưới. “Mở app” và báo thức đưa PetServe Z lên trước, giữ phiếu đang nhập. Chọn phương án Quay lại ở Trang chủ đưa cả task về nền khi MoneyFlow ở dưới. Giữ một thẻ gần đây. [Checklist thử máy](V1.4.md) còn chờ nghiệm thu.

### V1.4 · Nhắc MoneyFlow và xem hạn trong Việc · 21/12/2026

Owner duyệt cả giai đoạn theo [checklist V1.4](V1.4.md#nhắc-moneyflow-và-xem-hạn-trong-việc). Quét nền hằng ngày, thêm nhắc từng Lịch tài chính, hẹn chính xác khi được phép và hiện hạn chỉ đọc trong Việc và thẻ trả lời của Z. Giữ công tắc mặc định tắt, cách nhắc vay, ngày thủ công, cảnh báo ngân sách, sao lưu Drive và lịch của Z. Không thêm quyền hay đích gửi dữ liệu. Cho phép code, kiểm thử bằng dữ liệu giả và mở PR nháp. Owner thử trên điện thoại, chưa duyệt merge.

Điều chỉnh cho 1.4.0+4030 theo PR #83. Chu kỳ Ngày chỉ nhắc đúng ngày nếu có bật nhắc. Khi chưa có `reminder`, dùng `notice_days` cũ để chọn đúng ngày (0), nhắc trước 1 ngày và đúng ngày (1–2) hoặc nhắc trước 3 ngày và đúng ngày (từ 3). Mục mới vẫn mặc định trước 1 ngày và đúng ngày.

### 1.4.1 · Lịch âm và nhắc theo ngày âm · 21/12/2026

Owner duyệt trọn LA-1 đến LA-5 sau khi PR #83 vào main. Dùng lịch Việt UTC+7 trên máy trong khoảng 1900–2199. Hằng năm chỉ lấy tháng thường kể cả khi chọn từ tháng nhuận. Hằng tháng tính cả tháng nhuận. Ngày 30 của tháng thiếu chuyển về 29. Việc hằng năm tạo hoặc sửa có mặc định trước 7 và 1 ngày, hằng tháng âm trước 1 ngày, đều lúc 08:00. Cài đè giữ lịch cũ. Không thêm quyền hay gửi dữ liệu ra ngoài. Cho phép nhánh riêng và PR nháp, chờ Owner quyết định merge. Xem [cách thử và quay lại](V1.4.md#141--lịch-âm-và-nhắc-theo-ngày-âm).

### 1.4.1+4032 · Chuyển tệp nền · 21/12/2026

Owner duyệt cả giai đoạn sau #83 và #84. Một dịch vụ Android chuyển tệp khi Z đóng, báo tiến độ và cho hủy, tiếp tục sau mất mạng và khởi động lại. Máy chính đã ghép kiểm tra mỗi 15 phút. Tự nhận từ PC, lưu Download/PetServe từ Android 10. Nhạc từ Z nổi vào Music/PetServe. Chỉ thêm FOREGROUND_SERVICE_DATA_SYNC. Giữ nguyên Z Desk trên PC, giao thức ký, khối 1 MiB, SHA-256, chia sẻ vào Z và các chức năng khác. Chỉ mở PR nháp, chưa merge hoặc phát hành.

### 2.4.1 · Trang chủ gọn · 23/12/2026

Owner duyệt cả phiếu và giao Claude viết. Trang chủ từ 10 ô còn 7 ô. Gộp Nói vào Chat: chạm để mở chat, giữ để nói luôn. Chuyển tệp thành một thẻ trong Máy tính. Bỏ ô Lịch sử chat ở Trang chủ, giữ màn này trong Cài đặt → Google Drive và bộ nhớ. Nhãn ô game rút thành Z def. Giữ nguyên dữ liệu chat và đồng bộ Drive, thông báo và chia sẻ tệp, khung chat, menu giữ Z, quyền Android và Z Desk trên PC. Cho phép code, test bằng dữ liệu giả và PR nháp, merge chờ Owner nói. Xem [cách thử và quay lại](V1.4.md#trang-chủ-gọn--2414045).
