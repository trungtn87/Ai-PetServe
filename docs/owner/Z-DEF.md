# Z def · Giai đoạn 4 · Chương vô tận và sao lưu Drive · 1.7.0+4036

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Chờ Owner thử điện thoại.** Thắng bài 5 mở chương kế tiếp. Chương 1 giữ năm bài soạn tay. Từ Chương 2, máy lưu lịch từng robot của cả năm bài khi mở chương. Trinh sát và chơi lại dùng chính lịch đó. Biến đổi chỉ xuất hiện sau lần thắng đầu, tối đa hai biến đổi đang có và tối đa hai lần phát hiện mỗi loại trong một chương. Không cấp bù tiến hóa cho bài đã thắng trước khi cập nhật.

## Thử giai đoạn 4 trên máy

- [ ] Cập nhật tại chỗ bằng bản cùng chữ ký từ 1.6.0+4035. Tắt mạng, mở **Trang chủ → Z def**. So linh kiện, cấp, module, sao và Kho dữ liệu. Nếu đã qua bài 5, kiểm tra mở thẳng Chương 2. Nếu chưa, thử thắng bài 5 để thấy [thông báo mở chương](../../packages/z_def/test/goldens/linux/chapter_unlocked.png). Ảnh dùng một trận rút ngắn với dữ liệu giả.
- [ ] Vào [Chọn bài](../../packages/z_def/test/goldens/linux/chapter_open.png) và [trinh sát](../../packages/z_def/test/goldens/linux/chapter_scout.png). Kiểm tra Bầy sắt, bối cảnh, tốc độ +10%, hướng mở đợt và các biến đổi. Chọn chương cũ bằng mũi tên, mở lại app và so chương đang xem. Chơi lại bài đã thắng, kiểm tra cùng lịch robot, không thêm phát hiện.
- [ ] Thử Chương 3 bắt đầu với 100 điện trước cộng Kho điện, Chương 4 tường giảm 10%, Chương 5 qua đợt ngay, Chương 6 không báo hướng, Chương 7 khiên 40, Chương 8 tăng 3 điện/giây trước cộng Máy phát, Chương 9 khóa hai ô ngoài hàng cuối. Hai Ụ súng mua thêm giữ nguyên. Chương 10 có hai luật cố định, Chương 11 đổi đội hình mỗi đợt và có hai luật theo seed. Chương 12 trở lại Bầy sắt với luật thứ hai khác luật chính.
- [ ] Dùng tài khoản Google đã kết nối trong Z và tiến trình thử. Chơi một trận, mua hai nâng cấp trong 5 phút, kiểm tra dòng giờ lưu ở [căn cứ](../../packages/z_def/test/goldens/linux/drive_restore.png). Rời Z def để đẩy phần còn chờ. Trong **PetServe Z → Z def**, so `current.json` với bản ngày và tháng trong `backups`. Giữ 7 ngày và 12 tháng theo giờ Việt Nam.
- [ ] Tắt mạng, chơi và nâng cấp. Mở lại ngoại tuyến, đối chiếu số dư. Bật mạng và mở lại game hoặc chờ lần thử lại. Nếu tài khoản hay thư mục bị thay, kiểm tra cảnh báo và không có tệp ghi lẫn. Trở về đúng liên kết cũ để lưu tiếp.
- [ ] Bấm **Lấy tiến trình từ Drive**, so chương, bài, linh kiện, ngày. Chọn **Hủy** và kiểm tra máy giữ nguyên. Với bản thử có thể thay, bấm **Lấy lại**, kiểm tra `backups/before-restore.json` giữ bản trên máy trước đó. Nếu mất mạng khi ghi bản dự phòng, kiểm tra máy vẫn như cũ. Trên máy thử chưa có bản lưu, kiểm tra game tự đề nghị và vẫn đợi xác nhận.
- [ ] Chỉ với dữ liệu thử, vào **Kho dữ liệu → Chơi lại Chương 1 từ đầu**. Hủy trước, sau đó xác nhận xóa trên máy. Kiểm tra Drive giữ bản cũ, kể cả bản ngày sau khi chơi lại cùng ngày. Không gỡ app hoặc xóa dữ liệu PetServe Z.

## Đo 50 bài từ Chương 2 đến 11

