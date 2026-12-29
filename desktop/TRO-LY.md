# Thử Z Desk 0.6 trên Windows

**Antigravity là AI mặc định của trợ lý.** Z Desk dùng Gemini qua tài khoản Google trong Antigravity CLI. Bạn có thể chọn Codex qua tài khoản ChatGPT. Chỉ cấu hình trên PC được đổi AI. Z Desk không tự đổi AI khi hết lượt, khi thiếu đăng nhập hoặc khi có lỗi.

## Nhân viên văn phòng

Trên bản thử bổ sung nhân viên AI, dùng cùng CLI và cùng điều kiện kiểm định như báo cáo. Sau khi lưu cấu hình AI, mở **Văn phòng AI → dự án → Hộp việc**. Chọn một việc đã có người phụ trách, bấm **AI soạn → Chuẩn bị bản nháp → Xem trước yêu cầu**. Kiểm tra mô hình và nội dung trước khi gửi. Nếu chưa đủ điều kiện chạy, có thể sao chép yêu cầu đã xem.

**Kết nối → Bật tự soạn** chỉ áp dụng cho nhóm đã ghép của dự án đang mở. Khi bật, lệnh `/giao` mới từ chủ máy có người nhận sẽ gửi yêu cầu, ngữ cảnh dự án, lời dặn và kỹ năng của người nhận đến AI đã chọn. Có thể tiêu hao hạn mức. Không tự chọn ghi chú. Bản nháp chỉ hiện trong Hộp việc trên PC. **Tắt tự soạn** ngừng lượt chờ và lượt đang làm từ nhóm đó. Lưu lại cài đặt AI sẽ tắt tự soạn của mọi nhóm. Không tự chuyển sang nhà cung cấp khác.

## Bắt đầu

1. Dừng dịch vụ nhận lệnh của bản cũ. Giữ riêng thư mục và dữ liệu của bản cũ.
2. Với gói thử Windows x64, giải nén vào thư mục mới có quyền ghi, mở **Z Desk.cmd**. Gói có Node.js 24.22.3 và mô-đun Z Desk. Giữ cửa sổ dòng lệnh khi dùng. Bản thử chưa chạy trên Windows thật.
3. Bấm **Điều khiển từ xa → Bật nhận lệnh**. Cấu hình thử dùng 127.0.0.1 để chỉ nhận trên chính máy. Muốn ghép Android, dừng nhận lệnh, dùng **Tổng quan → Sửa tệp cấu hình** và bỏ trường `listen` để trở thành `{"servers":{},"remote":{}}` trong cấu hình thử. Đăng nhập Tailscale trên hai máy, bật nhận lệnh và ghép QR. Đừng thay nội dung cấu hình đang dùng của bản cũ.
4. Mở **Việc → Kết nối**. Đánh dấu **Bật Trợ lý**, chọn các AI được phép và AI mặc định. **Thử kết nối** kiểm tra CLI, tài khoản, rồi lấy danh sách mô hình Gemini của Antigravity. Chọn mã có trong danh sách. Bấm **Lưu cài đặt**. Lưu sẽ dừng các lượt soạn đang chạy và đang chờ.
5. Trong **Trợ lý**, gõ “Tuyển An làm thư ký. Báo cáo ngắn gọn, ghi rõ việc còn vướng.” Bấm **Tuyển trợ lý** để dùng mẫu trên máy hoặc **Gợi ý bằng AI** để gửi mô tả đã xem. Xem lại lời dặn, các mục báo cáo, chọn Máy tính hoặc Telegram nếu cần. **Theo cài đặt PC** dùng AI mặc định. Lưu sau khi kiểm tra.
6. Mở **Hộp việc**, chọn An, nhập ghi chú thử, xem lại người nhận và bấm **Giao việc**. Bản nháp có số dòng nguồn. **Chỉ sửa bản này** tạo lượt sửa, **Dạy An** lưu lời dặn sau xác nhận. **Duyệt bản này** chỉ chốt nội dung. Xuất văn bản trước khi xóa. Nếu CLI bị khóa, mở việc lỗi để **Sao chép yêu cầu**.

## Tài khoản và cách ly

