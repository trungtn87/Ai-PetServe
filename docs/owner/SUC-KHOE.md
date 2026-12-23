# Sức khỏe · Đạp xe có bản đồ và bước chân · 2.5.0+4044

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Trải nghiệm](UX.md)

Mở từ ô **Sức khỏe** ở Trang chủ, hoặc bật mục **Đạp xe** trong Cài đặt → Z nổi → Menu giữ Z (mặc định tắt).

## Đạp xe

- **Bắt đầu chuyến đạp** rồi **Kết thúc**, trong app hoặc trên thông báo. Khóa màn hình hay mở app khác vẫn ghi.
- Lần đầu Z xin quyền vị trí. Chọn **Trong khi dùng ứng dụng** và **Chính xác**. Z không xin vị trí Luôn cho phép.
- Trên máy Xiaomi, đặt pin của PetServe thành **Không hạn chế**, nếu không máy có thể tắt Z giữa chuyến.
- Z bỏ vị trí sai quá 30 m, điểm nhảy xa và dao động khi đứng yên. Mất GPS quá 30 giây thì bắt đầu đoạn mới, bản đồ vẽ nét đứt và **không cộng km đoạn đó**.
- Z bị tắt khi đang ghi: mở lại chọn **Ghi tiếp** hoặc **Kết thúc**. Tối đa mất khoảng 15 giây cuối.
- Chuyến dưới 200 m được hỏi lưu hay bỏ. Quên bấm Kết thúc thì Z tự dừng sau 12 giờ.
- Tốc độ trung bình tính cả lúc dừng.

## Bản đồ

- Nền đường phố lấy từ OpenStreetMap khi mở xem một chuyến. Không tải khi đang đạp, không tải trước cả vùng.
- Ảnh bản đồ giữ khoảng 50 MB. Bản đồ dọn ảnh cũ mỗi lần mở app, nên trong một lần xem có thể vượt một chút. Xóa bằng menu ba chấm → **Xóa ảnh bản đồ đã tải**.
- Không có mạng thì đường đi hiện trên nền trơn, km và thời gian vẫn đủ.
- Máy chủ bản đồ chỉ thấy vùng đang xem, địa chỉ mạng và tên app PetServeZ. Không nhận đường đi, km hay bước chân.

## Bước chân

- Đọc từ Health Connect mỗi lần mở màn: hôm nay, 7 ngày, 30 ngày. Nhiều app cùng đếm thì Health Connect tự gộp.
- Android 13 trở xuống cần cài app Health Connect. Từ Android 14 có sẵn trong máy.
- Chưa có số liệu thì ghi rõ, không hiện số 0.
- Mục tiêu bước đặt trong menu ba chấm, để trống là không dùng.

## Dữ liệu

| Dữ liệu | Ở đâu |
|---|---|
| Chuyến đạp và đường đi | `rides.db` trên máy. Xóa chuyến là xóa luôn đường đi |
| Bước chân | Chỉ đọc để hiện, không chép lại |
| Mục tiêu bước | Cài đặt của app trên máy |

Không có phần nào lên Drive, gửi Gemini, Claude hoặc ghi vào nhật ký. Gỡ Z hoặc đổi máy là mất lịch sử đạp.

Quyền mới: `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `health.READ_STEPS`. Thư viện mới: `flutter_map`, `latlong2`, `connect-client`. Android tối thiểu tăng từ 7 lên 8.

## Để sau

Cân nặng, giấc ngủ, nhịp tim, huyết áp, calo, nhắc vận động, tự nhận ra chuyến đạp, sao lưu Drive.

## Thử trên điện thoại

- [ ] Cài đè, mở Trang chủ và ô Sức khỏe.
- [ ] Cho quyền bước chân, so số hôm nay với Health Connect.
- [ ] Bắt đầu chuyến, cho quyền vị trí, chờ thông báo hiện km.
- [ ] Đạp một đoạn đã biết độ dài, khóa màn hình giữa chừng, mở app khác vài phút. So km và đường vẽ trên bản đồ.
- [ ] Bật chế độ máy bay, mở lại chuyến: vẫn thấy đường đi, km và thời gian.
- [ ] Đặt một báo thức reo khi đang ghi: chuông và nhiệm vụ như cũ, chuyến không mất.
- [ ] Vuốt Z khỏi ứng dụng gần đây khi đang ghi: thông báo còn, km vẫn tăng.
- [ ] Từ chối từng quyền: màn nói rõ thiếu gì, phần còn lại vẫn chạy.
- [ ] Bật mục Đạp xe trong Menu giữ Z, giữ Z rồi chạm: mở đúng màn Sức khỏe.

Quay lại: hoàn nguyên PR rồi dựng bản có số cao hơn. `rides.db` còn trên máy, bản cũ bỏ qua tệp này.
