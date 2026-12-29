# Văn phòng AI trên PC

Khung thử trên nền Z Desk 0.6. Mở bằng `npm ci`, `npm run build` rồi `npm run zdesk -- ui` trong thư mục `desktop` với Node.js 22 trở lên. Dùng được khi chưa kết nối tài khoản hay bật nhận lệnh.

## Cách dùng

- **Văn phòng AI** hiển thị tên và số lượng của từng dự án. Việc đang mở bao gồm việc chờ duyệt. Chọn một dự án hoặc bấm **Tạo dự án** để mở một nhóm trống.
- **Sửa dự án** đổi tên, hình đại diện và ngữ cảnh. Đổi tên giữ nguyên mã dự án.
- **Nhân viên** cho thêm hoặc sửa tên, vai trò, kỹ năng và lời dặn riêng. Tên được phép trùng giữa hai dự án.
- **Hộp việc** cho tạo, phân công, lọc và đổi trạng thái thủ công. Bấm một việc để mở và cập nhật.
- **Bộ nhớ** cho lưu và sửa ghi chú trong dự án đang mở. Chưa có tự học, tóm tắt hay tra cứu bằng AI.
- **Thư viện kỹ năng** dùng chung. Chỉ nhập phương pháp có thể dùng lại cho mọi dự án. Sửa kỹ năng ảnh hưởng tới các hồ sơ tham chiếu kỹ năng đó sau khi xác nhận. Dữ liệu khách hàng, giá và quy tắc riêng nên để ở Bộ nhớ hoặc Lời dặn riêng.
- **Kết nối** cho biết phần việc để sau. Không có luồng mới gửi tin, gọi AI hay chạy MCP. Các màn hình trong **Hệ thống** hoạt động riêng như trước và chưa biết dự án đang chọn.

## Dữ liệu và quay lại

Lần đầu, ứng dụng tạo ba nhóm mẫu và sáu kỹ năng. Có thể đặt tệp cục bộ `zdesk.office-names.json` bên cạnh cấu hình trước lần chạy đầu tiên. Tệp chứa một mảng đúng ba đối tượng có `name` và tùy chọn `context`, theo thứ tự hải sản, giao hàng, cá nhân. Tệp này là văn bản thường, chỉ dùng để khởi tạo và không đưa vào Git. Sửa tên và ngữ cảnh sau đó bằng giao diện.

Sổ văn phòng tách khỏi sổ trợ lý, lịch sử việc và cấu hình cũ. Mỗi cấu hình có một sổ, dữ liệu phân theo mã dự án trong cùng sổ dành cho một Owner. Đây là cách tách ngữ cảnh khi sử dụng, không phải phân quyền giữa nhiều người dùng. Trang tổng không tải chi tiết dự án. Hệ thống kiểm tra mã người nhận và mã bản ghi trong đúng dự án, ngăn ghi đè từ cửa sổ chưa cập nhật.

Trên Windows, tệp `%LOCALAPPDATA%\PetServe\ZDesk\<mã đường dẫn cấu hình>\office.v1` dùng DPAPI theo tài khoản Windows. Giữ nguyên đường dẫn thư mục và tài khoản để mở đúng sổ. Trên Linux và macOS, tệp nằm cạnh cấu hình, thêm đuôi `.office`, dùng quyền tệp riêng và không mã hóa. Chỉ dùng dữ liệu giả khi thử.

Muốn quay lại, thoát cửa sổ thử rồi mở bản cũ ở thư mục cũ. Không cần đổi cấu hình hay chuyển dữ liệu. Sổ văn phòng vẫn nằm trên máy.

## Kiểm tra trên Linux, Node 24.22.3

- [x] `npm test` trong desktop đạt 159 ca, 3 ca Windows bỏ qua. Sáu ca mới tại [office.test.ts](test/office.test.ts) kiểm tra phạm vi, mã lạ, trùng tên, cập nhật kỹ năng, đổi tên dự án, mở lại, dữ liệu lỗi, ghi đồng thời và API cửa sổ PC.
- [x] Chromium với dữ liệu mô phỏng. Thử các chiều rộng 320, 400, 768, 810, 960, 1080, 1440 px, sáng và tối. Thêm việc, đổi trạng thái, lưu ghi chú, sửa lời dặn, tạo dự án, gắn kỹ năng, mở lại và trở về màn hình cũ.
- [ ] Windows thật. Thử lưu, thoát, mở lại bằng cùng tài khoản và kiểm tra dấu tiếng Việt. Xem nhóm khác không có ghi chú vừa lưu.
- [ ] Owner nghiệm thu giao diện. Chưa phát hành.
