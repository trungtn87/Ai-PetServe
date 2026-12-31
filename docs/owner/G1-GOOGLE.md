# G1 + G2 · Kết nối Google Drive trực tiếp

Từ G1, điện thoại đọc quy tắc và lưu nhật ký chat thẳng vào Google Drive của bạn, không qua Apps Script. Từ G2, việc giao cho AI, ghi nhớ dài hạn và cấu hình AI nằm trong Google Sheet "PetServe Z dữ liệu" do app tạo trong thư mục "PetServe Z". Khi đã đăng nhập Google, app không gọi Apps Script nữa. App chỉ xin quyền `drive.file`: chỉ thấy và sửa tệp do chính app tạo. Các tệp khác trong Drive, kể cả thư mục cũ do Apps Script tạo, app không đọc được.

## Bạn làm một lần trên Google Cloud

1. Vào [console.cloud.google.com](https://console.cloud.google.com), tạo dự án tên "PetServe Z".
2. Vào APIs & Services → Library, bật **Google Drive API** và **Google Sheets API**.
3. Vào Google Auth Platform (OAuth consent screen): chọn External, để ở chế độ Testing, thêm Gmail của bạn vào Test users, thêm phạm vi `.../auth/drive.file`.
4. Vào Clients → Create client → Android:
   - Package name: `com.trungtn87.petserve`
   - SHA-1: lấy ở trang tóm tắt của lần chạy "Build Android APK" trên GitHub Actions, mục "SHA-1 cho Google Cloud". Đây là dấu vân tay công khai của chứng chỉ ký, không phải bí mật.
5. Không cần tải tệp JSON nào, không cần dán Client ID vào app.

## Trên điện thoại

1. Trên Google Drive, đổi tên thư mục cũ "PetServe Z" thành "PetServe Z (cũ)" để khỏi nhầm.
2. Nếu muốn chép dữ liệu cũ: dán [apps_script/Code.gs](../../apps_script/Code.gs) mới vào Apps Script và Deploy → Manage deployments → Edit → New version. Bản mới có thêm hành động `export_all`, chỉ đọc.
3. Cài APK mới, mở Cài đặt → thẻ **Google Drive** → **Đăng nhập Google**, chọn tài khoản, cho phép.
4. Bấm **Chuyển dữ liệu từ Apps Script**. Nếu app không còn lưu địa chỉ cũ, app hỏi Web App URL và Secret Token cho lần chép này (không lưu lại). App báo số tệp quy tắc, tin chat, việc và ghi nhớ đã chép. Bấm lại lần nữa không tạo bản trùng.
   - Với TaskQueue và MemoryCore, app giữ nguyên các dòng hiện có và chỉ thêm dòng còn thiếu. App đối chiếu theo `requestId`. Nếu dòng cũ chưa có mã, app đối chiếu thời điểm và nội dung.
   - App đọc hạn việc theo giờ Việt Nam, kể cả với dữ liệu cũ đã xuất theo giờ UTC.
   - Trang AiConfig chỉ ghi đè ô còn giá trị mặc định, nên phần bạn đã sửa trên bảng mới được giữ.
5. Mở Google Sheet "PetServe Z dữ liệu" trong thư mục để xem hoặc sửa việc, ghi nhớ (cột Active = FALSE để tắt một dòng) và cấu hình AI. Bấm **Đồng bộ ngay** trong thẻ Google Drive để app đọc lại. Từ 2.52.0, sau khi bạn xem lại ghi nhớ cũ, app không đọc trang ghi nhớ nữa. Sửa ở [Điều Z nhớ](BO-NHO-CHUNG.md).
6. Sau khi chép xong, Apps Script cũ không còn cần. Bạn có thể giữ nó làm bản lưu hoặc tự gỡ bản triển khai.
7. Trên máy tính, mở Z Desk và chọn lại thư mục "PetServe Z" mới trong Google Drive cho máy tính.

## Khi có lỗi

- **Google từ chối đăng nhập**: kiểm tra tên gói và SHA-1 trong OAuth client Android, và Gmail đã có trong Test users.
- **Cần đăng nhập Google lại**: ở chế độ Testing, Google có thể đòi đăng nhập lại sau 7 ngày. Tin chat vẫn chờ trên máy, đăng nhập lại là đẩy tiếp.
- **Không thấy rules/core.md**: nếu một trình sửa trên máy tính lưu thành tệp mới, app không thấy tệp đó. Z dùng bản quy tắc đã lưu trên máy và báo lỗi trong thẻ.
- **Bảng báo lỗi "Unable to parse range"** có thể do một trang bị đổi tên hoặc xóa. Kiểm tra tên TaskQueue, MemoryCore và AiConfig.
- **Đưa nhầm cả bảng hoặc thư mục `rules/`, `chats/` vào thùng rác** thì hãy khôi phục trên Drive trước khi đồng bộ để giữ dữ liệu cũ. Nếu mục đó vẫn thiếu khi app cần dùng, Z tìm lại hoặc tạo mục mới. Bảng mới có cấu hình mặc định, thư mục quy tắc mới có tệp mẫu. Z không tự lấy lại nội dung trong thùng rác.
- **Quay lại bản cũ**: trước khi G2 được merge, cài lại APK PetServe-Z-APK-16; Apps Script và thư mục cũ vẫn còn nguyên. Sau G2, đăng xuất Google trong app thì app quay về dùng địa chỉ Apps Script cũ nếu còn lưu.
