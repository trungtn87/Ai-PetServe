# Văn phòng AI trên PC

Khung thử trên nền Z Desk 0.6. Mở bằng `npm ci`, `npm run build` rồi `npm run zdesk -- ui` trong thư mục `desktop` với Node.js 22 trở lên. Dùng được khi chưa kết nối tài khoản hay bật nhận lệnh.

## Cách dùng

- **Văn phòng AI** hiển thị tên và số lượng của từng dự án. Việc đang mở bao gồm việc chờ duyệt. Chọn một dự án hoặc bấm **Tạo dự án** để mở một nhóm trống.
- **Sửa dự án** đổi tên, hình đại diện và ngữ cảnh. Đổi tên giữ nguyên mã dự án.
- **Nhân viên** cho thêm hoặc sửa tên, vai trò, kỹ năng và lời dặn riêng. Tên được phép trùng giữa hai dự án.
- **Hộp việc** cho tạo, phân công, lọc và đổi trạng thái thủ công. Bấm một việc để mở và cập nhật.
- **Bộ nhớ** cho lưu và sửa ghi chú trong dự án đang mở. Chưa có tự học, tóm tắt hay tra cứu bằng AI.
- **Thư viện kỹ năng** dùng chung. Chỉ nhập phương pháp có thể dùng lại cho mọi dự án. Sửa kỹ năng ảnh hưởng tới các hồ sơ tham chiếu kỹ năng đó sau khi xác nhận. Dữ liệu khách hàng, giá và quy tắc riêng nên để ở Bộ nhớ hoặc Lời dặn riêng.
- **Kết nối** cho ghép hoặc ngắt nhóm Telegram của dự án. Đây là lựa chọn riêng. Không ghép nhóm vẫn dùng được văn phòng trên PC.

## Nhóm Telegram

Bản thử trên nền 0.6, một tài khoản chủ máy, một bot và nhiều dự án. Một nhóm hoặc siêu nhóm gắn với đúng một dự án và ngược lại. Các chủ đề trong cùng siêu nhóm thuộc cùng dự án. Tạo nhóm riêng cho từng dự án cần tách biệt. Bot không tự lập nhóm hay mời thành viên.

### Ghép lần đầu

1. Trên Windows, dùng BotFather tạo bot riêng, cho phép tham gia nhóm, giữ chế độ riêng tư. Không cấp quyền quản trị nhóm. Bot cần đọc lệnh và gửi phản hồi. Tránh dùng chung bot với webhook hay chương trình khác.
2. Mở **Điều khiển từ xa → Bật nhận lệnh**, rồi **Việc → Kết nối → Bật Trợ lý → Lưu cài đặt**. Nếu đã chạy bản cũ, tắt nhận lệnh trước khi thay ứng dụng rồi bật lại. Để chỉ dùng Telegram trên PC, cấu hình có thể đặt `remote.listen` là `127.0.0.1` ngay từ đầu. Không đổi địa chỉ nếu còn dùng kết nối từ điện thoại. Không cần đăng nhập AI để ghi việc nhóm.
3. [Ghép bot riêng](TRO-LY.md) qua ô mật khẩu trên PC, gửi `/start <mã>` trong chat riêng, đối chiếu mã và tài khoản rồi bấm **Cho phép**. Không đưa token vào nhóm, lệnh, cấu hình hay log.
4. Tạo nhóm trong Telegram nếu chưa có. Mở **Văn phòng AI → dự án → Kết nối → Ghép nhóm Telegram**. Quét QR hoặc mở Telegram để chọn nhóm. Nếu đã thêm bot hoặc chưa thấy phản hồi, sao chép lệnh `/ghep@TenBot <mã>` từ PC và gửi vào nhóm bằng tài khoản đã ghép, không gửi ẩn danh. Mã có hiệu lực 5 phút, dùng một lần.
5. Đối chiếu tên và ID với tin bot trả trong nhóm rồi bấm **Xác nhận liên kết** trên PC. Nếu sai nhóm, chọn **Hủy ghép**. Lặp lại cho từng dự án khác.

### Giao việc

| Trong nhóm đã ghép | Kết quả trên PC với bộ mẫu |
| --- | --- |
| `/giao Viết bài giới thiệu món mới` | Nhóm hải sản chọn Mai, phụ trách nội dung. |
| `/giao@TenBot Điều phối tài xế giao đơn` | Nhóm giao hàng chọn An, phụ trách điều phối. Thay TenBot bằng tên bot thật. |
| `/giao Tổng hợp thu chi tuần này` | Nhóm cá nhân chọn Hà. Tên trùng ở dự án khác không được xét. |
| `/giao Linh: Trả lời khách hỏi giá` | Tìm đúng người trong dự án. Tên lạ hoặc thiếu dấu trùng nhiều người thì yêu cầu gửi lại. |