- [x] [Luật, chuyển bản lưu và tính tất định](../../packages/z_def/test/endless_test.dart), [giao diện](../../packages/z_def/test/ui_test.dart), [Drive giả](../../test/z_def_drive_test.dart) và các kiểm trước. Hai kỳ vọng cũ đổi theo duyệt mới ở bài 5 gồm mở bài 6 và tiếp tục tiến hóa.
- [x] [Bot](../../packages/z_def/test/endless_bot_test.dart) in bảng từng bài trong CI với `flutter test -r expanded` tại `packages/z_def`. Bot giỏi thắng ngay 50/50, đạt ba sao 20/50. Bot kém thua lần đầu 34/50 và qua mọi bài trong hai lượt. Cả 220 đợt của bot giỏi dài 42,0–67,1 giây ở ×1, bỏ nghỉ.

Dùng mức chơi lại Chương 1 trị giá 3.415 linh kiện. Các tháp cấp 6, module cấp 1, Kho điện cấp 3, Tường dày và Máy phát cấp 2. Bot giỏi giữ cấp, giữ tiền và tiến hóa xuyên suốt 50 bài. Bộ đối chứng là bộ đứng đầu bài 5 trong 240 bộ Chương 1. Bot giỏi đổi sang Điện chuỗi, Chùm, Tên lửa đôi, Không kích và Sửa tường. Đặt Phòng không trước ở chương 4, 7, 9, Pháo trước ở chương 3, 8, còn lại đặt Súng máy trước.

Để đo cùng cấp, bot kém bắt đầu **mỗi bài trên bản sao trước trận của bot giỏi**, đặt tháp mỗi 4 giây, không quá tải. Lượt đầu dùng Xuyên giáp, Tên lửa đôi, Cháy, Không kích và Sửa tường. Nếu thua, dùng số dư và thưởng thua để nâng rồi đổi sang bộ theo chương. Các nâng cấp thử lại không chuyển sang phép đo bài kế. Cột cuối liệt kê bài hơn bộ đối chứng ít nhất 1 sao hoặc 25% máu tường tối đa tại cùng mức nâng và biến đổi.

| Chương | Sao giỏi từng bài | Kém thua lượt đầu | Lượt qua tối đa | Giây/đợt | Bài đổi đồ đạt |
|---|---|---:|---:|---|---|
| 2 · Bầy sắt | 3 3 3 2 2 | 5 | 2 | 46,6–55,0 | 2, 3, 4 |
| 3 · Thành trì di động | 3 2 2 3 2 | 5 | 2 | 45,5–56,0 | 1, 5 |
| 4 · Trời đen | 3 3 3 2 2 | 0 | 1 | 45,4–59,3 | 1–5 |
| 5 · Kẻ phá tường | 3 3 3 3 1 | 2 | 2 | 44,2–65,5 | 1, 3, 4 |
| 6 · Hai mũi giáp công | 3 3 2 2 1 | 5 | 2 | 51,9–64,0 | 1, 2, 5 |
| 7 · Lá chắn xanh | 2 3 2 2 2 | 5 | 2 | 46,0–63,4 | 2–5 |
| 8 · Cạn năng lượng | 2 2 3 1 2 | 5 | 2 | 46,9–67,1 | 2–5 |
| 9 · Tường nứt | 2 3 3 2 1 | 4 | 2 | 47,5–67,1 | 1–5 |
| 10 · Bão thép | 3 2 2 1 1 | 3 | 2 | 42,0–60,2 | 1, 3 |
| 11 · Tổng hành dinh | 2 3 2 2 1 | 0 | 1 | 42,4–65,2 | 2, 3, 5 |

**Thông số.** Giữ toàn bộ số đã duyệt. Máu 160% rồi tăng 8 điểm phần trăm mỗi bài. Ba bài đầu có 4 đợt, hai bài cuối có 5. Ngân sách mới cho bài đầu từng chương lần lượt là 940, 300, 460, 70, 400, 330, 220, 90, 120, 100 robot, tính từng con Đàn. Trong chương, cộng 10 mỗi bài rồi nhân số đợt chia 4 và làm tròn xuống bội 10. Mỗi đợt có 70% robot chính, riêng Tổng hành dinh có cả sáu loại chính. Vòng sau dùng lại kịch bản theo thứ tự và hai luật khác nhau, giữ luật đầu nếu kịch bản đã có luật cố định.

**Dữ liệu và quay lại.** Máy là bản chính. Mở rộng `z_def.save.v2` bằng chương và lịch đã tạo, vẫn đọc v1. Chỉ sao lưu tiến trình qua Drive của Z, không dùng Hub, trí nhớ trò chuyện hoặc AI. Nếu cần quay lại, giữ bản sao và dùng build cao hơn có trình đọc tiến trình mới. Bản 4035 không hiểu bài sau Chương 1. Chưa thử trên thiết bị hay Drive thật.

