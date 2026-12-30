# Z def · Súng quay theo đạn · 2.50.0+4092

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md) · [Phiếu và số đo giai đoạn 1–7](https://github.com/trungtn87/Ai-PetServe/blob/1f39136df6ae326182b262dd9f7e98bf6013516e/docs/owner/Z-DEF.md)

[Giai đoạn 8](https://github.com/trungtn87/ai-petserve/blob/c0b66f494d526415b9e5cefed03d4c31fba6428e/docs/owner/Z-DEF.md) · [Súng quay theo đạn](#súng-quay-theo-đạn) · [Ngoài trận cũng sống](#ngoài-trận-cũng-sống) · [Mỗi khu một chiến trường](#mỗi-khu-một-chiến-trường) · [Trùm ra trùm](#trùm-ra-trùm) · [Mượt và có lực](#mượt-và-có-lực) · [Sửa giao diện và dáng quái](#sửa-giao-diện-và-dáng-quái) · [Bài có việc khác](#bài-có-việc-khác) · [Lắp lõi vào tháp](#lắp-lõi-vào-tháp) · [Đánh tiếp và gọi máy](#đánh-tiếp-và-gọi-máy) · [Bộ thẻ và ngã rẽ](#bộ-thẻ-và-ngã-rẽ) · [Món ghép và chạy tiếp](#món-ghép-và-chạy-tiếp) · [Ghép tháp bằng lõi](#ghép-tháp-bằng-lõi) · [Bốn máy, mỗi tầng một luật](#bốn-máy-mỗi-tầng-một-luật) · [Đợt cuối có chuyện](#đợt-cuối-có-chuyện) · [Trùm theo khu và ba tháp](#trùm-theo-khu-và-ba-tháp) · [Sửa lỗi 2.16.1](#sửa-lỗi-2161) · [Quà chờ](#quà-chờ) · [Ba trùm mới](#ba-trùm-mới) · [Sinh tồn](#sinh-tồn) · [Lái máy](#lái-máy) · [Căn cứ và các màn mới](#căn-cứ-và-các-màn-mới) · [Bản đồ nhiều đường](#bản-đồ-nhiều-đường) · [Hình ảnh 12B](#hình-ảnh-12b) · [Hình ảnh 12A](#hình-ảnh-12a) · [Bản đồ](#bản-đồ-theo-chương) · [Bảng bot](#bảng-bot) · [42 đặc tính](#42-đặc-tính)

Owner duyệt giai đoạn 11 lúc 00:01 ngày 24/12/2026 và giao Claude viết. Bản 4046 đã đo trên Linux, chờ thử máy. [Bảng theo bản đồ](#giai-đoạn-11--4046) · [Nghiệm thu và quay lại](#nghiệm-thu-4046) · [Bản 4043](https://github.com/trungtn87/ai-petserve/blob/1785bb5/docs/owner/Z-DEF.md)

## Súng quay theo đạn

**2.50.0+4092 · Chờ thử điện thoại và duyệt.** Owner nhờ ngày 30/12: "Chỉnh 1 cái nữa, cho súng quay theo hướng đạn nữa". [Trước và sau](z-def-sung-quay/truoc-sau.jpg) · [Các hướng](z-def-sung-quay/cac-huong.jpg)

Chỉ thay phần vẽ và tranh trong `packages/z_def`. Giữ nguyên luật, tầm bắn, nhịp bắn, bản lưu v10 và phát lại.

| Phần | Trước | Sau |
|---|---|---|
| Súng trên bàn trận | Một tranh liền khối, nòng luôn chĩa xuống góc trái hoặc phải, thân xô ngang một chút | Bệ đứng yên, đầu súng quay đủ vòng về phía quái đang bắn |
| Đạn | Bay ra từ giữa thân tháp | Bay ra từ đầu nòng, lửa nòng ở đúng chỗ đó |
| Giật | Cả thân nén xuống | Đầu súng lùi ngược hướng bắn |

- Súng có nòng: Súng liên thanh, Đại bác, Súng cối lửa, Tia laser, Máy phun độc, Cáp móc, Quạt lốc, đủ bốn dạng theo cấp. Tháp ghép có nòng: Bão lạnh, Lốc lửa, Bãi mìn lửa, Đạn tẩm độc và Laser hồi năng.
- Súng băng, Cột điện, Bể axit, Tháp mắt thần, Máy thả bình độc, Chuồng chó máy và các tháp ghép còn lại không có nòng nên giữ tranh cũ.
- Giữa hai phát súng giữ hướng. Quá 5 giây không bắn thì từ từ quay về giữa. Khi đổi mục tiêu, súng quay theo đường gần nhất.
- Thẻ, Chuẩn bị, Cây tiến hóa và Căn cứ giữ tranh cũ. Tranh súng xoay chưa nạp hoặc hỏng thì bàn trận cũng dùng tranh cũ.
- **Giảm rung và nhấp nháy:** súng chỉ thẳng hướng ngay, không giật.
- Tranh dựng bằng Blender, chín góc mỗi kiểu, góc lẻ xoay thêm tối đa 11 độ. Thêm 1.624.978 byte, cả bộ 8.112.417 byte. Giới hạn trong test nâng từ 6,6 lên 8,3 MB. Một trận chỉ nạp súng của đội đang mang.
- Test mới: [turret_test](../../packages/z_def/test/turret_test.dart) kiểm tra đủ tranh, nòng quay đúng hai bên và ra sau lưng, đầu nòng nằm trên đường tới quái, hết quái thì về giữa, và trận chỉ nạp tấm cần dùng. Ảnh chuẩn trên Linux có 72 tấm đổi vì có súng trên bàn và một tấm mới, đã xem.
- [ ] Thử trên điện thoại: chơi một bài có tháp giữa bàn, xem súng quay có kịp phát đầu và có mượt ở ×2 không.

**Quay lại** bằng cách hoàn tác bản này. Không cần đổi hay xóa tiến trình.

## Ngoài trận cũng sống

**2.49.0+4091 · Đã vào main ngày 30/12 (#144). Chờ thử điện thoại.** Bản cuối của đợt nâng cấp. [Căn cứ và Chuẩn bị](z-def-ban-11/can-cu-chuan-bi.jpg) · [Nâng tháp, Mệnh lệnh, Quái tiến hóa](z-def-ban-11/nang-cap-menh-lenh.jpg)

Chỉ thay giao diện và thêm một tấm tranh trong `packages/z_def`. Giữ nguyên luật, giá, cây tiến hóa vòng tròn, bản lưu v10 và phát lại.

| Chỗ | Trước | Sau |
|---|---|---|
| Căn cứ | Tranh đứng im | Ba robot chở linh kiện, khói, đèn, tia hàn, tia điện, bánh răng quay, sáng chạy từ lõi Z. Bốn tháp cấp cao nhất đứng gác tường, đúng hình và sơn đang có |
| Nút | Bấm không có gì đổi | Lún xuống rồi nảy lên. Chạm rất nhanh vẫn thấy |
| Nâng cấp | Số đổi, hết | Tháp nảy, vòng sáng, linh kiện và sát thương chạy số, máy rung nhẹ. Tháp đổi hình thì có thêm luồng sáng |
| Chuẩn bị | Hơn ba màn cuộn, ô chọn tháp nằm sau thẻ quái | Vừa một màn: tóm tắt bài, đội tháp, kỹ năng, học thuyết, rồi quái và thứ chúng sợ |
| Mệnh lệnh, Quái tiến hóa | Ô phẳng trên nền đen | Thẻ thép. Mệnh lệnh nổi trên bàn trận, Quái tiến hóa hiện đúng loài vừa đột biến |

- Lời dài của Chuẩn bị nằm trong **Xem kỹ** ở dải quái: luật bản đồ, thời tiết, chi tiết trùm, học thuyết được và mất, cặp module. Giữ ngón tay trên một tháp để xem cấp, đòn chính và đỉnh.
- Dòng "Thắng mở" chỉ hiện khi bài mở tháp hoặc kỹ năng mới, không nhắc khi chỉ mở bài hay chương kế.
- Từ Căn cứ tới trận vẫn hai lần chạm: Đánh tiếp, Vào trận.
- Căn cứ chạy 30 hình mỗi giây, dừng hẳn khi bị màn khác che hoặc khi ra khỏi ứng dụng. Màn thấp dùng lưới gọn thì không có cảnh này.
- **Giảm rung và nhấp nháy:** Căn cứ đứng yên, tháp không nảy, số đổi ngay. Nút vẫn lún.
- Tranh robot 29.852 byte. Cả bộ 6.472.106 byte, giới hạn vẫn 6,6 MB.
- Test mới: [hub_life_test](../../packages/z_def/test/hub_life_test.dart) đo nhịp 30 hình, dừng khi bị che và khi ra nền, đường robot, nút lún, tháp nảy, và Chuẩn bị không phải cuộn ở 412 × 915 qua 60 bài từ Chương 1 tới 100. Khi thua nhiều lượt có thêm thẻ cứu thua thì vẫn phải cuộn. Ảnh chuẩn trên Linux có 46 tấm đổi, đã xem.
- [ ] Thử trên điện thoại: để Căn cứ mở một phút xem có mượt và có nóng máy không, nâng vài cấp tháp, chuẩn bị một bài trùm từ Chương 20 xem chữ có quá nhỏ không.

**Quay lại** bằng cách hoàn tác bản này. Không cần đổi hay xóa tiến trình.

## Mỗi khu một chiến trường

**2.48.0+4090 · Đã vào main ngày 30/12 (#142). Chờ thử điện thoại.** [Năm khu](z-def-ban-10/nam-khu.jpg) · [Kho lạnh trước và sau](z-def-ban-10/kho-lanh.jpg) · [Bộ máy](z-def-ban-10/may-moc.jpg)

Chỉ thay phần vẽ và tranh trong `packages/z_def`. Giữ nguyên luật, đường đi, ô tháp, bản lưu v10 và phát lại.

| Phần | Trước | Sau |
|---|---|---|
| Khối chắn | Cùng một khối thép ở cả năm khu, chỉ nhuộm màu | Mỗi khu có boong riêng với bảy loại máy: bánh răng ở Nhà máy, bể khí lỏng ở Kho lạnh, bể axit và nấm ở Khu nhiễm độc, lò và máng gang ở Lò luyện, tổ ong và kén ở Hang nữ chúa |
| Đường đi | Lẫn với khối | Luôn sáng hơn boong, có gờ sáng theo màu khu. Ô đặt tháp để trống |
| Tháp | Đứng yên khi bắn | Quay mặt sang trái hoặc phải, thân nghiêng về mục tiêu và giật khi bắn. Bệ đứng yên |
| Quái | Trượt ngang khi rẽ, chết là biến mất | Nghiêng theo hướng rẽ. Chết thì đổ xuống sàn rồi mờ dần |

- Áp dụng cho mọi bản đồ có khối chắn của Chiến dịch và Sinh tồn. Tường thẳng và Rãnh axit không có khối nên giữ như cũ. Lái máy không đổi.
- Cách xếp máy tính từ hình bản đồ, nên cùng một bài luôn ra cùng một boong. Boong ghi một lần rồi dán lại.
- **Giảm rung và nhấp nháy:** tháp và quái đứng thẳng, không có xác ngã.
- Đông quái thì chỉ 16 con chết gần nhất có xác. Quái bầy nhỏ và quái đang chui không có xác.
- Tranh thêm năm tấm, 332.382 byte. Cả bộ 6.442.254 byte, nâng giới hạn từ 6,2 lên 6,6 MB. Một trận chỉ nạp thêm tấm của khu mình, khoảng 1,4 MB khi giải nén. Nạp hết năm khu là 116,1 MB, nâng giới hạn từ 110 lên 118 MB.
- 160 quái thêm ba đội tháp: 575, 805 và 764 lệnh vẽ, giới hạn 900. Đo trên Linux, chưa phải tốc độ trên điện thoại.
- Test mới: [yard_test](../../packages/z_def/test/yard_test.dart) đo đường sáng hơn boong ở mọi kiểu đường của cả năm khu, boong vẽ lại y hệt, tháp và quái nghiêng đúng phía, Giảm rung không có xác. Ảnh chuẩn trên Linux có 50 tấm đổi, đã xem.
- [ ] Thử trên điện thoại: mỗi khu một bài nhiều đường. Xem quái có nổi trên nền không, máy có rối mắt không, tháp quay có tự nhiên không. Bật đồng hồ khung hình ở bài đông.

**Quay lại** bằng cách hoàn tác bản này. Không cần đổi hay xóa tiến trình.

## Trùm ra trùm

**2.47.0+4089 · Đã vào main ngày 29/12 (#141). Chờ thử điện thoại.** [Trước và sau](z-def-ban-9/truoc-sau.jpg) · [Cảnh phá cửa](z-def-ban-9/pha-cua.jpg)

Chỉ thay phần vẽ trong `packages/z_def`. Giữ nguyên luật, chỉ số, bản lưu v10, phát lại và vùng trúng đòn: thân ở cột 4, hai cụm ở cột 3 và 5.

| Phần | Trước | Sau |
|---|---|---|
| Cỡ trùm | Rộng khoảng 3 ô | Gấp rưỡi. Vẽ trước, quái nhỏ và số đè lên trên nên vẫn thấy và chạm được |
| Ba hồi | Chỉ đổi thanh máu | Hồi 2 nứt một lớp, hồi 3 nứt hai lớp và bốc khói. Ánh sáng trong khe theo màu trùm |
| Khi trúng đòn | Cả thân trắng xóa vì bị bắn liên tục | Chỉ hắt sáng nhẹ, vẫn thấy mặt và vết nứt |
| Đòn lớn | Nét thẳng và vòng tròn | Tia khóa tháp có sét, mưa độc có axit, biển lửa phun lửa, húc tường nổ ở chân tường |
| Vào sân | Trùm hiện ra trên nền tia sáng | Cửa thép bị đập ba lần rồi bật tung, trùm lao ra. Dài 2,1 giây, chạm là qua. Dùng cho cả ba chế độ |
| Gục | Vệt màu trên sàn | Nổ lặt vặt một giây rồi nổ lớn. Nếu trận kết thúc ngay lúc đó thì diễn thêm 1,9 giây, chạm là qua |

- Trong Lái máy, trùm giữ nguyên cỡ vì va chạm tính theo thân. Trùm nứt khi còn 70% và 35% máu.
- **Giảm rung và nhấp nháy:** cảnh phá cửa đứng yên, trùm gục thì mờ đi, không nổ, không rung.
- Không thêm tranh. Vết nứt và cửa thép vẽ bằng nét, hiệu ứng dùng tấm của bản 2.46. Cả bộ vẫn 6.107.191 byte. Tranh trùm phóng to hơn trước nên viền có thể mềm đi một chút trên màn hình nét cao.
- Test mới: [boss_scene_test](../../packages/z_def/test/boss_scene_test.dart) kiểm thứ tự vẽ, vùng trúng đòn, vết nứt không lem ra ngoài thân, kết quả trận không đổi khi có vẽ, tối đa 900 lệnh vẽ khi 160 quái vây trùm hồi 3, chạm để qua cảnh cuối và Giảm rung.
- [ ] Thử trên điện thoại: đánh một bài trùm có ba hồi. Xem quái quanh trùm có dễ thấy không, chữ trên thanh máu có bị trùm che lúc mới vào không, cảnh vào và cảnh nổ có dài quá không. Bật đồng hồ khung hình khi trùm ở hồi 3.

**Quay lại** bằng cách hoàn tác bản này. Không cần đổi hay xóa tiến trình.

## Mượt và có lực

**2.46.0+4088 · Đã vào main ngày 29/12 (#140). Chờ thử điện thoại.** [Trận trước và sau](z-def-ban-8/truoc-sau.jpg) · [Lái máy trước và sau](z-def-ban-8/lai-may.jpg)

Chỉ thay phần vẽ trong `packages/z_def`. Giữ nguyên luật, chỉ số, bản lưu v10, phát lại và cách chơi.

| Phần | Trước | Sau |
|---|---|---|
| Chuyển động | Quái và đạn nhảy theo 30 nhịp luật mỗi giây | Vẽ theo tốc độ màn hình, trượt đều giữa hai nhịp. Quái chui đất hoặc bị ném xa hơn một ô thì tới thẳng chỗ mới. Đổi lại hình chậm hơn luật tối đa một nhịp, 1/30 giây |
| Đòn đánh | Nét vẽ và chấm tròn | Lửa đầu nòng, vệt đạn, cầu lửa, khói, mảnh thép, sét, băng, axit và vết cháy. Dùng chung cho Chiến dịch, Sinh tồn và Lái máy |
| Ánh sáng | Nhiều đòn chụm một chỗ thì cháy trắng | Đòn sau mờ dần. Đòn trúng hắt sáng xuống sàn, dưới chân quái |
| Số sát thương | Mỗi đòn một số, chồng lên nhau | Mỗi quái một số gộp, hiện tối đa năm số lớn nhất, không đè nhau |
| Thanh máu | Con nào mất máu cũng hiện | Từ 14 quái trở lên chỉ hiện ở quái to, quái lì, đầu đàn, trùm, quái của nhiệm vụ và con đang được ưu tiên bắn |
| Chữ trên sân | Tên bản đồ, thời tiết và "Hạ liền" che quái | Sau 4 giây đầu đợt chỉ còn biểu tượng. "Hạ liền" lên mép trên, ẩn khi có trùm hoặc nhiệm vụ |

- **Đồng hồ khung hình:** Cài đặt của Z def có công tắc mới. Khi bật, góc trận ghi thời gian vẽ trung bình và lâu nhất của một khung. Tắt lại khi đóng ứng dụng. Dưới 16 ms là theo kịp màn hình 60 Hz.
- **Tự bớt hiệu ứng:** ba lượt đo liền, mỗi lượt 60 khung, đều quá 15 ms thì trận đó bỏ mảnh văng, tia lửa và ánh sáng sàn. Đồng hồ ghi thêm chữ "gọn".
- **Giảm rung và nhấp nháy** vẫn tắt chớp nòng, ánh sáng sàn, chữ "Hạ liền" và xác nổ. Mỗi đòn chỉ còn một hình đứng yên mờ dần.
- Tranh thêm một tấm 85 hình, 260.346 byte, luôn nạp sẵn. Cả bộ 6.107.191 byte, giới hạn 6,2 MB. Giải nén 109,3 MB nếu nạp hết, giới hạn 110 MB.
- 160 quái thêm ba đội tháp đang bắn: 570, 801 và 759 lệnh vẽ, bản cũ 728, 948 và 954. Năm máy của khu tối đa 789, năm bầy quái 509, Lái máy 451. Giới hạn 900. Các số này đo trên Linux, chưa phải tốc độ trên điện thoại.
- Test mới: [smooth_test](../../packages/z_def/test/smooth_test.dart) kiểm chuyển động giữa hai nhịp, kết quả trận không đổi khi vẽ dày hơn, số không đè nhau, hình đứng yên khi giảm rung. Ảnh chuẩn trên Linux có 84 tấm đổi, đã xem từng tấm.
- [ ] Thử trên điện thoại: bật đồng hồ, đánh một bài đông ở ×1 và ×2, một ván Sinh tồn ×3, một tầng Lái máy có máy lửa. Ghi lại số trung bình và lâu nhất. Xem số sát thương có dễ đọc không, lửa có che quái không.

**Quay lại** bằng cách hoàn tác bản này. Không cần đổi hay xóa tiến trình.

## Sửa giao diện và dáng quái

**2.45.0+4087 · Đã vào main ngày 29/12 (#139). Chờ thử điện thoại.** [Phiếu](z-def-giao-dien/cau-lenh.md) · [Ảnh lỗi trước khi sửa](z-def-giao-dien/loi-giao-dien.jpg) · [Ảnh ghép các dáng](z-def-giao-dien/dang-moi.jpg)

Chỉ thay phần hiển thị và tranh trong `packages/z_def`. Giữ nguyên luật, chỉ số, bản lưu v10, phát lại và bố cục Cây tiến hóa.

| Chỗ sửa | Trước | Sau | Ảnh chuẩn |
|---|---|---|---|
| Cây tiến hóa | Đang lọc "Có thể nâng", mua một nút thì màn nhảy sang tháp khác | Danh sách chỉ tính lại khi chạm bộ lọc. Đứng yên ở tháp đang xem | [Cây](../../packages/z_def/test/goldens/linux/tree_mid.png) |
| Mắt chúa | Lúc giận quay về tranh cũ, nhắm mắt lại mọc đủ mắt nhỏ | Mở hay nhắm đều là con đã mất mắt nhỏ | [Các dáng](z-def-giao-dien/dang-moi.jpg) |
| Cổng Lái máy | Đạn và quái che tên món | Chữ vẽ sau quái và đạn của mình, có nền tối. Vệt báo đòn và đạn địch vẫn nằm trên | [Cổng ghép](../../packages/z_def/test/goldens/linux/mech_combo_gate.png) |
| Kéo ghép | Mất mũi tên giữa hai tháp | Dùng biểu tượng mũi tên | [Kéo ghép](../../packages/z_def/test/goldens/linux/fusion_drag.png) |
| Bể axit, Cáp móc | Biểu tượng bông tuyết, đầu mũi lao | Giọt axit, đầu móc | |

- Mỗi loài có 4 dáng đi. Loài biết đánh có thêm 2 dáng, lấy đà và đập xuống. Quái đào đất có 4 hình chui lên. Nữ chúa có dáng đẻ, Chó ba đầu có dáng há miệng phun lửa, năm đầu đàn và bốn loại máy của Lái máy có dáng đi riêng.
- Dáng mới dựng từ chính bộ tranh hiện có: tách chân, tay, cánh, đầu, xoay quanh khớp rồi vẽ bù phần thân bị che. Không phải tranh vẽ mới từ đầu, nên góc nhìn của mỗi con vẫn như cũ.
- Tranh gồm 377 hình, 5.786.398 byte, giới hạn 6,2 MB. Giải nén 107,1 MB nếu nạp hết, giới hạn 110 MB.
- 160 quái: tối đa 789 lệnh vẽ trên năm máy của khu, 509 lệnh trên năm bầy quái, một nhịp luật không quá 115 µs trên Linux. Giới hạn 900 lệnh và 1.000 µs.
- Test mới: [look_fix_test](../../packages/z_def/test/look_fix_test.dart) cho năm chỗ sửa và [phase12_test](../../packages/z_def/test/phase12_test.dart) đếm số dáng từng loài. Danh sách khung trong phase12_test đổi vì đầu đàn có tấm tranh riêng và các mảnh rời không dùng đã bỏ.
- [ ] Thử trên điện thoại: nhìn quái đi và đập tường ở ×1 và ×2, mua nâng cấp khi đang lọc, đánh Mắt chúa tới lúc giận, đọc tên cổng khi đông quái, theo dõi độ mượt.

**Quay lại** bằng cách hoàn tác hai commit của bản này. Không cần đổi hay xóa tiến trình.

## Bài có việc khác

**2.44.0+4086 · Đã vào main ngày 29/12 (#134). Chờ thử điện thoại.** [Phiếu](z-def-viec-khac/cau-lenh.md) · [Sửa PR #134](https://github.com/trungtn87/Ai-PetServe/blob/e869c404a63d6259a71c4f86227e3baba75145e8/docs/owner/z-def-viec-khac/sua-134.md) · [Mẫu](z-def-viec-khac/mau-viec-khac.jpg) · [Bản đồ](../../packages/z_def/test/goldens/linux/mission_map.png)

Từ Chương 6, mở bài 2 hoặc 4 có đường đi để xem việc ở Trinh sát. Chạm vào bài đã thắng vẫn thấy việc và giữ kỷ lục sao. Vẫn đặt, nâng, ghép tháp và dùng máy của khu như cũ. Quái thường còn 90% máu. Đầu đàn giữ máu cũ. Đánh tiếp chỉ giữ tường.

| Thử ở chiến dịch | Cách qua | Điều kiện thêm 10% linh kiện | Ảnh 412 × 915 |
|---|---|---|---|
| 6 · 2 · Phá ổ | Phá trước 40 giây hoặc hạ Gã khổng lồ sau khi nở. Chỉ thua khi vỡ tường. | Phá cả ba ổ | [Trinh sát](../../packages/z_def/test/goldens/linux/mission_hive_scout.png) · [Trận](../../packages/z_def/test/goldens/linux/mission_hive.png) · [Thua](../../packages/z_def/test/goldens/linux/mission_hive_lost.png) |
| 6 · 4 · Hộ tống xe | Che đường xe tự chạy từ đợt 2. Xe tới cổng thì an toàn. | Xe còn ít nhất nửa máu | [Trinh sát](../../packages/z_def/test/goldens/linux/mission_truck_scout.png) · [Trận](../../packages/z_def/test/goldens/linux/mission_truck.png) · [Thua](../../packages/z_def/test/goldens/linux/mission_truck_lost.png) |
| 7 · 2 · Chặn kẻ trộm | Hạ kẻ đang ôm lõi trước khi nó chạy khỏi sân. Mất ba lõi thì thua. | Không mất lõi | [Trinh sát](../../packages/z_def/test/goldens/linux/mission_thief_scout.png) · [Trận](../../packages/z_def/test/goldens/linux/mission_thief.png) · [Thua](../../packages/z_def/test/goldens/linux/mission_thief_lost.png) |
| 7 · 4 · Giữ máy khoan | Đặt tháp che vị trí được đánh dấu ở hàng 8. Máy hỏng thì thua. | Máy còn ít nhất nửa máu | [Trinh sát](../../packages/z_def/test/goldens/linux/mission_drill_scout.png) · [Trận](../../packages/z_def/test/goldens/linux/mission_drill.png) · [Thua](../../packages/z_def/test/goldens/linux/mission_drill_lost.png) |

- Xe có 50% máu tường. Máy khoan có 25%, từ Chương 61 có 34%. Ổ có máu gấp 5,5 lần Gã khổng lồ, kẻ trộm gấp 4 lần, từ Chương 61 gấp 2 lần.
- Thưởng một lần mỗi bài khi thắng đủ điều kiện, kể cả bài đã thắng trước cập nhật. Tự đánh và Máy đánh giúp dùng chung danh sách. Chơi lại, đóng rồi mở game để kiểm tra.
- Từ lần thua thứ năm, nếu bài còn việc, màn kết quả nhắc **Về bài giữ tường**. Vào Trinh sát và thử chọn ngay cả khi đã đổi bản đồ. Không tốn lượt đổi bản đồ hay bỏ luật. Bài trở về máu thường, tối đa hai sao trong lần chơi này. Thắng xong mở lại để lấy đủ ba sao.
- Bật Giảm hiệu ứng rồi thử khi xe gần hỏng hoặc mất lõi. Chữ, vạch và vòng đếm vẫn hiện. Trong Sinh tồn, chốt trước khi qua đợt đầu tiên được 0 kinh nghiệm chỉ huy.
- Giữ khóa lưu và schema 10. Hai mục tùy chọn là danh sách `missionRewards` và mã `mission` trong `eased`. Bản ghi có việc dùng luật 17, luật 9–16 giữ cách đánh cũ. Sao lưu trước khi quay lại bản 4085 vì bản cũ có thể bỏ danh sách thưởng, không đọc bản ghi mới hoặc bỏ trợ giúp đang dùng. Khôi phục bản sao sẽ mất phần tiến trình sau lúc sao lưu.

### Đo chiến dịch có việc

Từ `packages/z_def`, chạy `MISSION=on,normal,1 flutter test --no-pub -r expanded test/mission_measure.dart`. Thay `on` bằng `off` để đối chứng, `nofocus` để tắt ưu tiên ngắm. Dùng `normal`, `skilled`, `fixed` với từng hạt 1–3. Chạy xuyên tới bài 600 theo `fusion_measure.dart`, ghép theo sát thương, không mở rương, không Đánh tiếp. So số thắng ngay lượt đầu trên cùng bộ bài. Cộng linh kiện thực nhận qua mọi lần chốt, kể cả đánh lại và thưởng làm tốt. Kẹt nghĩa là chưa thắng lần nào sau 40 lượt.

Đo trên Linux bằng Dart 3.14.0 AOT, đối chiếu với main `653734d`. Toàn bộ `packages/z_def` trên main `e80f6cd` giống hệt mốc đo. Cả hai bản dùng vòng chiến dịch của `fusion_measure.dart` với hạt 1, 2, 3 cho từng nhóm. Trên main chỉ thêm phần ghi số sau mỗi trận. Ghép theo sát thương, không mở rương, không Đánh tiếp và không chọn Về bài giữ tường. Ghép cặp theo nhóm, bài và hạt, phân loại theo việc trên PR. Mỗi nhóm có 1.755 lượt đầu từ Chương 4 đến 120, gồm 690 lượt có việc và 1.065 lượt giữ tường.

Các bảng ghi tỷ lệ thắng ngay lần đầu (%) trên main → PR. Trong ngoặc là chênh lệch điểm phần trăm tính trước khi làm tròn. Linh kiện tính cả lượt đánh lại và thưởng làm tốt.

| Chương 4–60 | Mẫu mỗi nhóm | Bot thường | Bot giỏi | Đội cố định |
|---|---:|---:|---:|---:|
| Hộ tống xe | 84 | 64,29 → 65,48 (+1,19) | 85,71 → 82,14 (−3,57) | 76,19 → 75,00 (−1,19) |
| Giữ máy khoan | 81 | 82,72 → 81,48 (−1,23) | 90,12 → 87,65 (−2,47) | 86,42 → 77,78 (−8,64) |
| Phá ổ | 84 | 75,00 → 75,00 (+0,00) | 90,48 → 88,10 (−2,38) | 94,05 → 90,48 (−3,57) |
| Chặn kẻ trộm | 81 | 69,14 → 66,67 (−2,47) | 96,30 → 90,12 (−6,17) | 85,19 → 82,72 (−2,47) |
| Gộp bốn việc | 330 | 72,73 → 72,12 (−0,61) | 90,61 → 86,97 (−3,64) | 85,45 → 81,52 (−3,94) |
| Bài không có việc | 525 | 70,86 → 72,57 (+1,71) | 87,62 → 87,81 (+0,19) | 89,33 → 90,10 (+0,76) |

| Chương 61–120 | Mẫu mỗi nhóm | Bot thường | Bot giỏi | Đội cố định |
|---|---:|---:|---:|---:|
| Hộ tống xe | 90 | 51,11 → 53,33 (+2,22) | 71,11 → 70,00 (−1,11) | 64,44 → 66,67 (+2,22) |
| Giữ máy khoan | 90 | 67,78 → 62,22 (−5,56) | 83,33 → 82,22 (−1,11) | 82,22 → 78,89 (−3,33) |
| Phá ổ | 90 | 55,56 → 53,33 (−2,22) | 71,11 → 72,22 (+1,11) | 65,56 → 70,00 (+4,44) |
| Chặn kẻ trộm | 90 | 55,56 → 61,11 (+5,56) | 74,44 → 64,44 (−10,00) | 64,44 → 56,67 (−7,78) |
| Gộp bốn việc | 360 | 57,50 → 57,50 (+0,00) | 75,00 → 72,22 (−2,78) | 69,17 → 68,06 (−1,11) |
| Bài không có việc | 540 | 56,85 → 55,93 (−0,93) | 69,07 → 70,93 (+1,85) | 73,89 → 76,48 (+2,59) |

| Chương 4–120 | Mẫu mỗi nhóm | Bot thường | Bot giỏi | Đội cố định |
|---|---:|---:|---:|---:|
| Hộ tống xe | 174 | 57,47 → 59,20 (+1,72) | 78,16 → 75,86 (−2,30) | 70,11 → 70,69 (+0,57) |
| Giữ máy khoan | 171 | 74,85 → 71,35 (−3,51) | 86,55 → 84,80 (−1,75) | 84,21 → 78,36 (−5,85) |
| Phá ổ | 174 | 64,94 → 63,79 (−1,15) | 80,46 → 79,89 (−0,57) | 79,31 → 79,89 (+0,57) |
| Chặn kẻ trộm | 171 | 61,99 → 63,74 (+1,75) | 84,80 → 76,61 (−8,19) | 74,27 → 69,01 (−5,26) |
| Gộp bốn việc | 690 | 64,78 → 64,49 (−0,29) | 82,46 → 79,28 (−3,19) | 76,96 → 74,49 (−2,46) |
| Bài không có việc | 1.065 | 63,76 → 64,13 (+0,38) | 78,22 → 79,25 (+1,03) | 81,50 → 83,19 (+1,69) |

| Bot thường | Thua vì việc / lượt đầu 4–60 | Thua vì việc / lượt đầu 61–120 | Thua vì việc / lượt đầu 4–120 | Làm tốt / thắng lượt đầu 4–120 |
|---|---:|---:|---:|---:|
| Hộ tống xe | 0/84 (0,00%) | 2/90 (2,22%) | 2/174 (1,15%) | 94/103 (91,26%) |
| Giữ máy khoan | 5/81 (6,17%) | 6/90 (6,67%) | 11/171 (6,43%) | 113/122 (92,62%) |
| Phá ổ | — | — | — | 53/111 (47,75%) |
| Chặn kẻ trộm | 9/81 (11,11%) | 0/90 (0,00%) | 9/171 (5,26%) | 90/109 (82,57%) |

Số ổ nở trung bình trên 3 ổ mỗi lượt đầu của bot thường là 0,45 ở Chương 4–60, 0,73 ở Chương 61–120, 0,60 ở Chương 4–120.

| Chương 4–120 | Trận main → PR | Linh kiện main → PR | Tăng | Lượt nhiều nhất mới thắng main → PR | Kẹt main → PR |
|---|---:|---:|---:|---:|---:|
| Bot thường | 4.023 → 3.972 | 3.802.906 → 3.923.932 | +3,18% | 38 → 36 (bài 469, hạt 2) | 0 → 0 |
| Bot giỏi | 3.895 → 3.994 | 4.019.687 → 4.224.281 | +5,09% | 36 → 36 (bài 469, hạt 1) | 0 → 0 |
| Đội cố định | 4.778 → 4.759 | 4.548.228 → 4.703.875 | +3,42% | 37 → 37 (bài 152, hạt 3) | 0 → 0 |

Tất cả 12.696 trận trên main và 12.725 trận trên PR đều kết thúc. Không bài nào kẹt sau 40 lượt.

### Đối chiếu mục “Phải đạt”

**Chương 4–120 đạt tất cả các ngưỡng với hạt 1–3.** Mức lệch khi gộp bốn việc lớn nhất là 3,19 điểm (giới hạn 6). Bot thường lệch 0,29 điểm khi gộp (giới hạn 3) và tối đa 3,51 điểm cho từng việc (giới hạn 6). Các bài giữ tường lệch tối đa 1,69 điểm (giới hạn 2). Bot thường thua vì việc từ 1,15% đến 6,43% số lượt đầu, trong khoảng 1–12% cho ba việc có thể làm thua. Linh kiện tăng tối đa 5,09% (giới hạn 6%).

**Khi tách theo giai đoạn**, có ba kết quả ngoài ngưỡng nếu áp riêng cho từng khoảng chương.

- Chương 4–60, bot thường không thua vì hỏng xe trong 84 lượt đầu.
- Chương 61–120, bot thường không thua vì mất hết lõi trong 90 lượt đầu.
- Chương 61–120, đội cố định thắng ngay 413/540 bài giữ tường so với 399/540 trên main, tăng 2,59 điểm.

Riêng Chặn kẻ trộm ở Chương 61–120, bot giỏi giảm 10,00 điểm và đội cố định giảm 7,78 điểm so với main. Phiếu giới hạn từng việc cho bot thường. Bảng tham khảo trong `sua-134.md` dùng sáu hạt cho bot thường và bot giỏi, còn lần đo này dùng ba hạt cho cả ba nhóm.

### Thông số của PR #134

So với `06ab10b`, chỉ đổi máu kẻ trộm từ ×2,8 về ×2 từ Chương 61. Đến hết Chương 60 vẫn là ×4. Giữ máu máy khoan 25% rồi 34% từ Chương 61, xe 50%, ổ ×5,5, máu quái thường ×0,9 và thưởng làm tốt 10%. Không chỉnh thêm theo số đo từng giai đoạn.

### Hiệu năng trên Linux

| 160 quái | ms/nhịp, trung bình 500 nhịp | Lệnh vẽ sân |
|---|---:|---:|
| Hộ tống xe | 0,0393 | 474 |
| Giữ máy khoan | 0,0311 | 487 |
| Phá ổ | 0,0202 | 480 |
| Chặn kẻ trộm | 0,0757 | 469 |

Đo bằng `missions_ui_test.dart` trên Linux với Flutter 3.50.1. Chạy nóng trên sân riêng trước khi đo. Cả bốn dưới 1 ms và không quá 900 lệnh. Chưa thử điện thoại.

## Giữ tiến trình khi đổi máy

Trên nhánh [Đợt 04](BO-NHO-THONG-NHAT-04.md), nếu máy và Drive có hai tiến trình khác nhau mà Z chưa xác nhận được lần lưu trước, Z dừng ghi cả bản ngày, bản tháng và bản hiện tại. Mở **Lấy lại từ Drive** để so sánh. Hủy sẽ giữ cả hai. Khi bạn chọn thay, Z đọc lại bản đã chọn và giữ bản trên máy trong `before-restore.json` trước khi thay. Máy cũ nên dừng chơi sau khi đổi máy.

## Làm mới giao diện

Bản chơi thử PetServe Z 2.41.0+4082 tích hợp thay đổi giao diện trên nền 2.40.0+4081. Cài cập nhật bằng APK PetServe Z từ GitHub Actions để giữ dữ liệu hiện có.

**Đã kiểm tra giao diện trên Linux với nền 2.39.0+4080, mốc `bd29af8`. Chờ thử điện thoại và Owner duyệt.** Chỉ thay phần hiển thị và tranh trong `packages/z_def`. Giữ nguyên cách chơi, nhịp mô phỏng, vùng chạm trên sân, điều kiện mở khóa, chỉ số, phần thưởng, bản lưu v10 và cách đồng bộ Drive.

### Đối chiếu giao diện

- [x] [Căn cứ](../../packages/z_def/test/goldens/linux/base.png) đưa Chỉ huy, chương và sao lên đầu, giữ các nút chơi dưới cùng. [Màn nhỏ](../../packages/z_def/test/goldens/linux/base_320.png) xếp năm công trình thành lưới. Vạch trên bệ cho biết bậc công trình.
- [x] [Chiến dịch](../../packages/z_def/test/goldens/linux/chapter_open.png) phân biệt bài hiện tại và bài đang chọn. [Chuẩn bị](../../packages/z_def/test/goldens/linux/loadout.png) hiện hệ còn thiếu cùng chi phí tháp trong đội. [Cây tiến hóa](../../packages/z_def/test/goldens/linux/tree_mid.png) lọc theo nhánh đã mở hoặc có thể nâng. Bộ lọc chỉ dùng trong lần mở hiện tại.
- [x] [Giao chiến](../../packages/z_def/test/goldens/linux/battle.png) dùng nền tối hơn, viền xanh cho lựa chọn và nút vàng cho thao tác chính. [Kéo ghép](../../packages/z_def/test/goldens/linux/fusion_drag.png) ghi tháp tiêu hao và tháp giữ lại. [Trùm](../../packages/z_def/test/goldens/linux/boss_cast_1.png) hiện thời gian và sát thương cần thêm dưới thanh máu.
- [x] [Sinh tồn](../../packages/z_def/test/goldens/linux/area_360_setup.png), [Lái máy](../../packages/z_def/test/goldens/linux/mech_garage.png), [kết quả](../../packages/z_def/test/goldens/linux/result.png), [sơn tháp](../../packages/z_def/test/goldens/linux/command_paints.png) và [Sổ quan sát](../../packages/z_def/test/goldens/linux/archive.png) dùng chung bảng màu và bộ tranh.
- [x] [Lấy lại từ Drive](../../packages/z_def/test/goldens/linux/drive_compare.png) cho xem cả tiến trình trên máy và trên Drive trước khi xác nhận. Ca thử dùng dữ liệu giả và kiểm tra cả nhánh Hủy.

### Tranh và kiểm thử

Ảnh WebP nằm trong `assets/art` và `assets/herds` của gói, tổng 3.684.316 byte so với 6.107.184 byte ở mốc cũ. Mỗi mục trong `index.json` ghi vùng ảnh nguồn và vị trí trong khung vẽ. Nhiều nhịp dùng cùng một hình với vị trí hoặc cỡ khác nhau. Chuyển động đi và ra đòn vì vậy đơn giản hơn ở một số loài. Hiệu ứng trên sân vẫn chạy theo đồng hồ của trận. Năm quái đầu đàn có năm hình riêng trong `mob_heavy`. Các sàn và một số chi tiết phụ dùng lại tranh cũ.

- [x] [Đối chiếu khi vẽ và khi chỉ chạy mô phỏng](../../packages/z_def/test/render_parity_test.dart) với cùng đầu vào cho năm trùm, một đợt Sinh tồn và bốn loại máy. Kiểm tra nhịp, sát thương, giáp, điểm, vật phẩm và trạng thái lưu tương ứng.
- [x] [Kiểm tra bộ tranh](../../packages/z_def/test/phase12_test.dart) giữ nguyên trần dung lượng và yêu cầu năm hình đầu đàn khác nhau. [Kiểm tra màn nhỏ](../../packages/z_def/test/ui_test.dart) thử chạm các công trình và xác minh đổi bộ lọc không ghi tiến trình.
- [x] Trong `packages/z_def`, `flutter analyze --no-pub` không báo lỗi. 268 ca kiểm tra màn hình và luồng sử dụng cùng 142 ca thuộc nhóm ảnh chuẩn và đối chiếu khi vẽ đã qua với `flutter test --no-pub`. Bộ ảnh gồm 180 trạng thái cập nhật và hai ảnh mới cho Căn cứ nhỏ và hộp so sánh bản lưu. Lượt đối chiếu cuối dùng ảnh chuẩn cố định, không ghi lại ảnh.
- [x] Thử 160 quái trên năm máy của khu bằng [kiểm thử máy](../../packages/z_def/test/zone_machine_ui_test.dart). Lượt cuối trên Linux ghi nhận tối đa 789 lệnh vẽ và 364 µs mỗi nhịp luật sau khi làm tròn lên. Giới hạn là 900 lệnh vẽ và dưới 1.000 µs. Đây là số đo trong kiểm thử, tốc độ khung hình trên điện thoại cần đo riêng.
- [ ] Thử trên điện thoại với dữ liệu thử. Mở đủ năm công trình, kiểm tra chữ lớn, kéo ghép hai chiều, chạm chỉ định khi đông quái, mở lại trận Sinh tồn và thử cổng Lái máy. Theo dõi độ mượt, độ rõ của đòn đánh và các dấu hỏng bộ phận trùm.
- [ ] Owner xác nhận giao diện sau khi thử máy.

**Quay lại** bằng cách hoàn tác commit giao diện cùng tranh, mục lục và ảnh chuẩn. Giữ nguyên dữ liệu trên thiết bị. Không cần chuyển đổi hay xóa tiến trình.

## Bản chung 4079

[PR nháp #132](https://github.com/trungtn87/ai-petserve/pull/132) vào main. Gồm Lái máy và Săn trùm, Rương sao và điểm khu đang chơi, Trùm ba hồi và Cỗ máy điên, Cấp chỉ huy. Chưa thử điện thoại. Số phiên bản và phép đo trong từng phần bên dưới ghi lại mốc trước khi gộp. Bảng đo trên bản chung được cập nhật trong PR.

- Máy tia đổi từ ×1,12 lên ×1,36. Trong `packages/z_def`, chạy `dart run tool/pilot_measure.dart ray`. Leo tầng dùng hạt 1–12 trên chín tầng. Săn trùm dùng hạt 1–48 ở từng bậc, cấp máy theo gợi ý, bot thường ở bậc 1–9 và bot giỏi ở bậc 10.
- Để kiểm tra lõi, lấy đủ 15 sao ở Chương 12 rồi qua bậc săn đầu tiên. Hai mốc cùng cộng lõi Nữ chúa. Hạ bốn trùm nhận 240 kinh nghiệm, dừng ở hai trùm khi thua nhận 120. Xem lại kết quả không được cộng hai lần. Thử đóng và mở lại game.
- Giữ bản sao trước khi thử. Khi quay về bản trước #132, dùng bản sao tương ứng vì bản cũ có thể bỏ các trường mới khi lưu. Tiến trình sau thời điểm sao lưu sẽ mất nếu khôi phục bản sao.

## Cấp chỉ huy

**2.38.0+4079 · Chờ thử điện thoại và duyệt.** [Phiếu](z-def-them-viec/cap-chi-huy/cau-lenh.md) · [Học thuyết](../../packages/z_def/test/goldens/linux/command_doctrines.png) · [Sơn tháp](../../packages/z_def/test/goldens/linux/command_paints.png) · [Lên cấp](../../packages/z_def/test/goldens/linux/command_result.png)

Chạm số cấp cạnh huy hiệu ở Căn cứ. Cấp 2 mở học thuyết đầu, cấp 12 mở ô thứ hai. Chọn lại miễn phí ở Chuẩn bị, có tác dụng từ Chương 6, cả Máy đánh giúp và Đánh tiếp. Sơn riêng từng loại tháp, giữ màu của tháp gốc khi ghép. Sau cấp 24 mỗi 1.740 kinh nghiệm lên thêm một cấp, hết quà.

**Cân học thuyết.** Hạt 1–3, bot thường từ Chương 6. Vốn sớm và Ít mà tinh thắng 65,33% ở Chương 61–120, cao hơn không mang 8,22 điểm. Giảm năng lượng Vốn sớm từ 75 xuống 70, còn 64,00% (+6,89 điểm). Diệt trùm và Dồn hỏa lực kẹt bài 469 ở hạt 1 sau 40 lần. Tăng phần được của Dồn hỏa lực từ 50% lên 55%, bot qua ở lần 38. Giữ nguyên phần mất của cả hai.

Thử bản lưu cũ có bài thắng, tầng máy và khu đã qua. Mỗi mục được 100 kinh nghiệm đúng một lần. Sau khi mở Chỉ huy, đóng và vào lại để kiểm tra dòng tính bù và chấm đỏ đã tắt. Thử thua, Đánh tiếp, chốt khu và mở lại kết quả. Kiểm tra dải cấp khi bật Giảm hiệu ứng. Bản ghi 16 lưu học thuyết đã chốt. Bản lưu v10 có thêm `command`, quà tính từ cấp. Sao lưu trước khi quay về bản cũ vì bản cũ ghi lại sẽ bỏ tiến trình Chỉ huy.

## Trùm ba hồi

**2.37.0+4078 · Chờ thử điện thoại và duyệt.** [Phiếu](z-def-them-viec/trum-ba-hoi/cau-lenh.md) · [Đang nạp](../../packages/z_def/test/goldens/linux/boss_cast_0.png) · [Chặn được](../../packages/z_def/test/goldens/linux/boss_blocked.png)

Trong bài trùm chiến dịch, nhìn hai vạch 70% và 35%. Mỗi lần sang hồi, dồn Không kích, máy của khu và Bùng sức để bắn hết đoạn vàng trong 7 giây. Chặn được thì trùm đứng yên 3 giây và nhận thêm 50% sát thương. Trùm có máu ×1,52 trước khi chia bộ phận. Lần đo đầu ở mức chặn 24% cho bot thường thắng ngay 98/147 bài trùm Chương 12–60, thấp hơn 103/147 của #128. Sau khi thử ngưỡng 22% và 20% rồi mới chỉnh máu, chọn 23%, giữ Nữ chúa 20%. Bot thường thắng 100/147 bài trùm Chương 12–60, 74/180 ở Chương 61–120. [Bảng theo từng trùm và nhóm bot](https://github.com/trungtn87/Ai-PetServe/pull/131).

Ở Nhà máy từ Chương 12, phá từng cụm máy để trừ 6% máu thân và gây choáng. Để thử nhánh thất bại, đợi Húc tường đánh ra. Bật Giảm hiệu ứng để kiểm tra vòng và chữ còn rõ, máy không rung. Hạ Cỗ máy điên vẫn nhận lõi Nữ chúa theo luật cũ. Thử lại với Máy đánh giúp và phát lại. Bản ghi 15 thêm cờ ba hồi. Bản ghi cũ, Sinh tồn và Lái máy giữ luật cũ. Có thể trở về bản #128 với cùng bản lưu v10.

## Lái máy mới và Săn trùm

**2.35.0+4076** · [Phiếu](z-def-mot-luot/lai-may/cau-lenh.md) · Chờ Owner duyệt, chưa thử điện thoại.

- Mỗi ván rút bốn cảnh. Bắn hộp hoặc kẻ trộm để nhận món, bắn thùng để nổ lan, tránh thép nặng khi đứng ì. Đứng thẳng một cửa 3,5 giây để nhân đôi món, trong lúc nạp hỏa lực chính còn 30%.
- Trùm còn bộ phận bên hông chỉ nhận 55% sát thương vào thân. Giận thì quét tia ngược, đập kèm vũng độc, phun lửa lặp cột hoặc đẻ trứng tùy trùm.
- Qua Tầng 4, vào **Gara → Săn trùm**. Dọn đường 16 giây mỗi chặng, hạ bốn trùm liền để mở bậc tiếp và nhận lõi lần đầu. Dùng chung ba lượt đủ thưởng mỗi ngày. Bỏ ván không tốn lượt, không thay chuỗi Leo tầng.
- Giữ khóa lưu và schema 10. Trong `mech` chỉ thêm `hunt` và `hunted` tùy chọn. Chuỗi cũ tiếp tục theo luật mới. Thử lại bằng cách để dành chuỗi, săn tới trùm thứ ba, thoát về gara và chơi tiếp chuỗi. Muốn quay lại, giữ bản sao trước thử và dùng main trước PR. Bản cũ có thể bỏ hai số mới và nguồn lõi tương ứng khi lưu lại.

### Đo Lái máy trước khi gộp · Máy tia ×1,12

So main `ef6c4a6` với bản này bằng `dart run tool/pilot_measure.dart` trong `packages/z_def` (trên main dùng số quái thật cho thưởng). Cùng seed 1–12 mỗi tầng 3, 4, 5, 6, 7, 8, 12, 15, 20. Mỗi ô tỷ lệ tính trên 108 ván. Cấp máy bằng 1 cộng phần làm tròn của 1,7 × (tầng − 1), thấp nhất là 1.

| Thắng (%) trước → sau | Súng | Tia | Cối | Lửa | Mốc |
|---|---:|---:|---:|---:|---|
| Thường | 98,15 → 97,22 | 97,22 → 95,37 | 97,22 → 100 | 99,07 → 100 | ≥90 |
| Giỏi | 98,15 → 99,07 | 100 → 98,15 | 98,15 → 99,07 | 100 → 100 | ≥ thường − 3 điểm |
| Thiếu 4 cấp | 69,44 → 80,56 | 64,81 → 78,70 | 72,22 → 82,41 | 86,11 → 90,74 | 60–92 |
| Tay mơ | 62,04 → 54,63 | 75,93 → 46,30 | 50,93 → 62,04 | 53,70 → 65,74 | ≥35 |
| Đứng yên | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 | 0 |

| Người thường | Súng | Tia | Cối | Lửa | Mốc |
|---|---:|---:|---:|---:|---|
| Giây mỗi ván thắng | 126,94 | 130,44 | 127,59 | 127,84 | 120–140 |
| Giây đánh trùm | 14,94 | 18,44 | 15,59 | 15,84 | 14–25 |
| Số chặng thắng trung bình | 2,28 | 2,51 | 3,23 | 3,00 | 2–3,5 |
| Dài nhất | 3 | 4 | 4 | 4 | Có hồi kết |
| Linh kiện mỗi ván đủ thưởng, bỏ thưởng lần đầu | 134,79 → 135,94 | 138,62 → 138,14 | 137,17 → 137,81 | 138,19 → 138,28 | Lệch ≤10% |

Seed 7 trên 50 tầng cho **50** bộ cảnh có thứ tự khác nhau, yêu cầu ít nhất 40. Khung đông nhất khi đo bốn máy Tầng 7 seed 3 có **522** lệnh vẽ. Trên Linux, 29.689 nhịp trung bình 15,75 µs. Test kiểm tra dưới 900 lệnh và dưới 500 µs mỗi nhịp.

| Bậc | Súng /12 | Tia /12 | Cối /12 | Lửa /12 | Thắng /48 | Mốc |
|---|---:|---:|---:|---:|---:|---:|
| 1 | 11 | 11 | 12 | 12 | 95,83% | ≥80% |
| 2 | 10 | 7 | 12 | 11 | 83,33% | ≥80% |
| 3 | 11 | 9 | 12 | 10 | 87,50% | ≥80% |
| 4 | 10 | 5 | 9 | 11 | 72,92% | ≥40% |
| 5 | 9 | 5 | 9 | 9 | 66,67% | ≥40% |
| 6 | 8 | 4 | 9 | 9 | 62,50% | ≥40% |
| 7 | 10 | 3 | 9 | 11 | 68,75% | ≥30% |
| 8 | 6 | 2 | 5 | 9 | 45,83% | ≥30% |
| 9 | 10 | 4 | 9 | 4 | 56,25% | ≥30% |
| 10, giỏi | 7 | 4 | 7 | 7 | 52,08% | ≥10% |

Săn trùm đo tỷ lệ chung bốn máy, người thường ở bậc 1–9 và giỏi ở bậc 10. Mẫu Máy tia yếu hơn, nhất là bậc 8. Máy lửa thiếu 4 cấp thắng 96,30% khi dùng hệ số 1,95 nên hạ còn 1,8. Riêng Tầng 1 giữ hệ số máu trùm 1 thay vì 1,2 vì có ván thắng mất 168,53 giây, vượt trần 165 giây của test cũ. Từ Tầng 2 dùng 1,2. Áp dụng đúng phiếu cho máu quái, chặng ×4, trùm tiến từ giây 48, đạn súng ×1,3 và tia ×1,12.

Test cũ cập nhật danh sách tranh (phase12), lịch cổng (15), tách đá khỏi chiêu trùm (16), quái và luật theo cảnh (18), sát thương nền và đo cổng trước khi nhận đồ (19a), cuộn tới nút ghép và chạy tiếp (ui). Thêm test đường, trùm, né đòn, săn, bản lưu và ảnh hai kích thước.

| Màn | 412 × 915 | 360 × 640, chữ ×1,3 |
|---|---|---|
| Hộp và cửa | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_crate.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_crate_360.png) |
| Thùng nổ | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_drum.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_drum_360.png) |
| Hẻm thép | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_block.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_block_360.png) |
| Trùm giận | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_rage.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_rage_360.png) |
| Gara Săn trùm | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_hunt.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_hunt_360.png) |
| Kết quả | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_result.png) | [Ảnh](../../packages/z_def/test/goldens/linux/pilot_result_360.png) |

## Rương sao và điểm khu đang chơi

**2.36.0+4077** · [Phiếu](z-def-mot-luot/ruong-sao/cau-lenh.md) · Chờ Owner duyệt, chưa thử điện thoại.

- Từ Chương 4, đạt 10 và 15 sao để nhận lần lượt 30% và 25% linh kiện của một lần thắng lại bài 5. Từng phần làm tròn xuống tại lúc mở. Có thể nhận hai phần trong một lần. Thiếu sao thì nút mờ, đã nhận đủ thì ẩn nút.
- Chạm tên chương để mở mục lục. Chọn bài gần mốc tiếp theo hoặc nhận tất cả rương sẵn sàng. Khi các chương bằng nhau, ưu tiên chương cao hơn, rồi bài thiếu ít sao hơn, rồi số bài nhỏ hơn. Nút mũi tên xuống đưa tới đầu chiến dịch. Từ Chương 60 về Chương 5 mất ba chạm. Lưới chỉ dựng ô quanh vùng nhìn, đã thử với 200 chương.
- Mỗi khu có 1 rồi 3 chương đạt 15 sao được thêm một lõi mỗi mốc, tối đa 10 lõi. Nhà máy và Hang nữ chúa đếm riêng. Tính từ sao cũ, không phụ thuộc mở rương.
- Vẫn dùng `z_def.save.v10`, schema 10. Trường `chests` tùy chọn lưu số phần đã mở theo chương. Bỏ từng mục hỏng. Nhận một hoặc nhiều rương đều cộng linh kiện cùng lần ghi. Khôi phục Drive đọc cả hai, chơi lại từ đầu xóa cả hai.
- Sinh tồn hiện **Đang chơi** cùng điểm và huy chương tạm nếu đã qua khu mà chưa có điểm chốt. Bản đồ, thông tin khu và xếp hạng dùng chung điều kiện. Khi có kỷ lục thì ưu tiên kỷ lục, kể cả khi ván dở có điểm cao hơn. Không đổi chấm điểm, chốt ván hoặc dữ liệu khu.

### Đo thưởng rương trước khi gộp · nền ef6c4a6

Dùng nhóm test `fusion_*near_test.dart`, ghép theo sát thương, seed 1, Chương 4–60, không mở rương trong trận đo. Linh kiện trận là tổng tăng qua các lần chốt, kể cả đánh lại. Linh kiện rương là giá trị nếu nhận hết sau Chương 60. Số trận theo bộ đo hiện tại khác ví dụ trong phiếu. Tỷ lệ dưới trần 10% ở cả ba cách chơi.

| Người máy | Trận | ≥10 sao /57 | 15 sao /57 | Trận, linh kiện | Rương, linh kiện | Tăng |
|---|---:|---:|---:|---:|---:|---:|
| Thường | 404 | 55 | 2 | 331.771 | 18.580 | 5,60% |
| Đội cố định | 467 | 53 | 2 | 382.577 | 18.002 | 4,71% |
| Giỏi | 526 | 57 | 36 | 402.051 | 28.017 | 6,97% |
| Giỏi, giữ riêng lõi sao | 489 | 57 | 36 | 389.971 | 28.422 | 7,29% |

**Giới hạn khi so với main.** Dù không mở rương, người máy giỏi vẫn tự dùng lõi khu để học công thức. Trong ván đo, máy học `grove` sau bài 80, trước đây là sau bài 107. Vì thế số liệu mặc định của người máy giỏi khác main. Riêng Chương 12–60, thắng lần đầu 214 → 213 trên 245 bài, ba sao lần đầu 190 → 192 và ba sao trong ba lượt vẫn là 223. Giữ nguyên cách mua trong phép đo mặc định và luật nhận lõi tự động cho người chơi.

Chạy đối chứng trong `packages/z_def` bằng `CHEST_CONTROL=1 flutter test -r expanded test/fusion_*near_test.dart test/fusion_*far_test.dart`. Chỉ người máy đối chứng để dành số lõi mới, cùng ngân sách mua công thức như main `ef6c4a6`. Bỏ biến này để đo cả ảnh hưởng của lõi mới. Test kiểm tra tỷ lệ thưởng ở cả hai cách đo.

### Thử và quay lại

- Mở lại bản có 10 sao, bấm nhận hai lần, thử lại sau khi khôi phục bản sao. Kiếm đủ 15 sao và nhận phần còn lại. Bật Giảm rung để kiểm tra số đổi ngay.
- Qua khu Sinh tồn lần đầu rồi về bản đồ trước khi chốt. Test dùng 1.105 điểm, được Bạc. Chốt ván, quay lại khu và để dở ở 2.222 điểm, vẫn hiện kỷ lục 1.105.
- Giữ bản sao trước thử. Trước khi gộp có thể về main trước PR. Bản cũ không giữ trường mới khi ghi lại và không tính lõi sao. Khôi phục bản sao trước thử sẽ mất tiến trình phát sinh sau thời điểm sao lưu.

| Màn | 412 × 915 | 360 × 640, chữ ×1,3 | 320 × 568 |
|---|---|---|---|
| Chương | [Ảnh](../../packages/z_def/test/goldens/linux/chests_412_chapter.png) | [Ảnh](../../packages/z_def/test/goldens/linux/chests_360_chapter.png) | [Ảnh](../../packages/z_def/test/goldens/linux/chests_320_chapter.png) |
| Mục lục | [Ảnh](../../packages/z_def/test/goldens/linux/chests_412_index.png) | [Ảnh](../../packages/z_def/test/goldens/linux/chests_360_index.png) | [Ảnh](../../packages/z_def/test/goldens/linux/chests_320_index.png) |

## Máy của khu

**1B · 2.34.0+4075 · Chờ thử điện thoại và duyệt merge.** [Yêu cầu](z-def-may-cua-khu/cau-lenh.md) · [Hình mẫu](z-def-may-cua-khu/mau-may-cua-khu.png) · [Tranh trong game](../../packages/z_def/assets/art/zone_machines.webp)

Mỗi bài chiến dịch từ Chương 6 dùng máy của khu, kể cả bài trùm và bài đã lưu. Trinh sát ghi tác dụng ngay trên phần kỹ năng. Trong trận, giữ nút để xem lại. Chỉ chạm một lần khi có lượt và quái trong vùng. Càng đông quái lúc bấm càng mạnh, tối đa 150%. Máy tự nạp sau 20 giây giao chiến, kể cả khi đang chạy. Ba chấm là ba lượt có thể để dành tới Đánh tiếp. Máy đánh giúp cũng biết chờ dồn quái.

| Khu | Máy đang chạy | Tác dụng ở 100% |
|---|---|---|
| Nhà máy | [Máy ép](../../packages/z_def/test/goldens/linux/machine_press.png) | Hàng 6–8, mất 60% máu |
| Kho lạnh | [Van khí lạnh](../../packages/z_def/test/goldens/linux/machine_vent.png) | Hàng 5–11, cả quái bay, đông 4 giây và mất 15% máu |
| Nhiễm độc | [Van axit](../../packages/z_def/test/goldens/linux/machine_acid.png) | Hàng 8–10, ngập 6 giây, mất 8% máu mỗi giây và 4 giáp |
| Lò luyện | [Máng gang](../../packages/z_def/test/goldens/linux/machine_chute.png) | Cột nhiều điểm nhất, hàng 3–13, cháy 5 giây, mất 5% máu mỗi giây |
| Hang nữ chúa | [Kén nổ](../../packages/z_def/test/goldens/linux/machine_cocoon.png) | Hai cột mỗi bên, hàng 3–13, cả quái bay, lùi 2 ô và mất 5% máu |

Sức máy chốt lúc bấm. Axit và gang vẫn đánh quái vào sau. Thống kê máy tách khỏi tháp, thông thạo và thử thách. Ba đợt cuối tăng dần tới ×2 ở Chương 4–11, ×6 ở Chương 12–60 và ×3,4 từ Chương 61. Giữ hệ số Đánh tiếp và cách tính linh kiện. Luật 14 ghi cờ máy, bản ghi 9–13 giữ lịch và hệ số cũ.

### Kết quả đo 1B

Bot thường dùng hạt 1–6, đội cố định và bot giỏi dùng hạt 1–3. Mỗi hạt nặng như nhau. Chương 12–60 có 245 bài mỗi hạt, Chương 61–120 có 300. Bốn cột chiến thuật là tỷ lệ thắng ngay lần đầu của bot thường. Bản 2.31 chạy lại với M cũ và tắt máy. Bot bấm ngay thử ở từng nhịp khi nút sáng. Bot để dành quyết định cùng lúc với các thao tác khác, theo cùng điều kiện như Máy đánh giúp.

- Chương 12–60, để dành thắng 1.009/1.470 bài ngay lần đầu, hơn bấm ngay 38 bài (2,59 điểm phần trăm) và thấp hơn 2.31 0,61 điểm. Đội cố định 3★ lần đầu từ 47,21% xuống 42,18%. Bot giỏi 3★ trong ba lượt từ 92,11% lên 93,33%.
- Chương 61–120, tỷ lệ thắng ngay tăng 0,72 điểm. Đánh tiếp lệch dưới 0,5 đợt ở cả hai nhóm. Thời gian tính theo giây ×1, gồm các lần đánh lại, tách riêng Đánh tiếp.
- Mọi trận đo đều kết thúc. Không kẹt khi dùng máy tới Chương 120. Đối chứng 2.31 kẹt bài 469 hạt 3, không bấm với M mới kẹt bài 65 hạt 2. Kẹt nghĩa là hết 40 lần thử mà chưa thắng.
- Các ngưỡng bot áp dụng cho cả nhóm chương. Riêng Kho lạnh và Hang nữ chúa, không bấm chỉ thắng ngay khoảng 54%. Riêng Lò luyện, bot giỏi đạt 86% trong ba lượt. Ở Khu nhiễm độc, ba chiến thuật cùng đạt 70%.

#### Chương 12–60

| Khu | 2.31 % | Để dành % | Bấm ngay % | Không bấm % | Cố định 3★ đầu % | Giỏi 3★ ≤3 % |
|---|---:|---:|---:|---:|---:|---:|
| Chung | 69,25 | 68,64 | 66,05 | 64,08 | 42,18 | 93,33 |
| Máy ép | 74,33 | 77,00 | 74,67 | 74,00 | 56,00 | 94,00 |
| Van khí lạnh | 65,00 | 63,33 | 58,33 | 54,00 | 36,00 | 100,00 |
| Van axit | 68,67 | 70,00 | 70,00 | 70,00 | 39,33 | 96,00 |
| Máng gang | 74,67 | 68,67 | 65,33 | 67,33 | 41,33 | 86,00 |
| Kén nổ | 62,96 | 63,70 | 61,48 | 54,07 | 37,78 | 90,37 |

| Khu | Giây cũ | Giây mới | Lượt thường | Lượt giỏi | Đánh tiếp cũ | Đánh tiếp mới |
|---|---:|---:|---:|---:|---:|---:|
| Chung | 301,34 | 315,46 | 5,62 | 6,37 | 2,73 | 2,77 |
| Máy ép | 282,63 | 284,89 | 4,03 | 4,63 | 3,22 | 3,24 |
| Van khí lạnh | 311,02 | 334,41 | 6,59 | 6,77 | 2,31 | 2,52 |
| Van axit | 300,89 | 308,36 | 1,99 | 2,59 | 2,60 | 2,34 |
| Máng gang | 322,90 | 328,35 | 6,69 | 8,17 | 3,00 | 3,16 |
| Kén nổ | 293,07 | 326,77 | 9,39 | 9,19 | 2,53 | 2,57 |

#### Chương 61–120

| Khu | 2.31 % | Để dành % | Giây mới | Lượt thường | Đánh tiếp cũ | Đánh tiếp mới |
|---|---:|---:|---:|---:|---:|---:|
| Chung | 56,56 | 57,28 | 235,60 | 4,98 | 2,43 | 2,24 |
| Máy ép | 46,67 | 50,00 | 209,60 | 2,92 | 2,65 | 2,27 |
| Van khí lạnh | 56,94 | 60,56 | 245,13 | 6,34 | 2,43 | 2,45 |
| Van axit | 51,11 | 49,72 | 202,09 | 2,72 | 1,90 | 1,50 |
| Máng gang | 63,33 | 60,83 | 274,16 | 6,61 | 2,51 | 2,62 |
| Kén nổ | 64,72 | 65,28 | 271,75 | 8,07 | 2,65 | 2,34 |

#### Sức từng máy và tải khi có 160 quái

So sánh trên cùng 60 lịch thường, mỗi lịch ba hạt 1–3, giữ thời tiết và đường, bỏ thay loài theo khu. Vì phiếu chưa chỉ định đội tháp, phép đo dùng sáu ghế lần lượt là Súng liên thanh, Cột điện, Tia laser, Đại bác, Súng liên thanh và Đại bác. Dò sáu lần bằng chia đôi để tìm mức máu còn giữ được tường, tính theo máu gốc của lịch. Dưới độ phân giải thì tính 0. Trung bình khi tắt máy là **0,3044**, khác mốc 0,378 trong phiếu. Tỷ số lấy trên cùng đội và lịch của lần đo này.

| Máy | Mức máu ban đầu | Sau chỉnh | Tỷ số sau chỉnh | Nhịp luật (ms) | Lệnh vẽ |
|---|---:|---:|---:|---:|---:|
| Máy ép | 0,3991 | 0,3991 | 1,3113 | 0,215 | 761 |
| Van khí lạnh | 0,3863 | 0,3863 | 1,2690 | 0,019 | 785 |
| Van axit | 0,4121 | 0,3835 | 1,2597 | 0,291 | 788 |
| Máng gang | 0,4280 | 0,4086 | 1,3424 | 0,029 | 496 |
| Kén nổ | 0,3569 | 0,3569 | 1,1724 | 0,048 | 668 |

Ban đầu Van axit đạt ×1,3538 và Máng gang ×1,4061. Hạ axit từ 11% xuống 8% máu/giây (−27,27%), gang từ 6% xuống 5% (−16,67%). Giữ các số khác của phiếu. Cả năm nằm trong khoảng ×1,15–1,35. Đo nhịp luật trên Linux khi máy chạy, lấy số lệnh vẽ cao nhất giữa hiệu ứng. Đây là số trên môi trường phát triển, chờ đối chiếu trên CI và điện thoại.

#### Kiểm tra lại

Trong `packages/z_def`, chạy `ZM=save,normal,1 flutter test --no-pub -r expanded test/machine_measure.dart` rồi lưu đầu ra từng hạt. Dùng `before` để mô phỏng 2.31, `save` để dành, `immediate` bấm ngay, `never` không bấm. Đổi `normal` thành `fixed` hoặc `skilled` cho đội cố định hoặc bot giỏi. Tổng hợp bằng `dart run tool/machine_report.dart` kèm các tệp đầu ra. Đo sức bằng `dart run tool/machine_power.dart 1`, thay 1 bằng 2 rồi 3. Bảng chiến dịch dùng cùng hàm đo biên dịch Dart AOT để chạy nhiều hạt.

- Luật và phát lại ở `zone_machine_test.dart`. Nút, giữ xem luật, tạm dừng, bảy ảnh và giới hạn tải ở `zone_machine_ui_test.dart`. Máy đánh giúp thử thêm đội gọn trong 24 phương án, giữ nguyên test 10 bài cũ.
- Test cũ đổi M ở `fusion_waves_test.dart`, thêm phép đo ở `fusion_measure.dart`. Theo xác nhận của Owner, `phase12_test.dart` thêm đúng 11 khung, giới hạn riêng WebP 68.108 byte, phần còn lại gồm cả index vẫn dưới 5 MiB (5.186.045 byte).
- Ảnh chuẩn cập nhật ở Chương 6 trở đi gồm `fusion_drag`, `fusion_selected`, `fusion_rare`, `herd_overlay`, `phase6` và hai ảnh chuẩn bị `fusion_prepare` (gợi ý máy), `scout_lanes` (máu đầu đàn theo M).

### Thử trên điện thoại

- [ ] Mở bài cũ ở Chương 5 rồi Chương 6. Kiểm tra tên máy trong Trinh sát, giữ nút, [đếm giây](../../packages/z_def/test/goldens/linux/machine_empty.png), bấm khi có viền sáng và thử giữ tới ba lượt.
- [ ] Thử năm khu ở ×1 và ×2. Chọn tháp giữa sân khi máy chạy. Thử giảm hiệu ứng, tạm dừng, chuyển ứng dụng và quay lại.
- [ ] Thử trùm và [Đánh tiếp ở 360 điểm](../../packages/z_def/test/goldens/linux/machine_extra.png), gọi máy chiến đấu riêng. Xem số lần chạy, sát thương và thời gian đóng băng ở kết quả.
- [ ] Chơi lại bằng Máy đánh giúp. Kiểm tra Sinh tồn và Lái máy không có nút mới.

**Quay lại.** Bỏ hai commit của 1B trên nhánh thử. Giữ khóa `z_def.save.v10` và schema 10. Bản ghi luật 14 chỉ phát trên bản có hỗ trợ máy.

## Menu giữ Z

**2.31.0+4072 · Chờ thử máy.** Khi dùng ứng dụng khác, giữ Z rồi chạm **Z def**. Nếu game đang mở, trở lại đúng màn đang chơi. Ô ở Trang chủ và menu dùng chung màn game, bản lưu máy và sao lưu Drive. Để về menu cũ, vào **Cài đặt → Z nổi → Menu giữ Z** rồi tắt **Z def**.

- [x] [Menu](../../test/pet_quick_menu_test.dart) hiện hai hàng nút, thêm cuối cấu hình cũ, nhớ khi tắt và chỉ gọi mở game một lần. Kiểm tra sát đỉnh và sát đáy, có và không có nhạc.
- [x] [Plugin Android](../../packages/petserve_android/android/src/test/java/com/trungtn87/petserve_android/PetserveAndroidPluginTest.java) mở đúng MainActivity với action riêng và cùng cờ như Đạp xe.
- [x] [Điều hướng](../../test/widget_test.dart) mở lạnh rồi Quay lại về Trang chủ, giữ trận khi gọi lại game, mở thông báo hoặc chuyển qua Đạp xe.
- [ ] Thử trên điện thoại từ ứng dụng khác, khi mở lạnh và khi đang ở bản đồ khu, trận Sinh tồn hoặc Lái máy. Thử lúc chuông đang reo và xác nhận báo thức vẫn ở trên cùng.

## Sinh tồn · Bản đồ khu

**2.30.0+4071 · PR b, chờ thử máy và duyệt merge.** Từ **Z def → Sinh tồn** vào thẳng [bản đồ](../../packages/z_def/test/goldens/linux/area_360_start.png). Các phần bên dưới mục này ghi lại những bản trước.

### Thử trên điện thoại

1. Dùng bản thử từ nhánh PR trên máy thử. Sao lưu trước khi nâng cấp. Nếu có ván cũ, ghi nhớ lượt và số linh kiện. Vào Sinh tồn, xem dòng chốt ván, ra vào lại và đối chiếu. Kỷ lục cũ giữ nguyên sau lần chuyển này.
2. Chạm một trong hai khu đầu để xem [đường, quái, súng và mốc](../../packages/z_def/test/goldens/linux/area_390_preview.png). Đổi khu miễn phí trước khi qua và khi không có ván dở ở đó. Máy đánh thử lần lượt, ưu tiên ô đang chờ. Khi lỗi, chạm **Thử lại**.
3. Đặt súng, ghép và đổi module. Chuyển nền lúc xếp rồi quay lại. Thử ×3, gộp, thoát hẳn lúc đang đánh. **Chơi tiếp** phải đánh lại từ đầu lượt với đúng cách xếp, số đợt và máu từng cổng. Vào khu khác phải hỏi chốt một lần.
4. Đủ điểm thì mở khu giáp ngay. Thử đường 1 → 3 → 6 → 8 → 11. [Khu trùm](../../packages/z_def/test/goldens/linux/area_390_boss.png) phát 6 súng trên bàn rộng. Không gộp qua đợt 6, 12, 18… Chạm bỏ qua màn ra mắt. Qua lần đầu nhận lõi và mở 12, 13. Vùng 2 có thời tiết, vùng 3–5 có một đột biến, từ vùng 6 có hai. Vuốt xuống vùng cũ để đánh lại.
5. Chốt ván, kiểm tra [khu mới mở và điểm thành phần](../../packages/z_def/test/goldens/linux/area_360_opened.png). Đánh lại cùng súng, xem [xếp hạng](../../packages/z_def/test/goldens/linux/area_390_ranks.png). Mỗi khu giữ 5 ván, bằng điểm ưu tiên ván trước. Ba lượt đầu ngày nhận 15 linh kiện mỗi đợt, sau đó 5. Qua lần đầu thêm 60 kể cả khi hết lượt. Chưa qua đợt nào thì không thưởng và không mất lượt.
6. Kiểm tra cửa căn cứ, việc qua 10 đợt, hạ 400 quái, phá kỷ lục khu và huy hiệu Trụ vững (5/20/50 khu, giữ bậc cũ). Chưa kiểm trên điện thoại thật, gồm tốc độ tính mốc, cuộn và chơi ×3.

### Dữ liệu và quay lại

Giữ `z_def.save.v10`, schema 10. Ngăn tùy chọn `areas` ghi luật 1, hạt, túi súng, sức quái, số ô khi tính máu, mốc, trạng thái qua khu, điểm và ngày. Ván dở giữ bản chép đội lúc vào khu để học công thức sau đó không đổi tháp đã ghép. Không chép `areas` vào đội đánh thử. Tắt ứng dụng lúc chốt chỉ có hai trạng thái lưu hợp lệ, trước chốt hoặc đã cộng thưởng và xóa ván. Bản sao Drive dùng chung bộ đọc. Mẫu 100 khu đã tính mốc, đủ 500 điểm kèm ngày, chưa có ván dở, tăng **20.385 byte**. Đội chờ tính mốc và ván dở tốn thêm chỗ tạm thời.

Kiểm tra bằng dữ liệu giả xuất từ mã 2.29.0 ở `050309f`. Đang ở đợt 5, kỷ lục 20 và đã dùng một lượt. Lần đầu vào bản đồ nhận 40 linh kiện, từ 300 lên 340 và còn một lượt. Thử đọc lại, kiểm tra lõi đang lắp, đã tiêu, tổng lõi và bậc Bạc. So 20 bài Máy đánh giúp (31–50, đội Chương 10, kế hoạch thắng đầu tiên nếu có) trước và sau tách mã, khớp cả đội, hướng xây, kết quả, máu tường, số nhịp và tiền hạ quái.

Muốn quay lại trước merge, dùng mã `050309f` trên nhánh riêng. Sau merge có thể hoàn tác PR và đóng bản mới cùng chữ ký với mã phiên bản cao hơn. Giữ riêng bản sao trước khi thử. 2.29.0 bỏ ngăn `areas` khi ghi lại, mất khu đã mở, điểm, mốc, ván dở, tốc độ và nguồn lõi từ khu trùm. Lõi lắp có thể bị tháo nếu không còn đủ nguồn. Ván kiểu cũ đã chốt không tự trở lại. Khôi phục bản sao trước nâng cấp sẽ mất cả tiến trình chơi sau thời điểm sao lưu. Không gỡ ứng dụng để hạ phiên bản.


### Đo 720 khu

Mỗi hàng 60 khu từ hạt 10000–10059. Bừa, Kỹ, Sai 1 và Sai 3 là **số khu qua trên 60** khi đặt bừa, tính kỹ, hay sai lần đầu và hay sai trong ba lần. Phút là trung vị ván tính kỹ, bỏ thời gian xếp. Hai cột mất điểm so tổng với ván tính kỹ. Bốc lại đếm số khu cần đổi ít nhất một lần, cột dưới 8 đếm khu vẫn thiếu sau tám lần.

| Khu | Chương | Bừa | Kỹ | Sai 1 | Sai 3 | Mất khi bỏ ghép | Mất khi đảo ô | Phút ×2 | Bốc lại | <8 | ≥180s / lượt trùm | ≥300s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Vùng 1 | 3 | 10 | 51 | 36 | 50 | 35.0% | 49.8% | 3.95 | 3 | 0 | – | – |
| Vùng 1 | 10 | 16 | 45 | 32 | 51 | 26.6% | 40.4% | 3.26 | 10 | 0 | – | – |
| Vùng 1 | 45 | 17 | 50 | 33 | 50 | 14.0% | 40.0% | 4.10 | 3 | 0 | – | – |
| Vùng 3 | 3 | 8 | 50 | 32 | 46 | 30.7% | 47.9% | 3.80 | 4 | 0 | – | – |
| Vùng 3 | 10 | 11 | 47 | 26 | 50 | 27.5% | 44.9% | 3.36 | 9 | 0 | – | – |
| Vùng 3 | 45 | 15 | 48 | 29 | 44 | 10.2% | 39.0% | 4.01 | 5 | 0 | – | – |
| Vùng 6 | 3 | 10 | 51 | 27 | 43 | 35.3% | 58.3% | 3.88 | 2 | 0 | – | – |
| Vùng 6 | 10 | 15 | 48 | 25 | 45 | 29.1% | 48.7% | 3.32 | 8 | 0 | – | – |
| Vùng 6 | 45 | 12 | 43 | 27 | 44 | 11.9% | 50.8% | 4.36 | 6 | 0 | – | – |
| Trùm 1 | 3 | 7 | 54 | 37 | 54 | 44.3% | 57.9% | 3.53 | 1 | 0 | 0/479 | 0 |
| Trùm 1 | 10 | 11 | 47 | 30 | 49 | 31.9% | 39.9% | 3.11 | 10 | 0 | 2/469 | 0 |
| Trùm 1 | 45 | 17 | 48 | 42 | 52 | 21.8% | 29.8% | 4.23 | 1 | 0 | 6/672 | 0 |

Chạy trong `packages/z_def` với `dart tool/area_balance.dart 1 60`, thay 1 bằng 2 và 3 cho hai đội sau. Nối lần lượt `3`, `6` hoặc `1 boss` để đo hai vùng và khu trùm. Vùng 1 khớp từng ô PR a. Khu trùm có 8/1.620 lượt chạm 180 giây (0,49%), không lượt nào chạm 300 giây. Đếm các lượt tính kỹ, đặt bừa, ba lần hay sai và bỏ ghép. Test giữ trùm sống qua hai mốc cũng kiểm tra hết khống chế, tăng tốc và vỡ tường.

**Không chỉnh số cân bằng.** Qua khu bằng 65% Bạc rồi cộng 3 điểm phần trăm mỗi vùng, tối đa 75%. Trùm 55%, Vàng 120%. Trùm có `bossHp: 50`, nửa ngân sách, không nhân 1,6. Đội chỉ mở 3 hoặc 4 tháp dùng đủ các loại đã có.

### Linh kiện mỗi phút

Đội Chương 10, tốc độ ×2, lượt đủ thưởng, bỏ thời gian xếp. Hai kiểu Sinh tồn dùng 10 hạt 10000–10009. Bản cũ máy chỉ huy đi đường quen, bản mới tính kỹ vùng 1 qua 8/10 khu. Chiến dịch đánh lại bài 42 bằng Máy đánh giúp. Phút thực ở ×2 tính bằng số nhịp chia 3.600.

| Mẫu | Linh kiện | Nhịp | Linh kiện/phút | So với cũ |
|---|---:|---:|---:|---:|
| Sinh tồn 2.29.0 | 3.580 | 205.831 | 62,61 | – |
| Khu thường, đánh lại | 2.010 | 145.658 | 49,68 | −20,66% |
| Khu thường, tính cả lần đầu | 2.490 | 145.658 | 61,54 | −1,71% |
| Chiến dịch bài 42 | 398 | 12.918 | 110,92 | +77,14% |

### Test cũ đã gỡ hoặc thay

Giữ kiểm tra thưởng, đội, mốc lõi và dữ liệu hỏng ở phase15b/19b. Chuyển các ca trùm, rung, đầu đàn, tháp mới, module, lõi và bầy quái sang trận khu hoặc Game thường. Ca đọc ván 2.16.0 ở phase17 nay kiểm tra chốt ván. Ca vỡ tường kiểm tra một lần ghi ở area_book_test. Các ca sau phụ thuộc chế độ đã bỏ.

| Tệp test | Ca cũ | Lý do |
|---|---|---|
| phase15b | Máy chỉ huy chơi trọn ván · mới chơi | Bỏ máy chỉ huy và cách đo thời lượng ván cũ |
| phase15b | Máy chỉ huy chơi trọn ván · Chương 3 | Bỏ máy chỉ huy và cách đo thời lượng ván cũ |
| phase15b | Máy chỉ huy chơi trọn ván · Chương 10 | Bỏ máy chỉ huy và cách đo thời lượng ván cũ |
| phase15b | Máy chỉ huy chơi trọn ván · Chương 45 | Bỏ máy chỉ huy và cách đo thời lượng ván cũ |
| phase15b | Lưu ở đầu đợt rồi mở lại đánh ra đúng kết quả cũ | Ván cũ chỉ chốt, kiểm tra phát lại ở area_book_test |
| phase15b | Có 22 thẻ, ba độ hiếm, mỗi lượt ba thẻ khác nhau | Gỡ thẻ |
| phase15b | Thẻ hết lượt thì không ra nữa, thẻ lạ thì từ chối | Gỡ thẻ |
| phase15b | Từng thẻ đổi đúng chỉ số của ván | Gỡ thẻ |
| phase15b | Vá tường, pin và nâng cấp có tác dụng ngay | Gỡ thẻ |
| phase15b | Lõi dự phòng dựng lại tường đúng một lần | Gỡ thẻ |
| phase15b | Mưa sao băng, Tường gai và Súng liên thanh gây thêm sát thương | Gỡ thẻ |
| phase15b | Đổi khu mỗi 5 đợt, trùm ở đợt cuối, tháp giữ nguyên thứ tự ghế | Đổi sang trùm mỗi 6 đợt, kiểm tra ở area_regions_test |
| phase15b | Từ căn cứ vào sảnh, vào trận, máy tự xây và tự chọn thẻ | Bỏ sảnh, máy chỉ huy và chọn thẻ |
| phase15b | Tắt máy chỉ huy thì tự tay xếp như trận thường | Bỏ sảnh, máy chỉ huy và chọn thẻ |
| phase15b | Vỡ tường thì tổng kết, lưu kỷ lục và mở ván mới được | Chuyển sang kết quả, lưu và chơi lại theo khu |
| phase15b | Vừa màn 320×568, chữ ×1 | Bỏ sảnh và thẻ, kiểm tra màn mới ở phase16 và ui |
| phase15b | Vừa màn 360×640, chữ ×1.3 | Bỏ sảnh và thẻ, kiểm tra màn mới ở phase16 và ui |
| phase15b | Vừa màn 412×915, chữ ×2 | Bỏ sảnh và thẻ, kiểm tra màn mới ở phase16 và ui |
| phase15b | Vừa màn 800×1280, chữ ×1 | Bỏ sảnh và thẻ, kiểm tra màn mới ở phase16 và ui |
| phase19b | 22 thẻ chia bốn bộ, bộ nào cũng gom được 6 thẻ | Gỡ bộ thẻ và hiệu ứng |
| phase19b | Mốc 3 và 6 của từng bộ đổi đúng thứ nó nói | Gỡ bộ thẻ và hiệu ứng |
| phase19b | Thành trì tự hồi tường và đẩy lùi cả bầy đúng một lần | Gỡ bộ thẻ và hiệu ứng |
| phase19b | Ba thẻ mới gây tác dụng thật | Gỡ bộ thẻ và hiệu ứng |
| phase19b | Máy chọn giúp thích thẻ làm đủ mốc | Gỡ bộ thẻ và hiệu ứng |
| phase19b | Các đợt được vào là đầu khu, tới ba phần tư kỷ lục | Gỡ vào thẳng đợt |
| phase19b | Có đủ thẻ của các đợt bỏ qua, nghiêng về bộ đã chọn | Gỡ vào thẳng đợt |
| phase19b | Vào từ đợt 16 thì ván gọn và vẫn có hồi kết | Gỡ vào thẳng đợt |
| phase19b | Hạ trùm xong mới có ngã rẽ, chọn thẻ rồi mới chọn đường | Gỡ ngã rẽ và đường hiểm |
| phase19b | Đường hiểm trâu hơn 25%, đổi trùm, linh kiện gấp rưỡi | Gỡ ngã rẽ và đường hiểm |
| phase19b | Sảnh, chọn thẻ và ngã rẽ vừa màn 320 · chữ ×1 | Gỡ ngã rẽ và đường hiểm |
| phase19b | Sảnh, chọn thẻ và ngã rẽ vừa màn 360 · chữ ×1.3 | Gỡ ngã rẽ và đường hiểm |
| phase19b | Sảnh, chọn thẻ và ngã rẽ vừa màn 412 · chữ ×2 | Gỡ ngã rẽ và đường hiểm |
| phase19b | Sảnh, chọn thẻ và ngã rẽ vừa màn 800 · chữ ×1 | Gỡ ngã rẽ và đường hiểm |
| phase19b | Không chọn đường thì sau 8 giây đi đường quen | Gỡ ngã rẽ và đường hiểm |
| ui | Ảnh chuẩn: sảnh, chọn thẻ và kết quả Sinh tồn | Thay 5 ảnh chế độ cũ bằng ảnh bản đồ, ván khu và kết quả |

## Sinh tồn · Đánh một khu

**2.29.0+4070 · PR a, chờ thử điện thoại.** “Đi mở từng khu” thay “Nuôi tháp tới khi tiến hóa” trong lộ trình. Từ **Z def → Sinh tồn → Đánh thử khu mới**, máy chọn khu thường vùng 1. Bản thử không ghi ván, trả thưởng hay dùng lượt trong ngày. Có thể về sảnh để chơi tiếp ván cũ.

### Thử một tay

1. Bật chữ 1,3. Chờ máy đánh thử, xem điểm cần qua, Bạc và Vàng. Khi chưa chọn súng, xem túi súng và quái chính ngay trên khay. Trong [màn xếp](../../packages/z_def/test/goldens/linux/area_360_setup.png), chạm súng rồi chạm ô hoặc [kéo lên sân](../../packages/z_def/test/goldens/linux/area_360_drag.png). Xem ô đường sáng và số ô trong tầm. Phải xếp hoặc bỏ bớt để khay còn tối đa ba súng.
2. Mỗi đợt thắng thêm một súng và một lượt nâng, để dành được. Thử kéo từ khay và từ sân. Hai súng cùng loại chưa ghép, đều dưới cấp 3 thì cộng cấp, tối đa 3. Kéo cấp 3 lên cấp 1 hoặc ngược lại thì đổi chỗ. So số ô sáng trước khi thả với tầm của tháp sau khi nâng. Chạm tháp cấp 3 để đổi module đã nghiên cứu. Chạm **Đổi chỗ** trước khi chạm tháp kia nếu muốn đổi hai súng cấp 3.
3. [Kéo hai tháp cấp 3](../../packages/z_def/test/goldens/linux/area_360_fusion.png), xem tên, quà và tầm của tháp giữ rồi thả. Nếu kéo quá nhanh hoặc dùng cách chạm, bấm **Ghép** để xác nhận. Luật ghép tự do, quà và công thức đã học dùng chung với chiến dịch. Ghép lúc xếp không phải chờ một giây và được thêm hai lượt nâng. Chiến dịch vẫn cấm ghép khi chuẩn bị.
4. Chạm **Gộp** để chọn 1, 2 hay 3 đợt. Sau mỗi lượt, kiểm tra nút trở về **Gộp 1**. Khi [đang đánh](../../packages/z_def/test/goldens/linux/area_390_battle.png), thử ×1, ×2, ×3. Tốc độ được nhớ trong phiên mở ứng dụng. Các đợt gộp cách nhau 6 giây, dùng máu đợt đầu và nhân toàn bộ điểm lượt đó với 1,5. Từng cổng giữ nguyên máu qua lượt. Sau 180 giây quái đi gấp đôi và miễn khống chế. Tới 300 giây tính vỡ tường.
5. Hạ ở hàng 1–7 được gấp đôi. Khi xếp hoặc đang đánh, chạm **Dừng** rồi chờ 3 giây. Trận vẫn chạy và nút trở lại như cũ. Thử nút quay lại rồi chọn **Chơi tiếp**. Chạm **Dừng** rồi **Chốt ván?** trong 3 giây để xem [điểm từ đâu](../../packages/z_def/test/goldens/linux/area_390_result.png). Thử đánh lại để so cách đặt với cùng thứ tự phát, rồi chọn **Khu khác**. Kiểm tra cả khi giảm hiệu ứng. Thử lại ván Sinh tồn cũ và đối chiếu linh kiện, lượt thưởng, kỷ lục.

### Đo khu thường vùng 1

Máy tính mốc trong isolate, mỗi lần một khu. Bạc là điểm cao nhất của một ván tính kỹ và năm ván sai ngẫu nhiên khoảng một phần ba số lần đặt hoặc nâng. Qua khu bằng 65% Bạc, Vàng bằng 120%. Máy lấp ô lấy trung vị ba ván. Nếu ván Bạc qua dưới 8 đợt, thử tối đa 8 khu và giữ khu trụ lâu nhất nếu cả tám đều thiếu.

Từ `packages/z_def`, chạy `dart tool/area_balance.dart 1 60`, thay 1 bằng 2 rồi 3. Dùng tiến trình giả như bộ đo 15B, hạt 10000–10059. Các ván đo đánh từng đợt. Ván hay sai dùng hạt khác với máy tính mốc. Điểm mất so theo tổng điểm với máy tính kỹ. Khi đo sai chỗ, đảo ô trước khi đánh, trả về vị trí đã tính trước khi chọn nước tiếp theo. Thời gian là trung vị của 60 ván tính kỹ ở ×2, bỏ thời gian xếp.

| 60 khu mỗi đội | Chương 3 | Chương 10 | Chương 45 |
|---|---:|---:|---:|
| Đặt bừa qua ngay | 10/60 · 16,7% | 16/60 · 26,7% | 17/60 · 28,3% |
| Tính kỹ qua ngay | 51/60 · 85,0% | 45/60 · 75,0% | 50/60 · 83,3% |
| Hay sai qua ngay | 36/60 · 60,0% | 32/60 · 53,3% | 33/60 · 55,0% |
| Hay sai qua trong 3 lần | 50/60 · 83,3% | 51/60 · 85,0% | 50/60 · 83,3% |
| Mất điểm nếu không ghép | 35,0% | 26,6% | 14,0% |
| Mất điểm nếu đảo ô | 49,8% | 40,4% | 40,0% |
| Phút ở ×2 | 3,95 | 3,26 | 4,10 |
| Phải bốc lại | 3 | 10 | 3 |
| Vẫn dưới 8 đợt sau 8 lần | 0 | 0 | 0 |

Đặt bừa qua trung bình 43/180 (23,9%). Đội Chương 10 tính kỹ vừa chạm mốc 75%. Không chỉnh ngân sách, hệ số máu, mốc, điểm giữ tường hay hai lượt nâng sau ghép.

Chạy thêm `dart tool/area_balance.dart starters 60` cho đội mới. Nếu chỉ mở Liên thanh, Đại bác và Băng, không có ba súng khác nhau cùng bắn chính hoặc phòng không. Phát cả ba để không trùng và không phải chờ mở thêm tháp.

| Đội mới | Vào được | Qua đợt 1 khi tính kỹ | Bốc lại | Vẫn dưới 8 đợt |
|---|---:|---:|---:|---:|
| 3 tháp | 60/60 | 60/60 | 31 | 0 |
| 4 tháp | 60/60 | 60/60 | 8 | 0 |
| 5 tháp | 60/60 | 60/60 | 8 | 0 |

Kiểm trên Linux với Flutter 3.50.1. Phân tích tĩnh sạch, 114 test khu, giao diện và ghép súng đều đạt. Đã kiểm tra tầm của 13 tháp ở cấp 1 và 3, thao tác kéo và chạm, khung hình chậm 500 ms và cả hai khổ màn ở cỡ chữ 1,3. Cảnh 160 quái trung bình 0,142 ms/nhịp. Đo lại sau khi sửa thao tác chơi tay, mọi số trong hai bảng trên giữ nguyên. Không gỡ test cũ. Chưa thử tốc độ tính mốc, cảm giác kéo và độ mượt ×3 trên điện thoại.

**Hoãn tới PR b** sau khi a đã merge. Bản đồ, xếp hạng, khu trùm, vùng sau, bản lưu, thưởng và chuyển ván dở đi cùng việc thay hẳn phần cũ. Bản a không thay schema hay khóa lưu. Có thể bỏ qua nút thử, hoặc hoàn tác PR a trên một nhánh mới để gỡ phần thử.

## Ghép tự do và hai đợt mới

**2.28.0+4069 · Đã merge.** Hai thay đổi đi cùng một bản cài. Chưa đạt mốc của 16 cặp thường. [PR #121 và bảng bot](https://github.com/trungtn87/Ai-PetServe/pull/121). Chờ thử trên điện thoại.

1. Từ Chương 4, vào [Chuẩn bị](../../packages/z_def/test/goldens/linux/fusion_prepare.png) và mang tối đa năm loại tháp thường theo giới hạn của bài. Mua công thức cũ trong Cây tiến hóa để mở đòn hiếm. Công thức và lõi đã mua vẫn còn.
2. Nâng hai tháp lên cấp trận 3. Khi đang đánh hoặc nghỉ, [kéo tháp nhập lên tháp giữ](../../packages/z_def/test/goldens/linux/fusion_drag.png). Xem tên, tác dụng và chiều ngược ở dưới sân. Lúc kéo, cả trận dừng. Thả ngoài để hủy. Chạm để chọn, giữ yên để Bùng sức, dùng nút Dời để chuyển ô.
3. [Tháp giữ](../../packages/z_def/test/goldens/linux/fusion_selected.png) nghỉ một giây. Xây lại trên ô trống. Cùng loại được ×1,7 sát thương. Khác loại có quà của tháp nhập. Đúng chiều và đã học thì có thêm đòn riêng của [ghép hiếm](../../packages/z_def/test/goldens/linux/fusion_rare.png). Đổi module được, không thể tách hay ghép tiếp. Bán chỉ hoàn phần tháp giữ. Siêu tháp chỉ được giữ, quà không hưởng hệ số Siêu tháp.
4. Mở một bài đã lưu, xem Trinh sát, chơi rồi mở lại. Hai đợt mới lật cột của hai đợt cuối. Đầu đàn và trùm chỉ ra ở đợt cuối thật. Ba đợt cuối tăng dần tới ×2 ở Chương 4–11, ×4,3 ở 12–60, ×2 từ 61. Trùm và quái do trùm gọi giữ máu cũ. Đánh tiếp dùng hệ số cuối nhân lũy thừa 2,0 / 1,8 / 2,1 cho quái thường. Đầu đàn giữ hệ số cuối như khi vừa thắng.
5. Kiểm tra kho và phần thưởng theo số đợt gốc. Khi đợt đã ra hết và không con nào mất máu suốt 60 giây, quái nổi giận. Sát thương lên tường tăng gấp đôi và tiếp tục gấp đôi mỗi 30 giây cho tới khi quái mất máu.

### Cân bằng trong bản nháp

Chỉ tăng máu ở ba đợt cuối. Đo bot thường trên 245 bài × 3 hạt giống tại mỗi mốc thử. Do kết quả từng trận ảnh hưởng tới mua nâng cấp, tỉ lệ thắng không nhất thiết giảm ở mỗi nấc.

| M ở Chương 12–60 | Thắng ngay | Tỉ lệ |
|---|---|---|
| 4 | 515/735 | 70,07% |
| 4,1 | 521/735 | 70,88% |
| 4,3 | 510/735 | 69,39% |

Giữ ×1,7 cho cặp đôi. Súng băng đôi lên Siêu tháp giới hạn chậm ở 95% như mức tối đa của Siêu tháp cũ. Gió đi với Súng băng hoặc Bể axit giảm lực đẩy từ 0,4 xuống 0,28 ô. Với Bể axit, sát thương đất giảm từ 16 xuống 11,2. Quái đang chậm vì Súng băng đôi cũng chỉ lùi 0,28 ô, cách nhau ít nhất 2,6 giây. Khổng lồ và đầu đàn vẫn lùi nửa đoạn. Khi hiệu chỉnh ở M = 4, Bể axit Gió giảm từ 3,77 xuống 2,41. **Cáp móc đôi chưa đạt**. Đo ở M = 3 / 4 / 4,3 / 5 lần lượt được 0,98 / 1,08 / 1,13 / 1,02. Cặp đôi không có quà để chỉnh. Giữ nguyên tháp gốc, chờ quyết định trước khi vượt phạm vi.

### 169 cách ghép

Hạt giống 1 trên tám bài với M = 4,3. Hàng là tháp giữ, cột là tháp nhập. **153/169 cặp đạt 1,15–2,50.** In đậm 13 cặp dưới mốc và 3 cặp trên mốc, xét trước khi làm tròn. Bể axit Gió đạt 2,34 và Máy thả bình độc Lạnh đạt 1,55. Tia laser đôi, Cột điện đôi và Cáp móc đôi đều dưới mốc. Cặp đôi không có quà và không dùng hệ số hiếm. Giữ nguyên ×1,7 và tháp gốc, chưa duyệt thay luật.

| Giữ / Nhập | Súng liên thanh | Đại bác | Súng băng | Quạt lốc | Tia laser | Cột điện | Súng cối lửa | Máy phun độc | Cáp móc | Bể axit | Tháp mắt thần | Máy thả bình độc | Chuồng chó máy |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Súng liên thanh | 1,26 | 1,43 | 1,62 | 1,68 | 1,27 | 1,24 | 1,35 | 1,26 | 1,38 | 1,45 | 1,30 | 1,41 | 2,02 |
| Đại bác | 1,18 | 1,40 | 1,90 | 1,86 | 1,24 | 1,20 | 1,32 | 1,20 | 1,45 | 1,36 | 1,30 | 1,23 | 1,73 |
| Súng băng | 1,53 | 2,42 | 1,47 | **2,63** | 1,89 | 1,66 | 1,63 | 1,83 | 1,76 | 2,41 | 1,74 | 1,61 | 2,09 |
| Quạt lốc | 1,29 | 1,76 | 1,81 | 1,34 | 1,49 | 1,33 | 1,38 | 1,31 | 1,56 | 1,77 | 1,42 | 1,53 | 2,01 |
| Tia laser | 1,27 | 1,56 | 1,79 | 1,90 | **1,12** | 1,29 | 1,51 | 1,38 | 1,51 | 1,59 | 1,32 | 1,53 | 2,30 |
| Cột điện | **1,13** | 1,28 | 1,53 | 2,42 | 1,16 | **0,99** | 1,22 | **1,06** | **1,02** | 1,27 | **0,95** | 1,26 | 2,30 |
| Súng cối lửa | **1,09** | 1,41 | 1,57 | 1,58 | 1,24 | 1,15 | 1,51 | **1,09** | 1,48 | 1,31 | 1,30 | 1,23 | 1,68 |
| Máy phun độc | 1,26 | 1,48 | 1,66 | 1,97 | 1,26 | 1,27 | 1,25 | 1,39 | 1,65 | 1,59 | 1,34 | **1,13** | 2,06 |
| Cáp móc | 1,43 | 2,47 | **1,12** | 1,16 | 1,95 | 1,62 | **2,55** | 1,68 | **1,13** | 2,46 | 1,51 | **2,77** | 1,84 |
| Bể axit | 1,38 | 1,50 | 1,34 | 2,34 | 1,37 | 1,32 | 1,56 | 1,55 | 1,61 | 1,20 | 1,49 | 1,49 | 2,45 |
| Tháp mắt thần | 1,56 | 2,33 | 1,45 | 1,64 | 2,01 | 1,50 | 1,74 | 1,56 | 1,57 | 2,32 | 1,33 | 1,76 | 1,70 |
| Máy thả bình độc | 1,21 | 1,27 | 1,55 | 1,59 | 1,21 | 1,22 | 1,34 | **1,08** | 1,45 | 1,23 | 1,26 | 1,38 | 2,06 |
| Chuồng chó máy | 1,32 | 1,73 | 1,39 | 1,37 | 1,55 | 1,28 | 1,57 | 1,34 | **1,13** | 1,59 | 1,43 | 1,63 | 1,29 |

### 12 công thức hiếm

Hệ số riêng thay hệ số 1,6 chung và chỉ áp dụng cho phần giữ trong chiến dịch luật 13. Đòn riêng và module vẫn hoạt động. Ở M = 4,3, Lưới điện hơn ghép thường 14,24% khi dùng hệ số 2,6. Tăng riêng hệ số này lên 3,2 cho mức chênh 29,40%. Cả 12 công thức đạt khoảng 20–60%.

| Công thức | Hệ số | Thường / gốc | Hiếm / gốc | Hiếm hơn thường |
|---|---:|---:|---:|---:|
| Đạn napalm | 4,8 | 1,41 | 1,79 | 27,10% |
| Bão lạnh | 1,6 | 1,81 | 2,51 | 38,24% |
| Lưới điện | 3,2 | 1,53 | 1,98 | 29,40% |
| Laser hồi năng | 4,2 | 1,27 | 1,55 | 22,32% |
| Lốc lửa | 1,6 | 1,38 | 1,97 | 42,22% |
| Bãi chông | 0,95 | 1,18 | 1,73 | 46,54% |
| Bom khí độc | 3,5 | 1,97 | 2,56 | 29,82% |
| Bể độc | 2,6 | 1,55 | 2,23 | 43,93% |
| Đạn tẩm độc | 1,6 | 1,26 | 1,62 | 28,48% |
| Mắt sấm | 1,6 | 1,50 | 2,29 | 52,84% |
| Bãi mìn lửa | 2,3 | 1,34 | 1,74 | 29,79% |
| Bầy chó độc | 2 | 1,34 | 2,04 | 52,14% |

### Đo và thử lại

Trong `packages/z_def`, chạy `flutter test -r expanded` trên Linux. Đo ba hạt giống 1, 2, 3 bằng `FUSION_REPORT=1 flutter test -r expanded test/fusion_{normal,skilled}_{near,far}_test.dart test/fusion_fixed_near_test.dart`. Mỗi hàng in số thắng ngay, 3★ ngay, 3★ trong ba lượt, số trận, số ghép, tổng nhịp, nhịp hết việc, số lần Đánh tiếp, số đợt vượt qua và bài kẹt. Các nhóm có 40, 245, 300 bài. So sánh luật 12, ghép theo sát thương và ghép ngẫu nhiên. Mặc định CI chạy riêng từng chặng, một hạt giống, không chạy bảng 169 cặp. Tập hợp đầu ra thành bảng Markdown bằng `dart run tool/fusion_report.dart log-bot.txt log-cap.txt`. Ô chưa đo ghi dấu gạch ngang.

Chạy `dart run tool/fusion_pairs.dart` hoặc thêm `rare` để chỉ đo công thức. Mẫu gồm bài 116, 132, 148, 163, 181, 207, 229, 251. Mỗi bài giữ sáu ghế cố định, đặt Súng liên thanh và Cột điện ở hai ghế đầu để chống bay, Đại bác ở ghế cuối. Ba ghế còn lại dùng cùng một loại tháp giữ. Đo ngưỡng máu vẫn thắng bằng chia đôi, lấy trung bình tám ngưỡng rồi chia cho đội chưa ghép. Các cột lần lượt là tháp giữ, tháp nhập, ghép thường so với đội gốc, ghép hiếm so với đội gốc và hiếm so với thường.

Giữ `z_def.save.v10` và lịch gốc 4–5 đợt. Chỉ tạo hai đợt khi lấy bài sau giảm khó. Bản ghi 13 lưu lệnh ghép, số đợt thêm và hệ số cuối. Bản ghi 9–12, Sinh tồn và Lái máy dùng luật cũ. Khi cần quay lại, hoàn tác cả hai commit và dựng bản có số build cao hơn. Giữ bản lưu, không dùng bản ghi 13 với trình phát cũ.

## Module mở ở cấp 3

2.26.0+4067 · **PR #119 còn ở dạng nháp.** Ba chặng đạt các mốc đã duyệt trên Linux. Không có bài kẹt tới Chương 120. Đổi module giúp bot giỏi lấy thêm 11 bài 3★ trong ba lượt ở Chương 61–120, nhưng mất 5 bài ở Chương 12–60. Chưa thử điện thoại, chưa duyệt merge hay phát hành.

Ở chiến dịch luật 12, nghiên cứu module đầu tiên cho một loại tháp thường tăng 60% sát thương của loại tháp đó ngay khi xây. Hệ số 1,6 giữ nguyên ở cả ba cấp trận. Nghiên cứu module thứ hai không cộng dồn. Hiệu ứng riêng của module chỉ mở ở cấp trận 3. Với các tháp này, giá nâng cấp 3 vẫn bằng 1,2 lần giá xây, bán hoàn nửa số đã chi. Tháp chưa nghiên cứu và tháp ghép giữ nguyên giá và sức đánh. Không chỉnh máu quái.

### Cách chơi và cách thử

1. Nghiên cứu Đạn nảy và Đạn xuyên giáp ở căn cứ. Ở [Chuẩn bị](../../packages/z_def/test/goldens/linux/modules_prepare.png), chọn tháp và kỹ năng. Cặp phụ thuộc module ghi điều kiện khi đã có đủ hai tháp và đã nghiên cứu module đó.
2. Chọn Súng liên thanh vừa xây. [Cấp trận 2](../../packages/z_def/test/goldens/linux/modules_level2.png) báo trước module. Nâng lên [cấp trận 3](../../packages/z_def/test/goldens/linux/modules_level3.png) để gắn. Cấp Thân ở căn cứ không mở module trong trận. Chưa dùng lần nào thì chọn cấp nghiên cứu cao nhất, hòa thì theo thứ tự trong Module.
3. Chạm tên còn lại để đổi miễn phí. Tháp ngừng bắn một giây. Chạm lại nút sáng hoặc lúc đang nâng, dời hay bị trói sẽ không đổi. Đổi xóa điện tích và nhịp Đóng băng. Quái đã trúng đòn tiếp tục chịu hiệu ứng. [Siêu tháp](../../packages/z_def/test/goldens/linux/modules_surge.png) vẫn nằm ở hàng lệnh cũ.
4. Đổi ở một tháp rồi kiểm tra tháp cùng loại đã cấp 3 vẫn giữ module riêng. Tháp tiếp theo lên cấp 3 dùng lựa chọn vừa đổi. Bán rồi xây lại về cấp 1. Đánh tiếp giữ tháp. Thử thắng, thua hoặc thoát, đóng và mở lại để kiểm tra lựa chọn được nhớ.
5. Máy chỉ huy dùng module cấp cao nhất. Đã bỏ hai đội thử thêm với Máy phun độc và Máy thả bình độc vì đội hình cũ qua được bài 222 và các bài còn lại trong test máy chỉ huy. Chạy thử và đánh thật cùng luật. Tháp ghép không gắn module.

Bản lưu vẫn dùng schema 10 và khóa `z_def.save.v10`. Trường `lastModules` không bắt buộc, bỏ qua tên lạ và sai loại tháp. Ghi vào máy khi gắn hoặc đổi, không gọi thêm mạng. Bản sao Drive cũ vẫn đọc được. Bản ghi chiến dịch mới dùng luật 12, lưu bộ ban đầu và lệnh đổi. Sinh tồn, Lái máy và bản ghi đến luật 11 giữ luật cũ. Giữ nguyên bầy quái, tỷ lệ, Dò hang và thẻ gặp lần đầu của 1A.

### Đối chiếu bot

Hai bên dùng hạt giống 1 và quái theo khu từ Chương 6. Chương 1 đo riêng với nâng tháp trong trận ở cả hai bên. Từ bài 6 dùng cùng tiến trình mẫu sau bài 5 như phép đo 1A. Đến Chương 11 dùng đội hình đối chứng. Chương 61–120 chạy lại từ đầu như 1A, kể cả lượt tích lũy của bot giỏi. Đổi module chỉ dựa vào quái hiện trên sân trong tầm tháp. Ví dụ, gặp nhóm từ ba con hoặc có màng thì dùng Đạn nảy, gặp một con có giáp hoặc trùm thì dùng Đạn xuyên giáp. Bot thường và đội cố định không đổi.

Kẹt là chưa thắng sau 40 lượt, kể cả các lần nới luật. Dòng lâu nhất ghi bài × số lượt, theo thứ tự bot thường, đội cố định và bot giỏi (được đổi ở luật 12). Cột 2.25.0 dùng chung một kết quả cho hai dòng bot giỏi vì bản này chưa có lệnh đổi.

| Chương 1–11 · 55 bài | 2.25.0 | 2.26.0 |
|---|---:|---:|
| Thường thắng ngay | 51 (92,7%) | 52 (94,5%) |
| Cố định 3★ ngay | 29 (52,7%) | 28 (50,9%) |
| Giỏi 3★ trong ba lượt, cho đổi ở luật 12 | 42 (76,4%) | 40 (72,7%) |
| Giỏi 3★ trong ba lượt, giữ module | 42 (76,4%) | 39 (70,9%) |
| Lâu nhất | 36 × 7, 36 × 7, 54 × 4 | 6 × 2, 6 × 2, 54 × 4 |
| Bài kẹt | 0 | 0 |

| Chương 12–60 · 245 bài | 2.25.0 | 2.26.0 |
|---|---:|---:|
| Thường thắng ngay | 163 (66,5%) | 167 (68,2%) |
| Cố định 3★ ngay | 124 (50,6%) | 124 (50,6%) |
| Giỏi 3★ trong ba lượt, cho đổi ở luật 12 | 225 (91,8%) | 227 (92,7%) |
| Giỏi 3★ trong ba lượt, giữ module | 225 (91,8%) | 232 (94,7%) |
| Lâu nhất | 215 × 8, 222 × 7, 229 × 38 | 58 × 3, 161 × 16, 117 × 23 |
| Bài kẹt | 0 | 0 |

| Chương 61–120 · 300 bài | 2.25.0 | 2.26.0 |
|---|---:|---:|
| Thường thắng ngay | 155 (51,7%) | 150 (50,0%) |
| Cố định 3★ ngay | 96 (32,0%) | 98 (32,7%) |
| Giỏi 3★ trong ba lượt, cho đổi ở luật 12 | 214 (71,3%) | 242 (80,7%) |
| Giỏi 3★ trong ba lượt, giữ module | 214 (71,3%) | 231 (77,0%) |
| Lâu nhất | 477 × 23, 419 × 21, 501 × 36 | 485 × 30, 420 × 40, 469 × 33 |
| Bài kẹt | 0 | 0 |

- Chương 1–11, bot thường tăng 1,82 điểm phần trăm, trong biên 5 điểm. Bot giỏi đổi module tăng 1,82 điểm so với giữ nguyên. Chặng này chỉ ghi nhận chênh lệch khi đổi.
- Chương 12–60, bot thường đạt 68,2% (mốc 60–70%), đội cố định đạt 50,6% (tối đa 60%), bot giỏi có đổi đạt 92,7% (tối thiểu 90%). Đổi kém giữ nguyên 2,04 điểm, trong giới hạn 2,5 điểm.
- Chương 61–120, đổi hơn giữ nguyên 3,67 điểm, vượt mốc 2 điểm. Đội cố định thắng bài 420 ở lượt 40, sát giới hạn.

### Lượt gắn và sát thương

Bảng tính tất cả lượt của bot thường, cố định và giỏi có đổi, từ Chương 12 đến 120. Mỗi cột là lượt gắn tự động cộng lượt đổi sang module đó, rồi đến phần trăm sát thương tháp ghi được trong thời gian gắn. Mẫu số gồm cả tháp chưa có module và tháp ghép. Số này gồm cả sát thương cơ bản của tháp. Tháp hỗ trợ có thể hữu ích dù ít sát thương.

| Module | 12–60 | 61–120 |
|---|---:|---:|
| Đạn xuyên giáp | 4086 · 17,04% | 5087 · 12,68% |
| Đạn nảy | 2784 · 11,74% | 3257 · 10,45% |
| Đạn chùm | 754 · 7,80% | 848 · 6,78% |
| Đạn cháy | 0 · 0,00% | 0 · 0,00% |
| Đóng băng | 0 · 0,00% | 0 · 0,00% |
| Giòn lạnh | 212 · 0,64% | 199 · 0,41% |
| Quạt đôi | 1114 · 7,97% | 1403 · 5,46% |
| Luồng xoáy | 0 · 0,00% | 0 · 0,00% |
| Laser phá màng | 0 · 0,00% | 0 · 0,00% |
| Tách tia | 125 · 1,29% | 101 · 0,51% |
| Giật choáng | 196 · 1,07% | 295 · 0,89% |
| Tụ điện | 210 · 0,60% | 268 · 0,61% |
| Đầu nổ xuyên | 145 · 1,72% | 136 · 1,04% |
| Khói mù | 0 · 0,00% | 0 · 0,00% |
| Độc đậm đặc | 124 · 1,02% | 161 · 0,97% |
| Vòi phun dài | 0 · 0,00% | 0 · 0,00% |
| Khóa cáp | 4 · <0,01% | 0 · 0,00% |
| Móc thép | 26 · 0,04% | 24 · 0,02% |
| Axit mạnh | 84 · 0,25% | 98 · 0,16% |
| Axit đặc | 0 · 0,00% | 0 · 0,00% |
| Kính khuếch đại | 0 · 0,00% | 0 · 0,00% |
| Soi khe giáp | 0 · 0,00% | 0 · 0,00% |
| Bình nén | 0 · 0,00% | 0 · 0,00% |
| Bình keo | 0 · 0,00% | 0 · 0,00% |
| Răng lửa | 0 · 0,00% | 0 · 0,00% |
| Pin lớn | 0 · 0,00% | 0 · 0,00% |

Không thấy bot gắn Đạn cháy, Đóng băng, Luồng xoáy, Laser phá màng, Khói mù, Vòi phun dài hay Axit đặc ở hai chặng này. Khóa cáp rất hiếm. Bot giữ lựa chọn cũ và không thử hết hai nhánh. Chưa có đối chứng để kết luận các module này yếu. Sáu module của Mắt thần, Máy thả bình độc và Chuồng chó máy nằm ngoài đội hình của phép đo.

### Kiểm tra và quay lại

Trong `packages/z_def`, chạy `flutter test test/battle_modules_test.dart test/battle_modules_ui_test.dart test/phase16b_test.dart test/phase17_test.dart test/ui_test.dart` và `flutter test -r expanded test/module_*_test.dart`. Sáu tệp đo bot chạy song song. `module_measure.dart` kiểm chênh lệch đổi theo từng chặng. `battle_modules_test.dart` kiểm hệ số ở ba cấp, một hoặc hai module, chưa nghiên cứu, tháp ghép và Sinh tồn. `battle_modules_ui_test.dart` kiểm năm nhãn cách viền trên ít nhất 3 điểm, nút module cao ít nhất 44 điểm và vị trí sân.

PR ban đầu sửa bước kiểm tra bỏ nút chọn Đạn xuyên giáp trong `ui_test.dart` và ảnh `loadout.png`. Lần cân bằng cập nhật [phase6.png](../../packages/z_def/test/goldens/linux/phase6.png), [tree_card.png](../../packages/z_def/test/goldens/linux/tree_card.png) cùng ba ảnh trong trận ở trên. Ảnh Chuẩn bị 412 × 915 giữ nguyên.

Chưa thử điện thoại. Muốn quay lại thì dùng mã 2.25.0 trước PR, giữ nguyên dữ liệu v10. Bản cũ bỏ qua trường mới và không hiểu lệnh đổi trong bản ghi luật 12.

## Mỗi khu một bầy quái

Bản 1A · 2.25.0+4066. Từ Chương 6, khi mở chương mới, xem hai ô quái ở trinh sát. Chạm để xem luật và cách trị. Trong trận, thẻ gặp lần đầu ở dưới sân tự tắt sau bốn giây. Sổ quan sát giữ tên từng con đã gặp, còn lại là bóng đen.

| Khu | Quái nhỏ | Quái to | Cách xử lý |
|---|---|---|---|
| Nhà máy | Bọc nổ | Kẻ ăn sắt | Dồn đạn vào Kẻ ăn sắt trước khi hạ cả cụm. Hạ Bọc nổ xa tường. |
| Kho lạnh | Trượt băng | Cua băng | Dùng cối phá băng hoặc bắn qua Cua, chặn cú lao bằng băng. |
| Nhiễm độc | Nấm xác | Sên nhớt | Dùng độc, cối hoặc hũ kết liễu Nấm. Hạ Sên để cả hàng chậm lại. |
| Lò luyện | Cặp xích | Cầu dung nham | Làm chậm để tăng sát thương và ngắt đà lăn. Cẩn thận con lẻ sau khi đứt xích. |
| Hang nữ chúa | Bóng ma | Nhện tơ | Đánh dấu để lộ Bóng ma và tăng sát thương. Tránh dồn sức vào một tháp gần Nhện. |

Giữ nguyên thông số Owner giao. Mỗi lần ra quân dùng số thứ tự từ 1 và chỉ số đợt để lọc quái bay rồi xét tỷ lệ 35% trên các loại đủ điều kiện. Đánh tiếp dùng cùng luật. Không thêm lượt rút số ngẫu nhiên. Trùm, đầu đàn, quái bầy và quái gọi giữa trận giữ luật cũ. Chương đã lưu, Chương 1–5, Sinh tồn, Lái máy và phát lại thiếu tỷ lệ đều dùng 0. Loại gốc vẫn quyết định chỉ số, thưởng và mồi ngọc.

Mười tấm WebP từ gói tranh 21 có 144 khung kể cả Cua vỡ băng và con thứ hai của Cặp xích. Đặt tại `assets/herds` với mục lục riêng, ghép khi đọc để giữ nguyên kiểm tra tập khung và giới hạn 5 MiB của `assets/art` ở giai đoạn 12. Khi đánh chỉ cần hai tấm quái của khu. Giảm hiệu ứng dừng vòng nổ động và tắt vệt nhớt.

### Dò hang, Dồn sức và thẻ gặp lần đầu

Trinh sát và kiểm tra đội dùng các loại thật sự ra trong bài. Chỉ hiện ô của quái theo khu có mặt. Game xê dịch nhịp trước khi xếp thứ tự ra quân. Trinh sát mô phỏng thứ tự ấy bằng một bộ sinh riêng với cùng hạt giống, kể cả lượt chọn cánh yếu. Dò hang lấy trực tiếp lịch đã xếp, giữ nhịp và cột, hiện tên quái theo khu. Ở bài 31, đợt 3 có 31 Mắt bay trên lịch gốc, sau đổi còn 0.

Dồn sức và điều kiện Xả năng lượng xét loại sau đổi. Dồn sức vẫn cộng 25% theo loại gốc của quái đã ra sân. Chẳng hạn Bọc nổ từ Lính được tính cùng Lính. Tỷ lệ 0 giữ cách đếm cũ. Các bảng bot dưới đây không đổi sau khi chạy lại.

Thẻ gặp lần đầu phủ phần trên sân trong bốn giây. Chạm xuyên qua thẻ được. Kiểm tra khung vẽ trước, trong và sau khi hiện, đối chiếu [ảnh Nhện tơ 412 × 915](../../packages/z_def/test/goldens/linux/herd_overlay.png). Chạy `flutter test test/forecast_test.dart test/herd_overlay_test.dart` để kiểm tra từng con, nhịp, cột, phát lại hai thẻ ở năm khu và vị trí sân.

### Đo bằng bot trên Linux

Dùng cùng chiến lược, trang bị, cách nâng và nới luật của bộ thử cũ. Không thêm luật chọn tháp hay cho bot xem lịch ra quân. Mỗi cột chạy lại tiến trình từ đầu, một bên tắt bầy, một bên bật từ Chương 6. Số đo mô phỏng chưa phản ánh trực tiếp người chơi.

| Chương 12–60 · 245 bài | Tắt | Bật |
|---|---:|---:|
| Thường thắng ngay | 158 (64,5%) | 163 (66,5%) |
| Đội cố định 3★ ngay | 128 (52,2%) | 124 (50,6%) |
| Giỏi 3★ trong ba lượt | 230 (93,9%) | 225 (91,8%) |
| Thường nhiều lượt nhất | 8 | 8 |

| Chương 61–120 · 300 bài | Tắt | Bật |
|---|---:|---:|
| Thường thắng ngay | 146 (48,7%) | 155 (51,7%) |
| Giỏi thắng ngay | 218 (72,7%) | 212 (70,7%) |
| Bài kẹt | 0 | 0 |

Số bài mà mỗi loại tháp dẫn đầu sát thương ở lượt đầu của bot thường, Chương 12–60. Xem toàn bộ thứ hạng trong kết quả `herds_campaign_test.dart`.

| Khu | Tắt | Bật |
|---|---|---|
| Nhà máy | cannon 15 | cannon 16 |
| Kho lạnh | mortar 14 | mortar 16 |
| Nhiễm độc | mortar 17 | mortar 18 |
| Lò luyện | gun và mortar cùng 11 | cannon 12 |
| Hang nữ chúa | gun 14 | gun 13 |

Có ba loại tháp dẫn đầu ở năm khu. So trực tiếp với bản cũ, chỉ Lò luyện đổi ngôi. Chưa đạt ba khu đổi ngôi. Không chỉnh số để ép thứ hạng.

### Kiểm tra 1A

- Chạy `flutter test test/herds_campaign_test.dart test/herds_fixed_test.dart test/herds_skilled_test.dart` trong gói để đo ba chiến lược. Phát lại một trận mỗi khu phải khớp sao và máu tường.
- Thử bản lưu mở đến Chương 6 trước cập nhật, mở tiếp tới Chương 60, ghi đủ mười loại đã gặp. Kích thước 528.478 byte. Xem phép so v9 và v10 ngay dưới.
- Xem năm ảnh chuẩn trong `test/goldens/herd_*.png`. Đo 160 quái trên năm sân độc lập, mỗi sân 200 nhịp mỗi khu, không đặt tháp, tính cả lượt đầu. Kiểm tra đủ quân sau mỗi lượt. Trung bình cao nhất 0,567 ms, tối đa 508 lệnh vẽ trên Linux cục bộ. Lần đo ngắn 200 nhịp khi chạy song song có lúc đạt 1,237 ms ở Nhà máy. Cần xác nhận trên CI.
- Trên điện thoại, thử đổi khu, chạm ô trinh sát, gặp lại quái sau khi thoát, bật giảm hiệu ứng và đánh tiếp. Khi quay lại bản trước, tiến trình mới ở v10 sẽ không xuất hiện trong bản 4065.

## Bản lưu gọn

1A, phần A. Mỗi đợt trong `generated` là một chuỗi Base64. Mỗi quái có một byte ghi chiều thay đổi nhịp, mã loại cố định và cột, tiếp theo là độ lệch nhịp dạng varint. Hai byte Fletcher-16 cuối đợt kiểm tra lỗi. Không sinh lại lịch, kể cả khi hai quái ra cùng nhịp. Danh sách `herds` trống nếu chưa gặp quái theo khu.

- Mở bản lưu cũ hoặc khôi phục Drive vẫn đọc được mảng ba trường. Sau khi kiểm tra, game ghi `z_def.save.v10` và giữ các khóa trước đó. Khi đặt lại, game xóa từ khóa cũ nhất tới v10.
- Thử với 295 bài đã mở đến Chương 60, ba sao mỗi bài đã qua. JSON UTF-8 giảm từ 2.223.796 xuống 524.339 byte. Đối chiếu từng quái, cột và nhịp sau khi đọc lại. Bảng hồi quy giai đoạn 9 giữ 161, 105, 142, 238.
- Thử máy bằng bản lưu mẫu, mở lại sau khi chơi một bài và kiểm tra sao cùng lịch cũ. Quay lại bản 4065 sẽ dùng tiến trình trước khi cập nhật. Các lượt mới chỉ có ở v10.

## Lắp lõi vào tháp

Phần 20B của giai đoạn 20, Owner duyệt lúc 20:06 ngày 25/12/2026. Mục đích: cùng một tháp mà chơi khác hẳn, và lõi trùm có việc để dùng rất lâu.

### Luật

- Mỗi tháp một ô lõi trong Cây tiến hóa, nhánh **Lõi**, mở từ khi có lõi đầu tiên.
- Cấp 1 tốn 1 lõi và 200 linh kiện, cấp 2 thêm 2 lõi và 400, cấp 3 thêm 3 lõi và 800. Đủ cấp 3 cho cả 13 tháp là 78 lõi.
- Tháo hoặc đổi loại thì lấy lại đủ lõi, không lấy lại linh kiện.
- Lõi đang lắp không dùng để mở máy hay ghép tháp được. Sắp thiếu lõi cho hai việc đó thì có dòng nhắc, không chặn.
- Tháp ghép dùng lõi của tháp gốc. Có tác dụng ở chiến dịch, đợt thêm và Sinh tồn.

| Lõi | Tháp được gì | Cấp 1 | Cấp 2 | Cấp 3 |
|---|---|---:|---:|---:|
| Nữ chúa | Cứ 8 giây thả 3 bọ cắn con khỏe nhất trong tầm, mỗi con bằng số giây bắn của tháp | 0,8 | 1,4 | 2,2 |
| Mắt chúa | Phát thứ tư trúng yếu điểm, đau gấp | 1,8 | 2,4 | 3,2 |
| Khổng lồ độc | Đòn trúng mất thêm máu, bỏ qua giáp và màng nhầy | 24% | 40% | 64% |
| Chó ba đầu | Đòn trúng văng sang 2 con bên cạnh, mỗi con | 9% | 15% | 24% |

- Súng băng không gây sát thương, nên lõi cho nó mỗi giây một cú chạm lạnh vào con sát tường nhất, tính như đòn 40 sát thương nhân cấp tháp.
- Tháp mắt thần bắn yếu nên lõi giúp ít, phần soi giữ nguyên.
- Quạt lốc thổi quái đất yếu hẳn, nên bọ của Nữ chúa cũng cắn quái đất nhẹ hơn.

Số trong bảng đã chỉnh so với phiếu sau khi đo: bọ 0,7 thành 1,4 giây bắn, yếu điểm 2,6 thành 2,4 lần, axit 45% thành 40%, văng 16% thành 15%.

### Đo 4065

Thắng ngay lượt đầu, Chương 4–60, 285 bài mỗi ô. Mọi tháp đang có đều lắp lõi từ Chương 4.

| | Không lõi | Cấp 1 | Cấp 2 | Cấp 3 |
|---|---:|---:|---:|---:|
| Người máy thường, bốn loại chia đều | 68,4% | 71,2% | 73,7% | 75,4% |
| Người máy giỏi, bốn loại chia đều | 90,5% | chưa đo | 91,9% | 92,3% |

| Cả đội một loại, cấp 2 | Nữ chúa | Mắt chúa | Khổng lồ độc | Chó ba đầu |
|---|---:|---:|---:|---:|
| Người máy thường | 70,5% | 73,0% | 75,1% | 74,7% |

- Bốn loại lệch nhau 4,6 điểm. Phiếu đặt không quá 5.
- Từng cặp lõi và tháp, cấp 2, sát thương trong 90 giây: Mắt chúa thêm 22 tới 36%, Khổng lồ độc 40 tới 44%, Chó ba đầu 19 tới 31% khi đông và gần như không có gì khi quái đi lẻ, Nữ chúa 6 tới 55%, hợp tháp bắn một con hơn tháp nổ lan.
- Đợt thêm 3 với đội có lõi, có gọi máy: 81% ở Chương 4–11, 76% ở Chương 12–29. Đợt thêm 5 ở Chương 12–29 là 10%.
- Sinh tồn, 8 ván mỗi ô: có lõi thì đánh nhanh hơn nhưng số đợt ở giữa bảng không đổi (24 đợt ở Chương 3 và 10, 30 đợt ở Chương 45), vì mỗi đợt quái trâu hơn khoảng một phần ba và ván thường dừng ở đợt trùm.

Hiệu ứng vẽ bằng code, không thêm tranh. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu chuyển sang kiểu 9. Bản lưu 2.23.0 được giữ riêng, cài lại 2.23.0 thì về đúng tiến trình trước khi cập nhật.

### Nghiệm thu 4065

- [x] [Test 20B](../../packages/z_def/test/phase20b_test.dart): giá từng cấp, đổi và tháo trả đủ lõi, dòng nhắc, bản lưu cũ và hỏng, bốn lõi trên mọi tháp đang có, tháp ghép, Sinh tồn, phát lại trận, màn nhỏ, chữ gấp đôi, Giảm rung.
- [x] Đã xem ảnh thẻ lắp lõi và tháp có lõi trong trận.
- [ ] Thử máy Android: nhận ra tháp nào lắp lõi gì giữa trận, vệt sáng không rối lúc đông quái.
- [ ] Chờ Owner nghiệm thu.

## Đánh tiếp và gọi máy

Phần 20A của giai đoạn 20, Owner duyệt lúc 20:06 ngày 25/12/2026. Mục đích: lúc tháp mạnh nhất thì được chơi thêm thay vì hết trận, và máy nuôi ở Lái máy có việc trong chiến dịch.

### Đánh tiếp

- Từ Chương 2, bài 1 tới 4 của mỗi chương. Thắng xong chọn **Cất thưởng** hoặc **Đánh tiếp**, tối đa năm đợt thêm. Bài trùm, máy đánh giúp và Sinh tồn không có.
- Mỗi đợt thêm là đợt cuối của bài, quái trâu gấp nhiều lần đợt trước và ra dày hơn (khoảng cách còn 40%). Chương 2–3 gấp 1,7 lần, Chương 4–11 gấp 2,3 lần, từ Chương 12 gấp 2,4 lần. Bàn có 80 con thì quái sau chờ ở cổng.
- Tháp, năng lượng, máu tường giữ nguyên. Sao, linh kiện, bài kế đã chốt từ lúc thắng.

| Qua đợt thêm | 1 | 2 | 3 | 4 | 5 |
|---|---:|---:|---:|---:|---:|
| Thưởng thêm, tính trên thưởng của bài | 20% | 50% | 100% | 180% | 300% |

- Vỡ tường hoặc dừng giữa đợt thì còn một phần ba thưởng thêm đang giữ. Đánh lại bài cũ thì thưởng thêm còn một phần ba.
- Lần đầu qua đợt thêm 3 ở mỗi chương nhận 1 lõi trùm của chương. Số lõi suy từ kỷ lục nên không nhận hai lần.
- Qua đợt nào thì cả phần đang giữ vào kho ngay. Bấm Đánh tiếp mới rút hai phần ba ra cược, nên tắt máy ở màn chọn không mất gì.
- Bản đồ chiến dịch ghi số đợt thêm nhiều nhất ở từng bài.

### Gọi máy

- Chỉ có trong đợt thêm. Máy đang dùng ở Lái máy ra giữ tường 20 giây, sạc 70 giây rồi gọi lại được.
- Máy tự đi tới chỗ đông. Kéo ngang trên bàn là cầm lái: đi nhanh hơn và mạnh thêm một phần tư.
- Máy súng bắn ba con sát tường, Máy tia xuyên cả cột, Máy cối ném vào chỗ đông, Máy lửa xòe rộng, gần tường thì đau hơn.
- Sức tính theo cấp máy so với chương: mỗi cấp hơn kém 10%, thấp nhất 50%, cao nhất 200%.

### Đo 4064

Người máy chơi như người thường, chơi thử trên cùng những trận đã thắng. Mỗi đợt dài khoảng 40 tới 70 giây ở ×1.

| Tỉ lệ qua đợt thêm | Số trận | Đợt 1 | Đợt 2 | Đợt 3 | Đợt 4 | Đợt 5 |
|---|---:|---:|---:|---:|---:|---:|
| Chương 2–3 | 8 | 100% | 88% | 63% | 50% | 0% |
| Chương 4–11 | 32 | 100% | 100% | 78% | 22% | 0% |
| Chương 12–29 | 72 | 100% | 93% | 68% | 29% | 7% |
| Chương 30–42 | 52 | 100% | 96% | 63% | 40% | 8% |

| Qua đợt thêm 3 | Không gọi máy | Súng | Tia | Cối | Lửa |
|---|---:|---:|---:|---:|---:|
| Chương 4–11 | 63% | 78% | 81% | 84% | 72% |
| Chương 12 trở lên | 56% | 68% | 75% | 69% | 67% |

- Máy gánh khoảng 5% tới 24% trận, Máy lửa ít nhất, Máy tia nhiều nhất.
- Người máy cầm lái gây thêm khoảng một phần năm sát thương so với để máy tự đi, nhưng tỉ lệ qua đợt gần như bằng nhau.
- Trận thường không đổi luật nên bảng cân bằng của 2.22.0 giữ nguyên.

Máy và đạn vẽ bằng code trên tranh có sẵn. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu giữ kiểu 8, thêm một mục kỷ lục đợt thêm. Cài lại 2.22.0 vẫn đọc được bản lưu, nhưng mất kỷ lục đợt thêm và lõi nhận từ đó.

### Nghiệm thu 4064

- [x] [Test 20A](../../packages/z_def/test/phase20a_test.dart): luật từng đợt, chốt sao, thưởng khi cất, vỡ tường và tắt máy, lõi mỗi chương, bốn máy, cầm lái, phát lại trận, bản lưu cũ và hỏng, ba cỡ màn, chữ gấp đôi, Giảm rung.
- [x] Đã xem ảnh màn chọn, máy trong trận và màn kết quả ở 412 × 915.
- [ ] Thử máy Android: đợt thêm đông quái ở ×2 không giật, kéo ngang lái máy không vướng chạm tháp.
- [ ] Chờ Owner nghiệm thu.

## Bộ thẻ và ngã rẽ

Phần 19B của giai đoạn 19, Owner duyệt lúc 12:32 ngày 25/12/2026. Mục đích: bỏ đoạn đầu ván Sinh tồn không có gì căng, thẻ có liên quan tới nhau, phá kỷ lục có thứ để nhận. Máy chỉ huy vẫn tự đánh.

### Vào thẳng

- Chọn vào từ đợt 1, 6, 11 và tiếp tục như vậy, tới ba phần tư kỷ lục.
- Có sẵn thẻ của các đợt đã bỏ qua, nghiêng về bộ thẻ bạn chọn, cứ ba thẻ chắc chắn có một thẻ của bộ đó. Năng lượng đủ xây kín ghế ngay.
- Thưởng tính theo số đợt như chơi từ đầu. Chưa qua đợt nào sau khi vào thì không có thưởng và không mất lượt.

### Bốn bộ thẻ

| Bộ | Thẻ | Đủ 3 thẻ | Đủ 6 thẻ |
|---|---|---|---|
| Hỏa lực | Nạp đạn nóng, Quay nòng nhanh, Kính ngắm, Đầu đạn thép, Súng liên thanh, Khắc trùm | Mọi tháp +50% sát thương | Cứ 10 giây có 5 giây bắn gấp đôi |
| Thiên tai | Mưa sao băng, Sấm rền, Bão tuyết, Sàn trơn | Thiên tai ra nhanh hơn 25% | Thiên tai mạnh thêm 30% |
| Thành trì | Vá tường, Thép dày, Khiên đầu đợt, Hàn tự động, Tường gai, Lõi dự phòng | Tường tự hồi 0,4% mỗi giây | Tường dưới nửa thì đẩy lùi cả bầy, mỗi đợt một lần |
| Hậu cần | Pin dự phòng, Máy phát, Kho pin, Hồi chiêu nhanh, Săn thưởng, Nâng cấp thần tốc | Quá tải rẻ một nửa, thêm 5 năng lượng mỗi giây | Mọi tháp +60%, mỗi đợt có một Siêu tháp |

Bốn thẻ mới: Sấm rền (mỗi 8 giây sét đánh ba con khỏe nhất), Bão tuyết (mỗi 12 giây mọi quái đứng yên nửa giây), Hàn tự động (tường hồi 0,3% mỗi giây), Kho pin (quá tải rẻ hơn 25%).

Số trong bảng đã chỉnh so với phiếu sau khi đo để bốn bộ gần nhau: Hỏa lực 30% thành 50% và 4 giây thành 5 giây, Thiên tai 50% thành 30%, Hậu cần 3 thành 5 năng lượng và 30% thành 60%.

### Ngã rẽ

- Hạ trùm, chọn thẻ xong thì chọn đường cho năm đợt sau. Màn chọn ghi khu, trùm, bản đồ, thời tiết và đột biến của cả hai đường.
- Đường quen như trước. Đường hiểm có bản đồ, trùm và đột biến khác, quái trâu hơn 25%, đổi lại nhận ngay một thẻ từ Hiếm trở lên ghi sẵn trên màn và linh kiện của khu gấp rưỡi.
- Không chọn thì sau 8 giây đi đường quen.

### Mốc nhận lõi

Lần đầu qua đợt 10, 15, 20 và cứ 5 đợt sau đó nhận 1 lõi của trùm ở mốc ấy theo đường quen. Kỷ lục đang có được tính ngay. Số lõi suy từ kỷ lục nên không thể nhận hai lần.

### Đo 4063

Máu quái đợt trùm giảm từ 55% xuống 45%, vì trước đây hầu hết ván dừng đúng ở đợt trùm 25. Mỗi ô 24 ván, thời gian ở ×2, chưa tính lúc chọn thẻ.

| Chương 10 | Vào từ đợt 1 | Vào từ đợt 16 |
|---|---:|---:|
| Thời gian | 5,4 phút | 3,4 phút |
| Đoạn đầu tường không xước | 3,5 phút | 1,8 phút |
| Số đợt, ngắn nhất · giữa · dài nhất | 23 · 24 · 29 | 21 · 24 · 29 |

| Số đợt ở giữa bảng, chơi từ đợt 1 | Hỏa lực | Thiên tai | Thành trì | Hậu cần |
|---|---:|---:|---:|---:|
| Chương 3 | 21 | 24 | 23 | 22 |
| Chương 10 | 23 | 24 | 24 | 23 |
| Chương 45 | 28 | 31 | 30 | 28 |

- Đường hiểm và đường quen lệch nhau không quá 2 đợt ở giữa bảng.
- Đoạn đầu êm còn khoảng nửa ván. Phiếu đặt mốc dưới một phần ba, chưa đạt.
- Chọn thẻ bừa vẫn trụ gần bằng chọn theo gợi ý, ở giữa bảng kém không quá 1 đợt từ Chương 3. Bộ thẻ làm ván khác nhau chứ chưa làm chọn sai bị phạt.

Hiệu ứng vẽ bằng code, không thêm tranh. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu giữ kiểu 8. Ván đang dở của 2.20.0 chơi tiếp được. Cài lại 2.20.0 vẫn đọc được bản lưu, nhưng mất ván dở có thẻ mới.

### Nghiệm thu 4063

- [x] [Test 19B](../../packages/z_def/test/phase19b_test.dart): bốn bộ và hai mốc, ba thẻ mới, vào thẳng, ngã rẽ, thưởng thêm, mốc lõi, ván dở bản cũ, bốn cỡ màn, chữ gấp đôi.
- [x] Đã xem ảnh sảnh, chọn thẻ, chọn đường và kết quả ở 412 × 915.
- [ ] Thử máy Android: sét và bão tuyết không giật lúc đông quái, đọc rõ thẻ và hai đường.
- [ ] Chờ Owner nghiệm thu.

## Món ghép và chạy tiếp

Phần 19A của giai đoạn 19, Owner duyệt lúc 12:32 ngày 25/12/2026. Mục đích: món ở cổng có liên quan tới nhau, và lúc máy mạnh nhất thì được đi tiếp thay vì hết ván. Vẫn một ngón tay, không thêm nút trong trận.

### Năm món ghép

| Món ghép | Từ | Việc của nó |
|---|---|---|
| Tên lửa sấm | Tên lửa dò và Tia sét | Tên lửa nổ thì sét nảy sang hai con trong vòng 2 ô |
| Mưa băng | Thêm nòng và Đạn băng | Cứ 5 giây băng rơi trúng mọi quái trên bàn, đau và chậm lại |
| Đại pháo | Sát thương và Đạn xuyên | Cứ 4 giây một phát rộng gần 2 ô, xuyên cả cột |
| Phi đội | Bắn nhanh và Máy bay con | Bốn máy bay con thay cho hai |
| Giáp sống | Vá giáp và Khiên | Mỗi giây hồi 0,3% giáp và 2 khiên, khiên dừng ở 40 |

- Đủ hai món thì tự ghép, món gốc vẫn còn. Mỗi món chỉ thuộc một cặp.
- Cổng ghi sẵn "Ghép: ..." trên món ghép được. Có một nửa cặp thì một nửa số cổng chắc chắn mời nửa kia.
- Gara có nút xem cả năm cặp.

### Chạy tiếp

- Hạ trùm xong: đi luôn tầng sau với hết món đang có, giáp còn lại cộng 40%. Hoặc về gara.
- Mỗi chặng quái trâu gấp 2,4 lần, cộng với phần tăng của tầng.
- Qua chặng nào nhận thưởng và lõi của tầng đó ngay. Cả chuỗi tính một lượt thưởng trong ngày. Hỏng thì hết chuỗi, phần đã nhận còn nguyên.
- Chuỗi được lưu ở đầu chặng. Thoát ra rồi vào lại thì đánh lại chặng đó. Thua một ván thường không làm mất chuỗi đang để dành.
- Gara ghi chuỗi dài nhất.

### Chỉnh sức

- Máu quái và trùm thêm 35% để bù cho món ghép. Phiếu ghi 25%, đo kỹ thì chưa đủ.
- Quái chạm vạch tường đau hơn 50%, tầng Bầy đàn thêm 35% máu, tầm ném của Máy cối từ 1,2 xuống 1,1 ô. Không có ba chỗ này thì đứng yên một chỗ thắng tới 17% số ván của Máy cối.

### Đo 4062

| Thắng tầng đầu của chuỗi | Máy súng | Máy tia | Máy cối | Máy lửa |
|---|---:|---:|---:|---:|
| Bình thường, vừa cấp | 100% | 97% | 98% | 100% |
| Tay mơ, vừa cấp | 62% | 83% | 61% | 68% |
| Bình thường, thiếu 4 cấp | 61% | 63% | 69% | 81% |

Mỗi ô 112 ván ở bảy tầng. Đứng yên thắng 1 trong 528 ván. Ván thắng dài 2 phút 8 tới 2 phút 20. Tay mơ khó hơn bản 4061.

Thắng khi có sẵn một cặp và thiếu 6 cấp, tắt rồi bật phần ghép, mỗi ô 80 ván:

| Món ghép | Máy súng | Máy tia | Máy cối | Máy lửa |
|---|---:|---:|---:|---:|
| Tên lửa sấm | 36 → 60 | 25 → 41 | 46 → 50 | 61 → 72 |
| Mưa băng | 21 → 56 | 26 → 55 | 51 → 76 | 61 → 77 |
| Đại pháo | 47 → 72 | 41 → 66 | 46 → 71 | 62 → 85 |
| Phi đội | 22 → 53 | 36 → 55 | 50 → 63 | 57 → 78 |
| Giáp sống | 6 → 21 | 11 → 40 | 7 → 37 | 32 → 83 |

Chuỗi: giữa bảng thắng liền thêm 2 tới 3 tầng sau tầng đầu, dài nhất thêm 4 tầng. Không ai chạy mãi.

Hiệu ứng vẽ bằng code, không thêm tranh. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu giữ kiểu 8, chỉ thêm chuỗi đang dở và chuỗi dài nhất. Cài lại 2.20.0 vẫn đọc được, chơi tiếp ở đó thì mất hai mục này.

### Nghiệm thu 4062

- [x] [Test 19A](../../packages/z_def/test/phase19a_test.dart): năm cặp, cổng báo, từng món ghép, thưởng và lõi của chuỗi, lưu và mở lại, chuỗi hỏng, bốn cỡ màn, chữ gấp đôi, thời gian vẽ.
- [x] Đã xem ảnh gara có chuỗi, bảng món ghép, cổng báo, Mưa băng và màn kết quả ở 412 × 915.
- [ ] Thử máy Android: hiệu ứng ghép không che đạn tím, không giật, chuỗi 3 tầng không mỏi tay.
- [ ] Chờ Owner nghiệm thu.

## Ghép tháp bằng lõi

Phần 18B của giai đoạn 18, Owner duyệt lúc 11:10 ngày 25/12/2026. Mục đích: lõi trùm có việc thứ hai, và ghép tháp không phải chờ tới bài 106.

- Ghép tháp mở từ Chương 12, trước đây là Chương 22. Vẫn cần chọn đỉnh cho cả hai tháp gốc.
- Mỗi cách ghép tốn 3 lõi trùm loại nào cũng được và 1500 linh kiện. Không tốn ngọc nữa. Cách ghép đã học bằng ngọc giữ nguyên.
- Máy tự chọn lõi: lấy loại đang dư nhiều trước, chừa lại lõi còn cần để mở máy chiến đấu. Nút ghi rõ sẽ dùng lõi nào trước khi bấm.
- Mỗi trận vẫn mang tối đa một tháp ghép.

| Ghép | Từ | Việc của nó |
|---|---|---|
| Mắt sấm | Tháp mắt thần và Cột điện | Soi con khỏe nhất, giật điện nó rồi nảy sang ba con gần đó. Cột điện đánh ở đâu cũng nảy thêm vào con bị soi. |
| Bãi mìn lửa | Máy thả bình độc và Súng cối lửa | Bình vỡ để lại vũng lửa 3 × 3 trong 3 giây. Để dành được 6 bình. |
| Bầy chó độc | Chuồng chó máy và Máy phun độc | Hai chó cùng ra, không tranh mồi, mỗi nhát cắn thêm 1 lớp độc. Quái chết thì lây độc. |

### Đo 4061

| Thắng ngay lượt đầu, Chương 12–60 | 4059 | 4061 | Mốc trong phiếu |
|---|---:|---:|---:|
| Bot thường | 63,7% (156/245) | 65,7% (161/245) | 62 tới 70% |
| Bot giỏi | 91,4% (224/245) | 90,6% (222/245) | từ 86% |

- Không bài nào kẹt tới Chương 120.
- Cùng bốn tháp thường ở Chương 26–50, đội có tháp ghép cũ thắng 23 tới 66%. Mắt sấm 44%, Bãi mìn lửa 52%, Bầy chó độc 53%, nằm giữa.
- Bài đo dài gặp một trận ở bài 563 kéo hơn 20 phút: con quái bay cuối cùng đập tường ở cột không tháp nào với tới, tường thì được vá lại. Luật game giữ nguyên, bot được dạy bán một tháp để xây tháp với tới như người chơi vẫn làm.

Hình dựng bằng Blender, thêm 0,15 MB. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu chuyển sang kiểu 8. Bản lưu 2.19.0 được giữ riêng, cài lại bản cũ thì về đúng tiến trình trước khi cập nhật.

### Nghiệm thu 4061

- [x] [Test 18B](../../packages/z_def/test/phase18b_test.dart): mở từ Chương 12, trừ lõi, chừa lõi cho máy, ba cách ghép mới, phát lại, bản lưu 2.19.0, màn nhỏ và chữ gấp đôi.
- [x] Đã xem ảnh màn Ghép nguyên tố ở 412 × 915.
- [ ] Thử máy Android: ba tháp ghép mới dễ nhận ra, không giật khi đông quái.
- [ ] Chờ Owner nghiệm thu.

## Bốn máy, mỗi tầng một luật

Phần 18A của giai đoạn 18, Owner duyệt lúc 11:10 ngày 25/12/2026. Mục đích: hạ trùm có thứ để giữ, và Lái máy hết cảnh tầng nào cũng như tầng nào. Vẫn chỉ kéo một ngón tay, không thêm nút trong trận.

### Lõi trùm

- Thắng lần đầu một bài trùm chiến dịch hoặc một tầng Lái máy thì nhận 1 lõi của trùm ở đó. Chơi lại không có lõi. Từ 2.22.0 Sinh tồn có [mốc nhận lõi](#bộ-thẻ-và-ngã-rẽ).
- Số lõi suy từ sao và tầng đã qua, nên bài và tầng thắng trước khi cập nhật cũng được tính. Bản lưu chỉ ghi số lõi đã dùng.
- Sổ quan sát ghi số lõi đang có của từng trùm. Lõi nào cũng dùng được để [ghép tháp](#ghép-tháp-bằng-lõi).

### Ba máy mới

| Máy | Mở bằng | Cách bắn |
|---|---|---|
| Máy súng | Có sẵn | Như cũ |
| Máy tia | 1 lõi Mắt chúa, 300 linh kiện | Tia liên tục xuyên cả cột. Con đứng sau chịu nhẹ dần, quái bay chịu ba phần tư. |
| Máy cối | 1 lõi Khổng lồ độc, 300 linh kiện | Mỗi giây tự ném hai quả vào chỗ đông nhất trong tầm 1,1 ô hai bên, nổ lan. |
| Máy lửa | 1 lõi Chó ba đầu, 300 linh kiện | Ba luồng lửa xòe rộng, sát máy đau gần gấp ba ngoài xa. |

- Cấp máy dùng chung cho cả bốn, đổi máy ở gara lúc nào cũng được.
- Mười món ở cổng nâng cấp có tác dụng với cả bốn máy. Thêm nòng làm tia to ra, cối thêm quả, lửa xòe rộng hơn. Đạn xuyên làm tia bớt yếu dần, vụ nổ cối rộng hơn, lửa đau hơn.
- Vệt báo và đạn tím luôn vẽ đè lên tia và lửa.

### Luật tầng

Từ Tầng 3, sáu luật đi vòng. Gara ghi trước luật và máy hợp.

| Luật | Có gì | Máy hợp |
|---|---|---|
| Bầy đàn | Nhiều bầy nhỏ và quái chạy nhanh | Máy nào cũng được |
| Không quân | Nhiều quái bay | Máy súng |
| Bọc thép | Nhiều quái dày giáp | Máy tia |
| Mưa đá | Cứ 6 giây một tảng đá, báo trước 1,3 giây | Máy nào cũng được |
| Nhiều cổng | Cổng ra 8 giây một lần thay cho 13, quái thêm 40% máu | Máy cối |
| Đầu đàn | Hai con to gấp rưỡi ở giây 45 và 80 | Máy lửa |

### Đo 4060

Tỉ lệ thắng khi máy vừa cấp, rồi khi thiếu 4 cấp. Mỗi ô 91 ván, trộn người máy lái bình thường và tay mơ ở bảy tầng.

| Luật | Máy súng | Máy tia | Máy cối | Máy lửa |
|---|---:|---:|---:|---:|
| Không luật | 96 / 66 | 93 / 64 | 93 / 62 | 88 / 62 |
| Bầy đàn | 99 / 74 | 99 / 73 | 100 / 66 | 95 / 70 |
| Không quân | 100 / 68 | 97 / 68 | 82 / 47 | 75 / 58 |
| Bọc thép | 96 / 54 | 97 / 60 | 93 / 48 | 93 / 62 |
| Mưa đá | 95 / 49 | 89 / 52 | 86 / 48 | 78 / 53 |
| Nhiều cổng | 98 / 76 | 99 / 75 | 98 / 85 | 89 / 69 |
| Đầu đàn | 90 / 42 | 90 / 45 | 81 / 41 | 86 / 58 |

- Riêng tay lái bình thường ở máy vừa cấp, máy nào cũng thắng 64/64. Ván thắng dài 1 phút 56 tới 2 phút 25.
- Đứng yên một chỗ thắng 2 trong 256 ván, một bằng Máy cối và một bằng Máy lửa.
- Chưa đo được cảm giác lái và tầm nhìn khi có tia, lửa trên điện thoại.

Hình dựng bằng Blender, thêm 0,2 MB. Không thêm thư viện, quyền, mạng, AI hay âm thanh. Bản lưu chuyển sang kiểu 7. Bản lưu 2.18.0 được giữ riêng, cài lại bản cũ thì về đúng tiến trình trước khi cập nhật.

### Nghiệm thu 4060

- [x] [Test 18](../../packages/z_def/test/phase18_test.dart): sức bốn máy, từng cách bắn, mười món, sáu luật, đếm lõi, mở máy, bản lưu 2.18.0, bốn cỡ màn, chữ gấp đôi, giảm rung, thời gian vẽ.
- [x] Đã xem ảnh gara, ba máy trong trận, tảng đá và màn kết quả ở 412 × 915.
- [ ] Thử máy Android: tia và lửa không che đạn, không giật, đổi máy dễ hiểu.
- [ ] Chờ Owner nghiệm thu.

## Đợt cuối có chuyện

Phần 17B của giai đoạn 17, Owner duyệt lúc 07:47 ngày 25/12/2026. Mục đích: cuối trận hết cảnh xây xong ngồi chờ, và năng lượng dư có chỗ tiêu.

| Phần | Luật |
|---|---|
| Quái đầu đàn | Từ Chương 4, ra giữa đợt cuối của bài 1–4. Là một Gã khổng lồ to gấp đôi, phá tường nhanh gấp ba, đi chậm còn hai phần ba. Có tên và thanh máu riêng. Bài trùm không có con này. |
| Máu đầu đàn | Gấp 8 lần Gã khổng lồ cùng bài. Từ Chương 22 gấp 7, từ Chương 32 gấp 6, vì quái ở đó đã trâu và có thêm chiêu. |
| Tên | Nhà máy: Lão Rỉ Sét. Kho lạnh: Cục Băng. Khu nhiễm độc: Bướu Độc. Lò luyện: Tai Lửa. Hang nữ chúa: Lính Gác. |
| Siêu tháp | Từ Chương 4, ở đợt cuối, chọn một tháp cấp trận 3 rồi chạm Siêu tháp: 250 năng lượng, sát thương gấp 2,5 lần tới hết trận. Mỗi trận một lần, bán tháp đi không được hoàn 250. |
| Hai tháp trợ lực | Tháp mắt thần soi thêm 30 điểm phần trăm. Súng băng không có sát thương nên làm chậm thêm 20 điểm phần trăm. |

- Đầu đàn ghi vào bài lúc mở chương, nên chương đã mở trước khi cập nhật không có con này. Siêu tháp thì dùng được ngay ở mọi bài từ Chương 4.
- Màn trinh sát báo trước tên và máu của đầu đàn. Tháp nào lên được Siêu tháp thì có mũi tên vàng trên đầu.
- Đi chậm hơn là điểm chỉnh thêm so với phiếu: giữ đúng tốc độ Gã khổng lồ thì bot giỏi tụt từ 92,7% xuống 85,7%, dưới mốc.
- Máy đánh giúp cũng biết để dành năng lượng và lên cho tháp đánh nhiều nhất.
- Lái máy và Sinh tồn không đổi luật. Hình dùng lại tranh đang có, không thêm dung lượng.

### Đo 4059

| Thắng ngay lượt đầu | 4058 | 4059 | Mốc trong phiếu |
|---|---:|---:|---:|
| Bot thường, Chương 12–60 | 63,3% | 63,7% (156/245) | từ 62% |
| Bot giỏi, Chương 12–60 | 92,7% | 91,4% (224/245) | từ 86% |
| Bot thường, Chương 4–11 | | 92,5% (37/40) | |

- Không bài nào kẹt tới Chương 120. Bot thường cần nhiều nhất 2 lượt một bài ở Chương 12–60.
- Bot giỏi có bài 229 phải đánh 38 lượt. Bỏ hẳn máu của đầu đàn thì bài này vẫn 38 lượt, nên lý do không nằm ở đầu đàn. Lối thoát sau 5 lượt thua vẫn dùng được.

### Nghiệm thu 4059

- [x] [Test 17B](../../packages/z_def/test/phase17b_test.dart): đầu đàn theo chương, bài đã mở giữ nguyên, tốc độ và sức phá tường, điều kiện và giới hạn của Siêu tháp, Sinh tồn không đổi, phát lại, màn 320 × 568 với chữ gấp đôi và giảm rung.
- [x] Đã xem ảnh trinh sát, lúc đầu đàn ra sân và lúc lên Siêu tháp ở 412 × 892.
- [ ] Thử máy Android: đợt cuối ở ×2 không giật, mũi tên vàng dễ thấy.
- [ ] Chờ Owner nghiệm thu.

## Trùm theo khu và ba tháp

Phần 17A của giai đoạn 17, Owner duyệt lúc 07:47 ngày 25/12/2026. Mục đích: chiến dịch hết gặp mãi một trùm, và sau bài 14 lại có tháp mới để mong. Phần 17B là [Đợt cuối có chuyện](#đợt-cuối-có-chuyện).

### Trùm theo khu

| Chương | Khu | Trùm ở bài 5 |
|---|---|---|
| 1–3 | Nhà máy | Nữ chúa, giữ như cũ |
| 4–5 | Kho lạnh | Mắt chúa |
| 6–7 | Khu nhiễm độc | Khổng lồ độc |
| 8–10 | Lò luyện | Chó ba đầu |
| 11 | Hang nữ chúa | Nữ chúa |
| Từ 12 | Năm khu quay vòng | Trùm của khu đó |

- Luật và màn ra mắt của từng trùm giữ như trong [Sinh tồn](#ba-trùm-mới).
- Từ Chương 4, trùm có thêm máu: Nữ chúa và Chó ba đầu 80%, Khổng lồ độc 60%, Mắt chúa 50%. Phần thêm vào dần từ Chương 4 tới Chương 8. Từ Chương 12, cứ mười chương lại giảm bớt, vì trùm và quái ở đó đã có thêm chiêu. Mức giảm dừng ở Chương 52.
- Trùm được ghi vào bài lúc mở chương. Chương đã mở trước khi cập nhật giữ Nữ chúa và máu cũ.
- Thử thách, trinh sát, màn kết quả và Căn cứ gọi đúng tên trùm.

### Ba tháp mới

| Tháp | Mở ở | Hệ | Giá | Việc của nó |
|---|---|---|---:|---|
| Tháp mắt thần | Hạ trùm bài 20 | Laser | 90 | Soi con khỏe nhất trên cả bàn. Con bị soi chịu thêm 25% sát thương từ tháp khác, kể cả trùm. Bản thân bắn yếu. |
| Máy thả bình độc | Hạ trùm bài 30 | Độc | 80 | Thả bình ra đường, để dành tối đa 3 bình. Quái đi đất giẫm vào thì nổ lan và dính 2 lớp độc. |
| Chuồng chó máy | Hạ trùm bài 40 | Lửa | 110 | Chó máy chạy ra cắn và giữ chân 3 quái đi đất trong 3 giây, rồi về sạc. Trùm chỉ bị cắn, không bị giữ. |

- Đã qua bài 20, 30 hay 40 thì có tháp ngay khi cập nhật.
- Mỗi tháp có 10 cấp, 2 module, 2 nhánh cấp 10, 6 đặc tính, điểm yếu và 4 hình theo cấp. Chưa có tháp ghép từ ba tháp này.
- Bình độc và chó máy không đụng quái bay và quái đang đào đất.
- Tháp tự làm hết, không thêm nút. Sinh tồn và Máy đánh giúp cũng dùng được.
- Phần sát thương cộng thêm nhờ soi được tính cho Tháp mắt thần trong bảng cuối trận.

Hình dựng bằng Blender, thêm 0,46 MB. Không thêm thư viện, quyền, mạng hay AI.

### Đo 4058

| Thắng ngay lượt đầu | 4056 | 4058 | Mốc trong phiếu |
|---|---:|---:|---:|
| Bot thường, Chương 12–60 | 65% | 63,3% (155/245) | từ 62% |
| Bot giỏi, Chương 12–60 | 93,5% ở Chương 12–45 | 92,7% (227/245) | từ 86% |

- Không bài nào kẹt ở Chương 2–120. Bài trùm Chương 2–12 cần nhiều nhất 2 lượt.
- Cùng đội hình và cùng máu cộng thêm theo chương, tỉ lệ hạ bốn trùm chênh nhau nhiều nhất 7 điểm.
- Đổi một tháp cũ cùng loại lấy tháp mới thì tỉ lệ thắng chênh nhiều nhất 1 điểm. Đổi mất tháp bắn được quái bay lấy bình độc hoặc chó máy thì mất 11 tới 12 điểm: hai tháp này không thay được tháp phòng không.
- Tháp mắt thần giúp nhiều nhất ở Bão cánh và Tường nứt, bình độc ở Bầy ký sinh và Tường nứt, chó máy ở Hai mũi giáp công và khi đánh Nữ chúa.
- Ván Sinh tồn vẫn khoảng 5 tới 6 phút ở ×2. Đội có Tháp mắt thần hạ quái nhanh hơn nên ngắn hơn, khoảng 4,5 phút với cùng số đợt.

Bản lưu chuyển sang kiểu 6. Bản lưu 2.16.0 và 2.16.1 được giữ riêng, cài lại bản cũ thì về đúng tiến trình trước khi cập nhật. Ván Sinh tồn đang dở mở lại chơi tiếp được.

### Nghiệm thu 4058

- [x] [Test 17](../../packages/z_def/test/phase17_test.dart): trùm theo chương, chương cũ giữ Nữ chúa, mở tháp, ba tháp mới, phát lại trận, bản lưu 4056 thật kèm ván Sinh tồn dở, màn nhỏ, chữ gấp đôi, giảm rung.
- [x] Chương 1–3 sinh ra giống hệt 4056.
- [x] Đã xem ảnh trận đánh, trinh sát, màn ra mắt trùm, cây tiến hóa và màn kết quả ở 412 × 915.
- [ ] Thử máy Android: độ mượt khi có nhiều bình và chó máy ở ×2, cỡ chữ và cảm giác đánh.
- [ ] Chờ Owner nghiệm thu.

## Sửa lỗi 2.16.1

Bước đầu của giai đoạn 17, Owner duyệt lúc 07:47 ngày 25/12/2026.

Từ 2.15.0, vừa thắng một bài chiến dịch thì trận nán lại 0,9 giây cho vụ nổ cuối. Trong lúc đó thanh trên hỏi hướng của đợt kế tiếp, mà đợt cuối thì không còn đợt nào, nên cả màn trận không vẽ được. Bài không có tên chương, chương Không báo trước hướng tấn công và lúc bật Giảm rung thì không bị. Sao, linh kiện và bản lưu không ảnh hưởng.

Bây giờ thanh trên giữ tên đợt cuối, hàng dưới giữ nút kỹ năng tới khi màn kết quả hiện ra. [Test 16](../../packages/z_def/test/phase16_test.dart) thắng một bài có tên chương rồi vẽ từng lúc.

- [x] Test lỗi trên bản 4056, đạt trên bản 4057.
- [ ] Thử máy Android: con cuối nổ chậm rồi tới kết quả, không có mảng xám.

## Quà chờ

Phần 16B của giai đoạn 16, Owner duyệt lúc 22:42 ngày 24/12/2026. Mục đích là có lý do quay lại mà không ép: không chạy ngầm, không gửi thông báo, nghỉ ngày nào cũng không mất gì.

| Phần | Luật |
|---|---|
| Kho linh kiện | Đầy dần trong 8 giờ rồi dừng. Kho đầy bằng nửa trận thắng ở bài đang chơi. Nhận lúc nào cũng được, nhận xong kho đếm lại từ đầu. Bản lưu cũ có sẵn một kho đầy. |
| Máy đánh giúp | Ở màn Chiến dịch, bài đã thắng có thêm nút Máy đánh giúp. Máy đánh thử vài cách trong đầu rồi ra trận bằng cách thắng được. Người chơi chỉ xem, đổi tốc độ, tạm dừng hoặc bỏ ván. |
| Thưởng máy đánh giúp | Bằng trận thắng lại bình thường, không có sao mới. Ba ván đầu trong ngày thưởng đủ, sau đó một phần ba. Không tính vào mẫu quái, thông thạo hay kháng tháp. |
| Việc hôm nay | Mỗi ngày một việc ở Chiến dịch, một ở Lái máy, một ở Sinh tồn. Xong cả ba thì mở hộp quà bằng một trận thắng. Quên mở thì hộp để dành sang hôm sau. |
| Huy hiệu | 8 loại, mỗi loại ba bậc đồng, bạc, vàng, tổng 24. Tính thẳng từ tiến trình nên bản lưu cũ có sẵn các bậc đã đạt. Riêng số hộp quà đếm từ bản này. |
| Đồng hồ | Chỉnh giờ tới thì nhận sớm được một lần, sau đó kho và việc hôm nay chờ tới khi đồng hồ thật đuổi kịp. Lùi giờ không nhận thêm được gì, kể cả lượt thưởng đủ của ba chế độ. |

Máy chưa tìm được cách thắng thì báo trước, không ra trận và không mất lượt.

### Đo phần quà

Máy đánh giúp thử trên tiến trình của người chơi thường tới Chương 40: thắng lại được cả 190 lượt bài vừa qua, thử nhiều nhất 12 cách, thường chỉ một. Bài lâu nhất mất khoảng 1 giây trên Linux để tính.

Mỗi ngày nhận hết quà được khoảng 5 trận thắng. Cộng phần này cho bot sau mỗi 10 trận, tỉ lệ thắng ngay lượt đầu từ Chương 7 tới 30 tăng nhiều nhất 3 điểm, số trận phải đánh gần như không đổi. Chiến dịch không dễ hẳn đi nên giữ mức thưởng này.

Tranh thùng, hộp quà và huy chương tự dựng bằng Blender, thêm 26 KB. Không thêm thư viện, quyền, mạng hay AI. Bản lưu có thêm mục `gifts`. Cài lại 2.15.0 vẫn đọc được bản lưu, chỉ mất phần quà khi chơi tiếp ở đó.

Ảnh chuẩn: [căn cứ có hàng quà](../../packages/z_def/test/goldens/linux/base.png).

### Nghiệm thu 4056

- [x] Bảng người máy của chiến dịch ra đúng số của 4055.
- [x] [Test 16B](../../packages/z_def/test/phase16b_test.dart): kho, chỉnh đồng hồ tới lui, việc và hộp để dành, thưởng máy đánh giúp, trận trên màn ra đúng như lúc đánh thử, huy hiệu, bản lưu cũ, bốn cỡ màn.
- [x] Đã xem các màn mới ở 412 × 915, 360 × 640 chữ 1,3 lần, 320 × 568 và chữ 2 lần.
- [ ] Thử máy Android. Bấm Máy đánh giúp phải vào trận trong khoảng 2 giây.
- [ ] Chờ Owner nghiệm thu.

## Ba trùm mới

Owner duyệt cả giai đoạn 16 lúc 22:42 ngày 24/12/2026. Phần 16A là trùm mới và hiệu ứng trong trận. Phần 16B là quà chờ, làm sau ở PR riêng.

Trùm đổi theo khu trong Sinh tồn và Lái máy. Từ 2.17.0, chiến dịch cũng [đổi trùm theo khu](#trùm-theo-khu-và-ba-tháp).

| Trùm | Khu | Trong Sinh tồn | Trong Lái máy |
|---|---|---|---|
| Nữ chúa | Nhà máy, Hang nữ chúa | Như cũ: phá hai túi trứng trước | Như cũ: né đạn tím |
| Mắt chúa | Kho lạnh | Mở mắt 5 giây chịu sát thương gấp rưỡi, nhắm 3 giây chỉ chịu một phần tư. Còn nửa máu thì rụng 6 mắt con biết bay | Quét tia sang một bên, né về phía ngược lại |
| Khổng lồ độc | Khu nhiễm độc | Hai bình độc trên lưng, bình vỡ trừ 60% máu quái đứng gần. Cứ 6 giây ném vũng độc khóa một tháp 4 giây | Đập hai vệt lớn, luôn chừa khe ở giữa |
| Chó ba đầu | Lò luyện | Hai đầu bên che đầu giữa. Cứ 6 giây mỗi đầu còn sống phun lửa vào tường, hạ đầu nào tắt lửa đầu đó | Ba luồng lửa quét lần lượt |

Chiêu nào trong Lái máy cũng hiện vệt đỏ trước ít nhất 0,9 giây và luôn còn chỗ đứng an toàn. Trùm ra sân có màn giới thiệu 1,5 giây kèm tên và điểm yếu, chạm để bỏ qua, trận đứng yên trong lúc đó.

Máy chỉ huy giữ kỹ năng khi mắt đang nhắm, chờ mắt mở mới đánh. Thẻ "Đánh Nữ chúa mạnh hơn 50%" đổi tên thành "Đánh trùm mạnh hơn 50%", tác dụng không đổi.

### Đánh đã tay

- Quái nổ theo màu của tháp vừa hạ nó, năng lượng bay về ô đếm.
- Hạ liền từ 8 con, Lái máy từ 10 con, thì hiện chữ "Hạ liền". Chỉ để nhìn, không cộng thưởng.
- Con cuối trận chậm lại 0,9 giây rồi mới hiện kết quả. Kết quả được lưu ngay, không chờ hiệu ứng.
- Điện thoại rung nhẹ khi trùm ra, khi hạ trùm và khi thắng. Tắt được ở nút Hiệu ứng trận đấu tại căn cứ. Bật Giảm rung và nhấp nháy thì cũng không rung.
- Sổ quan sát ghi từng trùm đã hạ mấy lần. Nữ chúa tính cả các bài trùm chiến dịch đã thắng.
- Thua khi còn dư năng lượng và ô trống thì lời nhắc bảo xây thêm. Trước đây có lúc bảo dời tháp dù chỉ có một tháp.

### Đo trùm mới

Sinh tồn chạy bằng máy chỉ huy, 40 ván mỗi tiến trình, năm tiến trình từ mới chơi tới chương 45: số đợt ở giữa từ 20 tới 28, ván ở giữa 4,7 tới 6,3 phút ở ×2, bản cũ 4,9 tới 6,2 phút. Tỉ lệ thua ở đợt trùm mới lệch không quá 10 điểm so với Nữ chúa.

Lái máy, 60 ván mỗi tầng có trùm mới, máy vừa sức: người chơi thường thắng 98–100%, tay mơ 90–100%, đứng yên gần như không thắng. Ván vẫn khoảng 2 phút.

Màn thấp như 360 × 640 trước đây che gần hết trùm trong Lái máy. Bản này thu bàn lại một chút để thấy cả con. Máy cao như 412 × 915 không đổi.

Tranh trùm tự dựng bằng Blender, thêm 334 KB. Không thêm thư viện, quyền, mạng hay AI. Bản lưu có thêm `bosses` và `buzz`, chỉ ghi khi có dùng. Cài lại 2.14.0 vẫn đọc được bản lưu và ván Sinh tồn đang dở, chỉ mất số lần hạ trùm và nút rung.

Ảnh chuẩn: [màn ra mắt](../../packages/z_def/test/goldens/linux/boss_intro.png), [Sổ quan sát](../../packages/z_def/test/goldens/linux/archive.png).

### Nghiệm thu 4055

- [x] Bảng người máy của chiến dịch ra đúng số của 4053.
- [x] [Test 16A](../../packages/z_def/test/phase16_test.dart): luật từng trùm, chiêu Lái máy luôn có chỗ né, máy chỉ huy qua đợt 20, màn ra mắt, rung và tắt rung, đếm hạ liền, sổ trùm, bản lưu cũ, bốn cỡ màn.
- [x] Ván Sinh tồn đang dở ở 4053 mở tiếp được ở 4055 và ngược lại.
- [x] Đã xem ba trùm ở cả hai chế độ tại 412 × 915, 360 × 640 chữ 1,3 lần, 320 × 568 và chữ 2 lần.
- [ ] Thử máy Android. Rung vừa tay, chạy mượt lúc trùm ra ở ×2.
- [ ] Chờ Owner nghiệm thu.

## Sinh tồn

Owner duyệt cả giai đoạn 15 lúc 19:05 ngày 24/12/2026. Lúc 20:24 Owner bảo làm luôn phần 15B, không chờ thử Lái máy.

Máy chỉ huy tự xây, tự đánh. Người chơi chỉ chọn thẻ sau mỗi đợt.

| Phần | Luật |
|---|---|
| Đội | Game tự chọn đội mạnh nhất đang có, luôn kèm Quạt lốc khi đã mở. Có công thức ghép thì mang theo một tháp ghép. |
| Máy chỉ huy | Tự xây, nâng tháp, dùng kỹ năng và Bùng sức bằng đúng các lệnh của người chơi. Chạm hình người máy để tắt, khi đó tự xếp tháp như trận thường, nghỉ 20 giây và dời miễn phí 2 lần giữa đợt. |
| Thẻ | Hết mỗi đợt chọn một trong ba thẻ. Có 18 thẻ, từ 2.22.0 có 22 thẻ và [bốn bộ](#bộ-thẻ-và-ngã-rẽ), ba độ hiếm. Hạ Nữ chúa thì chắc chắn có thẻ hiếm. Không chọn thì sau 8 giây máy chọn giúp. Thẻ chỉ có tác dụng trong ván. |
| Khu | Năm đợt một khu, đợt thứ năm có Nữ chúa. Khu đầu là bàn thẳng, từ khu thứ hai bốn đợt đầu đi theo đường tự sinh, đợt trùm đánh trên bàn rộng. Từ khu thứ ba quái có đột biến. |
| Độ khó | Máu quái tăng khoảng 20% mỗi đợt và tăng nhanh dần, quái phá tường mạnh thêm 5% mỗi đợt. Ván nào cũng có hồi kết. |
| Kết thúc | Thua khi vỡ tường. Kỷ lục là số đợt đã qua. |
| Nghỉ giữa chừng | Lưu ở đầu mỗi đợt và lúc đang chọn thẻ. Mở lại thì chơi tiếp từ đó. Có thể chốt ván dở để nhận thưởng. |
| Thưởng | 10 linh kiện mỗi đợt, thêm 25 mỗi Nữ chúa. Ba ván đầu trong ngày thưởng đủ, sau đó một phần ba. Lượt này tách riêng với Lái máy. |

### Đo Sinh tồn bằng máy chỉ huy

Mỗi dòng 20 ván, thời gian ở ×2, chưa tính lúc chọn thẻ.

| Tiến trình | Số đợt, ngắn nhất · trung bình · dài nhất | Phút, ngắn nhất · giữa · dài nhất |
|---|---:|---:|
| Mới chơi | 11 · 19 · 22 | 2,8 · 4,9 · 5,9 |
| Chương 3 | 19 · 22 · 24 | 4,6 · 5,4 · 7,3 |
| Chương 10 | 18 · 23 · 24 | 3,9 · 5,7 · 6,4 |
| Chương 22 | 24 · 26 · 29 | 4,5 · 6,0 · 9,6 |
| Chương 45 | 25 · 28 · 29 | 4,6 · 6,2 · 8,1 |

Trận Sinh tồn dùng chung luật tháp và quái với chiến dịch, phần riêng nằm trong `core/siege.dart`. Không thêm tranh, thư viện, quyền, mạng hay AI. Bản lưu có thêm mục `siege`, chỉ ghi khi đã chơi. Cài lại 4051 vẫn đọc được bản lưu. Nếu chơi tiếp ở 4051 thì mất kỷ lục và ván dở, chiến dịch và Lái máy còn nguyên.

Ảnh chuẩn: [sảnh](../../packages/z_def/test/goldens/linux/siege_lobby.png), [trong trận](../../packages/z_def/test/goldens/linux/siege_battle.png), [chọn thẻ](../../packages/z_def/test/goldens/linux/siege_cards.png), [kết quả](../../packages/z_def/test/goldens/linux/siege_result.png).

### Nghiệm thu 4053

- [x] Bảng bot của chiến dịch ra đúng số của 4051.
- [x] [Test 15B](../../packages/z_def/test/phase15b_test.dart): thời lượng ván, lưu và chơi tiếp ra đúng kết quả, bản lưu hỏng, thưởng, 18 thẻ, đổi khu, đội tự chọn, máy tự chọn thẻ sau 8 giây, tắt và bật máy chỉ huy, tổng kết, chơi lại.
- [x] Đã xem các màn mới ở 412 × 915, 360 × 640 chữ 1,3 lần, 320 × 568 và chữ 2 lần, có cả Giảm rung và nhấp nháy.
- [ ] Thử máy Android. Chạy mượt lúc đông quái ở ×2, đọc rõ thẻ, đóng app rồi mở lại chơi tiếp đúng đợt.
- [ ] Chờ Owner nghiệm thu.

## Lái máy

Owner duyệt cả giai đoạn 15 lúc 19:05 ngày 24/12/2026, giao Claude viết code. Phần 15A là Lái máy. Phần 15B là [Sinh tồn](#sinh-tồn).

Ở căn cứ có cửa Lái máy nằm trên nút Đánh tiếp, cạnh cửa Sinh tồn. Mỗi ván hơn 2 phút, chơi bằng một ngón tay.

| Phần | Luật |
|---|---|
| Điều khiển | Kéo ngón tay ở bất kỳ đâu, máy sang trái và sang phải theo. Máy tự bắn. Chỉ có thêm nút tạm dừng. Rời ứng dụng thì ván tự dừng. |
| Cổng nâng cấp | Khoảng 13 giây có hai cổng, đi qua cổng nào nhận món đó. Mười món: thêm nòng, bắn nhanh, sát thương, tên lửa dò, tia sét, đạn băng, đạn xuyên, máy bay con, vá giáp, khiên. |
| Bùng sức | Hứng đủ 5 viên pin thì bắn gấp đôi trong 6 giây. |
| Máy đổi hình | Sau 3 món và 6 món trong ván. |
| Trùm | Nữ chúa ra ở giây 112, nhả đạn tím phải né. |
| Tầng | Không giới hạn. Thắng thì mở tầng sau, quái khỏe hơn 18% mỗi tầng. Năm khu thay nhau theo tầng. |
| Cấp máy | Không giới hạn, nâng ở gara bằng linh kiện. Mỗi cấp thêm 10% sát thương và 8 giáp. Giá cấp đầu là 60, mỗi cấp đắt thêm 8%. |
| Thưởng | Linh kiện theo số quái đã hạ, thắng tầng mới có thêm thưởng. Ba ván đầu trong ngày thưởng đủ, sau đó một phần ba. Bỏ ván giữa chừng không tính lượt. Bỏ ngày không mất gì. |

Phiếu ghi quái khỏe hơn 16% mỗi tầng. Bản trong game chạy mượt hơn bản chạy thử nên dễ hơn, vì vậy tăng lên 18% và quái đánh đau hơn 10% mỗi tầng.

### Đo bằng người máy

Cấp máy vừa sức là khoảng 1,7 cấp cho mỗi tầng. Mỗi ô 12 ván.

| Tầng, cấp máy | Đứng yên | Tay mơ | Bình thường |
|---|---:|---:|---:|
| Tầng 1, cấp 1 | 0% | 100% | 100% |
| Tầng 3, cấp 4 | 0% | 83% | 100% |
| Tầng 8, cấp 13 | 0% | 100% | 100% |
| Tầng 15, cấp 25 | 0% | 100% | 100% |

Ván thắng dài 1 phút 45 đến 2 phút 45. Máy cấp 2 ở Tầng 9 thắng tối đa 2 trong 10 ván, nên phải nâng máy mới đi tiếp.

Nòng súng ngắn, không còn đoạn ống dài, theo góp ý của Owner lúc 20:05. Tranh thêm một tấm, 0,2 MB. Tổng tranh 4 MB. Không thêm thư viện, quyền, mạng hay AI. Bản lưu có thêm mục `mech`, chỉ ghi khi đã chơi Lái máy. Cài lại 4050 vẫn đọc được bản lưu. Nếu chơi tiếp ở 4050 thì mất tầng và cấp máy, chiến dịch còn nguyên.

Ảnh chuẩn: [gara](../../packages/z_def/test/goldens/linux/mech_garage.png), [trong trận](../../packages/z_def/test/goldens/linux/mech_battle.png), [kết quả](../../packages/z_def/test/goldens/linux/mech_result.png).

### Nghiệm thu 4051

- [x] Luật trận của chiến dịch không đổi dòng nào. Các bài bot chạy lại đều đạt mốc cũ.
- [x] [Test 15](../../packages/z_def/test/phase15_test.dart): luật, mốc thắng thua, thời lượng, bản lưu cũ và mới, ba ván thưởng đủ, giá nâng máy, kéo ngón tay, tạm dừng, bỏ ván, thắng, thua, lưu lỗi rồi thử lại.
- [x] Đã xem bốn màn mới ở 412 × 915, 360 × 640 chữ 1,3 lần, 320 × 568 và chữ 2 lần, có cả Giảm rung và nhấp nháy.
- [ ] Thử máy Android. Máy theo ngay ngón tay, không giật lúc đông quái, ván vừa tay.
- [ ] Chờ Owner nghiệm thu.

## Căn cứ và các màn mới

Owner bỏ phần âm thanh lúc 16:27 và duyệt giai đoạn 14 lúc 16:29 ngày 24/12/2026, giao Claude dựng tranh và viết code. Chỉ các màn ngoài trận và dấu trên quái thay đổi. Luật, chỉ số, giá, sao, bản đồ, bản lưu và phát lại giữ nguyên so với 4049.

| Màn | Bây giờ |
|---|---|
| Căn cứ | Cảnh 3D có năm công trình: Cây tiến hóa, Đài chỉ huy, Trạm năng lượng, Xưởng máy, Sổ quan sát. Chạm công trình để nâng. Số đỏ là số thứ đang mua được. Mỗi công trình có ba hình, đổi theo cấp đã nâng. Nút Đánh tiếp vào thẳng trinh sát của bài đang chơi. |
| Chiến dịch | Mỗi chương là một đường đi qua năm bài, có sao, bài đang chơi và bài trùm. |
| Trinh sát | Quái, tháp mang theo và module hiện bằng hình. Game đếm đội đang chọn khắc bao nhiêu loài và kể tên loài còn thiếu. Phần chi tiết quái và luật nằm trong mục Xem kỹ quái và luật của bài. |
| Cây tiến hóa | Mỗi tháp một tab có hình. Tháp ở giữa, các nhánh quanh nó. Chạm một nhánh thì thẻ trước và sau hiện ngay dưới. |
| Kết quả | Sao rơi vào chỗ, phần thưởng đếm dần, tỉ lệ sát thương của từng tháp, nút Bài tiếp. Bật Giảm rung và nhấp nháy thì hiện đủ ngay. |
| Trong trận | Màng nhầy còn một vòng dưới chân và một vành mảnh sau lưng, vẽ sau con quái nên không che nó. |

Tranh thêm hai tấm, 0,4 MB. Tổng tranh 3,8 MB. Không thêm thư viện, quyền, mạng hay AI. Thiếu tranh căn cứ thì nút công trình vẫn bấm được trên nền trơn. Bản lưu không đổi nên cài lại 4049 không mất gì.

Ảnh chuẩn: [căn cứ](../../packages/z_def/test/goldens/linux/base.png), [kết quả](../../packages/z_def/test/goldens/linux/result.png).

### Nghiệm thu 4050

- [x] Phần luật trong `lib/core` không đổi dòng nào. Các bài bot chạy lại đều đạt mốc cũ.
- [x] [Test 14](../../packages/z_def/test/phase14_test.dart): chạm năm công trình, số đỏ, hình theo cấp, Đánh tiếp, đường chương, đếm loài đội khắc được, cây tiến hóa, kết quả và Bài tiếp.
- [x] Đã xem các màn mới ở 412 × 915, 360 × 640 chữ 1,3 lần, 320 × 568 và chữ 2 lần. Không tràn, không mất chức năng cũ.
- [ ] Thử máy Android. Các màn mở mượt, bấm trúng công trình, đọc rõ chữ. Trận đông quái có Màng nhầy vẫn nhìn ra từng con.
- [ ] Chờ Owner nghiệm thu.

## Bản đồ nhiều đường

Owner duyệt giai đoạn 13 lúc 13:30 ngày 24/12/2026, giao Claude viết code. Từ Chương 6, bài 1–4 của mỗi chương có bản đồ riêng do game tự sinh. Bài trùm giữ [sáu bản đồ rộng](#bản-đồ-theo-chương) vì Nữ chúa to hơn một đường. Chương đã mở trước khi cập nhật giữ nguyên bản đồ cũ.

| Kiểu | Số cổng | Máu quái |
|---|---:|---:|
| Một đường ngoằn ngoèo | 1 | 106% |
| Hai đường nhập một, Ba đường nhập một, Tách ra rồi nhập lại | 1 | 106% |
| Hai đường bắt chéo | 2 | 100% |
| Hai đường uốn lượn, Một đường tách đôi | 2 | 92% |
| Hai đường gấp khúc | 2 | 88% |
| Ba đường | 3 | 96% |
| Bốn đường | 2–4 | 82% |

Hệ số máu bù cho số cổng và tầm bắn của từng kiểu. Bài chỉ cho 4 ô tháp nhân thêm 88%.

| Phần | Luật |
|---|---|
| Quái đi đất | Theo các ô của một đường từ hàng 1 tới hàng 13, rẽ ngang và rẽ xuống. Bảy cột ra quân chia đều cho các đường. Quãng đi dài hơn thì tới tường muộn hơn. |
| Quái bay | Lướt trên khối thép, thẳng về cổng gần cột ra quân nhất. |
| Quái đào đất | Theo đường tới hàng 4, chui thẳng dưới khối thép, ngoi lên đúng đường ở hàng 11. |
| Ô tháp | Sáu ô: bốn ở tường, hai cạnh khúc cua. Bài 4 ô dùng ba ở tường và một giữa bàn. Bệ tháp mở thêm tối đa hai ô giữa bàn. |
| Tầm bắn ô giữa bàn | Giữ độ sâu của tháp, một phần ba nằm phía dưới ô. Súng cối lửa giữ tầm cũ. |
| Ưu tiên gần nhất | Quái còn ít đường nhất tới cổng. Trên bản đồ rộng cho kết quả như trước. |
| Luật ít tháp | Bài 4 ô, bài chỉ mang 3 tháp chỉ gặp bản đồ tối đa hai cổng. |
| Thưởng | +10% linh kiện như các bản đồ khác Tường thẳng. |

Cùng số bài luôn ra cùng bản đồ. Game chỉ nhận bản đồ khi hai đường không áp sát nhau, dài không quá 30 ô, chênh nhau không quá 8 ô và mỗi đường có ít nhất 6 ô trong tầm của bốn ô tháp đầu. Các ô đường được lưu cùng bài nên đổi bộ sinh sau này không đổi bài đã mở. Game đi hết mười kiểu rồi mới lặp lại.

### Lối thoát khi kẹt

Cứ thua đủ 5 lượt ở một bài chưa thắng, màn trinh sát cho chọn một lần: bỏ một luật khó (giới hạn tháp, biến thể hoặc luật chương) hoặc đổi sang bản đồ kiểu khác. Bài đã bỏ luật tối đa 2 sao. Thắng thì số lượt thua và luật đã bỏ được xóa, chơi lại đủ luật để lấy 3 sao. Đổi bản đồ không ảnh hưởng tới sao.

Ổ trứng nở đủ 6 lứa thì tự vỡ. Trước đây một trận có thể kéo dài mãi khi ổ đứng yên và đội không phá nổi.

### Bảng bot 4049

| Bot, Chương 12–60 | Thắng ngay | 3 sao ngay | 3 sao trong 3 lượt | Kẹt |
|---|---:|---:|---:|---:|
| Thường | 159/245 · 64,9% | 88/245 · 35,9% | 135/245 · 55,1% | 0 |
| Cố định | 244/245 · 99,6% | 126/245 · 51,4% | 126/245 · 51,4% | 0 |
| Giỏi | 226/245 · 92,2% | 202/245 · 82,4% | 235/245 · 95,9% | 0 |

| Bot, Chương 61–120 | Thắng ngay | Lượt nhiều nhất | Dùng lối thoát | Kẹt |
|---|---:|---:|---:|---:|
| Thường | 142/300 · 47,3% | 23 | 68 lần | 0 |
| Giỏi | 228/300 · 76,0% | 17 | 59 lần | 0 |

Ở bản 4048, bot thường kẹt từ bài 308 (Chương 62) và bot giỏi từ bài 365 (Chương 73) dù thử 30 lượt. Bot giỏi cần 38 lượt ở bài 229 vì chỉ xoay ba đội hình có sẵn và bỏ hết luật trước khi đổi bản đồ.

Bản lưu thêm hai phần tùy chọn: đường của từng bài và lượt thua của bài đang kẹt. Bản 4048 bỏ qua các phần này, nên khi quay lại thì các bài đó thành Tường thẳng, sao và nâng cấp còn nguyên.

Ảnh chuẩn: [ngoằn ngoèo](../../packages/z_def/test/goldens/linux/lanes_snake.png), [ba đường](../../packages/z_def/test/goldens/linux/lanes_three.png), [nhập một](../../packages/z_def/test/goldens/linux/lanes_merge.png), [bắt chéo](../../packages/z_def/test/goldens/linux/lanes_cross.png), [trinh sát](../../packages/z_def/test/goldens/linux/scout_lanes.png).

### Nghiệm thu 4049

- [x] [Test 13](../../packages/z_def/test/phase13_test.dart): 10.000 bài liên tiếp ra bản đồ hợp lệ và lặp lại được. Ở cả mười kiểu, quái đi đúng ô đường, không đứng lại, chạm đúng cổng. Ưu tiên, tầm bắn, lối thoát, bản lưu, phát lại và Ổ trứng đúng luật.
- [x] [Bot 13](../../packages/z_def/test/phase13_campaign_test.dart): ba bot đạt mốc cân bằng, hai bot tới Chương 120 không kẹt.
- [x] Các bảng bot cũ vẫn đo trên sáu bản đồ rộng và đạt mốc cũ.
- [ ] Thử máy Android. Vào một chương mới từ Chương 6, nhìn ra đường đi ngay khi vào bài, đặt được tháp vào ô giữa bàn. Trận đông quái ở ×2 không giật hơn 2.8.0.
- [ ] Chờ Owner nghiệm thu.

## Hình ảnh 12B

Owner duyệt giai đoạn 12B lúc 11:49 ngày 24/12/2026, giao Claude dựng tranh và viết code, chốt hình 39 tháp lúc 11:58. Chỉ cảnh và hình thay đổi. Luật, chỉ số, giá, sao, bản lưu và phát lại giữ nguyên so với 4047.

| Phần | Bây giờ |
|---|---|
| Tháp theo cấp | 10 tháp đổi hình ở cấp 4, 7 và 10, thêm nòng, bệ và viền vàng. Cấp 1–3 giữ hình cũ. Hai nhánh cấp 10 dùng chung hình, phân biệt bằng dấu tam giác hoặc hình thoi trên bệ. |
| Tháp ghép | 9 hình riêng. |
| Khu | Nhà máy, Kho lạnh, Khu nhiễm độc, Lò luyện, Hang nữ chúa. Khối thép và ô tháp nhuộm màu theo khu. |
| Động tác | Quái lấy đà rồi đập tường, Quái húc tường kéo theo bụi khi tới gần, Quái hồi máu phát sáng mỗi nhịp chữa, Quái đào đất chui xuống và ngoi lên, Ấu thể nứt vỏ hóa quái lớn, Nữ chúa gầm gọi bầy. |
| Thời tiết | Mưa có hạt gần xa và vòng nước, nắng thành luồng, gió cuốn mảnh vụn, sương trôi từng đám. |

| Chương | Khu |
|---|---|
| 1–3 | Nhà máy |
| 4–5 | Kho lạnh |
| 6–7 | Khu nhiễm độc |
| 8–10 | Lò luyện |
| 11 | Hang nữ chúa |
| 12 trở đi | Lần lượt năm khu, mỗi chương một khu |

Khu tính từ số chương nên không lưu thêm gì. Trang trí của khu nằm sát hai mép, giữa làn chỉ có vết mờ để không lẫn với vùng axit, độc và cháy.

Tranh chia thành tấm nhỏ theo từng tháp, từng loài và từng khu, tổng 3,3 MB so với 1,2 MB ở 4047. Vào trận game chỉ giải nén tấm của khu, quái trong bài và tháp mang theo, rời trận thì trả bộ nhớ. Hỏng tranh tháp cấp cao thì dùng hình tháp gốc kèm vòng sáng, hỏng sàn khu thì dùng sàn Nhà máy. Để quay lại, cài bản 4047, bản lưu không đổi.

Ảnh chuẩn: [Kho lạnh](../../packages/z_def/test/goldens/linux/zone_cold.png), [Khu nhiễm độc](../../packages/z_def/test/goldens/linux/zone_toxic.png), [Lò luyện](../../packages/z_def/test/goldens/linux/zone_forge.png), [Hang nữ chúa](../../packages/z_def/test/goldens/linux/zone_hive.png), [động tác](../../packages/z_def/test/goldens/linux/actions.png).

### Nghiệm thu 4048

- [x] Toàn bộ test gói Z def chạy trên Linux. Phần luật trong `lib/core` không đổi dòng nào, mọi dòng của bảng bot trùng với bản 4047.
- [x] [Test 12B](../../packages/z_def/test/phase12b_test.dart): khu đúng theo chương, hình tháp đổi đúng cấp, trận chỉ gọi tranh cần dùng, rời trận trả bộ nhớ, trận mới mở trước khi trận cũ đóng vẫn giữ tranh, thiếu tranh tháp, sàn hoặc quái vẫn vẽ được.
- [x] [Test 12A](../../packages/z_def/test/phase12_test.dart) mở rộng: đủ khung cho 30 hình tháp theo cấp, chín tháp ghép và mười động tác, tổng tranh dưới 4,2 MB.
- [x] Đã xem ảnh chuẩn của năm khu, năm thời tiết, sáu bản đồ và mọi màn có hình tháp.
- [x] Ghi lệnh vẽ một khung với 149 quái mất trung bình dưới 5 mili giây khi chạy test trên Linux. Chưa đo trên điện thoại.
- [ ] Thử máy Android. Chơi trận đông quái ở ×2, so độ mượt với 2.7.0. Nhìn trong trận phân biệt cấp 1, 4, 7, 10 và chín tháp ghép. Đọc rõ trận ở năm khu. Bật Giảm rung và nhấp nháy.
- [ ] Chờ Owner nghiệm thu.

## Hình ảnh 12A

Owner chọn mẫu Máy móc chống quái lúc 07:07 và duyệt giai đoạn 12A lúc 08:16 ngày 24/12/2026, giao Claude dựng tranh và viết code. Trận đánh dùng tranh dựng 3D có chuyển động thay hình vẽ tay. Tên gọi trong cả game chuyển sang tháp máy và quái đột biến. Luật, chỉ số, lịch đợt, sao, bản lưu và phát lại giữ nguyên so với 4046.

| Phần | Bây giờ |
|---|---|
| Quái | 13 loài, mỗi loài 8 khung bước đi, cùng Nữ chúa, túi trứng, thân giun và quái đang chui. Chân bước theo quãng đường nên quái chậm thì chân cũng chậm. |
| Tháp | 10 tháp, 6 khung nghỉ và 1 khung bắn. Tháp cấp cao và tháp ghép dùng hình tháp gốc, thêm vòng sáng theo cấp và màu của hệ thứ hai. |
| Bàn chơi | Một sàn thép cho sáu bản đồ. Khối thép chắn đường, rãnh axit, tường thép có trụ cổng và thanh máu từng cổng. |
| Hiệu ứng | Mười loại đạn riêng. Quái trúng đòn nháy sáng trên chính thân nó, chết thì nổ thành bãi nhầy và năng lượng bay lên thanh trên. |
| Giao diện trong trận | Thanh trên gồm tường, đợt, năng lượng, tốc độ, tạm dừng. Thẻ tháp có hình, tên và giá. Nút kỹ năng tối dần theo thời gian hồi. |

Tranh nằm trong [assets/art](../../packages/z_def/assets/art), tổng 1,2 MB, do Claude tự dựng, không dùng tài sản tải về. Ứng dụng giải nén khi vào Z def và trả bộ nhớ khi thoát. Thiếu hoặc hỏng tấm nào thì phần đó vẽ hình đơn giản, trận không dừng. Phần vẽ chỉ đọc trạng thái trận, không ghi ngược lại và không rút số ngẫu nhiên.

Bài đã tạo từ bản cũ còn lưu tên chương và câu bối cảnh cũ. Game lấy chữ mới theo số chương khi hiển thị, giữ nguyên đợt quái. Nhật ký tiến hóa cũ đọc ra tên mới, chuỗi đã lưu không đổi. Không có công tắc về hình cũ; để quay lại, cài bản 4046, bản lưu v5 vẫn đọc được.

Hình riêng cho tháp cấp cao và tháp ghép, động tác riêng của quái đặc biệt và thời tiết vẽ mới để ở 12B. Căn cứ, chọn bài, trinh sát, cây nâng cấp theo mẫu mới để ở giai đoạn 14.

Ảnh chuẩn: [trận](../../packages/z_def/test/goldens/linux/battle.png), [trùm](../../packages/z_def/test/goldens/linux/mother.png), [kết quả](../../packages/z_def/test/goldens/linux/result.png), [nâng tháp](../../packages/z_def/test/goldens/linux/phase6.png).

### Nghiệm thu 4047

- [x] Toàn bộ test gói Z def chạy trên Linux. Mọi dòng của bảng bot giai đoạn 5–11 trùng với bản 4046, chỉ khác tên gọi. Phát lại bản cũ ra cùng kết quả.
- [x] [Test 12A](../../packages/z_def/test/phase12_test.dart): đủ khung tranh cho mọi quái và tháp, tổng dưới 3 MB, tranh hỏng vẫn vẽ được, dấu vết không đổi kết quả trận, nhật ký và bài tạo từ bản cũ hiện chữ mới, bốn cỡ màn hình và chữ to không tràn.
- [x] [Test chữ](../../packages/z_def/test/phase8_test.dart) chặn chữ của chủ đề khu vườn trong mọi màn, danh mục, chương, bản đồ và thời tiết.
- [x] Ghi lệnh vẽ một khung với 149 quái mất trung bình 3–4 mili giây khi chạy test trên Linux. Chưa đo trên điện thoại.
- [ ] Thử máy Android. Chơi trận đông quái ở ×2, xem có giật không. Phân biệt 13 quái và 10 tháp chỉ bằng hình. Bật Giảm rung và nhấp nháy, vẫn phải thấy rõ đạn.
- [ ] Chờ Owner nghiệm thu.

## Bản đồ theo chương

Chương 1–5 giữ Tường thẳng. Từ Chương 6, mỗi chương rút một bản đồ theo seed chương, sáu kiểu ngang nhau, rồi lưu cùng lịch. Năm bài trong chương dùng chung bản đồ. Khi rút, loại bản đồ có cổng không tháp nào trong bài với tới, và loại Ba cổng nhỏ nếu thử thách là Chỉ mang 3 tháp. Bài đã tạo trước 4046 giữ Tường thẳng. Bản đồ khác Tường thẳng nhân linh kiện thêm 1,10 sau thời tiết, rồi bỏ phần lẻ. Lần đầu gặp một bản đồ, Trinh sát ghi Bản đồ mới và vẽ hình thu nhỏ.

Tường chia thành các cổng theo tỉ lệ máu. Thua khi một cổng vỡ. Sao tính theo cổng yếu nhất, tính theo phần trăm máu của cổng đó. Vá tường, Laser hồi năng và lệnh Vá nhanh hồi cho cổng yếu nhất. Quái đất đi tới cổng gần nhất, hòa thì rút theo seed. Quái bay, Quái đào đất khi chui, Nữ chúa và các phần của Nữ chúa không bị khối thép cản. Giun khổng lồ đi theo đốt trước. Ô tháp giữa bàn bắn xa hơn đúng số hàng đã tiến lên, trừ Không kích.

| Bản đồ | Khối thép và axit | Cổng (cột · máu) |
|---|---|---|
| Tường thẳng | Không | 1–7 · 100% |
| Hai cổng | Vách thép cột 4, hàng 8–13 | 1–3 · 50%, 5–7 · 50% |
| Phễu thép | Khối thép cột 1, 2, 6, 7, hàng 5–9 | 1–7 · 100% |
| Ba cổng nhỏ | Khối thép cột 3 và 5, hàng 9–13 | 1–2 · 40%, 4 · 20%, 6–7 · 40% |
| Rãnh axit | Axit hàng 7–8, quái đất chậm 40%. Thêm hai ô tháp ở cột 2 và 6 hàng 8 | 1–7 · 100% |
| Đường rẽ | Khối thép (1,8), (2,9), (3,10), quái đất dạt sang phải | 1–3 · 21%, 4–7 · 79% |

Đường rẽ khác phiếu. Phiếu ghi khối thép hàng 6–9 và cổng 30/70. Khi đo, quái dồn hết sang cổng phải, tháp bên trái không với tới. Bot giỏi kẹt ở bài 260 và bot thường cần 8 lượt ở bài 215. Đổi sang ba khối thép chéo ở hàng 8–10 để quái về cột 4, rồi chỉnh máu theo lượng quái thực tế vào từng cổng. Thử 30/70 với cách xếp mới thì bot thường vẫn cần 5 lượt.

Bảng máu từng cổng nằm ở đáy bàn, đổi đỏ khi dưới 60%. Kết quả trận ghi tên cổng yếu nhất. Ảnh chuẩn: [Hai cổng](../../packages/z_def/test/goldens/linux/map_twoGates.png), [Phễu thép](../../packages/z_def/test/goldens/linux/map_funnel.png), [Ba cổng nhỏ](../../packages/z_def/test/goldens/linux/map_threeGates.png), [Rãnh axit](../../packages/z_def/test/goldens/linux/map_moat.png), [Đường rẽ](../../packages/z_def/test/goldens/linux/map_bend.png), [Trinh sát](../../packages/z_def/test/goldens/linux/scout_map.png).

## Giai đoạn 10 · Độc và thời tiết

## Chương xa và thời tiết

Từ Chương 12, xem biểu tượng và tên ở đầu chương, từng bài, Trinh sát và góc bàn. Năm bài dùng chung một lần rút theo seed chương, trọng số Trời đẹp 2, mỗi kiểu khác 1. Khi tạo chương, loại Sương mù nếu bài chỉ còn tháp tầm dưới 6 hàng. Loại Mưa nếu thử thách cần Lửa và Nắng gắt nếu cần Chất lỏng. Lưu ngay cùng lịch. Khi thời tiết khác Trời đẹp, nhân linh kiện sau biến thể với 1,10 rồi bỏ phần lẻ. **Giảm rung và nhấp nháy** tắt hiệu ứng, giữ biểu tượng, luật và thưởng.

| Thời tiết | Tác dụng |
|---|---|
| Trời đẹp | Giữ nguyên chỉ số. Bài đã tạo trước 4043 mặc định Trời đẹp. |
| Mưa | Sát thương Lửa −20%, Điện +20%, axit rộng thêm một cột. |
| Nắng gắt | Sát thương Tia laser +20%, Chất lỏng −15%. |
| Gió mạnh | Quạt lốc +20%. Mỗi 5 giây quái bay có 30% lệch sang cột cạnh theo seed. |
| Sương mù | Mất một hàng tầm đánh, trừ Tia laser. |

## Ba tháp và 18 đặc tính

Chỉ số cơ bản dưới đây do nhóm triển khai chọn ở những mục Owner để mở. Không điều chỉnh các tỉ lệ đã duyệt hoặc chỉ số tháp, quái cũ để đạt mốc bot. Mỗi tháp có Thân 1–10, Đòn chính 1–5, hai module ba cấp, hai hướng đỉnh, tinh luyện, ngọc và thông thạo theo luật cũ.

- [Máy phun độc](../../packages/z_def/test/goldens/linux/tree_spore.png) tốn 85 năng lượng, chọn một cột trong vùng 5 × 10 mỗi giây. Mỗi lần thêm một chấm độc, tối đa 5. Mỗi lớp gây 9 sát thương/giây trong 4 giây, bỏ qua màng nhầy, trừ giáp từng lớp. Đòn mới làm mới thời gian. Quái chết khi trúng độc lan 2 lớp sang quái gần nhất trong 1 ô.
- [Cáp móc](../../packages/z_def/test/goldens/linux/tree_vine.png) tốn 55 năng lượng, vùng 5 × 9. Mỗi 4 giây gây 24 sát thương và trói quái nhanh nhất 1,5 giây. Ưu tiên thân Nữ chúa, trói 0,75 giây, làm tròn 22,5 thành 23 nhịp ở 30 Hz.
- [Bể axit](../../packages/z_def/test/goldens/linux/tree_swamp.png) tốn 75 năng lượng. Axit rộng 3 ô ở hàng 2–4 tính từ tường, chậm 30%, gây 14 sát thương/giây, kéo Quái đào đất lên, bỏ qua quái bay.
- Mỗi cấp Đòn chính trên cấp 1 giảm 0,1 giây giữa hai đòn của Máy phun độc hoặc Cáp móc, tăng 10% sát thương axit của Bể axit.

| Tháp | Module cấp 1 / 2 / 3 | Hướng đỉnh |
|---|---|---|
| Máy phun độc | Độc đậm đặc tăng sát thương mỗi lớp 10 / 20 / 30%. Vòi phun dài tăng tầm 1 / 2 / 3 hàng. | Bình độc lớn tăng sát thương độc 35%. Độc lan cho lan trong 2 ô. |
| Cáp móc | Khóa cáp trói lâu hơn 10 / 20 / 30%. Móc thép tăng sát thương 20 / 40 / 60%. | Khóa chặt trói lâu hơn 40%. Roi thép nhân đôi sát thương. |
| Bể axit | Axit mạnh tăng sát thương axit 10 / 20 / 30%. Axit đặc tăng mức chậm 3 / 6 / 9 điểm phần trăm. | Bể rộng thêm 2 cột. Axit dính tăng mức chậm 15 điểm phần trăm. |

| Hiệu lực | Máy phun độc | Cáp móc | Bể axit |
|---|---|---|---|
| Sát thương +5% | Độc mạnh | Cáp thép | Axit nóng |
| Tốc đánh +5% | Phun nhanh | Cuốn nhanh | Sủi bọt |
| Tầm +5% | Phun xa | Cáp dài | — |
| Sức làm chậm +5% | — | — | Bể sâu |
| Sát thương lên quái có giáp +8% | Ăn mòn giáp | Móc xé giáp | Mòn giáp |
| Sát thương khi quái còn nửa máu +8% | Thấm vết thương | — | Axit săn mồi |
| Sát thương lên quái chậm +10% | Độc lạnh | — | Đáy dính |
| Sát thương lên Nữ chúa +8% | — | Siết chúa | — |
| Sát thương lên quái đầy máu +8% | — | Móc phủ đầu | — |

## Bốn loài quái

Mỗi loài thay quái có cùng máu lúc xếp đợt. Ổ trứng thay Chó đột biến, Ấu thể thay Kẻ chạy điên, Dơi phấn độc thay Mắt bay và toàn bộ năm đốt thay một Gã khổng lồ. Máu phát sinh khi nở hoặc lột xác phụ thuộc diễn biến trận.

- **Chương 14** · Ổ trứng rơi theo seed ở hàng 6–10. Tối đa hai ổ, đứng yên và không đánh tường. Mỗi 6 giây nở 3 Ấu thể tới khi bị phá. Khi còn chỗ, mỗi lần Nữ chúa Đẻ trứng có 50% gọi một ổ thay Bầy ký sinh.
- **Chương 14** · Ấu thể sống đủ 8 giây lột xác theo seed, 70% thành Chó đột biến, 30% thành Gã khổng lồ, giữ tỉ lệ máu còn lại.
- **Chương 20** · Dơi phấn độc bay, mỗi 4 giây rắc phấn trong bán kính 2 ô. Tháp trúng phấn bắn chậm 30% trong 3 giây.
- **Chương 26** · Giun khổng lồ đi 0,4 ô/giây. Năm đốt có máu riêng, đốt còn sống kế tiếp thay đầu đã chết. Mỗi đốt ở tường gây 15 sát thương/giây.

## Giữ tường thép

Mở **Trang chủ → Z def → Chọn bài**. Quái tràn từ trên xuống qua bảy cột. Hạ hết quái trước khi tường thép ở đáy sàn hết máu.

1. Xem **Trinh sát** để biết loại quái, hướng vào, đột biến, luật và giới hạn tháp. Mang tối đa 4 tháp, mỗi tháp 1 module và cả bộ 2 kỹ năng. Khi có đủ bảy tháp đầu, mở khe thứ 5. Giới hạn riêng của bài vẫn áp dụng.
2. Chạm dấu + để xem vùng đánh. Dùng năng lượng đặt tháp rồi chọn **Bắt đầu**. Cột 4 ở hàng cuối dành cho dấu Z. Bệ tháp mở thêm ô ở hàng 13, lần lượt tại cột 2 và 6.
3. Chạm tháp để đổi ưu tiên, nâng trong trận, bán hoặc dời. Dời giữa đợt tốn 25 năng lượng ở mức cơ bản và tháp ngừng 2 giây. Lúc nghỉ được dời hoặc đổi chỗ miễn phí một lần trước khi tính nâng cấp.
4. Giữ tháp để **Bùng sức**. Mỗi lần thường tốn 50 năng lượng, hồi sau 20 giây. Dùng **Không kích** đánh theo hàng, **Vá tường** hồi máu tường, **Xung điện** phá khiên và giữ chân quái.
5. Sau đợt 2 chọn một trong ba lệnh được đưa ra. Tám lệnh gồm Tiếp năng lượng, Khiên khẩn cấp, Vá nhanh, Dồn sức, Tăng công suất, Xả năng lượng, Khởi động lại và Dò hang.
6. Xem **Kết quả** để biết máu tường, năng lượng, số quái bị hạ và đóng góp từng tháp. Ba dòng sao cho biết từng mốc đạt hay trượt và lý do.

Linh kiện dùng để nâng cấp lâu dài. Thắng hay thua đều nhận nửa tổng thưởng hạ quái, bỏ phần lẻ, cộng 20 mỗi đợt vượt qua. Thắng thêm 50 và mỗi sao mới thêm 30. Từ Chương 12, thưởng tăng 2 điểm phần trăm mỗi chương. Mỗi biến thể cộng thêm 15% sau khi tính thưởng chương.

## Sao thứ ba

Thắng được 1 sao. Ở Chương 1–3, giữ ít nhất 50% máu tường được 2 sao, ít nhất 90% được 3 sao. Từ Chương 4, giữ ít nhất **60%** máu tường tối đa được 2 sao. Muốn có sao thứ ba, cần đạt cả 2 sao và hoàn thành thử thách trong cùng trận. Máu tường được tính trước khi làm tròn.

Xem dòng vàng khi chọn bài, trong [Trinh sát](../../packages/z_def/test/goldens/linux/limited_scout.png) và [Mang theo](../../packages/z_def/test/goldens/linux/challenge_loadout.png). Cảnh báo vẫn cho vào trận. Dưới thanh trên cùng, [✓](../../packages/z_def/test/goldens/linux/challenge_pass.png) cho biết đang đạt hoặc còn cơ hội, [✗](../../packages/z_def/test/goldens/linux/challenge_fail.png) báo trượt. Tỉ lệ sát thương có thể tăng lại. Xem [lý do từng sao](../../packages/z_def/test/goldens/linux/challenge_result.png) trước khi chọn chơi lại.

| Thử thách | Cách đạt |
|---|---|
| Chỉ mang 3 tháp | Mang tối đa 3 loại. Mỗi tháp ghép tính 1 loại. |
| Không mang … | Bỏ loại gây tổng sát thương cao nhất trong 5 trận thắng gần nhất khi tạo bài. Mỗi tháp ghép có tên riêng. |
| Không dùng Vá tường | Có thể mang theo, tránh dùng trong trận. |
| Không dùng kỹ năng | Không dùng Không kích, Xung điện hoặc Vá tường. Vẫn được Bùng sức. |
| Không để quái chạm tường | Không mất máu tường do quái. Khiên đỡ hết vẫn đạt. Hồi máu sau đó không xóa lần trượt. |
| Không dùng Bùng sức | Không kích hoạt lần nào, kể cả lượt miễn phí. |
| Không bán hay dời tháp | Được sửa lúc chuẩn bị. Từ khi bắt đầu đợt 1, kể cả lúc nghỉ, tránh bán, dời hoặc đổi chỗ. |
| Đánh vào điểm yếu | Gây ít nhất **30%** tổng sát thương thực bằng nguyên tố ghi trên bài. Tính cả tháp đã bán, tháp ghép có nguyên tố đó tính một lần. Không kích chỉ cộng vào tổng. |
| Hạ Nữ chúa trong 60 giây | Chỉ ở bài 5. Tính từ khi xuất hiện đến lúc thân bị hạ theo đồng hồ trận, kể cả khi chơi ×2. |

Mỗi bài tạo từ Chương 4 rút đều một thử thách hợp lệ bằng luồng riêng theo số bài. Ở bài thường, loài mới có thể thay loài chủ lực cùng máu làm mục tiêu điểm yếu. Ở bài trùm, giữ loài chủ lực đầu tiên mà Nữ chúa gọi. Bỏ các mục đã bị luật tháp loại trừ hoặc đã được thỏa sẵn, bỏ mục chủ lực khi chưa đủ lịch sử. Để lấy điểm yếu Chất lỏng cần mở Bể axit, Bể độc, Bão lạnh hoặc Lưới điện và được phép mang vào bài. Súng băng chỉ làm chậm, phần cộng của Giòn lạnh chưa tới 28% ngay cả khi đạt tối đa. Các biến thể hiện có không cấm kỹ năng.

Bản 4042 giữ schema 3. Khi mở bản 4041, game bổ sung thử thách còn thiếu trên lịch đã lưu, dùng tháp đang mở và lịch sử hiện có. Mục tiêu giữ nguyên khi đổi chủ lực, mở lại hoặc khôi phục. Kỷ lục không giảm, mỗi sao mới khi chơi lại vẫn thêm 30 linh kiện trước hệ số chương và biến thể. Bản phát lại cũ giữ luật sao cũ.

## Căn cứ và Cây tiến hóa

Vuốt ngang hoặc chạm tên tháp. Kéo dọc để xem các thẻ, so tác dụng và giá rồi nâng ngay. Chạm tab xám để xem điều kiện mở. Chấm vàng báo đủ điều kiện mua hoặc còn lượt chọn đặc tính. Màn mở ở chấm vàng đầu tiên, mặc định là Súng liên thanh.

Trong **Căn cứ → Cài đặt**, bật **Giảm rung và nhấp nháy** vẫn thấy đường bắn. **Hiện số sát thương** mặc định bật, tự ẩn khi giảm hiệu ứng. Số gộp theo từng quái trong 5 nhịp. Đường bắn kéo dài 15 nhịp, khoảng nửa giây, có viền sáng. Tối đa 48 đường bắn, 24 số và 24 vệt hạ quái. Hình vẽ dùng dữ liệu trận, không rút thêm số ngẫu nhiên.

Đài chỉ huy mở tab Kỹ năng. Trạm năng lượng dẫn đến Máy phát, Bình ắc quy và Tự sửa. Xưởng máy dẫn đến Tường thép dày và Bệ tháp. Nhãn nguyên tố xuất hiện trên thẻ tháp trong trận, màn Mang theo và Cây tiến hóa.

| Nhóm | Tháp · Nguyên tố | Điều kiện mở | Module | Hai hướng đỉnh |
|---|---|---|---|---|
| Cơ động | Súng liên thanh · Cơ khí | Có sẵn | Đạn xuyên giáp, Đạn nảy | Bắn liên hồi, Đạn xuyên |
| Cơ động | Quạt lốc · Khí nén | Thắng bài 3 và Súng liên thanh cấp 3 | Quạt đôi, Luồng xoáy | Luồng dò, Luồng quật |
| Thuốc nổ | Đại bác · Đạn nặng | Có sẵn | Đạn chùm, Đạn cháy | Đạn cỡ lớn, Đạn đôi |
| Thuốc nổ | Súng cối lửa · Lửa | Thắng trùm Chương 3 và Đại bác cấp 5 | Đầu nổ xuyên, Khói mù | Bắn xa, Đạn napalm |
| Điện lạnh | Súng băng · Chất lỏng | Thắng bài 1 và Đại bác cấp 2 | Đóng băng, Giòn lạnh | Lạnh lâu, Băng vỡ |
| Điện lạnh | Tia laser · Laser | Thắng bài 4 và Súng băng cấp 3 | Laser phá màng, Tách tia | Tia hội tụ, Tia quét |
| Điện lạnh | Cột điện · Điện | Thắng trùm Chương 2 và Tia laser cấp 4 | Giật choáng, Tụ điện | Bão điện, Điện xích |
| Thuốc nổ | Máy phun độc · Độc | Thắng trùm Chương 12 và Súng cối lửa cấp 4 | Độc đậm đặc, Vòi phun dài | Bình độc lớn, Độc lan |
| Cơ động | Cáp móc · Cơ khí | Thắng trùm Chương 17 và Súng liên thanh cấp 6 | Khóa cáp, Móc thép | Khóa chặt, Roi thép |
| Điện lạnh | Bể axit · Chất lỏng | Thắng trùm Chương 23 và Súng băng cấp 6 | Axit mạnh, Axit đặc | Bể rộng, Axit dính |

Đòn chính mở khi Thân đạt cấp 2. Hai module mở ở cấp 4 và 6. Thân cấp 10 và Đòn chính cấp 5 cho phép chọn đỉnh với 600 linh kiện. Đổi hướng tốn 300 và giữ bậc tinh luyện.

Tinh luyện sau khi chọn đỉnh hoặc khi Tường thép dày đạt cấp 5. Mỗi bậc tăng 3% sát thương hoặc 2% máu tường. Súng băng tăng 1 điểm phần trăm làm chậm tới 75%, sau đó tăng 0,1 giây mỗi bậc. Sau n bậc, giá là 500 × (28/25)ⁿ, làm tròn một lần và dừng tăng ở 999.999.999 linh kiện.

## Đọc dấu quái

Chó đột biến đi thành hàng. Kẻ chạy điên tìm cột yếu. Dùng Cột điện đánh Bầy ký sinh và Súng cối lửa phá Gã khổng lồ. Quạt lốc ưu tiên Mắt bay. Đổi ưu tiên sang Nguy hiểm khi Quái húc tường áp sát.

- **Quái hồi máu** hồi 8 máu mỗi giây trong phạm vi 1 ô. Đạn cháy ngăn hồi máu.
- **Quái màng nhầy** tạo 30 màng nhầy mỗi 6 giây trong phạm vi 1 ô. Dùng Laser phá màng hoặc Xung điện.
- **Quái đào đất** để lại vệt đất khi đào từ hàng 10 đến hàng 3. Đặt Súng băng sát tường.
- **Nữ chúa** vào cột 4 ở đợt cuối bài 5. Dùng Tập trung phá hai túi trứng ở cột 3 và 5. Mỗi túi có 1/8 máu thân. Khi còn 70% máu, Nữ chúa có khiên và dừng 6 giây. Dưới 35%, bụng lộ ra và nhận gấp đôi sát thương.

Súng băng phối hợp với Đại bác để tăng 30% sát thương lan lên quái chậm, hoặc với Tia laser để tích nhiệt nhanh gấp đôi. Đại bác gắn Đạn cháy phối hợp với Súng liên thanh khiến quái đang cháy mất 3 giáp. Cột điện giúp Tia laser gắn Laser phá màng phá khiên trúng sét nhanh gấp đôi.

### Sổ quan sát

Nhật ký tiến hóa của quái ghi ngày, lý do và cách ứng phó. Quái thích nghi theo ba trận gần nhất. Hạ đủ 100 con có cùng đột biến để mở công nghệ tương ứng trong **Cây tiến hóa → Nghiên cứu quái**. Riêng Ray trượt cần 60 mẫu, mỗi Kẻ chạy điên hoặc quái Đánh sườn bị hạ tính một lần. Ba cấp lần lượt tốn 150, 200 và 350 linh kiện.

| Đột biến | Công nghệ | Tác dụng mỗi cấp |
|---|---|---|
| Da dày +3 | Đạn cứng | Súng liên thanh bỏ qua thêm 1 giáp |
| Màng nhầy 60 | Tường phủ khiên | Thêm 40 khiên cho tường đầu mỗi đợt |
| Kháng lạnh | Lạnh sâu | Súng băng làm chậm thêm 10% với quái có Kháng lạnh |
| Tách đôi | Ngăn tách đôi | Thêm 15% cơ hội chặn tách đôi |
| Tản bầy | Nổ rộng | Tăng 10% bán kính lan của Đại bác |
| Đánh sườn | Ray trượt | Thêm 1 lượt dời miễn phí lúc nghỉ. Cấp 3 dời giữa đợt chỉ tốn 10 năng lượng |

### Các chương

Chương 1 gồm Dấu chân lạ, Lớp da đầu tiên, Tràn vào tường, Mắt trên trời và Nữ chúa xuất hiện. Từ Chương 2, mười kịch bản [theo chương](../../packages/z_def/assets/chapters.json) lặp theo thứ tự. Mỗi bài giữ lịch đã tạo. Luật riêng có thể cấm một tháp, giới hạn ba tháp hoặc chỉ cho dùng một nhóm và một tháp tự chọn.

Từ Chương 12, 22, 32 và 42, mỗi bài lần lượt có 1, 2, 3 và 4 biến thể. Bài đã có luật giới hạn tháp chỉ thêm 1 biến thể. Từ Chương 52, mỗi vòng 10 chương tăng một bậc. Quái giữ tối đa 3 đột biến từ Chương 22 và 4 từ Chương 42. Giữ nguyên seed, thứ tự rút và các ngưỡng của bản 4039.

## Khắc chế và kháng tháp

Trinh sát và thẻ quái cho biết nguyên tố phù hợp. Số vàng báo thêm 25% sát thương, số xám báo giảm 25%. Nữ chúa và túi trứng trung tính.

| Quái | Sợ | Chịu được |
|---|---|---|
| Chó đột biến | Đạn nặng | Khí nén |
| Kẻ chạy điên | Cơ khí | Chất lỏng |
| Gã khổng lồ | Lửa | Cơ khí |
| Bầy ký sinh | Điện | Đạn nặng |
| Mắt bay | Khí nén | Đạn nặng |
| Quái húc tường | Chất lỏng | Laser |
| Quái hồi máu | Điện | Chất lỏng |
| Quái màng nhầy | Laser | Lửa |
| Quái đào đất | Chất lỏng | Lửa |
| Ổ trứng | Lửa | Chất lỏng |
| Ấu thể | Độc | Đạn nặng |
| Dơi phấn độc | Khí nén | Độc |
| Giun khổng lồ | Độc | Cơ khí |

Sau mỗi chiến thắng, tính tỉ lệ từ tổng sát thương của từng loại tháp trong 5 chiến thắng gần nhất, kể cả khi chơi lại. Khi đủ 5 trận, loại chiếm ít nhất 40% tăng 1 bậc kháng, các loại còn lại giảm 1 bậc về tối thiểu 0. Mỗi bậc giảm 10%, tối đa 30%, nhân sau khắc chế. Mỗi công thức ghép có lịch sử riêng. Xem cảnh báo ở [Trinh sát](../../packages/z_def/test/goldens/linux/scout_elements.png) để đổi chủ lực.

Bài 5 từ Chương 12, 22, 32, 42, 52… có lần lượt 1, 2, 3, 4, 5… chiêu. Seed là số bài toàn chiến dịch. Rút hết bốn trước khi xáo lại. Nữ chúa dùng lần lượt từ lúc xuất hiện, cách nhau 5 giây. Đẻ trứng gọi 10 muỗi. Màng nhầy cả bầy thêm 60 màng nhầy trong 2 ô. Đào xuống lặn 3 giây. Phun nọc làm tháp gần nhất đánh chậm trong 2 giây. Giữ quy luật máu quái theo chương.

## Ngọc và thông thạo

- Từ Chương 12, lần đầu thắng bài 5 nhận một ngọc và lần đầu đạt 3 sao nhận thêm một ngọc. Có thể nhận cả hai cùng lúc. Mỗi mốc dùng một lần rút riêng theo seed của bài. Bậc 1–5 bắt đầu ở Chương 12, 22, 32, 42, 52.
- [Thẻ Ngọc](../../packages/z_def/test/goldens/linux/gems.png) mở lần lượt ba ô ở Chương 12, 22, 32. Gắn và tháo miễn phí. Trong tab Căn cứ, ghép ba ngọc trống cùng loại, cùng bậc và cùng loài mục tiêu thành một ngọc bậc kế. Bậc dùng số nguyên BigInt, lưu dạng chuỗi, ghép không giới hạn. Chỉ khi chuyển từ BigInt vào bộ mô phỏng mới giới hạn từng phần cộng ở 2⁵⁰ để tránh tràn khi cộng các ô và đặc tính.
- Giữ số gợi ý mỗi bậc. Sát thương +4%, tốc đánh +3%, tầm +0,1 ô đến tổng +1 ô, xuyên 2 giáp, sát thương lan +5%, sát thương lên một loài +8%. Chọn ngọc theo cơ chế tháp, ví dụ Đại bác có đòn lan, Súng băng chủ yếu làm chậm.
- [Thông thạo](../../packages/z_def/test/goldens/linux/mastery.png) tính sát thương thực gây ra trong trận thắng từ Chương 12. Hai tháp dẫn đầu 5 chiến thắng trước nhận hệ số 1, các tháp khác nhận 1,5 khi đã có đủ lịch sử. Giòn lạnh ghi phần sát thương tăng thêm cho Súng băng. Sát thương tháp ghép chia đôi điểm cho hai tháp gốc.
- Từ cấp n lên cấp kế cần **2.000 × 1,30ⁿ** sát thương. Giữ điểm dư và lượt chưa dùng. Mỗi lượt chọn một trong tối đa ba đặc tính chưa chọn của chính tháp đó. Sau sáu cấp đặc tính, mỗi cấp thêm 1% sát thương.

## Ghép nguyên tố

Mở [tab Ghép nguyên tố](../../packages/z_def/test/goldens/linux/fusion.png) từ Chương 22. Cả hai tháp phải có đỉnh. Trả 1.500 linh kiện và tự chọn ba ngọc trống, mỗi viên bậc 2 trở lên, có thể khác loại và bậc. Mỗi công thức chỉ cần mở một lần. Chọn tối đa một tháp ghép trong Mang theo, tốn một khe và chỉ đặt một tháp ghép cùng lúc. Vẫn có thể chọn và đặt cả hai tháp gốc. Bài cấm một tháp cũng cấm công thức dùng tháp đó.

| Công thức | Giá năng lượng | Tác dụng |
|---|---:|---|
| Lửa + Đạn nặng → Đạn napalm | 110 | Vùng cháy 3 × 3 trong 4 giây, phá 3 giáp |
| Chất lỏng + Khí nén → Bão lạnh | 90 | Chậm vùng 45% trong 3 giây, mạnh với quái bay |
| Điện + Chất lỏng → Lưới điện | 85 | Đánh 5 × 5, nảy 4 lần, thêm 2 nếu mục tiêu đang dính lạnh |
| Laser + Cơ khí → Laser hồi năng | 125 | Xuyên cột, hạ mỗi quái hồi 2 máu tường |
| Khí nén + Lửa → Lốc lửa | 90 | Xoáy dọc cột, đốt 8 máu mỗi giây trong 4 giây |
| Cơ khí + Đạn nặng → Bãi chông | 100 | Chông thép trong 4 giây, chậm 50% và gây sát thương |
| Máy phun độc + Quạt lốc → Bom khí độc | 85 | Mây độc trôi dọc cột trong 4 giây, thêm 2 lớp độc mỗi giây |
| Máy phun độc + Bể axit → Bể độc | 75 | Axit kèm 1 lớp độc mỗi giây |
| Súng liên thanh + Máy phun độc → Đạn tẩm độc | 50 | Bắn nhanh, mỗi viên thêm 1 lớp độc |

Lấy hệ số nguyên tố có lợi hơn. Hệ số sát thương cơ bản ×1,6 so với tháp đỉnh tương ứng cùng giá, trước đặc tính riêng của đòn đánh, số mục tiêu, giáp và khắc chế.

## Bảng bot

### Giai đoạn 11 · 4046

[Đo 245 bài Chương 12–60 có bản đồ](../../packages/z_def/test/phase11_campaign_test.dart) theo cách đo giai đoạn 10, thêm đội cố định có tháp mới: Máy phun độc thay Quạt lốc (Đại bác ở chương có quái bay), Bể axit thay hai chỗ Súng liên thanh cuối. Bot chuẩn không cần luật đặt tháp riêng vì thứ tự ô 2, 6, 3, 5, 1, 7 đã phủ mọi cổng. Số trong bảng là số bài đạt.

| Bản đồ | Chương | Thường thắng đầu | Cố định 3★ đầu | Cố định có tháp mới 3★ đầu | Giỏi 3★ ≤3 lượt |
|---|---:|---:|---:|---:|---:|
| Tường thẳng | 9 | 25/45 | 21 | 20 | 43 |
| Hai cổng | 6 | 21/30 | 18 | 18 | 29 |
| Phễu thép | 8 | 26/40 | 15 | 15 | 37 |
| Ba cổng nhỏ | 6 | 14/30 | 17 | 19 | 30 |
| Rãnh axit | 8 | 27/40 | 16 | 15 | 40 |
| Đường rẽ | 12 | 43/60 | 33 | 33 | 58 |
| **Tổng** | **49** | **156/245 · 63,7%** | **120/245 · 49,0%** | **120/245 · 49,0%** | **237/245 · 96,7%** |
| Mục tiêu | | 40–70% | ≤60% | ≤60% | ≥90%, mỗi bản đồ ≥85% |

Không bài nào kẹt. Lượt nhiều nhất là 3 với bot thường, đội có tháp mới và bot giỏi. Riêng đội cố định cũ cần 5 lượt ở bài 215, bài chúa trên Đường rẽ. Bot giỏi chưa đạt 3 sao sau ba lượt ở bài 56, 67, 84, 108, 123, 175, 212 và 260. Bảy bài trong số này cũng trượt ở 4043, chỉ bài 123 (Phễu thép) mới. Đối chứng tắt bản đồ vẫn ra 157 / 118 / 238 như 4043.

### Nghiệm thu 4046

- [x] [13 test bản đồ](../../packages/z_def/test/phase11_test.dart): hình học, máu cổng, quái rẽ, quái bay, Nữ chúa, Quái đào đất, Giun khổng lồ, ổ trứng, rãnh, ô giữa bàn, thua một cổng, sao, vá tường, rút bản đồ, thưởng, bản lưu cũ và phát lại. Test cũ chạy với bản đồ tắt cho số đo không đổi. 228 test và giải đấu đạt.
- [x] Ảnh chuẩn Linux cho năm bản đồ và Trinh sát. Thử lưu máy v5, giữ khóa v4. Không đổi quyền Android hoặc đường gửi dữ liệu.
- [ ] Thử máy Android. Mở bản 4043 đã có bài, kiểm tra bài cũ vẫn Tường thẳng. Tạo chương mới từ Chương 6, xem khối thép, rãnh axit, thanh máu từng cổng và quái rẽ cột khi chơi ×2.
- [ ] Chờ Owner nghiệm thu. Bản lưu v5 đọc v4, v3, v2. Để quay lại, giữ bản sao 4043 trước khi thử. Khóa v4 trên máy được giữ tới khi xóa tiến trình. Bản 4043 không đọc tiến trình mới v5.

### Giai đoạn 10 · 4043

[Đo 245 bài Chương 12–60](../../packages/z_def/test/phase9b_campaign_test.dart) theo 9b. Ba tiến trình tách từ lần thắng bài 5, tính thưởng, kháng, nâng cấp và lịch sử sau từng lượt. Giữ bot thường xoay bộ và đối chứng Không kích + Vá tường, lượt đầu k=2, lượt gỡ k=3 của đối chứng. Bot giỏi mới đọc thử thách, dùng thêm tháp, ngọc và ghép mới theo quái, thời tiết và giới hạn. Số trong bảng là số bài đạt.

| Thời tiết | Chương | Thường thắng đầu | Cố định 3★ đầu | Giỏi 3★ ≤3 lượt |
|---|---:|---:|---:|---:|
| Trời đẹp | 13 | 38 | 30 | 62 |
| Mưa | 7 | 14 | 16 | 34 |
| Nắng gắt | 9 | 28 | 23 | 44 |
| Gió mạnh | 9 | 33 | 22 | 43 |
| Sương mù | 11 | 44 | 27 | 55 |
| **Tổng** | **49** | **157/245 · 64,1%** | **118/245 · 48,2%** | **238/245 · 97,1%** |
| Mục tiêu | | 40–70% | ≤60% | ≥90% |

| Thử thách | Bài | Cố định 3★ đầu | Giỏi 3★ ≤3 lượt |
|---|---:|---:|---:|
| Chỉ mang 3 tháp | 28 | 8 | 28 |
| Không mang chủ lực | 24 | 2 | 24 |
| Không dùng Vá tường | 40 | 34 | 40 |
| Không dùng kỹ năng | 30 | 0 | 30 |
| Không để quái chạm tường | 27 | 19 | 26 |
| Không Bùng sức | 25 | 7 | 25 |
| Không bán hay dời | 35 | 34 | 34 |
| Đánh vào điểm yếu | 29 | 7 | 24 |
| Hạ chúa trong 60 giây | 7 | 7 | 7 |

Bot giỏi chưa đạt 3 sao sau ba lượt ở bài 56, 67, 84, 108, 175, 212 và 260. Tính mỗi bài một lần khi đã đặt tháp thường trong trận, loại tháp ghép khỏi số đếm. Cả ba công thức mới đều được dùng.

| Tháp | Bài đã đặt / bài sau mở | Tỉ lệ, cần ≥10% |
|---|---:|---:|
| Máy phun độc | 95/240 | 39,6% |
| Cáp móc | 33/215 | 15,3% |
| Bể axit | 67/185 | 36,2% |

| Quái trong lịch đợt | Bài | Lượt tối đa thường | Cố định | Giỏi |
|---|---:|---:|---:|---:|
| Ổ trứng | 94 | 2 | 2 | 3 |
| Ấu thể | 94 | 2 | 2 | 3 |
| Dơi phấn độc | 82 | 2 | 2 | 3 |
| Giun khổng lồ | 70 | 3 | 2 | 3 |

### Nghiệm thu 4043

- [x] So [máu từng đợt, thời tiết, độc, quái và phát lại](../../packages/z_def/test/phase10_test.dart) với lịch cũ. Đối chứng giai đoạn 7 và 9 dùng đúng bảy tháp và lịch cũ. Mốc 4041 giữ 159 / 109 / 144 / 237. Giải đấu 37.274 trận vẫn đổi bộ 69/89 bài.
- [x] [Ảnh chuẩn Linux](../../packages/z_def/test/goldens/linux) cho ba tab, ba đòn, bốn quái, năm kiểu thời tiết và [trinh sát](../../packages/z_def/test/goldens/linux/scout_elements.png). Thử lưu máy, Drive giả và phát lại có ghép cũ, ghép mới. Không đổi quyền Android hoặc đường gửi dữ liệu.
- [ ] Thử máy Android. Mở bản 4042 đã có bài, kiểm tra đợt cũ, sao và Trời đẹp. Tạo chương mới, đối chiếu bốn vị trí hiện thời tiết, bật Giảm rung và nhấp nháy rồi thử lại. Kiểm tra chấm độc, dây trói, đốt sâu và vùng axit khi chơi ×2. Máy Linux đo bot thiếu Android SDK.
- [ ] Chờ Owner nghiệm thu. Bản lưu v4 đọc v3, v2, v1. Bài cũ giữ lịch, không đổi chiêu Đẻ trứng. Để quay lại, giữ bản sao 4042 trước khi thử và dùng lại mã 4042 với dữ liệu v3. Khóa v3 trên máy được giữ tới khi xóa tiến trình. Bản 4042 không đọc tiến trình mới v4.

### Giai đoạn 9b · 4042

[Đo Chương 12–60](../../packages/z_def/test/phase9b_campaign_test.dart) trên 245 bài. Ba bản sao độc lập từ trận thắng bài 5, mỗi lượt tính thưởng, mua nâng cấp, cập nhật ngọc, thông thạo và kháng theo đúng tiến trình. Cùng seed, số bài từng thử thách có thể khác do chủ lực, tháp bị cấm và tháp ghép đang mở khác nhau.

- Bot thường dùng bộ xoay giai đoạn 9, tính thắng ngay lượt đầu. Nếu thua, dùng lại chuỗi lượt 1, 2, 3 để đi tiếp. Bài 215 cần 5 lượt.
- Đối chứng dùng bộ đồ giai đoạn 7 với Không kích và Vá tường, gọi đúng `run(k=2, control: true)` của giai đoạn 9 ở **tất cả lượt đầu**, không đọc thử thách. Nếu thua, dùng lượt gỡ `k=3` có sẵn, lặp 2 rồi 3 để mở bài sau. Chỉ tính lượt đầu. Thử riêng `k=2` ở cả các lượt gỡ vẫn chưa vượt bài 159 sau 3.000 lượt, nên bảng dưới chưa xác nhận trường hợp giữ nguyên bộ cả khi thua.
- Bot giỏi bỏ tháp thừa, thay chủ lực, bỏ kỹ năng bị cấm, tránh Bùng sức khi cần, đổi vị trí tháp đúng nguyên tố và tập trung Nữ chúa. Kể cả khi thắng 1 hoặc 2 sao, bot vẫn thử tiếp đến đủ 3 sao hoặc hết 3 lượt. Không cộng kết quả sau lượt thứ ba.

| Thử thách | Số bài cố định / giỏi | Cố định 3 sao lần đầu | Giỏi 3 sao trong 3 lượt |
|---|---:|---:|---:|
| Chỉ mang 3 tháp | 22 / 22 | 5 | 22 |
| Không mang chủ lực | 23 / 24 | 2 | 24 |
| Không dùng Vá tường | 44 / 43 | 36 | 43 |
| Không dùng kỹ năng | 28 / 28 | 0 | 28 |
| Không để quái chạm tường | 33 / 34 | 26 | 34 |
| Không dùng Bùng sức | 26 / 26 | 8 | 26 |
| Không bán hay dời tháp | 31 / 31 | 30 | 31 |
| Đánh vào điểm yếu | 31 / 30 | 8 | 23 |
| Hạ Nữ chúa trong 60 giây | 7 / 7 | 7 | 7 |
| **Tổng** | **245 / 245** | **122 (49,80%)** | **238 (97,14%)** |

Bot thường thắng ngay **157/245 (64,08%)**. Trong cả ba phép đo, luật thắng và chỉ số tháp, quái giữ nguyên.

**Điều chỉnh duy nhất** · Đánh vào điểm yếu từ 40% xuống 30%. Ở mức 40%, bot giỏi trượt 12/30 bài (40%). Đo lại từ đầu ở 30%, bot trượt 7/30 (23,33%). Các thử thách khác không vượt 25%. Giữ Nữ chúa ở 60 giây.

**Test cũ** · [Đối chứng giai đoạn 9](../../packages/z_def/test/phase9_campaign_test.dart) dùng luật sao 4041 để kiểm lại mốc 159 lần thắng ngay của bot thường, 109 lần 3 sao thường, 144 lần 3 sao giỏi và 237 lần 3 sao có Vá tường. Nếu áp luật mới lên cùng phép đo, tiến trình nhận ít linh kiện và ngọc hơn, bot giỏi dùng chung tiến trình trượt bài 215 sau 3 lượt. Bảng 4042 dùng tiến trình độc lập. Giữ nguyên mã bot chuẩn và các ngưỡng cũ.

[Chiến dịch giai đoạn 7](../../packages/z_def/test/phase7_campaign_test.dart) chạy cùng mã test trên `00fcad6` và bản 4042. Thường vẫn thắng ngay 156/245, số bài 3 sao ngay giảm từ 109 xuống 84. Giỏi cùng tiến trình vẫn thắng ngay 241/245, số bài 3 sao ngay giảm từ 235 xuống 139. Luật sao mới làm đổi phần thưởng và thời điểm nâng. Giữ nguyên ngưỡng kiểm tra. Test chuyển bản 4038 ở giai đoạn 6 và 7 kiểm thêm thử thách, đối chiếu nguyên vẹn mọi trường cũ. Ảnh danh sách chương thêm hướng dẫn, ảnh trinh sát thêm mục tiêu, ảnh kết quả thêm ba dòng sao.

### Nghiệm thu 4042

- [x] Linux, Flutter 3.50.4. [Luật, bản lưu giả tạo bằng mã 4041 và phát lại](../../packages/z_def/test/phase9b_test.dart), [giao diện](../../packages/z_def/test/ui_test.dart), [ảnh chuẩn](../../packages/z_def/test/goldens/linux), 449 test ứng dụng gồm lưu máy và Drive giả, hai test Apps Script. Phân tích tĩnh Z def và thư mục lib, test của ứng dụng.
- [ ] Chưa build APK trên máy Linux này vì thiếu Android SDK. Chờ Owner thử trên điện thoại với bản sao 4041 đã giữ. So kỷ lục cũ, mở Chương 4, thử vào trận dù có cảnh báo, kiểm lý do trượt, chơi lại lấy sao mới rồi mở lại khi ngoại tuyến.
- Khi cần quay lại, giữ riêng bản sao trước khi nâng, dùng mã 4041 với số build tương thích. Bản cũ không giữ trường thử thách khi ghi lại. Không gỡ ứng dụng hay đặt lại để thử.

### Giai đoạn 9 · 4041

**Phần A** · Trước khi bắt đầu B, đã đối chiếu [139386f](https://github.com/trungtn87/ai-petserve/commit/139386f3816ed65cd10b7b041f5ece4bb84e2a6a) với c0b66f4 trên cùng Flutter 3.50.1. Bỏ dòng tiến độ của trình chạy test, sắp thứ tự các dòng in, giữ cả dòng lặp. Khớp **518/518** dòng, gồm giải đấu 37.274 trận. SHA-256 cùng bằng `daf223ed00399523fa078069ca2d7b94d3313d7bc61a558b4a07a225f45543d6`.

**Phần B** · [Bot chiến dịch](../../packages/z_def/test/phase9_campaign_test.dart) đi từ bộ thắng bài 5, giữ ngân sách, nâng bằng phần thưởng thật, gắn ngọc bậc cao trước, chọn đặc tính đầu tiên, mở công thức đầu tiên đủ điều kiện. Đo 245 bài từ Chương 12 đến 60. Bot thường xoay bốn tháp và module theo seed, thao tác mỗi 4 giây. Bot giỏi dùng cùng bộ tháp và Không kích, Xung điện, chọn module theo tháp, thao tác mỗi giây và dùng Bùng sức. Khi thua, đổi sang đội hình theo trinh sát có Vá tường. Chỉ bot thường cập nhật tiến trình chung.

| Phép đo | Kết quả |
|---|---:|
| Bot thường thắng ngay | 159/245 (64,90%) |
| Bot thường 3 sao ngay | 109/245 (44,49%) |
| Bot giỏi thắng ngay | 189/245 (77,14%) |
| Bot giỏi 3 sao ngay, chuẩn Owner chọn | 144/245 (58,78%) |
| Đối chứng cố định có Vá tường 3 sao ngay | 237/245 (96,73%) |
| Nhiều lượt nhất để qua một bài, thường / giỏi | 3 / 3 |

Bot thường đổi thứ tự 17 lần do kháng. Trong 4 chiến thắng ngay sau khi đổi, tháp gây nhiều sát thương nhất chuyển từ chủ lực bị kháng sang tháp chưa bị kháng. Bot đặt tháp ghép trong 183 lượt. Ray trượt đủ mẫu ở Chương 2.

Chỉ chỉnh hệ số tăng ngưỡng thông thạo khi cân bằng. Ở 1,15 bot thường thắng ngay 165 bài và bot giỏi đạt 3 sao ngay 153 bài. Với 1,25 là 160 và 148. Chọn 1,30 cho 159 và 144. Giữ máu quái, Vá tường và ngưỡng sao. Các phép thử lịch sử 4037–4038 dùng luật chiến đấu cũ qua cùng đường phát lại. Bảng dưới dùng luật mới.

Mỗi chương có 5 bài. Cột thắng đầu tính bot thường. Số ngọc gồm kho và ngọc đang gắn sau bài 5. Cấp trung bình tính trên 7 tháp. Kháng trung bình tính cả tháp ghép đã mở.

| Chương | Thắng đầu | 3 sao đầu thường / giỏi | Ngọc | Cấp TB | Kháng TB |
|---:|---:|---:|---:|---:|---:|
| 12 | 2 | 1 / 2 | 1 | 12.29 | 0.43 |
| 13 | 2 | 1 / 1 | 3 | 13.71 | 0.43 |
| 14 | 4 | 2 / 4 | 5 | 15.29 | 0.14 |
| 15 | 4 | 3 / 5 | 6 | 15.57 | 0.00 |
| 16 | 3 | 3 / 4 | 8 | 16.57 | 0.43 |
| 17 | 3 | 3 / 3 | 9 | 17.43 | 0.43 |
| 18 | 4 | 4 / 5 | 11 | 17.57 | 0.43 |
| 19 | 5 | 3 / 4 | 13 | 17.86 | 0.14 |
| 20 | 4 | 3 / 4 | 15 | 18.29 | 0.00 |
| 21 | 3 | 3 / 3 | 17 | 18.43 | 0.00 |
| 22 | 4 | 3 / 5 | 19 | 19.43 | 0.00 |
| 23 | 5 | 4 / 4 | 21 | 20.29 | 0.00 |
| 24 | 3 | 2 / 4 | 20 | 20.57 | 0.00 |
| 25 | 4 | 4 / 5 | 19 | 20.71 | 0.11 |
| 26 | 2 | 2 / 2 | 21 | 21.29 | 0.11 |
| 27 | 4 | 3 / 4 | 19 | 21.57 | 0.00 |
| 28 | 2 | 2 / 2 | 21 | 21.71 | 0.10 |
| 29 | 3 | 1 / 2 | 19 | 21.86 | 0.00 |
| 30 | 4 | 4 / 4 | 21 | 22.14 | 0.00 |
| 31 | 4 | 4 / 4 | 20 | 22.14 | 0.17 |
| 32 | 0 | 0 / 1 | 19 | 22.43 | 0.23 |
| 33 | 3 | 1 / 2 | 20 | 22.71 | 0.15 |
| 34 | 1 | 1 / 4 | 22 | 23.29 | 0.00 |
| 35 | 3 | 2 / 3 | 24 | 23.29 | 0.00 |
| 36 | 4 | 2 / 3 | 26 | 23.57 | 0.00 |
| 37 | 3 | 1 / 0 | 27 | 23.86 | 0.00 |
| 38 | 3 | 3 / 2 | 29 | 23.86 | 0.15 |
| 39 | 5 | 4 / 5 | 30 | 23.86 | 0.00 |
| 40 | 2 | 1 / 1 | 32 | 24.00 | 0.00 |
| 41 | 3 | 2 / 4 | 34 | 24.00 | 0.00 |
| 42 | 2 | 1 / 2 | 36 | 24.57 | 0.08 |
| 43 | 1 | 0 / 1 | 38 | 24.71 | 0.23 |
| 44 | 4 | 1 / 3 | 39 | 25.00 | 0.08 |
| 45 | 5 | 2 / 2 | 40 | 25.14 | 0.00 |
| 46 | 4 | 2 / 2 | 41 | 25.43 | 0.00 |
| 47 | 3 | 1 / 4 | 43 | 25.43 | 0.00 |
| 48 | 2 | 2 / 1 | 45 | 25.43 | 0.15 |
| 49 | 5 | 3 / 3 | 47 | 25.57 | 0.08 |
| 50 | 4 | 3 / 2 | 49 | 25.71 | 0.00 |
| 51 | 4 | 3 / 4 | 51 | 25.71 | 0.00 |
| 52 | 3 | 3 / 3 | 53 | 26.00 | 0.00 |
| 53 | 3 | 1 / 1 | 55 | 26.57 | 0.00 |
| 54 | 2 | 1 / 1 | 57 | 26.57 | 0.00 |
| 55 | 4 | 2 / 3 | 59 | 26.71 | 0.08 |
| 56 | 2 | 2 / 2 | 61 | 26.71 | 0.00 |
| 57 | 3 | 1 / 2 | 63 | 26.86 | 0.00 |
| 58 | 5 | 4 / 5 | 65 | 26.86 | 0.00 |
| 59 | 4 | 4 / 5 | 67 | 26.86 | 0.00 |
| 60 | 3 | 1 / 2 | 69 | 26.86 | 0.00 |

## 42 đặc tính

| Tháp | Tên | Tác dụng |
|---|---|---|
| Súng liên thanh | Đạn sắc | Sát thương +5% |
| Súng liên thanh | Nạp nhanh | Tốc đánh +5% |
| Súng liên thanh | Nòng dài | Tầm +5% |
| Súng liên thanh | Lõi thép | Sát thương lên quái có giáp +8% |
| Súng liên thanh | Ngắm săn | Sát thương khi quái còn nửa máu +8% |
| Súng liên thanh | Đạn nóng | Sát thương lên quái cháy +10% |
| Đại bác | Đạn đặc | Sát thương +5% |
| Đại bác | Nạp dồn | Tốc đánh +5% |
| Đại bác | Chấn động | Bán kính lan +8% |
| Đại bác | Đạn phá chúa | Sát thương lên Nữ chúa +8% |
| Đại bác | Mảnh vụn | Sát thương lên ký sinh +8% |
| Đại bác | Nứt băng | Sát thương lên quái chậm +10% |
| Súng băng | Lạnh sâu | Sức làm chậm +5% |
| Súng băng | Lạnh dai | Thời gian giữ chậm +10% |
| Súng băng | Băng cứng | Thời gian đóng băng +10% |
| Súng băng | Vòi dài | Tầm +5% |
| Súng băng | Nứt da | Hiệu lực Giòn lạnh +8% |
| Súng băng | Băng sớm | Hồi Đóng băng nhanh hơn 5% |
| Quạt lốc | Quạt nhanh | Tốc đánh +5% |
| Quạt lốc | Cánh quạt dài | Tầm +5% |
| Quạt lốc | Cắt cánh | Sát thương lên quái bay +8% |
| Quạt lốc | Luồng sát đất | Sát thương lên quái mặt đất +5% |
| Quạt lốc | Lốc mở màn | Sát thương lên quái đầy máu +8% |
| Quạt lốc | Khí lạnh | Sát thương lên quái chậm +10% |
| Tia laser | Tia mạnh | Sát thương +5% |
| Tia laser | Khởi động nhanh | Tốc độ tích nhiệt +10% |
| Tia laser | Tia soi giáp | Sát thương lên quái có giáp +8% |
| Tia laser | Tia xuyên màng | Sát thương lên màng nhầy +10% |
| Tia laser | Tia kết liễu | Sát thương khi quái còn nửa máu +8% |
| Tia laser | Tia đốt | Sát thương lên quái cháy +10% |
| Cột điện | Cuộn dây dày | Sát thương +5% |
| Cột điện | Phóng dồn | Tốc đánh +5% |
| Cột điện | Dẫn điện | Hiệu lực Tụ điện +10% |
| Cột điện | Choáng lâu | Thời gian Giật choáng +10% |
| Cột điện | Giật bầy | Sát thương lên ký sinh +8% |
| Cột điện | Tan màng | Sát thương lên màng nhầy +10% |
| Súng cối lửa | Lõi nóng | Sát thương +5% |
| Súng cối lửa | Địa chấn | Bán kính lan +8% |
| Súng cối lửa | Khói dày | Thời gian Khói mù +10% |
| Súng cối lửa | Nhắm chúa | Sát thương lên Nữ chúa +8% |
| Súng cối lửa | Loạt mở màn | Sát thương lên quái đầy máu +8% |
| Súng cối lửa | Đạn lạnh | Sát thương lên quái chậm +10% |

## Bản lưu và nghiệm thu giai đoạn 9 · 4041

Máy dùng `z_def.save.v3` với schema 3. Khi chưa có v3, đọc v2 của 2.1.0 hoặc v1, kiểm tra trước khi ghi và giữ khóa cũ cho tới khi đặt lại. Bản hỏng không bị ghi đè khi mở. Ngọc, ô đang dùng, điểm và đặc tính, công thức, sát thương 5 trận, kháng và cài đặt đi cùng tiến trình. Không cấp lại quà đã qua mốc. Bản ghi trận cũ dùng luật cũ, bản mới đánh dấu luật 9.

Sao lưu Drive giữ kết nối sẵn có, gộp thay đổi trong 5 phút và lưu khi rời game. Giữ 7 ngày và 12 tháng. Khi khôi phục cần xem trước và xác nhận. Bản hiện tại được giữ trong `before-restore.json`. Đặt lại chỉ xóa tiến trình trên thiết bị. Không thêm quyền Android, đích mạng hoặc gửi dữ liệu cho AI.

- [x] Linux, Flutter 3.50.1. Phần A có 137 test Z def đạt. Phần B có 159 test Z def đạt khi gộp các nhóm và loại hai test hiệu ứng chạy lặp. Giải đấu 37.274 trận đổi bộ ở 69/89 bài giới hạn. Bộ test ứng dụng có 448 ca đạt và một ca chụp ảnh tùy chọn đạt khi chạy riêng. Trong đó có 13 ca về lưu máy và Drive giả. Phân tích Flutter đạt ở Z def và thư mục lib, test của ứng dụng. Phân tích toàn kho còn thiếu phụ thuộc đã khóa của Z Mini trên máy chạy.
- [x] Kiểm tra [luật và phát lại](../../packages/z_def/test/phase9_test.dart), [giao diện](../../packages/z_def/test/ui_test.dart), [ảnh chuẩn Linux](../../packages/z_def/test/goldens/linux), [chuyển bản lưu](../../test/z_def_storage_test.dart) và [Drive giả](../../test/z_def_drive_test.dart).
- [ ] Owner thử trên điện thoại. Trước khi nâng, giữ riêng một bản 4040. So sao, tháp, hướng đỉnh và linh kiện sau khi mở. Thử ngoại tuyến, mở Đài chỉ huy, vuốt tab, bật giảm hiệu ứng và xem đường bắn khi đông quái. Đánh trùm, gắn ngọc, đổi chủ lực, kiểm tra lượt chọn sau khi mở lại. Thử khôi phục bằng dữ liệu thử.
- Khi cần quay lại, dùng mã 4040 trong bản cài tương thích có số build cao hơn và bản sao 4040 đã giữ. Tiến trình mới ở v3 không đồng bộ ngược vào v2. Không gỡ ứng dụng hoặc đặt lại để thử.

**Hoãn** âm thanh, Gemini, nguyên tố thứ chín và chế độ mới.
