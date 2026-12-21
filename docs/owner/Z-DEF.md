# Z def · Giai đoạn 2 · Vòng chơi · 1.5.0+4034

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Đã kiểm tra bằng Flutter và bot, chờ thử trên điện thoại.** Từ Trang chủ mở **Z def** vào căn cứ. Chọn bài, xem trinh sát, mang theo đồ rồi chiến đấu. Thắng hay thua đều có thể về căn cứ dùng linh kiện ngay. Kho dữ liệu vẫn khóa. Bài thử cũ chỉ dành cho kiểm thử.

## Cách thử trên máy

- [ ] Trên tiến trình mới, mở **Chọn bài → Bài 1 · Tín hiệu lạ**. Trinh sát có 3 đợt, Lính và Chạy. Mang Súng máy, Pháo và Không kích. **Vào trận**, đặt Súng máy cột 2, Pháo cột 6 rồi **Bắt đầu**. Chỉ bấm **Đợt tiếp** mỗi lúc nghỉ. Trong kiểm thử giao diện, cách này thắng 2 sao, còn 837/1.000 máu, nhận 488 linh kiện và mở Băng.
- [ ] Mở kết quả, xem thời gian, robot hạ và chạm tường, điện dùng và dư, số quá tải, sát thương và tỉ lệ từng tháp. Băng tính bằng giây làm chậm. Thắng lại cùng số sao thì không nhân đôi và không thưởng lại sao cũ.
- [ ] Thử bài 2 trước khi nâng. Khi thua, xem một gợi ý rồi về **Căn cứ → Phòng nghiên cứu**, mở **Xuyên giáp** với 150 linh kiện. Mang theo module đó để thử lại khi gặp Giáp nặng. Đổi sang Điện chuỗi, kiểm tra màu đạn và kết quả. Nếu mua ngay sau ván 488 ở trên thì còn 338.
- [ ] Trong **Xưởng vũ khí** nâng tháp và đạn chính. Thử nâng ở **Trung tâm chỉ huy**, **Nhà máy điện** và **Xưởng cơ khí**. Mua Ụ súng để mở lần lượt cột 2 và 6 hàng 13. Thoát hẳn app, mở lại khi ngoại tuyến, so số dư, cấp, module, sao và bài đã mở.
- [ ] Thắng bài 2, 3, 4, 5 lần đầu mở lần lượt Sửa tường, Phòng không, Tia, Xung EMP. Bài 5 là tổng tấn công. Mốc mở Chương 2 chưa có bài để chơi. Khi đủ đồ, thử giới hạn 4 tháp, 1 module mỗi tháp và 2 kỹ năng.
- [ ] Thử ×1, ×2, bán, dời, đổi ưu tiên và giữ tháp để quá tải. Nguy hiểm chọn Phá tường. Phòng không nhắm Bay trước. Pháo và Băng bỏ qua Bay. Khi còn robot, đợt tiếp tục. Đưa app xuống nền rồi thử báo thức mẫu giữa trận. Game phải dừng đến khi bấm **Chơi tiếp**.

## Kiểm tra kỹ thuật

- [x] [Luật và kinh tế](../../packages/z_def/test/progression_test.dart) cộng linh kiện từ robot hạ được, 20 mỗi đợt qua và 50 khi thắng. Nhân đôi tổng này ở lần thắng đầu rồi cộng 30 mỗi sao mới. Một, hai và ba sao lần lượt cần thắng, còn ít nhất 50% và 90% máu tường. Thua giữ phần đã kiếm.
- [x] [Luật trận và phát lại](../../packages/z_def/test/chapter_rules_test.dart), [module và kỹ năng](../../packages/z_def/test/modules_test.dart), [mở từ Trang chủ](../../test/widget_test.dart), [luồng chơi và lưu lại](../../packages/z_def/test/ui_test.dart). Ảnh chuẩn gồm [căn cứ](../../packages/z_def/test/goldens/linux/base.png), [mang theo](../../packages/z_def/test/goldens/linux/loadout.png), [kết quả](../../packages/z_def/test/goldens/linux/result.png) cùng hai ảnh giai đoạn 1.
- [x] [Bot Chương 1](../../packages/z_def/test/chapter_bot_test.dart) chạy cùng sáu kiểm cũ. Trong `packages/z_def`, dùng `flutter test -r expanded` để xem bảng như CI hoặc `dart tool/balance.dart` để đo riêng.