**Hoãn** Gemini soạn chương, các trùm kể cả MOTHER-01, lời ngoài câu soạn sẵn, mệnh lệnh chiến thuật, nghiên cứu ngược, tháp và robot mới, âm thanh.

# Z def · Giai đoạn 3 · Robot tiến hóa · 1.6.0+4035

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Đã kiểm tra bằng Flutter và bot, chờ Owner thử điện thoại.** Mỗi lần thắng lần đầu bài 1–4 có thể làm robot ở bài kế tiếp thay đổi. Nếu không còn biến đổi phù hợp mà người chơi có cách trị, lịch sử giữ nguyên. Bài đã mở giữ cấu hình cũ, kể cả khi chơi lại để kiếm linh kiện.

## Thử giai đoạn 3 trên máy

- [ ] Cập nhật tại chỗ từ 1.5.0 bằng bản cùng chữ ký. Mở **Trang chủ → Z def** ngoại tuyến. So linh kiện, cấp tháp, đạn, module, kỹ năng, bị động, sao và bài mở trước và sau khi mở lại app. Bài đã thắng ở bản cũ không được cấp biến đổi hồi tố.
- [ ] Vào **Căn cứ → Kho dữ liệu**, cuộn xuống cuối và bấm **Chơi lại Chương 1 từ đầu**. Đọc [hộp xác nhận](../../packages/z_def/test/goldens/linux/reset_confirmation.png), chọn **Hủy** rồi mở lại Z def. Kiểm tra tiến trình và lịch sử vẫn như cũ.
- [ ] **Chỉ thử trên tiến trình có thể bỏ.** Bấm lại nút trên và chọn **Xóa và chơi lại**. Thao tác này không thể hoàn tác. Kiểm tra căn cứ có 0 linh kiện, 0 sao, chỉ mở bài 1, đồ về mặc định và Kho dữ liệu trống. Thoát hẳn app rồi mở lại, kiểm tra tiến trình cũ không trở lại và dữ liệu khác của PetServe Z vẫn còn.
- [ ] Trên tiến trình mới, vào bài 1 với đồ mặc định. Đặt Súng máy cột 2, Pháo cột 6. Chỉ bấm **Bắt đầu** và **Đợt tiếp**. [Phát hiện tiến hóa](../../packages/z_def/test/goldens/linux/discovery.png) báo **Tản hàng** vì Pháo gây 68% sát thương tháp. Kiểm tra **Xem robot** và **Tiếp tục** để thấy 2 sao, 222 linh kiện và Băng. Có thể thử **Đến Xưởng** trên lần phát hiện sau.
- [ ] Trên tiến trình mới khác, dùng toàn Súng máy, đặt đều hai cánh. Khi thắng, kiểm tra **Giáp +3**. Vào bài 2, xem trinh sát trước khi chọn đồ, so bộ cũ với Pháo hoặc Xuyên giáp. Quan sát [màu tím và dấu riêng ở ×2](../../packages/z_def/test/goldens/linux/evolved_battle.png).
- [ ] Thua một lần, chơi lại bài đã thắng, kiểm tra trinh sát và [Kho dữ liệu](../../packages/z_def/test/goldens/linux/archive.png). Lịch sử không tăng. Thắng bài mới, kiểm tra ngày, lý do và cách trị. Mở lại app rồi kiểm tra bài cũ. Bài 5 không sinh biến đổi mới.
- [ ] Thử đưa app xuống nền và chen báo thức mẫu. Kiểm tra game dừng tới khi bấm **Chơi tiếp** và dấu tím vẫn dễ phân biệt trên máy.

## Luật và bằng chứng