Chỉ nhận lệnh của tài khoản đã ghép. Để bot nhận đúng lệnh khi nhóm có nhiều bot hoặc bật chế độ riêng tư, ưu tiên dùng `/giao@TenBot`. Không nhận tệp, lệnh chuyển tiếp, tin sửa, nút duyệt từ chat riêng hay tin cũ quá 10 phút. Mỗi việc vào **Hộp việc → Cần làm**, bấm **Làm mới** nếu đang mở. Nếu chưa ghi tên, Z xét từ khóa trong vai trò và kỹ năng. Chỉ khi đúng một người khớp thì Z phân công. Các trường hợp còn lại để trống người phụ trách. Người dùng có thể chỉnh lại trên PC.

Nội dung và tên người nhận việc có thể được mọi thành viên nhóm xem trên Telegram. Bot chỉ trả thông báo ngắn trong đúng nhóm và chủ đề. Mặc định nhóm chỉ tạo việc. Bạn có thể bật riêng tính năng soạn nháp bên dưới. Bot không mở liên kết, dùng MCP hoặc chuyển ngữ cảnh, việc trên PC và bản nháp sang Telegram. Chat riêng vẫn có luồng báo cáo với nút xác nhận. Không thêm cổng mạng. Tiến trình nền chủ động kết nối Telegram qua HTTPS và vẫn chạy sau khi đóng cửa sổ.

### Dừng và khôi phục

- **Ngắt nhóm** giữ việc cũ, dừng nhận tin mới. Gỡ bot khỏi nhóm trong Telegram nếu cần. Khi nhận sự kiện bot bị gỡ hoặc nhóm đổi ID, Z bỏ liên kết cũ. Ghép và xác nhận lại để dùng tiếp.
- **Ngắt Telegram** hoặc tắt **Trợ lý** gỡ mọi liên kết nhóm. **Tắt nhận lệnh** chỉ dừng tiến trình nền. Ngắt không xóa tin đã có trên Telegram.
- Liên kết nằm trong sổ trợ lý được bảo vệ trên Windows. Việc vẫn dùng sổ văn phòng v1. Nếu thiếu phản hồi, kiểm tra Hộp việc trước khi gửi lại. Cùng một tin không tạo việc lần hai. Một tin mới có mã mới.
- Sau sự cố tắt máy giữa lúc ghi, nếu báo khóa liên tục, hãy tắt nhận lệnh, đóng mọi cửa sổ Z Desk, bảo đảm các tiến trình đã dừng rồi đổi tên riêng tệp khóa `office.v1.lock` bên cạnh sổ. Giữ nguyên tệp dữ liệu.
- Muốn quay lại bản trước, ngắt nhóm, tắt nhận lệnh và đóng ứng dụng. Khôi phục bản chương trình đã sao lưu, giữ đường dẫn cấu hình và sổ cũ.

### Nghiệm thu nhóm với dữ liệu giả

- [x] **TG1** · Mã ghép, đối chiếu PC, từ chối sai tài khoản, sai mã, liên kết trùng, hủy và hết hạn.
- [x] **TG2** · Phân công theo tên và kỹ năng, trùng tên khác dự án, tin cũ, tin lặp, chuyển tiếp, lỗi lưu, lỗi gửi phản hồi, cùng một vòng nhận tin nhóm và riêng.
- [x] **TG3** · Cửa sổ PC, ngắt từng nhóm và ngắt bot, giữ sổ khi mở lại. [Kiểm thử tự động](test/telegram-groups.test.ts) cùng bộ desktop trên Linux đạt 165 ca, 3 ca Windows bỏ qua. Chromium với bot giả đã thử từ 320 tới 1240 px.
- [ ] Máy Windows thật và Telegram thật. Xác minh DPAPI, quyền riêng tư bot, QR, hai nhóm và việc đến đúng dự án trước khi dùng dữ liệu thật. Chờ Owner nghiệm thu.

## Nhân viên AI soạn nháp

Bản thử nối Hộp việc với hàng đợi soạn văn bản của Z Desk 0.6. Nhân viên có thể viết bài, soạn phản hồi, lập kế hoạch hoặc tóm tắt thông tin bạn cung cấp. Với yêu cầu cần thao tác thật, kết quả vẫn là văn bản. Nhân viên không tự đăng bài, liên hệ khách hàng, điều phối xe, gửi lệnh hệ thống, mở liên kết hoặc dùng công cụ.