### Lần đầu chơi Chương 1

Bot thử đặt một tháp mỗi 4 giây khi giao chiến, giữ ưu tiên mặc định, không dời và không quá tải. Sau trận bot mua theo thứ tự ưu tiên, bắt đầu bằng Cháy và Xuyên giáp.

| Bài | Lần | Kết quả | Máu tường | Nhận | Số lần nâng từ riêng tiền trận | Đã nâng cả số dư |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | Thắng | 1.000 | 518 | 3 | 3 |
| 2 | 1 | Thắng | 1.000 | 888 | 2 | 3 |
| 3 | 1 | Thắng | 1.000 | 1.154 | 11 | 11 |
| 4 | 1 | Thắng | 91 | 2.174 | 13 | 13 |
| 5 | 1 | Thua | 0 | 1.016 | 7 | 8 |
| 5 | 2 | Thắng | 703 | 2.306 | 8 | 8 |

Mốc 1–3 lần nâng ở bài 1–2 phụ thuộc món mua. Lần đầu chi 500 để mở Cháy, lên cấp 2 và mở Xuyên giáp. 18 dư cộng với 888 đủ mua tiếp ba cấp giá 350, 200 và 350. Nếu chọn các nâng cấp giá từ 30 thì có thể mua hơn ba lần. Không giới hạn số lần mua.

Ở ca riêng bài 2 giữ nguyên cách đánh, thua khi chưa nâng vẫn nhận 307. Mở hai module Súng máy, mỗi lượt chỉ mang một. Xuyên giáp giữ 1.000 máu tường, Điện chuỗi giữ 898.

### Chơi lại sau khi mở đủ đồ

Dùng 3.415 linh kiện từ ngân sách kiếm được trong chương để dựng cùng một mức nâng. Mỗi bài so 240 bộ đủ 4 tháp, 4 module và 2 kỹ năng với cùng cách xếp tháp. Xếp theo máu còn lại. Trong nhóm đồng hạng đầu, đo ván nhanh nhất từ lệnh bắt đầu đến lúc hết robot, 30 nhịp mỗi giây ở ×1, bỏ nghỉ.

| Bài | Tốt nhất | Kém nhất | Giây từng đợt ×1 | Đồng hạng đầu |
| --- | --- | --- | --- | --- |
| 1 | 3★ 1.200 | 1★ 470 | 52,1 / 53,3 / 54,7 | 192 |
| 2 | 3★ 1.200 | 0★ 0 | 54,5 / 54,7 / 54,6 / 55,4 | 196 |
| 3 | 3★ 1.200 | 0★ 0 | 54,6 / 56,5 / 55,5 / 57,5 | 176 |
| 4 | 3★ 1.200 | 0★ 0 | 55,2 / 55,4 / 60,2 / 57,7 / 56,4 | 35 |
| 5 | 3★ 1.200 | 0★ 0 | 55,5 / 54,9 / 57,2 / 56,6 / 57,6 | 14 |

Cả 5 bài vượt ngưỡng chênh lệch 1 sao hoặc 25% tường. Các bộ đồng hạng đầu có 5/5 tháp đã gây sát thương hoặc làm chậm, 10/10 module gắn trên các tháp đó và 3/3 kỹ năng đã dùng. Ion có mặt nhưng Chương 1 chưa có robot mang khiên. Hiệu ứng nhân sát thương khiên chỉ được kiểm tra với dữ liệu giả.

**Cân bằng.** Máu robot tính theo số gốc nhân lần lượt 100%, 105%, 110%, 115%, 120% ở bài 1–5, làm tròn khi xuất hiện. Giữ nguyên giá nâng, thưởng và mốc sao. Bảng bên dưới ghi riêng số đo bài thử cũ.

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