- [x] [Thống kê, chọn và phát lại](../../packages/z_def/test/evolution_test.dart) tính cả thua và chơi lại trong 3 trận kết thúc gần nhất. Cộng sát thương theo loại tháp rồi tính phần trăm. Ghi nhịp làm chậm, lượt xây theo loại và cột, quá tải, lượt dùng từng kỹ năng, thời gian trung bình từ xuất hiện đến bị hạ theo loại robot.
- [x] Khi nhiều điều kiện cùng đúng, xét cánh có ít nhất 75% lượt đặt trong tối thiểu 2 lượt, rồi thời gian chậm trung bình từ 30 giây robot mỗi trận, rồi loại tháp dẫn đầu. Bỏ qua biến đổi đang hoạt động, đã xuất hiện hai lần hoặc thiếu cách trị đã mở. Hai lần phát hiện gần nhất trước bài quyết định cấu hình. Mỗi đợt phân khoảng một phần ba robot gốc, giới hạn 20–35%, mỗi con một dấu. Hai robot con mỗi con có 25% máu tối đa của mẹ làm tròn lên, không tách tiếp, không cho thêm điện hay linh kiện. Giáp +3 vẫn nhận ít nhất 1 sát thương mỗi phát.
- [x] [Giao diện và ảnh chuẩn](../../packages/z_def/test/ui_test.dart) bao gồm mở Kho, trinh sát, ba nút phát hiện, chơi lại và bàn đấu ×2. [Chuyển khóa lưu](../../test/z_def_storage_test.dart) kiểm tra cả bản hỏng. Khi mở Z def lần đầu, kiểm tra v1 rồi ghi `z_def.save.v2`, giữ nguyên `z_def.save.v1`. Bản hỏng có cảnh báo, chưa ghi đè khi mở.
- [x] [Bot giai đoạn 3](../../packages/z_def/test/evolution_bot_test.dart) chạy cùng các kiểm giai đoạn 1 và 2. Trong `packages/z_def` chạy `flutter test -r expanded` như CI hoặc `dart tool/balance.dart` để xem bảng. Giữ nguyên thông số đã duyệt và năm tệp bài.

### Bot kém đổi đồ theo trinh sát

Khởi đầu từ 0 linh kiện. Bot đặt một tháp mỗi 4 giây, không quá tải hay dời. Bộ cố định là Súng máy, Pháo, Không kích. So ở cùng lượt thắng của bot đổi đồ, cùng cấp nâng, seed và cấu hình. Bot đổi đồ dùng Súng máy gắn Xuyên giáp khi gặp Tản hàng ở bài 2, thêm lại Pháo và Sửa tường từ bài 3, bổ sung Phòng không từ bài 4.

| Bài | Biến đổi đã có | Lượt thắng | Cố định | Đổi đồ | Tường tối đa |
|---|---|---:|---:|---:|---:|
| 1 | Chưa có | 1 | 3★ 1.000 | 3★ 1.000 | 1.000 |
| 2 | Tản hàng | 1 | 1★ 102 | 3★ 1.000 | 1.000 |
| 3 | Giáp +3, Tản hàng | 1 | 3★ 1.000 | 3★ 1.000 | 1.000 |
| 4 | Giáp +3, Tản hàng | 2 | 0★ 0 | 2★ 600 | 1.000 |
| 5 | Giáp +3, Tản hàng | 2 | 0★ 0 | 1★ 229 | 1.500 |

Hai lần phát hiện khác nhau, sau bài 1 và 2. Bài 4 và 5 chênh lần lượt 2 và 1 sao. Trường hợp thay cũ và xuất hiện lại lần hai được thử riêng bằng thống kê giả.

### Đo riêng từng biến đổi

So có và không có biến đổi trên 20 seed, mỗi nhóm 12 robot ở mức 120% máu. Đo số robot gốc dọn được mỗi phát, kể cả công dọn con, với Súng máy cấp 1 hoặc Phòng không cấp 6 đánh Bay. Với Băng đo quãng đường giữ lại sau 17 giây, Pháo đo sát thương phát đầu vào cụm, cánh yếu đo sát thương Súng máy tới giây 32 hoặc hết trận. Đây là phép thử cô lập. Cột cuối là trận bài 5 riêng cho từng biến đổi với bot giỏi dùng đồ mua từ số linh kiện bot kém đã kiếm trong chương.

| Biến đổi | Hiệu suất giảm | Cách trị đã thử | Tường trên 1.500 |
|---|---:|---|---:|
| Giáp +3 | 18,18% | Xuyên giáp | 2★ 1.333 |
| Khiên 60 | 22,86% | Điện chuỗi | 2★ 1.012 |
| Miễn chậm 50% | 16,67% | Pháo | 3★ 1.500 |
| Chia đôi khi chết | 25,00% | Pháo Chùm | 3★ 1.428 |
| Tản hàng | 31,25% | Súng máy | 3★ 1.500 |
| Dồn vào cánh yếu | 33,33% | Đổi tháp giữa hai đợt | 2★ 988 |