### AI1 · Giao từ PC

1. Dùng [hướng dẫn kiểm định và cài đặt AI trên Windows](TRO-LY.md). Mở **Điều khiển từ xa → Bật nhận lệnh**. Trong **Việc → Kết nối**, bật Trợ lý, chọn nhà cung cấp mặc định được phép, thử kết nối và lưu. Với Antigravity cần chọn mô hình Gemini. Không cần Telegram cho việc tạo tại PC.
2. Trong **Hộp việc**, thêm việc hoặc chọn một việc chưa xong. Lưu người phụ trách. Bấm **AI soạn → Chuẩn bị bản nháp**. Chọn tối đa 8 ghi chú trong chính dự án nếu cần. Bấm **Xem trước yêu cầu**.
3. Kiểm tra dữ liệu và nhà cung cấp. **Gửi AI soạn** sử dụng tài khoản đã cấu hình và có thể dùng hạn mức. Xem trước hoặc sao chép chỉ xử lý tại máy. Z gửi nội dung đã xem, gồm tên và ngữ cảnh dự án, yêu cầu, vai trò, lời dặn, phương pháp của kỹ năng đã gắn và các ghi chú đã chọn. Chỉ khi sửa mới kèm bản trước và góp ý. Tránh nhập bí mật vào dữ liệu này.
4. Khi người phụ trách, yêu cầu, hồ sơ, kỹ năng, ghi chú đã chọn hoặc cấu hình thay đổi, hãy mở lại để kiểm tra. Nếu có MCP riêng tư, chưa đăng nhập hoặc CLI Windows chưa kiểm định, Z chặn việc gửi. Không chuyển qua dịch vụ khác.

### AI2 · Tự soạn từ nhóm

- Mặc định tắt, kể cả nhóm đã ghép từ bản cũ. Sau khi ghép, mở **Dự án → Kết nối → Bật tự soạn**, xem mô hình và phạm vi dữ liệu rồi xác nhận. Chỉ áp dụng cho liên kết nhóm hiện tại, từ giây tiếp theo. Lệnh `/giao` được tiếp nhận từ chủ máy có người phụ trách sẽ xếp hàng soạn luôn. Chế độ này không lấy ghi chú từ Bộ nhớ. Không dùng cho tin cũ trước khi bật, việc tạo thủ công hoặc việc chưa có người nhận.
- Ví dụ, gửi `/giao Viết bài giới thiệu món mới`. Bot xác nhận trong nhóm. Mở **Hộp việc** trên PC, bấm **Làm mới** nếu đã mở từ trước. Nếu chưa xác định được người nhận, chọn người rồi soạn từ PC.
- Bấm **Tắt tự soạn** để dừng lượt tự động của nhóm, vẫn nhận việc mới. Ngắt liên kết nhóm sẽ hủy quyền tự soạn của nhóm đó. Lưu cài đặt AI sẽ dừng lượt hiện tại và tắt tự soạn trên mọi nhóm, cần bật lại nếu muốn. Không thể thu hồi dữ liệu đã chuyển tới nhà cung cấp.

### AI3 · Duyệt và sửa

- Mỗi việc chạy một lượt tại một thời điểm. Tối đa 12 lượt văn phòng đang chờ hoặc chạy. Một lượt đang chạy giới hạn 5 phút. Có thể **Dừng soạn**. Không tự chạy lại việc bị gián đoạn. Nếu mất phản hồi, mở lại Hộp việc để xem trước khi gửi lại.
- Khi xong, việc chuyển sang **Chờ duyệt**. Chọn **Xem nháp** để sao chép, **Yêu cầu sửa** kèm góp ý hoặc **Duyệt và hoàn thành**. Duyệt chỉ chốt bản trong dự án và chuyển việc thành **Đã xong**. Không tự gửi nháp sang Telegram hoặc điện thoại. Nếu lượt sửa gặp lỗi, có thể duyệt bản thành công gần nhất. Khi đổi yêu cầu hay người phụ trách, bản cũ chỉ dùng tham khảo.
- Nội dung bài được giữ trong sổ trợ lý trên máy, tách khỏi danh sách báo cáo và gắn riêng với mã dự án, mã việc. Tối đa 5 kết quả gần nhất mỗi việc. Bật nhận lệnh để xem nháp. Sổ văn phòng giữ nguyên định dạng v1. Để quay lại, tắt tự soạn, dừng lượt chờ, tắt nhận lệnh, đóng cửa sổ rồi khôi phục chương trình cũ trong cùng thư mục. Bản cũ không hiển thị các nháp mới.

