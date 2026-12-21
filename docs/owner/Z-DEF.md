# Z def · Giai đoạn 2 · Vòng chơi · 1.5.0+4034

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md)

**Đang làm, chưa thể chơi Chương 1 trên điện thoại.** Bản nháp vào căn cứ. Chọn bài hiện thông báo chưa có dữ liệu. Các nhà chưa có danh mục nâng cấp trong app. Bài thử giai đoạn 1 chỉ còn dùng để kiểm tra. Chưa có bảng trong `z-def-thiet-ke.md` để đối chiếu nên các ca có chỉ số giả chỉ kiểm tra cơ chế.

## Những gì đã kiểm tra

- [x] [Luật và thu chi](../../packages/z_def/test/progression_test.dart) kiểm tra giá 30/42/59/82/115/161/226/316/443, module 150/200/350, giới hạn mang theo, mở bài sau chiến thắng, mốc 50% và 90%. Tạm tính gấp đôi tổng linh kiện hạ robot, qua đợt và thắng trong lần thắng đầu, sau đó cộng 30 cho mỗi sao mới.
- [x] [Lưu trên máy](../../test/widget_test.dart) dùng một chuỗi JSON ở `z_def.save.v1`. Khi mở bản hỏng, báo trên màn hình và dùng tiến trình mới trong bộ nhớ. Chỉ ghi khi có thay đổi. Không đọc, hiện hay xóa `z_def.best.v1` hoặc dữ liệu Giữ Cổng.
- [x] [Luật trận](../../packages/z_def/test/chapter_rules_test.dart) kiểm tra Bay, Phá tường, Phòng không, Tia, ô hàng 13, kỹ năng theo bảng thử, phát lại cùng lệnh và seed. Tạm đặt ụ ở cột 2 rồi 6. Thử EMP theo số nhịp dừng robot, Sửa tường theo số máu hồi. Phần trăm sát thương lẻ được giữ đến phần nghìn.
- [x] [Giao diện với dữ liệu mẫu](../../packages/z_def/test/ui_test.dart) gồm [căn cứ](../../packages/z_def/test/goldens/linux/base.png), [mang theo](../../packages/z_def/test/goldens/linux/loadout.png) và [kết quả](../../packages/z_def/test/goldens/linux/result.png). Giữ ảnh chuẩn bị và giao chiến. Đã thử tạm dừng với vòng đời app và màn chuông mô phỏng.
- [x] Sáu kiểm giai đoạn 1 cho kết quả như bảng bên dưới. [Bot Chương 1](../../packages/z_def/lib/core/chapter_bot.dart) đã được [thử cơ chế đo](../../packages/z_def/test/chapter_bot_test.dart) bằng dữ liệu giả.
- [ ] Cần đối chiếu bảng đã duyệt về đạn, đường nâng Băng, 10 module, quá tải hai tháp mới, kỹ năng, robot và câu gợi ý khi thua. Còn thiếu năm bài với số đợt, loại robot, phần thưởng và món mở tương ứng.
- [ ] Chưa có số đo bot trên năm bài. Cần đo lại số lần thử (tối đa 5 mỗi bài), sức mua sau mỗi trận bài 1–2 (1–3 lần nâng), chênh lệch ít nhất 1 sao hoặc 25% tường ở ít nhất 3 bài, độ phủ của cả 5 tháp, 10 module và 3 kỹ năng trong lựa chọn tốt nhất, cùng từng đợt 40–70 giây ở ×1. Không thay thế số đo này bằng kết quả bài thử cũ.

## Cách thử trên máy

- [ ] Với bản nháp, từ Trang chủ bấm **Z def**, kiểm tra sáu nhà trên bảng mạch, Kho dữ liệu khóa, không thấy kỷ lục. Quay lại Trang chủ, mở lần nữa. Không dùng dữ liệu thật để thử lỗi lưu.
- [ ] Khi đã có bảng Chương 1, mở **Chọn bài**, xem trinh sát và số đợt. Bỏ chọn một tháp, đổi module, chọn tối đa hai kỹ năng rồi **Vào trận**. Kiểm tra chỉ đặt được loại tháp đã chọn.
- [ ] Thử ×1 và ×2, dời, bán, đổi ưu tiên, quá tải và kỹ năng. Xuống nền và thử chuông mẫu. Phải bấm Chơi tiếp mới chạy lại. Đợt không tự hết khi còn robot.
- [ ] Thử thua rồi nâng ngay. So số linh kiện với thống kê, lời gợi ý và giây làm chậm của Băng. Thắng lần đầu rồi chơi lại, kiểm tra thưởng sao mới, mở khóa và giữ sao cao nhất. Thoát hẳn app rồi mở lại sau nâng cấp.
- [ ] Kiểm tra khi mất mạng. Không thêm quyền, đồng bộ, AI, thể lực hay thời gian chờ nâng cấp.

Muốn quay lại, hoàn tác thay đổi của PR trên một build tương thích có số cao hơn. Giữ dữ liệu ứng dụng và cả hai khóa, không gỡ cài đặt. Các bước bên dưới mô tả bản cũ.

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