**Dữ liệu và quay lại.** Chỉ lưu trên máy, không thêm quyền, gọi mạng, gửi AI hay lên Drive. **Xóa và chơi lại** chỉ xóa `z_def.save.v1` và `z_def.save.v2`. Hoàn tác PR bằng build tương thích có số cao hơn. Bản cũ chỉ đọc được mốc v1 nếu mốc đó vẫn còn. Hoàn tác PR không khôi phục tiến trình đã xóa. Không gỡ app hay xóa dữ liệu ứng dụng.

**Hoãn** đội hình đặt tên, lời Z ngoài câu soạn sẵn, mệnh lệnh chiến thuật, MOTHER-01, nghiên cứu ngược, phối hợp tháp, âm thanh, Gemini và sao lưu Drive.

## Giai đoạn 2 · Vòng chơi · 1.5.0+4034

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Ghi nhận của bản 4034.** Từ Trang chủ mở **Z def** vào căn cứ. Chọn bài, xem trinh sát, mang theo đồ rồi chiến đấu. Thắng hay thua đều có thể về căn cứ dùng linh kiện ngay. Kho dữ liệu vẫn khóa. Bài thử cũ chỉ dành cho kiểm thử.

## Cách thử trên máy

- [ ] Trên tiến trình mới, mở **Chọn bài → Bài 1 · Tín hiệu lạ**. Trinh sát có 3 đợt, Lính và Chạy. Mang Súng máy, Pháo và Không kích. **Vào trận**, đặt Súng máy cột 2, Pháo cột 6 rồi **Bắt đầu**. Chỉ bấm **Đợt tiếp** mỗi lúc nghỉ. Trong kiểm thử giao diện, cách này thắng 2 sao, còn 837/1.000 máu, nhận 222 linh kiện (52 từ robot, 60 qua đợt, 50 thắng, 60 sao mới) và mở Băng.
- [ ] Mở kết quả, xem thời gian, robot hạ và chạm tường, điện dùng và dư, số quá tải, sát thương và tỉ lệ từng tháp. Băng tính bằng giây làm chậm. Thắng lại cùng số sao và hạ đủ robot ở bài 1 thì nhận 162 linh kiện.
- [ ] Thử bài 2 trước khi nâng. Khi thua, xem một gợi ý rồi về **Căn cứ → Phòng nghiên cứu**, mở **Xuyên giáp** với 150 linh kiện. Mang theo module đó để thử lại khi gặp Giáp nặng. Đổi sang Điện chuỗi, kiểm tra màu đạn và kết quả. Nếu mua ngay sau ván 222 ở trên thì còn 72.
- [ ] Trong **Xưởng vũ khí** nâng tháp và đạn chính. Thử nâng ở **Trung tâm chỉ huy**, **Nhà máy điện** và **Xưởng cơ khí**. Mua Ụ súng để mở lần lượt cột 2 và 6 hàng 13. Thoát hẳn app, mở lại khi ngoại tuyến, so số dư, cấp, module, sao và bài đã mở.
- [ ] Thắng bài 2, 3, 4, 5 lần đầu mở lần lượt Sửa tường, Phòng không, Tia, Xung EMP. Bài 5 là tổng tấn công. Mốc mở Chương 2 chưa có bài để chơi. Khi đủ đồ, thử giới hạn 4 tháp, 1 module mỗi tháp và 2 kỹ năng.
- [ ] Thử ×1, ×2, bán, dời, đổi ưu tiên và giữ tháp để quá tải. Nguy hiểm chọn Phá tường. Phòng không nhắm Bay trước. Pháo và Băng bỏ qua Bay. Khi còn robot, đợt tiếp tục. Đưa app xuống nền rồi thử báo thức mẫu giữa trận. Game phải dừng đến khi bấm **Chơi tiếp**.

## Kiểm tra kỹ thuật

- [x] [Luật và kinh tế](../../packages/z_def/test/progression_test.dart) chia đôi tổng linh kiện từ robot hạ trong cả trận, làm tròn xuống cả khi thắng lẫn khi thua. Cộng 20 mỗi đợt qua, 50 khi thắng và 30 mỗi sao mới. Bỏ nhân đôi lần thắng đầu. Một, hai và ba sao lần lượt cần thắng, còn ít nhất 50% và 90% máu tường. Thua giữ phần đã kiếm.
- [x] [Luật trận và phát lại](../../packages/z_def/test/chapter_rules_test.dart), [module và kỹ năng](../../packages/z_def/test/modules_test.dart), [mở từ Trang chủ](../../test/widget_test.dart), [luồng chơi và lưu lại](../../packages/z_def/test/ui_test.dart). Ảnh chuẩn gồm [căn cứ](../../packages/z_def/test/goldens/linux/base.png), [mang theo](../../packages/z_def/test/goldens/linux/loadout.png), [kết quả](../../packages/z_def/test/goldens/linux/result.png) cùng hai ảnh giai đoạn 1.
- [x] [Bot Chương 1](../../packages/z_def/test/chapter_bot_test.dart) chạy cùng sáu kiểm cũ. Trong `packages/z_def`, dùng `flutter test -r expanded` để xem bảng như CI hoặc `dart tool/balance.dart` để đo riêng.

