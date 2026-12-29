# Cách Owner dùng Z mỗi ngày

[Lộ trình](../ROADMAP.md) · [Hệ thống](SYSTEM.md) · [Cách đo trên máy](VALIDATION.md)

Mỗi thay đổi bắt đầu từ một việc Owner thường làm. Xem Owner có phải rời ứng dụng đang dùng, gõ lại, sửa lỗi hoặc tắt thông báo ngoài ý muốn hay không. Đề xuất dưới đây dùng để trao đổi trước khi sửa giao diện.

## Mốc hiện tại cần giữ

- [PetOverlayView](../../lib/features/pet_overlay/pet_overlay_view.dart) đang phản ứng cục bộ khi chạm. Chạm đúp mở chat, nhấn giữ mở menu nhanh. Kéo để di chuyển. Trong menu giữ Z, **Nói** nhập chữ vào Chat, **Ra lệnh** mở lượt nghe trực tiếp. Chạm một lần giữ nguyên.
- [Gọi “Z ơi”](VOICE-WAKE.md) là lựa chọn riêng trong Cài đặt → Z nổi. Dạy ba lần, thử nhận giọng rồi bật khi cần. Chờ rung hoặc màn nghe trước khi nói. Dùng **Dừng** trên thông báo hoặc trong cài đặt. Sau khi tắt màn hình phải tự bật lại.
- [Thử V4](VOICE-V4.md) · Sau khi học tiếng gọi, có thể bật **Nói liền sau “Z ơi”** cho từng phiên trên Android 13 trở lên. Học riêng **Dừng**, **Nói lại**, **Nói ngắn thôi** để ngắt khi Z đọc. Trong Hội thoại, hỏi “Mai mình có việc gì?” rồi “Dời sang 10 giờ”. Z chỉ đề nghị nếu có đúng một việc phù hợp và sẽ đọc cả giờ cũ lẫn giờ mới trước khi xin xác nhận.
- [OverlayConstants](../../lib/core/constants/overlay_constants.dart) có ba kích thước danh nghĩa. Pet 96 × 96 dp với hình 84 dp, bong bóng 190 × 170 dp và chat 332 × 430 dp. Khi mở cửa sổ và đổi cỡ, chú ý khác biệt đơn vị của hai hàm plugin đã ghi trong tệp. Không nhân mật độ hai lần.
- [AppTheme](../../lib/core/theme/app_theme.dart) dùng BeVietnamPro, màu nhấn hổ phách `#F59E0B` và chủ đề hệ thống, sáng, tối. [Báo thức](../../lib/features/alarm/presentation/alarm_theme.dart) dùng nền tối, điểm nhấn `#E6B800`. [Bản thiết kế cũ](../../design-system/petserve-z/MASTER.md) ghi Fira và xanh lá. Khi chưa duyệt đổi nhận diện, giữ giao diện đang chạy và chỉ ra chỗ lệch nếu liên quan.
- App có hai trang: Trang chủ (thẻ Z, lưới chức năng, tổng quan) và Cài đặt (danh sách mở trang con). Nhật ký nằm trong Cài đặt › Nâng cao, lưu trên máy 7 ngày, chỉ gửi đi khi Owner bấm Xuất. Chat trong app dùng chung thành phần với overlay. Giữ “Vào app”, “Xóa hội thoại”, bản nháp và khả năng dùng app khi tắt quyền nổi.

## Bố cục đề xuất theo nơi sử dụng

| Bề mặt | Thứ tự nhìn từ trên xuống | Thao tác chính và đường lui |
|---|---|---|
| Pet thu gọn | Nhân vật, dấu trạng thái ngắn khi cần | Kéo khỏi nội dung. Chạm đúp mở chat. Ẩn từ menu hoặc Trang chủ. |
| Mini Chat | Tiêu đề để kéo, menu, thu gọn → tin gần nhất → thẻ hành động nếu có → ô nhập, mic và gửi | Gõ hoặc nói. Thu gọn giữ nháp, trả vị trí cũ và quyền chạm cho app bên dưới. |
| Trang chủ | Hiện/Ẩn Z, lưới chức năng (Chat, Máy tính, MoneyFlow, Nhạc, Báo thức, Việc, Z def, Sức khỏe), tổng quan | Một chạm mở chi tiết. Giữ ô Chat để nói luôn. Chuyển tệp nằm trong Máy tính, Lịch sử chat nằm trong Cài đặt › Google Drive và bộ nhớ. Chỉ thêm thẻ khi Owner đã chọn dùng. |
| Hôm nay | Việc quá hạn → tiếp theo → còn lại → xong, mặc định thu gọn | Xong, hoãn hoặc sửa ngay trên dòng. Xem nguồn và thời điểm đồng bộ. |
| Cài đặt | Tác vụ thường dùng → quyền tại thời điểm cần → dữ liệu, kết nối → nâng cao | Một công tắc tắt từng khả năng. Nêu rõ dữ liệu còn lại sau khi tắt. |
| Nhật ký | Thời điểm, loại tác vụ, kết quả, hành động khắc phục | Xem lý do Z làm hoặc không làm việc gì. Không hiện câu riêng, khóa hoặc ảnh. |
| Đang báo thức | Bật nhiệm vụ thì làm bài rồi xem bản tin. Với lịch chỉ đổ chuông, chạm Tắt báo thức. | Báo thức ưu tiên cao nhất. Dừng đọc thành tiếng, đóng mic, hoãn gợi ý. Giữ lối thoát khẩn cấp. |