### Kiểm thử nhân viên AI

- [x] Linux, Node 24.22.3. Bộ desktop đạt 173 ca, 3 ca Windows bỏ qua. Thử đổi riêng thư mục runtime từ gói nhóm cũ sang gói AI, giữ ghi chú và kiểm tra bản xem trước không chứa ghi chú chưa chọn.
- [x] Với ba yêu cầu không chỉ định người trong bảng mẫu, chọn đúng 3 người, gọi trình soạn giả 3 lần với tổng 3.113 ký tự. Một lượt đo gồm đọc sổ, tạo việc, xem trước, soạn giả và đọc kết quả của ba việc mất 376 ms tại máy thử. Không dùng số này để ước tính tốc độ AI thật.

- [x] [Kiểm thử bằng bot và AI giả](test/office-writer.test.ts). Kiểm tra yêu cầu gửi khớp bản xem trước, tách ghi chú, dự án và kênh, không lộ token bot, không chạy lại khi gửi lặp. Kiểm tra thu hồi, dừng, sửa, lỗi và duyệt đúng phiên bản.
- [x] Chromium với dữ liệu giả. Tạo việc, chọn ghi chú, xem yêu cầu, nhận việc Telegram, sửa, duyệt, đổi dự án và tắt tự soạn. Kiểm tra sáng tối từ 320 đến 1240 px.
- [ ] Windows, DPAPI, CLI đã kiểm định và Telegram thật. Chờ Owner thử. Chưa phát hành.

## Dữ liệu và quay lại

Lần đầu, ứng dụng tạo ba nhóm mẫu và sáu kỹ năng. Có thể đặt tệp cục bộ `zdesk.office-names.json` bên cạnh cấu hình trước lần chạy đầu tiên. Tệp chứa một mảng đúng ba đối tượng có `name` và tùy chọn `context`, theo thứ tự hải sản, giao hàng, cá nhân. Tệp này là văn bản thường, chỉ dùng để khởi tạo và không đưa vào Git. Sửa tên và ngữ cảnh sau đó bằng giao diện.

Sổ văn phòng tách khỏi sổ trợ lý, lịch sử việc và cấu hình cũ. Mỗi cấu hình có một sổ, dữ liệu phân theo mã dự án trong cùng sổ dành cho một Owner. Đây là cách tách ngữ cảnh khi sử dụng, không phải phân quyền giữa nhiều người dùng. Trang tổng không tải chi tiết dự án. Hệ thống kiểm tra mã người nhận và mã bản ghi trong đúng dự án, ngăn ghi đè từ cửa sổ chưa cập nhật.

Trên Windows, tệp `%LOCALAPPDATA%\PetServe\ZDesk\<mã đường dẫn cấu hình>\office.v1` dùng DPAPI theo tài khoản Windows. Giữ nguyên đường dẫn thư mục và tài khoản để mở đúng sổ. Trên Linux và macOS, tệp nằm cạnh cấu hình, thêm đuôi `.office`, dùng quyền tệp riêng và không mã hóa. Chỉ dùng dữ liệu giả khi thử.

Muốn quay lại, thoát cửa sổ thử rồi mở bản cũ ở thư mục cũ. Không cần đổi cấu hình hay chuyển dữ liệu. Sổ văn phòng vẫn nằm trên máy.

## Kiểm tra riêng khung văn phòng trước khi thêm nhóm trên Linux, Node 24.22.3

- [x] `npm test` trong desktop đạt 159 ca, 3 ca Windows bỏ qua. Sáu ca mới tại [office.test.ts](test/office.test.ts) kiểm tra phạm vi, mã lạ, trùng tên, cập nhật kỹ năng, đổi tên dự án, mở lại, dữ liệu lỗi, ghi đồng thời và API cửa sổ PC.
- [x] Chromium với dữ liệu mô phỏng. Thử các chiều rộng 320, 400, 768, 810, 960, 1080, 1440 px, sáng và tối. Thêm việc, đổi trạng thái, lưu ghi chú, sửa lời dặn, tạo dự án, gắn kỹ năng, mở lại và trở về màn hình cũ.
- [ ] Windows thật. Thử lưu, thoát, mở lại bằng cùng tài khoản và kiểm tra dấu tiếng Việt. Xem nhóm khác không có ghi chú vừa lưu.
- [ ] Owner nghiệm thu giao diện. Chưa phát hành.