### Lần đầu chơi Chương 1

Hai bot bắt đầu riêng từ 0 linh kiện và chỉ dùng đồ đã mở. Mỗi ô thưởng dưới đây tính riêng trận thắng đầu của bài, không cộng dồn linh kiện các lần thua.

| Bài | Máu robot | Bot kém thắng ở lượt | Tường còn | Linh kiện | Bot giỏi thắng ở lượt | Tường còn | Linh kiện |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 100% | 1 | 1.000/1.000 | 252 | 1 | 1.000/1.000 | 252 |
| 2 | 120% | 3 | 934/1.000 | 354 | 1 | 932/1.000 | 354 |
| 3 | 135% | 1 | 1.000/1.000 | 421 | 1 | 1.000/1.000 | 421 |
| 4 | 145% | 4 | 166/1.000 | 641 | 1 | 1.200/1.200 | 701 |
| 5 | 145% | 4 | 227/1.400 | 669 | 1 | 729/1.400 | 707 |

**Bot kém** đặt một tháp mỗi 4 giây khi giao chiến, giữ ưu tiên mặc định, không dời hay quá tải. Bot vẫn ưu tiên mua Cháy và Xuyên giáp. Bot thua lượt đầu ở 3 trong 4 bài từ bài 2, có nâng cấp sau mỗi trận thua và qua từng bài trong tối đa 4 lượt. Các lần thua bài 2 nhận 169 và 169 linh kiện, bài 4 nhận 487, 517 và 525, bài 5 nhận 527, 542 và 562.

**Bot giỏi** ra lệnh mỗi giây, dùng ưu tiên Nguy hiểm cho Súng máy và quá tải khi đã đặt đủ tháp. Bài 1–3 dùng Súng máy và Pháo. Từ bài 4 đặt lần lượt Pháo, Súng máy và Phòng không. Kế hoạch nâng cấp chuẩn được đặt trước, chi từ số dư sau từng bài và chỉ chơi một lượt mỗi bài.

| Sau bài | Món mua hoặc cấp mục tiêu |
| --- | --- |
| 1 | Xuyên giáp 1, Súng máy 3 |
| 2 | Cháy 1, Pháo 3, Súng máy 5 |
| 3 | Tên lửa đôi 1, Phòng không 3, Kho điện 2, Tường dày 2, Máy phát 2 |
| 4 | Súng máy 6, Pháo 5, Phòng không 5, Tường dày 4 |

Cả hai bot đạt khoảng 200–300 linh kiện ở bài 1 và 280–420 ở bài 2. Trong ca riêng bài 2, bot chưa nâng thua và nhận 168. Thử hai cách chi 150 trên hai bản sao cùng số dư. Xuyên giáp giữ 906 máu tường, Điện chuỗi giữ 525.

### Chơi lại sau khi mở đủ đồ

Dùng 3.415 linh kiện từ ngân sách bot kém kiếm được trong chương để dựng cùng một mức nâng. Mỗi bài so 240 bộ đủ 4 tháp, 4 module và 2 kỹ năng với cùng cách xếp tháp. Xếp theo máu còn lại. Trong nhóm đồng hạng đầu, đo ván nhanh nhất từ lệnh bắt đầu đến lúc hết robot, 30 nhịp mỗi giây ở ×1, bỏ nghỉ.

| Bài | Tốt nhất | Kém nhất | Giây từng đợt ×1 | Đồng hạng đầu |
| --- | --- | --- | --- | --- |
| 1 | 3★ 1.200 | 1★ 470 | 52,1 / 53,3 / 54,7 | 192 |
| 2 | 3★ 1.200 | 0★ 0 | 52,5 / 54,7 / 54,8 / 55,3 | 194 |
| 3 | 3★ 1.200 | 0★ 0 | 54,8 / 56,8 / 55,8 / 57,8 | 180 |
| 4 | 3★ 1.200 | 0★ 0 | 55,0 / 54,4 / 60,8 / 57,7 / 59,5 | 6 |
| 5 | 2★ 1.003 | 0★ 0 | 55,6 / 56,9 / 58,6 / 57,6 / 63,4 | 2 |