Không kèm tài khoản hay chính sách giả đã duyệt. Cài riêng [Antigravity CLI](https://antigravity.google/docs/cli/reference/) hoặc [Codex CLI](https://developers.openai.com/codex/noninteractive/). Đăng nhập đúng tài khoản bằng `agy login` hoặc `codex login` trong môi trường Windows được kiểm định. Không dán khóa hoặc token vào chat. Việc soạn AI có truyền nội dung đã chọn tới nhà cung cấp trực tuyến và chịu hạn mức tài khoản.

Để tránh gửi dữ liệu từ PC cá nhân vào một tác nhân có công cụ, cả hai CLI ban đầu bị khóa. Không được bỏ qua kiểm định. Nếu có MCP riêng tư, kể cả không mở được, Z Desk vẫn chặn cả hai CLI. Phần **Việc có công cụ** tiếp tục dùng cấu hình Gemini API và Claude, với bước duyệt riêng.

### Dành cho người kiểm định Windows

Kiểm chứng trên tài khoản chạy cách ly với tệp giả. Hệ điều hành và chính sách CLI phải ngăn đọc tệp ngoài, chạy shell, mở trình duyệt, nạp MCP, tiện ích, quy tắc cá nhân và gửi tới đích lạ. Thử cả lệnh thoát, đổi model, đăng nhập bằng khóa API, từ chối công cụ, hết hạn và hủy tiến trình con. Z Desk kiểm tra hồ sơ đã duyệt và dấu vân tay tệp. Ứng dụng không tự tạo tường lửa, tài khoản hay môi trường cách ly.

Sau khi kiểm chứng, người quản trị lưu biên bản tại `%ProgramData%\PetServe\verified-cli.json` với quyền ghi dành riêng cho quản trị viên. Mỗi khóa cấp ngoài là `antigravity` hoặc `codex`. Giá trị là đối tượng có các trường sau.

| Trường | Nội dung được kiểm tra |
|---|---|
| `user`, `until` | Tên người dùng Windows chạy dịch vụ và thời điểm hết hiệu lực bằng mili giây Unix. |
| `exe`, `version`, `sha256` | Đường dẫn tuyệt đối tới `agy.exe` hoặc `codex.exe`, toàn bộ dòng kết quả `--version`, SHA-256 của tệp dạng hex chữ thường. |
| `policy`, `policySha256` | Đường dẫn tuyệt đối và SHA-256 của tệp chính sách cách ly đã kiểm định. |
| `isolated`, `networkRestricted`, `noTools` | Ba kết quả kiểm chứng kiểu boolean. Chỉ giá trị đúng cho cả ba mới được nhận. |

Không có tệp, sai phiên bản, khác tài khoản, thay đổi tệp hoặc hết hạn đều chặn CLI. Cần kiểm định lại sau khi nâng cấp. Tệp biên bản chỉ ghi nhận kết quả kiểm định. Cờ trong tệp không tự tạo lớp bảo vệ.

## Từ điện thoại

- **Chat Android và Z nổi** vẫn xử lý việc điện thoại. Vào **Máy tính → Giao việc cho Z Desk**, hoặc mở Máy tính trong Mini Chat rồi chọn **Trợ lý Z Desk · Báo cáo**. Xem trước khi gửi. Việc đã nhận vẫn chạy khi rời Máy tính. Tìm lại trong **Việc gần đây**. Nháp chưa gửi chỉ giữ trong cửa sổ hiện tại.
- **Báo cáo Telegram** dùng chat riêng. Để ghi việc dự án qua nhóm, xem [Nhóm Telegram](VAN-PHONG.md#nhóm-telegram). Dùng BotFather tạo bot. Trong **Việc → Kết nối** nhập token, bấm **Lấy mã ghép**, rồi nhắn `/start <mã>` cho bot trong 5 phút. Bấm **Kiểm tra ghép** trên PC, so sánh tài khoản và mã đối chiếu, bấm **Cho phép**. Chỉ dùng ghi chú được phép gửi qua Telegram.
- Dùng `/doi`, `/giao An: nội dung`, `/viec`, `/viec B1`, `/dung B1`, `/tuyen Vy: lời dặn` hoặc `/huy`. Giao việc cần nhấn nút. Bot không nhận lệnh tắt máy hoặc duyệt công cụ. Đề nghị dạy hoặc tuyển chờ duyệt trên PC, có thể chuyển riêng đến một điện thoại đã chọn. PC phải chạy dịch vụ. Không có cổng Telegram mở ra Internet.

## Dữ liệu và quay lại

Sổ trợ lý và token bot nằm tại `%LOCALAPPDATA%\PetServe\ZDesk\<mã cấu hình>\assistants.v1`. Khóa của sổ được bảo vệ bằng DPAPI của tài khoản Windows. Giữ tối đa 50 chuỗi đã kết thúc, mỗi chuỗi tối đa 5 bản. Bản đang chờ duyệt được giữ lại. Không đưa báo cáo vào Drive, tin báo hệ thống hay lịch sử Chat thường. Tin đã đưa lên Telegram vẫn có thể còn trên Telegram.

Muốn quay lại, bấm **Ngắt Telegram** và chọn xóa token nếu cần. Bỏ **Bật Trợ lý**, lưu, rồi **Tắt nhận lệnh** trước khi dùng lại bản trước. Không cần sửa sổ cũ hoặc khóa ký. Khi lộ token, thu hồi ở BotFather.

## Chạy từ mã nguồn

Trong thư mục `desktop` dùng Node.js 22 trở lên. Chạy `npm ci`, `npm test` rồi `npm run zdesk -- ui`. Muốn đóng gói theo quy trình của repo trên Windows, chạy `npm run build:exe`. Android dùng Flutter 3.50.1 và quy trình ký hiện có. Bản này chưa phát hành hoặc ký APK.
