# Phần 3 · Nhắc việc reo chuông

**Owner hỏi (28/12):** "Kiểm tra luôn nhắc việc có chuông ko", rồi chọn "Bật riêng từng việc".

**Hiện nay:** `TaskReminders.publish()` đăng một thông báo trên kênh `z_tasks`, âm thông báo mặc định, một lần. Để máy im lặng hoặc rung thì không có tiếng. Không rung, không màn hình.

**Mục tiêu:** mỗi việc có công tắc **Reo chuông**, mặc định tắt. Bật thì tới giờ chuông reo lặp và rung tới khi bấm Xong hoặc Hoãn, kể cả khi khóa máy. Hình mẫu: `mau-nhac-viec.png`.

**Giữ nguyên:** việc không bật chuông chạy y như nay. "Nhắc trước ngày", "Nhắc đã lỡ" và nhắc MoneyFlow không reo. Giữ cách hẹn, quy tắc lặp, lịch âm và luật lỡ 30 phút.

## 1. Dữ liệu

- `z_tasks.db` lên phiên bản 4: `reminders` thêm `ring INTEGER NOT NULL DEFAULT 0`. Việc cũ là tắt. Nâng cấp giữ nguyên mọi hàng.
- `putReminder` nhận thêm `ring`. **Không gửi `ring` thì giữ giá trị cũ,** việc mới thì là tắt. "Chuyển sang mai" ở Hôm nay và các lệnh sửa bằng chat không được làm mất chuông.
- Nhánh `keepSchedule` cũng lưu được `ring`, không đổi giờ hẹn và không hủy lần đang hoãn.
- `listReminders` và `loadTasksSnapshot` trả thêm `ring`.

## 2. Lúc reo

- Reo cho lần đến hạn chính và lần sau khi Hoãn, khi trễ không quá 10 phút. Trễ hơn thì thông báo thường như nay.
- Mỗi lần đến hạn chỉ reo một lần. Đăng lại sau khởi động máy hoặc cập nhật app (`publish(restore = true)`) thì không reo, dùng thông báo thường.
- Dùng `RingService`, `RingActivity`, âm, rung, âm lượng, cuộc gọi, dự phòng và ưu tiên báo thức thật đúng như phần 1.
- **Tự tắt sau 5 phút.** Việc chưa xong thì để lại thông báo thường, im lặng, có Hoãn và Xong. Không tự đánh dấu xong.
- Trong lúc reo, mỗi việc chỉ có một thông báo là thông báo của dịch vụ. Hết reo mà chưa xử lý thì đăng thông báo thường với tag cũ.
- **Xong** và **Hoãn** đi qua đúng `TaskReminders.notification` với `id`, lần đến hạn và phiên bản, trên `TaskReminders.worker`. Tắt tiếng ngay khi bấm, không chờ ghi dữ liệu. Ghi không được vì phiên bản cũ thì để lại thông báo thường.
- Việc được xong, hoãn, sửa, chuyển ngày hoặc hủy từ nơi khác (màn Việc, Hôm nay, chat) thì chuông tắt. Đối chiếu ở cuối `publish()`: mục đang reo mà lần đến hạn không còn `posted` thì gỡ.
- `publish()` chạy trên luồng nền. Khởi động dịch vụ được từ đó, còn sự kiện Flutter phải về luồng chính.

**Nhiều thứ cùng đến giờ:** `RingService` giữ danh sách mục đang reo, gồm việc và đếm ngược, mỗi mục có hạn riêng.

- Chỉ một tiếng chuông. Màn reo và thông báo hiện mục đến trước, kèm "Còn 2 mục nữa".
- Xử lý xong mục này thì hiện mục kế, chuông reo tiếp tới khi hết danh sách.
- Danh sách lưu lại được để reo tiếp nếu tiến trình bị dựng lại. Nội dung việc đọc lại từ `z_tasks.db`, không chép tiêu đề sang kho khác.
- Vuốt bỏ thông báo khi đang reo nghĩa là tắt tiếng mục đó. Với việc thì để lại thông báo thường.

## 3. Giao diện

- **Thêm và sửa việc** (`editTaskDraft`): công tắc "Reo chuông", dòng phụ "Reo tới khi bạn bấm Xong hoặc Hoãn". Bật mà thiếu quyền thì hiện dòng Cài đặt như màn Đếm ngược. Thẻ nhắc trong chat bấm Sửa cũng ra công tắc này vì dùng chung hộp thoại.
- **Danh sách Việc:** việc có chuông hiện biểu tượng chuông, có nhãn cho trình đọc màn hình. Menu ba chấm thêm **Bật chuông** hoặc **Tắt chuông việc này**, một chạm là xong, giờ hẹn giữ nguyên.
- **Màn reo:** giờ, tên việc, ghi chú nếu có, nút **XONG**, nút **Hoãn 15 phút**, dòng chữ **Chỉ tắt chuông**. Tên dài tối đa ba dòng, ghi chú hai dòng.
- **Thông báo khi reo:** "Z nhắc bạn", tên việc, nút **Xong** và **Hoãn 15 phút**. Giữ `VISIBILITY_PRIVATE`. Màn reo toàn màn hình vẫn hiện tên việc khi máy khóa.
- **Trong chat:** đuôi câu "có chuông", "kèm chuông", "reo chuông", "đổ chuông" thì bật chuông và bỏ đuôi đó khỏi tên việc, cả khi có dấu phẩy phía trước: "nhắc mình 8 giờ tối uống thuốc, có chuông". Chỉ nhận ở cuối câu. "Nhắc mình mai sửa chuông cửa" giữ nguyên tên. Thẻ xác nhận ghi "Có chuông".

## 4. Test

**JVM:** nâng cấp từ v1, v2, v3 giữ đủ dữ liệu và `ring` bằng 0; không gửi `ring` thì giữ cũ; việc tắt chuông cho ra thông báo y như trước; bật thì vào `RingService` đúng một lần; hoãn rồi reo lại; trễ 9 và 11 phút; khởi động lại không reo; tự tắt 5 phút để lại thông báo và việc vẫn chưa xong; xong từ màn Việc và từ chat thì chuông tắt; phiên bản cũ không đổi việc; hai việc cùng giờ; việc cùng lúc với đếm ngược; báo thức thật chen vào; nhắc trước ngày không reo.

**Flutter:** công tắc khi thêm và khi sửa, sửa mỗi chuông thì gửi `keepSchedule`, menu bật tắt, "Chuyển sang mai" giữ chuông, các câu chat ở mục 3. Ảnh chuẩn cho hộp thoại và danh sách có biểu tượng.

## 5. Bài thử trên điện thoại

1. Thêm việc sau 2 phút, bật Reo chuông, khóa máy: màn sáng lên, chuông reo, bấm Hoãn.
2. Thêm việc khác không bật chuông: chỉ có thông báo như trước.
3. Nhắn Z "đếm ngược 1 phút nghỉ 10 giây làm 3 lượt", khóa máy, không bấm gì: hết lượt có chuông, hết nghỉ có tiếng ngắn, lượt cuối báo "Xong cả 3 lượt".