Cả 5 bài vượt ngưỡng chênh lệch 1 sao hoặc 25% tường. Các bộ đồng hạng đầu có 5/5 tháp đã gây sát thương hoặc làm chậm, 10/10 module gắn trên các tháp đó và 3/3 kỹ năng đã dùng. Ion có mặt nhưng Chương 1 chưa có robot mang khiên. Hiệu ứng nhân sát thương khiên chỉ được kiểm tra với dữ liệu giả.

**Cân bằng ngày 21/12/2026 lúc 22:00.** Bắt đầu với 100/120/135/150/160%. Bot kém chưa qua bài 4 sau 5 lượt ở 150%. Khi bài 4 về 145%, bot vẫn thua bài 5 sau 5 lượt ở 160%, 155% và 150%. Chọn 145% cho cả hai bài cuối. Máu làm tròn khi robot xuất hiện. Giữ nguyên giá nâng, mốc sao và bài thử cũ.

**Dữ liệu và quay lại.** Chỉ lưu một chuỗi JSON trong `z_def.save.v1` trên máy. Nếu bản lưu hỏng, game báo lỗi và dùng tiến trình mới trong bộ nhớ, ghi lại khi có thay đổi. Giữ nguyên `z_def.best.v1` và dữ liệu Giữ Cổng. Không thêm quyền, gọi mạng, gửi AI hay sao lưu Drive. Muốn quay lại, hoàn tác PR trên build tương thích có số cao hơn. Giữ dữ liệu, tránh gỡ app vì sẽ mất tiến trình.

## Giai đoạn 1 · Bài thử một trận · 1.4.0+4029