Đề xuất thêm màn hình qua nút hoặc thẻ có sẵn trước khi mở tab mới. Trên overlay chỉ giữ một hành động chính ở mỗi bước. Danh sách dài, sửa dữ liệu và xin quyền phức tạp mở trong app. Nếu mở thất bại, giữ nguyên nội dung ở overlay.

## Các tương tác cần thử cùng Owner

| Việc | Phương án ít thay đổi nhất | Phương án thử khi được duyệt |
|---|---|---|
| [Nói với Z](VOICE-COMMANDS.md) | Giữ Z → Ra lệnh để nghe trực tiếp, giữ Z → Nói để nhập chữ trong Chat. | Bật Hội thoại khi ra lệnh trong Cài đặt → Menu giữ Z. Chạm một lần giữ hành vi cũ, chạm đúp mở Chat. |
| Sức khỏe | Nút **12 tháng** ở đầu màn, dòng **Trên Drive** cuối màn. | Chạm cột để xem số ngày. Chạm dòng đăng nhập hoặc **Mở bảng**. **Lấy lại từ Drive** cho xem trước rồi mới **Chép về**. Khi xóa hết giờ ngủ, chọn **Chỉ trên máy** hoặc **Xóa cả hai** nếu đã đăng nhập. |
| Hỏi sức khỏe | Cuối màn Sức khỏe có dòng hướng dẫn. Gợi ý “Sức khỏe:” đứng đầu Chat trong app. Z nổi không hiện hàng gợi ý. | Gõ hoặc nói câu hỏi rõ về số của mình. Nếu phiên đã đổi, Z tải lại lịch sử và giữ bản nháp để gửi lại. Chạm “Đã gửi” dưới câu trả lời để xem số và nơi nhận. Khóa “Chỉ trên máy” trong lịch sử đánh dấu tin riêng. |
| Xem nhanh công việc | Chạm “Hôm nay” trong chat | Vuốt lên nếu không gây nhầm với kéo pet. |
| Bớt che màn hình | Tự nép cạnh sau 5 giây, kéo sát mép để nép ngay. | Chạm để hiện, chạm đúp mở chat, kéo ra để di chuyển. |
| Xem video hoặc chơi game | Menu nhanh → Tạm ẩn Z. | Tự ẩn nếu Android 11 trở lên báo cả hai thanh hệ thống đang ẩn. |
| Xác nhận việc quan trọng | Thẻ hiển thị đúng đối tượng và tác động | Cho phép rút gọn riêng thao tác ít rủi ro đã chốt. Không thêm xác nhận cho việc chỉ xem. |

## Trạng thái và lời thoại mẫu

| Tình huống | Z hiển thị | Hành động |
|---|---|---|
| Giờ chưa rõ | “Bạn muốn 7 giờ sáng hay 7 giờ tối?” | Hai lựa chọn. Chưa tạo lịch. |
| Dữ liệu chưa đồng bộ | “Đây là danh sách lưu lúc 8 giờ. Z chưa kết nối được.” | Thử lại hoặc dùng danh sách hiện có. |
| Ghi chưa rõ kết quả | “Z chưa kiểm tra được việc này đã lưu chưa.” | Kiểm tra lại bằng mã yêu cầu cũ. |
| Không có việc thật | “Hôm nay bạn chưa có việc nào.” | Thêm việc. Không điền việc mẫu. |
| Muốn tắt báo thức | “Tắt lịch 6 giờ 30 từ thứ Hai đến thứ Sáu?” | “Giữ lịch” và “Tắt lịch”. Không làm im phiên đang reo. |
| Quyền bị từ chối | “Bạn vẫn có thể gõ trong chat.” | Giữ bản nháp. Chỉ mở cài đặt khi Owner chọn. |
| Đã hoàn tất | “Đã nhắc lúc 15 giờ hôm nay.” | Cho xem hoặc sửa mục vừa lưu. Chỉ báo thành công sau khi hệ thống xác nhận. |

## Quy ước nghiệm thu giao diện

- [ ] Chụp mốc cũ và bản thử bằng dữ liệu giả trên cùng kích cỡ. So số chạm, số lần rời ứng dụng và số lần nhập lại.
- [ ] Thử một tay, ở hai mép màn hình, bàn phím mở, chữ lớn, chế độ sáng/tối, xoay màn hình và quay về từ ứng dụng khác.
- [ ] Trạng thái không chỉ dựa vào màu. Nút có nhãn đọc được, vùng chạm đề xuất ít nhất 48 dp, hành động nguy hiểm tách khỏi nút thường dùng.
- [ ] Thử thu gọn lúc đang soạn, đang gửi và đang lỗi. Không mất nháp, không gửi hai lần, không chặn chạm ngoài cửa sổ.
- [ ] Với luồng mới, hỏi Owner “Dùng như cũ, giữ bản này hay chỉnh bước nào?” Ghi lựa chọn, không suy diễn sở thích từ chỉ số.