[Lộ trình](../ROADMAP.md) · [Quyết định ngày 21/12/2026](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Ghi nhận của bản 4029.** Trang chủ → **Z def** mở thẳng bàn dọc 7 × 14. Mục tiêu là hạ hết robot ở cả bốn đợt khi tường vẫn còn máu. Một ván của bot giỏi mất khoảng 3 phút 35 giây ở ×1 nếu bỏ qua nghỉ.

### Thử trên điện thoại ở bản 4029

- [ ] Mở bài thử, chờ hơn một phút. Tường vẫn 1.000 máu, còn 150 điện. Chạm ô + ở hàng cuối rồi chọn từng tháp để so vùng bắn. Cột 4 là lõi, không đặt được.
- [ ] Đặt Súng máy ở cột 2 và 6. Bấm **Bắt đầu**. Chuyển ×1 và ×2. Đủ 100 điện thì thử đặt Pháo ở cột 3. Thử Băng trong ván khác để kiểm tra vùng làm chậm.
- [ ] Chạm tháp đang bắn rồi chạm lại hoặc bấm tên ưu tiên để đổi lần lượt. **Tập trung** cho phép chọn một robot. Khi nó chết, tháp trở về **Gần nhất**. **Nguy hiểm** nhắm robot gây nhiều sát thương tường mỗi giây nhất.
- [ ] Giữ tháp khi giao chiến. Với 50 điện, Súng máy bắn nhanh gấp đôi 6 giây, Pháo bắn ngay 3 quả, Băng đóng băng 2 giây. Thử giữ lại trước khi hết 20 giây. Bấm **Không kích** rồi chạm một hàng có robot, kiểm tra hồi 40 giây.
- [ ] Thử **Dời** vào ô trống khi đánh, mất 25 điện và tháp ngừng 2 giây. Bán nhận lại nửa giá, kể cả 37,5 điện của Băng. Trong thời gian nghỉ, dời hoặc đổi chỗ hai tháp miễn phí được một lần. Bấm **Đợt tiếp** hoặc chờ hết giờ.
- [ ] Chuyển ứng dụng và thử báo thức mẫu giữa ván. Chuông và nhiệm vụ vẫn hoạt động. Quay lại, tường và điện đứng yên tới khi bấm **Chơi tiếp**.
- [ ] Kiểm tra khi còn robot sau 70 giây, ván vẫn đánh tiếp. Nếu hạ con cuối bằng Không kích hoặc quá tải Pháo, kiểm tra chuyển sang nghỉ hoặc thắng ngay.
- [ ] Thử cả thắng và thua. Đối chiếu tường, điện và từng tháp kể cả tháp đã bán. Băng tính tổng số giây từng robot bị làm chậm. Bấm **Chơi lại**, thoát rồi mở lại. Kỷ lục tốt nhất vẫn còn. Kiểm tra độ mượt và nhiệt máy qua bốn đợt.

### Luật và số đo

Giữ nguyên các chỉ số trong yêu cầu. Lịch ra quân và thưởng nằm trong [config.json](../../packages/z_def/assets/config.json). Mỗi nhóm ghi giây bắt đầu, cột, loại, số nhóm và khoảng cách tính theo phần mười giây. Mỗi robot lệch 0–3 nhịp theo seed. Chạy chọn cột có tổng hỏa lực thấp nhất lúc xuất hiện. Một nhóm Đàn gồm 10 con.

Các giá trị chọn cho bài thử gồm nghỉ 10 giây và thưởng mỗi Lính / Chạy / Giáp nặng / Đàn lần lượt 2 / 2 / 6 / 1 điện. Giáp trừ 5 mỗi lần trúng, kể cả Không kích. Hồi chiêu tính theo thời gian giao chiến. Sau khi tất cả robot của đợt đã xuất hiện, hạ con cuối là vào nghỉ ngay hoặc thắng nếu đang ở đợt 4. Qua 70 giây mà còn robot thì vẫn tiếp tục giao chiến. Tường vỡ thì thua ngay.

Mục tiêu 40–70 giây ở ×1 chỉ dùng để kiểm tra cân bằng với bot giỏi. Test đo số nhịp giữa các lần bắt đầu đợt và tới khi thắng, chia cho 30 để ra giây. Nhóm 14 robot Chạy cuối đợt 4 bắt đầu ở giây 35, muộn hơn 5 giây so với bản đầu. Chỉ số tháp và robot giữ nguyên.

Chạy trong `packages/z_def` với Flutter 3.50.1.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test -r expanded
dart run tool/balance.dart
```

- [x] [Test luật](../../packages/z_def/test/core_rules_test.dart) và [phát lại](../../packages/z_def/test/balance_test.dart) cùng seed, cùng lệnh ở 30 nhịp/giây.
- [x] [Test giao diện](../../packages/z_def/test/ui_test.dart) với ảnh chuẩn Linux khi [chuẩn bị](../../packages/z_def/test/goldens/linux/prepare.png), [giao chiến](../../packages/z_def/test/goldens/linux/battle.png) và [thắng](../../packages/z_def/test/goldens/linux/result.png).
- [x] [Test Trang chủ và kỷ lục](../../test/widget_test.dart) trên bản sao dùng SQLite hệ thống. Cấu hình SQLCipher của app giữ nguyên, cần CI kiểm tra toàn app.
- [x] [Bot đo](../../packages/z_def/lib/core/balance_bot.dart) dùng seed ván 1 như màn chơi, ra lệnh mỗi giây, bỏ qua nghỉ. 200 lượt ngẫu nhiên dùng seed xáo 17, thay thứ tự ô và loại tháp, giữ ưu tiên mặc định, vẫn dùng quá tải và Không kích.

| Tiêu chí | Kết quả cục bộ |
|---|---|
| Bot giỏi thắng, còn từ 300 máu | 464/1.000 |
| Bỏ quá tải mất thêm ít nhất 150 máu hoặc thua | Thua đợt 4 |
| Ưu tiên mặc định, không dời mất thêm ít nhất 100 máu | Còn 176, mất thêm 288 |
| Dư trên 200 điện liên tục tối đa 20 giây | 0 giây |
| Ngẫu nhiên thắng tối đa 20/200 | 19/200 (9,5%) |
| Mỗi đợt 40–70 giây ở ×1 | 46,4 · 53,6 · 55,5 · 59,0 giây |

### Dữ liệu và quay lại

Chỉ ghi số máu tường cao nhất khi thắng vào SharedPreferences `z_def.best.v1`. Bản ghi lệnh nằm trong RAM. Không đọc, ghi hay hiện `giu_cong.records.v1`. Không thêm quyền Android, gọi mạng, gửi AI hay đồng bộ Drive. Muốn quay lại, hoàn tác PR và tạo build mới tương thích, giữ dữ liệu ứng dụng trên máy.

**Hoãn** Căn cứ, Xưởng, linh kiện, lưu tiến trình, Phòng không, Tia, module đạn, kỹ năng khác, robot Bay và Phá tường, robot tiến hóa, lời của Z, mệnh lệnh chiến thuật, trùm, âm thanh và Gemini.
