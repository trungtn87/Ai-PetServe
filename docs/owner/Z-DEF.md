# Z def · Giai đoạn 11 · Nhiều cổng, mỗi chương một bản đồ · 2.6.0+4046

[Lộ trình](../ROADMAP.md) · [Quyết định](DECISIONS.md) · [Nghiệm thu](VALIDATION.md) · [Phiếu và số đo giai đoạn 1–7](https://github.com/trungtn87/Ai-PetServe/blob/1f39136df6ae326182b262dd9f7e98bf6013516e/docs/owner/Z-DEF.md)

[Giai đoạn 8](https://github.com/trungtn87/ai-petserve/blob/c0b66f494d526415b9e5cefed03d4c31fba6428e/docs/owner/Z-DEF.md) · [Bản đồ](#bản-đồ-theo-chương) · [Bảng bot](#bảng-bot) · [42 đặc tính](#42-đặc-tính)

Owner duyệt giai đoạn 11 lúc 00:01 ngày 24/12/2026 và giao Claude viết. Bản 4046 đã đo trên Linux, chờ thử máy. [Bảng theo bản đồ](#giai-đoạn-11--4046) · [Nghiệm thu và quay lại](#nghiệm-thu-4046) · [Bản 4043](https://github.com/trungtn87/ai-petserve/blob/1785bb5/docs/owner/Z-DEF.md)

## Bản đồ theo chương

Chương 1–5 giữ Tường thẳng. Từ Chương 6, mỗi chương rút một bản đồ theo seed chương, sáu kiểu ngang nhau, rồi lưu cùng lịch. Năm bài trong chương dùng chung bản đồ. Khi rút, loại bản đồ có cổng không tháp nào trong bài với tới, và loại Ba cổng nhỏ nếu thử thách là Chỉ mang 3 tháp. Bài đã tạo trước 4046 giữ Tường thẳng. Bản đồ khác Tường thẳng nhân hạt giống thêm 1,10 sau thời tiết, rồi bỏ phần lẻ. Lần đầu gặp một bản đồ, Trinh sát ghi Bản đồ mới và vẽ hình thu nhỏ.

Rào chia thành các cổng theo tỉ lệ máu. Thua khi một cổng vỡ. Sao tính theo cổng yếu nhất, tính theo phần trăm máu của cổng đó. Sửa rào, ghép Ánh sáng và chiến thuật Vá rào hồi cho cổng yếu nhất. Bọ đất đi tới cổng gần nhất, hòa thì rút theo seed. Bọ bay, Dế trũi khi chui, Kiến chúa và các phần của Kiến chúa không bị đá cản. Sâu khổng lồ đi theo đốt trước. Ô tháp giữa bàn bắn xa hơn đúng số hàng đã tiến lên, trừ Mưa đá.

| Bản đồ | Đá và nước | Cổng (cột · máu) |
|---|---|---|
| Tường thẳng | Không | 1–7 · 100% |
| Hai cổng | Vách đá cột 4, hàng 8–13 | 1–3 · 50%, 5–7 · 50% |
| Phễu đá | Đá cột 1, 2, 6, 7, hàng 5–9 | 1–7 · 100% |
| Ba cổng nhỏ | Đá cột 3 và 5, hàng 9–13 | 1–2 · 40%, 4 · 20%, 6–7 · 40% |
| Hào nước | Nước hàng 7–8, bọ đất chậm 40%. Thêm hai ô tháp ở cột 2 và 6 hàng 8 | 1–7 · 100% |
| Đường rẽ | Đá (1,8), (2,9), (3,10), bọ đất dạt sang phải | 1–3 · 21%, 4–7 · 79% |

Đường rẽ khác phiếu. Phiếu ghi đá hàng 6–9 và cổng 30/70. Khi đo, bọ dồn hết sang cổng phải, tháp bên trái không với tới. Bot giỏi kẹt ở bài 260 và bot thường cần 8 lượt ở bài 215. Đổi sang ba khối đá chéo ở hàng 8–10 để bọ về cột 4, rồi chỉnh máu theo lượng bọ thực tế vào từng cổng. Thử 30/70 với đá mới thì bot thường vẫn cần 5 lượt.

Bảng máu từng cổng nằm ở đáy bàn, đổi đỏ khi dưới 60%. Kết quả trận ghi tên cổng yếu nhất. Ảnh chuẩn: [Hai cổng](../../packages/z_def/test/goldens/linux/map_twoGates.png), [Phễu đá](../../packages/z_def/test/goldens/linux/map_funnel.png), [Ba cổng nhỏ](../../packages/z_def/test/goldens/linux/map_threeGates.png), [Hào nước](../../packages/z_def/test/goldens/linux/map_moat.png), [Đường rẽ](../../packages/z_def/test/goldens/linux/map_bend.png), [Trinh sát](../../packages/z_def/test/goldens/linux/scout_map.png).

## Giai đoạn 10 · Độc và thời tiết

## Chương xa và thời tiết

Từ Chương 12, xem biểu tượng và tên ở đầu chương, từng bài, Trinh sát và góc bàn. Năm bài dùng chung một lần rút theo seed chương, trọng số Trời đẹp 2, mỗi kiểu khác 1. Khi tạo chương, loại Sương mù nếu bài chỉ còn tháp tầm dưới 6 hàng. Loại Mưa nếu thử thách cần Lửa và Nắng gắt nếu cần Nước. Lưu ngay cùng lịch. Khi thời tiết khác Trời đẹp, nhân hạt giống sau biến thể với 1,10 rồi bỏ phần lẻ. **Giảm rung và nhấp nháy** tắt hiệu ứng, giữ biểu tượng, luật và thưởng.

| Thời tiết | Tác dụng |
|---|---|
| Trời đẹp | Giữ nguyên chỉ số. Bài đã tạo trước 4043 mặc định Trời đẹp. |
| Mưa | Sát thương Lửa −20%, Sấm +20%, bùn rộng thêm một cột. |
| Nắng gắt | Sát thương Tia nắng +20%, Nước −15%. |
| Gió mạnh | Gió lốc +20%. Mỗi 5 giây bọ bay có 30% lệch sang cột cạnh theo seed. |
| Sương mù | Mất một hàng tầm đánh, trừ Tia nắng. |

## Ba tháp và 18 đặc tính

Chỉ số cơ bản dưới đây do nhóm triển khai chọn ở những mục Owner để mở. Không điều chỉnh các tỉ lệ đã duyệt hoặc chỉ số tháp, bọ cũ để đạt mốc bot. Mỗi tháp có Thân 1–10, Đòn chính 1–5, hai module ba cấp, hai hướng đỉnh, tinh luyện, ngọc và thông thạo theo luật cũ.

- [Nấm độc](../../packages/z_def/test/goldens/linux/tree_spore.png) tốn 85 nhựa, chọn một cột trong vùng 5 × 10 mỗi giây. Mỗi lần thêm một chấm độc, tối đa 5. Mỗi lớp gây 9 sát thương/giây trong 4 giây, bỏ qua màng nhầy, trừ giáp từng lớp. Đòn mới làm mới thời gian. Bọ chết khi trúng độc lan 2 lớp sang bọ gần nhất trong 1 ô.
- [Dây leo](../../packages/z_def/test/goldens/linux/tree_vine.png) tốn 55 nhựa, vùng 5 × 9. Mỗi 4 giây gây 24 sát thương và trói bọ nhanh nhất 1,5 giây. Ưu tiên thân Kiến chúa, trói 0,75 giây, làm tròn 22,5 thành 23 nhịp ở 30 Hz.
- [Đầm lầy](../../packages/z_def/test/goldens/linux/tree_swamp.png) tốn 75 nhựa. Bùn rộng 3 ô ở hàng 2–4 tính từ rào, chậm 30%, gây 14 sát thương/giây, kéo Dế trũi lên, bỏ qua bọ bay.
- Mỗi cấp Đòn chính trên cấp 1 giảm 0,1 giây giữa hai đòn của Nấm độc hoặc Dây leo, tăng 10% sát thương bùn của Đầm lầy.

| Tháp | Module cấp 1 / 2 / 3 | Hướng đỉnh |
|---|---|---|
| Nấm độc | Mật độc tăng sát thương mỗi lớp 10 / 20 / 30%. Bụi nấm tăng tầm 1 / 2 / 3 hàng. | Mũ tím tăng sát thương độc 35%. Tản nấm cho lan trong 2 ô. |
| Dây leo | Nút thắt trói lâu hơn 10 / 20 / 30%. Móc gai tăng sát thương 20 / 40 / 60%. | Rễ sâu trói lâu hơn 40%. Roi gai nhân đôi sát thương. |
| Đầm lầy | Phù sa tăng sát thương bùn 10 / 20 / 30%. Bùn đặc tăng mức chậm 3 / 6 / 9 điểm phần trăm. | Ao rộng thêm 2 cột. Bùn lún tăng mức chậm 15 điểm phần trăm. |

| Hiệu lực | Nấm độc | Dây leo | Đầm lầy |
|---|---|---|---|
| Sát thương +5% | Nọc tím | Thân gai | Bùn nóng |
| Tốc đánh +5% | Nấm bung | Tua cuốn | Sủi bọt |
| Tầm +5% | Bụi nhẹ | Dây dài | — |
| Sức làm chậm +5% | — | — | Lầy sâu |
| Sát thương lên bọ có giáp +8% | Mốc vỏ | Gai móc | Lún giáp |
| Sát thương khi bọ còn nửa máu +8% | Nấm ký sinh | — | Đầm săn |
| Sát thương lên bọ chậm +10% | Nấm lạnh | — | Cát lún |
| Sát thương lên Kiến chúa +8% | — | Siết chúa | — |
| Sát thương lên bọ đầy máu +8% | — | Chồi đón | — |

## Bốn loài bọ

Mỗi loài thay bọ có cùng máu lúc xếp đợt. Tổ trứng thay Kiến lính, Ấu trùng thay Gián chạy, Bướm đêm thay Ong vò vẽ và toàn bộ năm đốt thay một Bọ hung giáp. Máu phát sinh khi nở hoặc lột xác phụ thuộc diễn biến trận.

- **Chương 14** · Tổ trứng rơi theo seed ở hàng 6–10. Tối đa hai tổ, đứng yên và không đánh rào. Mỗi 6 giây nở 3 Ấu trùng tới khi bị phá. Khi còn chỗ, mỗi lần Kiến chúa Đẻ trứng có 50% gọi một tổ thay Đàn muỗi.
- **Chương 14** · Ấu trùng sống đủ 8 giây lột xác theo seed, 70% thành Kiến lính, 30% thành Bọ hung giáp, giữ tỉ lệ máu còn lại.
- **Chương 20** · Bướm đêm bay, mỗi 4 giây rắc phấn trong bán kính 2 ô. Tháp trúng phấn bắn chậm 30% trong 3 giây.
- **Chương 26** · Sâu khổng lồ đi 0,4 ô/giây. Năm đốt có máu riêng, đốt còn sống kế tiếp thay đầu đã chết. Mỗi đốt ở rào gây 15 sát thương/giây.

## Giữ rào đá

Mở **Trang chủ → Z def → Chọn bài**. Bọ tràn từ trên xuống qua bảy cột. Hạ hết bọ trước khi rào đá ở đáy vườn hết máu.

1. Xem **Trinh sát** để biết loại bọ, hướng vào, đột biến, luật và giới hạn tháp. Mang tối đa 4 tháp, mỗi tháp 1 module và cả bộ 2 kỹ năng. Khi có đủ bảy tháp đầu, mở khe thứ 5. Giới hạn riêng của bài vẫn áp dụng.
2. Chạm dấu + để xem vùng đánh. Dùng nhựa sống đặt tháp rồi chọn **Bắt đầu**. Cột 4 ở hàng cuối dành cho dấu Z. Ụ đất mở thêm ô ở hàng 13, lần lượt tại cột 2 và 6.
3. Chạm tháp để đổi ưu tiên, nâng trong trận, bán hoặc dời. Dời giữa đợt tốn 25 nhựa sống ở mức cơ bản và tháp ngừng 2 giây. Lúc nghỉ được dời hoặc đổi chỗ miễn phí một lần trước khi tính nâng cấp.
4. Giữ tháp để **Bùng sức**. Mỗi lần thường tốn 50 nhựa sống, hồi sau 20 giây. Dùng **Mưa đá** đánh theo hàng, **Mọc rễ** hồi máu rào, **Khói xua** phá khiên và giữ chân bọ.
5. Sau đợt 2 chọn một trong ba lệnh được đưa ra. Tám lệnh gồm Tiếp nhựa, Rào gai khẩn, Mọc nhanh, Dồn sức, Mùa sinh trưởng, Bung nhựa, Hồi sinh lực và Dò tổ.
6. Xem **Kết quả** để biết máu rào, nhựa sống, số bọ bị hạ và đóng góp từng tháp. Ba dòng sao cho biết từng mốc đạt hay trượt và lý do.

Hạt giống dùng để nâng cấp lâu dài. Thắng hay thua đều nhận nửa tổng thưởng hạ bọ, bỏ phần lẻ, cộng 20 mỗi đợt vượt qua. Thắng thêm 50 và mỗi sao mới thêm 30. Từ Chương 12, thưởng tăng 2 điểm phần trăm mỗi chương. Mỗi biến thể cộng thêm 15% sau khi tính thưởng chương.

## Sao thứ ba

Thắng được 1 sao. Ở Chương 1–3, giữ ít nhất 50% máu rào được 2 sao, ít nhất 90% được 3 sao. Từ Chương 4, giữ ít nhất **60%** máu rào tối đa được 2 sao. Muốn có sao thứ ba, cần đạt cả 2 sao và hoàn thành thử thách trong cùng trận. Máu rào được tính trước khi làm tròn.

Xem dòng vàng khi chọn bài, trong [Trinh sát](../../packages/z_def/test/goldens/linux/limited_scout.png) và [Mang theo](../../packages/z_def/test/goldens/linux/challenge_loadout.png). Cảnh báo vẫn cho vào trận. Dưới thanh trên cùng, [✓](../../packages/z_def/test/goldens/linux/challenge_pass.png) cho biết đang đạt hoặc còn cơ hội, [✗](../../packages/z_def/test/goldens/linux/challenge_fail.png) báo trượt. Tỉ lệ sát thương có thể tăng lại. Xem [lý do từng sao](../../packages/z_def/test/goldens/linux/challenge_result.png) trước khi chọn chơi lại.

| Thử thách | Cách đạt |
|---|---|
| Chỉ mang 3 tháp | Mang tối đa 3 loại. Mỗi tháp ghép tính 1 loại. |
| Không mang … | Bỏ loại gây tổng sát thương cao nhất trong 5 trận thắng gần nhất khi tạo bài. Mỗi tháp ghép có tên riêng. |
| Không dùng Mọc rễ | Có thể mang theo, tránh dùng trong trận. |
| Không dùng kỹ năng | Không dùng Mưa đá, Khói xua hoặc Mọc rễ. Vẫn được Bùng sức. |
| Không để bọ chạm rào | Không mất máu rào do bọ. Khiên đỡ hết vẫn đạt. Hồi máu sau đó không xóa lần trượt. |
| Không dùng Bùng sức | Không kích hoạt lần nào, kể cả lượt miễn phí. |
| Không bán hay dời tháp | Được sửa lúc chuẩn bị. Từ khi bắt đầu đợt 1, kể cả lúc nghỉ, tránh bán, dời hoặc đổi chỗ. |
| Đánh vào điểm yếu | Gây ít nhất **30%** tổng sát thương thực bằng nguyên tố ghi trên bài. Tính cả tháp đã bán, tháp ghép có nguyên tố đó tính một lần. Mưa đá chỉ cộng vào tổng. |
| Hạ Kiến chúa trong 60 giây | Chỉ ở bài 5. Tính từ khi xuất hiện đến lúc thân bị hạ theo đồng hồ trận, kể cả khi chơi ×2. |

Mỗi bài tạo từ Chương 4 rút đều một thử thách hợp lệ bằng luồng riêng theo số bài. Ở bài thường, loài mới có thể thay loài chủ lực cùng máu làm mục tiêu điểm yếu. Ở bài trùm, giữ loài chủ lực đầu tiên mà Kiến chúa gọi. Bỏ các mục đã bị luật tháp loại trừ hoặc đã được thỏa sẵn, bỏ mục chủ lực khi chưa đủ lịch sử. Để lấy điểm yếu Nước cần mở Đầm lầy, Đầm độc, Bão tuyết hoặc Mưa giông và được phép mang vào bài. Sương giá chỉ làm chậm, phần cộng của Giá buốt chưa tới 28% ngay cả khi đạt tối đa. Các biến thể hiện có không cấm kỹ năng.

Bản 4042 giữ schema 3. Khi mở bản 4041, game bổ sung thử thách còn thiếu trên lịch đã lưu, dùng tháp đang mở và lịch sử hiện có. Mục tiêu giữ nguyên khi đổi chủ lực, mở lại hoặc khôi phục. Kỷ lục không giảm, mỗi sao mới khi chơi lại vẫn thêm 30 hạt giống trước hệ số chương và biến thể. Bản phát lại cũ giữ luật sao cũ.

## Khu vườn và Cây tiến hóa

Vuốt ngang hoặc chạm tên tháp. Kéo dọc để xem các thẻ, so tác dụng và giá rồi nâng ngay. Chạm tab xám để xem điều kiện mở. Chấm vàng báo đủ điều kiện mua hoặc còn lượt chọn đặc tính. Màn mở ở chấm vàng đầu tiên, mặc định là Gai bắn.

Trong **Khu vườn → Cài đặt**, bật **Giảm rung và nhấp nháy** vẫn thấy đường bắn. **Hiện số sát thương** mặc định bật, tự ẩn khi giảm hiệu ứng. Số gộp theo từng bọ trong 5 nhịp. Đường bắn kéo dài 15 nhịp, khoảng nửa giây, có viền sáng. Tối đa 48 đường bắn, 24 số và 24 vệt hạ bọ. Hình vẽ dùng dữ liệu trận, không rút thêm số ngẫu nhiên.

Chòi canh mở tab Kỹ năng. Cây nhựa sống dẫn đến Rễ hút, Bình nhựa và Hồi xanh. Vườn ươm dẫn đến Rào đá dày và Ụ đất. Nhãn nguyên tố xuất hiện trên thẻ tháp trong trận, màn Mang theo và Cây tiến hóa.

| Nhóm | Tháp · Nguyên tố | Điều kiện mở | Module | Hai hướng đỉnh |
|---|---|---|---|---|
| Cây gió | Gai bắn · Cây | Có sẵn | Gai nhọn, Gai nảy | Gai liên hồi, Gai xuyên |
| Cây gió | Gió lốc · Gió | Thắng bài 3 và Gai bắn cấp 3 | Lốc đôi, Gió xoáy | Gió dò, Gió quật |
| Đất lửa | Đá lăn · Đất | Có sẵn | Đá vụn, Đá nung | Tảng đá, Đá đôi |
| Đất lửa | Núi lửa · Lửa | Thắng trùm Chương 3 và Đá lăn cấp 5 | Nham thạch, Tro bụi | Phun xa, Dung nham |
| Trời | Sương giá · Nước | Thắng bài 1 và Đá lăn cấp 2 | Đóng băng, Giá buốt | Giá lâu, Băng vỡ |
| Trời | Tia nắng · Ánh sáng | Thắng bài 4 và Sương giá cấp 3 | Nắng gắt, Khúc xạ | Nắng hội tụ, Nắng quét |
| Trời | Mây sấm · Sấm | Thắng trùm Chương 2 và Tia nắng cấp 4 | Sấm rền, Tích sấm | Bão sấm, Sét xích |
| Đất lửa | Nấm độc · Độc | Thắng trùm Chương 12 và Núi lửa cấp 4 | Mật độc, Bụi nấm | Mũ tím, Tản nấm |
| Cây gió | Dây leo · Cây | Thắng trùm Chương 17 và Gai bắn cấp 6 | Nút thắt, Móc gai | Rễ sâu, Roi gai |
| Trời | Đầm lầy · Nước | Thắng trùm Chương 23 và Sương giá cấp 6 | Phù sa, Bùn đặc | Ao rộng, Bùn lún |

Đòn chính mở khi Thân đạt cấp 2. Hai module mở ở cấp 4 và 6. Thân cấp 10 và Đòn chính cấp 5 cho phép chọn đỉnh với 600 hạt giống. Đổi hướng tốn 300 và giữ bậc tinh luyện.

Tinh luyện sau khi chọn đỉnh hoặc khi Rào đá dày đạt cấp 5. Mỗi bậc tăng 3% sát thương hoặc 2% máu rào. Sương giá tăng 1 điểm phần trăm làm chậm tới 75%, sau đó tăng 0,1 giây mỗi bậc. Sau n bậc, giá là 500 × (28/25)ⁿ, làm tròn một lần và dừng tăng ở 999.999.999 hạt giống.

## Đọc dấu bọ

Kiến lính đi thành hàng. Gián chạy tìm cột yếu. Dùng Mây sấm đánh Đàn muỗi và Núi lửa phá Bọ hung giáp. Gió lốc ưu tiên Ong vò vẽ. Đổi ưu tiên sang Nguy hiểm khi Mối phá rào áp sát.

- **Bọ chữa** hồi 8 máu mỗi giây trong phạm vi 1 ô. Đá nung ngăn hồi máu.
- **Bọ rùa vỏ cứng** tạo 30 màng nhầy mỗi 6 giây trong phạm vi 1 ô. Dùng Nắng gắt hoặc Khói xua.
- **Dế trũi** để lại vệt đất khi đào từ hàng 10 đến hàng 3. Đặt Sương giá sát rào.
- **Kiến chúa** vào cột 4 ở đợt cuối bài 5. Dùng Tập trung phá hai túi trứng ở cột 3 và 5. Mỗi túi có 1/8 máu thân. Khi còn 70% máu, Kiến chúa có khiên và dừng 6 giây. Dưới 35%, bụng lộ ra và nhận gấp đôi sát thương.

Sương giá phối hợp với Đá lăn để tăng 30% sát thương lan lên bọ chậm, hoặc với Tia nắng để tích nắng nhanh gấp đôi. Đá lăn gắn Đá nung phối hợp với Gai bắn khiến bọ đang cháy mất 3 giáp. Mây sấm giúp Tia nắng gắn Nắng gắt phá khiên trúng sét nhanh gấp đôi.

### Sổ quan sát

Nhật ký tiến hóa của bọ ghi ngày, lý do và cách ứng phó. Bọ thích nghi theo ba trận gần nhất. Hạ đủ 100 con có cùng đột biến để mở công nghệ tương ứng trong **Cây tiến hóa → Nghiên cứu bọ**. Riêng Rễ trượt cần 60 mẫu, mỗi Gián chạy hoặc bọ Bò sườn bị hạ tính một lần. Ba cấp lần lượt tốn 150, 200 và 350 hạt giống.

| Đột biến | Công nghệ | Tác dụng mỗi cấp |
|---|---|---|
| Vỏ dày +3 | Gai cứng | Gai bắn bỏ qua thêm 1 giáp |
| Màng nhầy 60 | Rào phủ nhựa | Thêm 40 khiên cho rào đầu mỗi đợt |
| Chân bám | Sương sâu | Sương giá làm chậm thêm 10% với bọ có Chân bám |
| Tách đôi | Ngăn tách đôi | Thêm 15% cơ hội chặn tách đôi |
| Tản đàn | Đá văng xa | Tăng 10% bán kính lan của Đá lăn |
| Bò sườn | Rễ trượt | Thêm 1 lượt dời miễn phí lúc nghỉ. Cấp 3 dời giữa đợt chỉ tốn 10 nhựa sống |

### Các chương

Chương 1 gồm Dấu chân trên lá, Lớp vỏ đầu tiên, Mối tràn vào, Ong trên vườn và Kiến chúa xuất hiện. Từ Chương 2, mười kịch bản [trong vườn](../../packages/z_def/assets/chapters.json) lặp theo thứ tự. Mỗi bài giữ lịch đã tạo. Luật riêng có thể cấm một tháp, giới hạn ba tháp hoặc chỉ cho dùng một nhóm và một tháp tự chọn.

Từ Chương 12, 22, 32 và 42, mỗi bài lần lượt có 1, 2, 3 và 4 biến thể. Bài đã có luật giới hạn tháp chỉ thêm 1 biến thể. Từ Chương 52, mỗi vòng 10 chương tăng một bậc. Bọ giữ tối đa 3 đột biến từ Chương 22 và 4 từ Chương 42. Giữ nguyên seed, thứ tự rút và các ngưỡng của bản 4039.

## Khắc chế và kháng tháp

Trinh sát và thẻ bọ cho biết nguyên tố phù hợp. Số vàng báo thêm 25% sát thương, số xám báo giảm 25%. Kiến chúa và túi trứng trung tính.

| Bọ | Sợ | Chịu được |
|---|---|---|
| Kiến lính | Đất | Gió |
| Gián chạy | Cây | Nước |
| Bọ hung giáp | Lửa | Cây |
| Đàn muỗi | Sấm | Đất |
| Ong vò vẽ | Gió | Đất |
| Mối phá rào | Nước | Ánh sáng |
| Bọ chữa | Sấm | Nước |
| Bọ rùa vỏ cứng | Ánh sáng | Lửa |
| Dế trũi | Nước | Lửa |
| Tổ trứng | Lửa | Nước |
| Ấu trùng | Độc | Đất |
| Bướm đêm | Gió | Độc |
| Sâu khổng lồ | Độc | Cây |

Sau mỗi chiến thắng, tính tỉ lệ từ tổng sát thương của từng loại tháp trong 5 chiến thắng gần nhất, kể cả khi chơi lại. Khi đủ 5 trận, loại chiếm ít nhất 40% tăng 1 bậc kháng, các loại còn lại giảm 1 bậc về tối thiểu 0. Mỗi bậc giảm 10%, tối đa 30%, nhân sau khắc chế. Mỗi công thức ghép có lịch sử riêng. Xem cảnh báo ở [Trinh sát](../../packages/z_def/test/goldens/linux/scout_elements.png) để đổi chủ lực.

Bài 5 từ Chương 12, 22, 32, 42, 52… có lần lượt 1, 2, 3, 4, 5… chiêu. Seed là số bài toàn chiến dịch. Rút hết bốn trước khi xáo lại. Kiến chúa dùng lần lượt từ lúc xuất hiện, cách nhau 5 giây. Đẻ trứng gọi 10 muỗi. Màng nhầy cả đàn thêm 60 màng nhầy trong 2 ô. Đào xuống lặn 3 giây. Phun nọc làm tháp gần nhất đánh chậm trong 2 giây. Giữ quy luật máu bọ theo chương.

## Ngọc và thông thạo

- Từ Chương 12, lần đầu thắng bài 5 nhận một ngọc và lần đầu đạt 3 sao nhận thêm một ngọc. Có thể nhận cả hai cùng lúc. Mỗi mốc dùng một lần rút riêng theo seed của bài. Bậc 1–5 bắt đầu ở Chương 12, 22, 32, 42, 52.
- [Thẻ Ngọc](../../packages/z_def/test/goldens/linux/gems.png) mở lần lượt ba ô ở Chương 12, 22, 32. Gắn và tháo miễn phí. Trong tab Khu vườn, ghép ba ngọc trống cùng loại, cùng bậc và cùng loài mục tiêu thành một ngọc bậc kế. Bậc dùng số nguyên BigInt, lưu dạng chuỗi, ghép không giới hạn. Chỉ khi chuyển từ BigInt vào bộ mô phỏng mới giới hạn từng phần cộng ở 2⁵⁰ để tránh tràn khi cộng các ô và đặc tính.
- Giữ số gợi ý mỗi bậc. Sát thương +4%, tốc đánh +3%, tầm +0,1 ô đến tổng +1 ô, xuyên 2 giáp, sát thương lan +5%, sát thương lên một loài +8%. Chọn ngọc theo cơ chế tháp, ví dụ Đá lăn có đòn lan, Sương giá chủ yếu làm chậm.
- [Thông thạo](../../packages/z_def/test/goldens/linux/mastery.png) tính sát thương thực gây ra trong trận thắng từ Chương 12. Hai tháp dẫn đầu 5 chiến thắng trước nhận hệ số 1, các tháp khác nhận 1,5 khi đã có đủ lịch sử. Giá buốt ghi phần sát thương tăng thêm cho Sương giá. Sát thương tháp ghép chia đôi điểm cho hai tháp gốc.
- Từ cấp n lên cấp kế cần **2.000 × 1,30ⁿ** sát thương. Giữ điểm dư và lượt chưa dùng. Mỗi lượt chọn một trong tối đa ba đặc tính chưa chọn của chính tháp đó. Sau sáu cấp đặc tính, mỗi cấp thêm 1% sát thương.

## Ghép nguyên tố

Mở [tab Ghép nguyên tố](../../packages/z_def/test/goldens/linux/fusion.png) từ Chương 22. Cả hai tháp phải có đỉnh. Trả 1.500 hạt giống và tự chọn ba ngọc trống, mỗi viên bậc 2 trở lên, có thể khác loại và bậc. Mỗi công thức chỉ cần mở một lần. Chọn tối đa một tháp ghép trong Mang theo, tốn một khe và chỉ đặt một tháp ghép cùng lúc. Vẫn có thể chọn và đặt cả hai tháp gốc. Bài cấm một tháp cũng cấm công thức dùng tháp đó.

| Công thức | Giá nhựa | Tác dụng |
|---|---:|---|
| Lửa + Đất → Dung nham | 110 | Vùng cháy 3 × 3 trong 4 giây, phá 3 giáp |
| Nước + Gió → Bão tuyết | 90 | Chậm vùng 45% trong 3 giây, mạnh với bọ bay |
| Sấm + Nước → Mưa giông | 85 | Đánh 5 × 5, nảy 4 lần, thêm 2 nếu mục tiêu đang dính sương |
| Ánh sáng + Cây → Quang hợp | 125 | Xuyên cột, hạ mỗi bọ hồi 2 máu rào |
| Gió + Lửa → Lốc lửa | 90 | Xoáy dọc cột, đốt 8 máu mỗi giây trong 4 giây |
| Cây + Đất → Rừng đá | 100 | Gai đá trong 4 giây, chậm 50% và gây sát thương |
| Nấm độc + Gió lốc → Khí độc | 85 | Mây trôi dọc cột trong 4 giây, thêm 2 lớp độc mỗi giây |
| Nấm độc + Đầm lầy → Đầm độc | 75 | Bùn kèm 1 lớp độc mỗi giây |
| Gai bắn + Nấm độc → Gai độc | 50 | Bắn nhanh, mỗi gai thêm 1 lớp độc |

Lấy hệ số nguyên tố có lợi hơn. Hệ số sát thương cơ bản ×1,6 so với tháp đỉnh tương ứng cùng giá, trước đặc tính riêng của đòn đánh, số mục tiêu, giáp và khắc chế.

## Bảng bot

### Giai đoạn 11 · 4046

[Đo 245 bài Chương 12–60 có bản đồ](../../packages/z_def/test/phase11_campaign_test.dart) theo cách đo giai đoạn 10, thêm đội cố định có tháp mới: Nấm độc thay Gió lốc (Đá lăn ở chương có bọ bay), Đầm lầy thay hai chỗ Gai bắn cuối. Bot chuẩn không cần luật đặt tháp riêng vì thứ tự ô 2, 6, 3, 5, 1, 7 đã phủ mọi cổng. Số trong bảng là số bài đạt.

| Bản đồ | Chương | Thường thắng đầu | Cố định 3★ đầu | Cố định có tháp mới 3★ đầu | Giỏi 3★ ≤3 lượt |
|---|---:|---:|---:|---:|---:|
| Tường thẳng | 9 | 25/45 | 21 | 20 | 43 |
| Hai cổng | 6 | 21/30 | 18 | 18 | 29 |
| Phễu đá | 8 | 26/40 | 15 | 15 | 37 |
| Ba cổng nhỏ | 6 | 14/30 | 17 | 19 | 30 |
| Hào nước | 8 | 27/40 | 16 | 15 | 40 |
| Đường rẽ | 12 | 43/60 | 33 | 33 | 58 |
| **Tổng** | **49** | **156/245 · 63,7%** | **120/245 · 49,0%** | **120/245 · 49,0%** | **237/245 · 96,7%** |
| Mục tiêu | | 40–70% | ≤60% | ≤60% | ≥90%, mỗi bản đồ ≥85% |

Không bài nào kẹt. Lượt nhiều nhất là 3 với bot thường, đội có tháp mới và bot giỏi. Riêng đội cố định cũ cần 5 lượt ở bài 215, bài chúa trên Đường rẽ. Bot giỏi chưa đạt 3 sao sau ba lượt ở bài 56, 67, 84, 108, 123, 175, 212 và 260. Bảy bài trong số này cũng trượt ở 4043, chỉ bài 123 (Phễu đá) mới. Đối chứng tắt bản đồ vẫn ra 157 / 118 / 238 như 4043.

### Nghiệm thu 4046

- [x] [13 test bản đồ](../../packages/z_def/test/phase11_test.dart): hình học, máu cổng, bọ rẽ, bọ bay, Kiến chúa, Dế trũi, Sâu khổng lồ, tổ trứng, hào, ô giữa bàn, thua một cổng, sao, sửa rào, rút bản đồ, thưởng, bản lưu cũ và phát lại. Test cũ chạy với bản đồ tắt cho số đo không đổi. 228 test và giải đấu đạt.
- [x] Ảnh chuẩn Linux cho năm bản đồ và Trinh sát. Thử lưu máy v5, giữ khóa v4. Không đổi quyền Android hoặc đường gửi dữ liệu.
- [ ] Thử máy Android. Mở bản 4043 đã có bài, kiểm tra bài cũ vẫn Tường thẳng. Tạo chương mới từ Chương 6, xem đá, hào, thanh máu từng cổng và bọ rẽ cột khi chơi ×2.
- [ ] Chờ Owner nghiệm thu. Bản lưu v5 đọc v4, v3, v2. Để quay lại, giữ bản sao 4043 trước khi thử. Khóa v4 trên máy được giữ tới khi xóa tiến trình. Bản 4043 không đọc tiến trình mới v5.

### Giai đoạn 10 · 4043

[Đo 245 bài Chương 12–60](../../packages/z_def/test/phase9b_campaign_test.dart) theo 9b. Ba tiến trình tách từ lần thắng bài 5, tính thưởng, kháng, nâng cấp và lịch sử sau từng lượt. Giữ bot thường xoay bộ và đối chứng Mưa đá + Mọc rễ, lượt đầu k=2, lượt gỡ k=3 của đối chứng. Bot giỏi mới đọc thử thách, dùng thêm tháp, ngọc và ghép mới theo bọ, thời tiết và giới hạn. Số trong bảng là số bài đạt.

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
| Không dùng Mọc rễ | 40 | 34 | 40 |
| Không dùng kỹ năng | 30 | 0 | 30 |
| Không để bọ chạm rào | 27 | 19 | 26 |
| Không Bùng sức | 25 | 7 | 25 |
| Không bán hay dời | 35 | 34 | 34 |
| Đánh vào điểm yếu | 29 | 7 | 24 |
| Hạ chúa trong 60 giây | 7 | 7 | 7 |

Bot giỏi chưa đạt 3 sao sau ba lượt ở bài 56, 67, 84, 108, 175, 212 và 260. Tính mỗi bài một lần khi đã đặt tháp thường trong trận, loại tháp ghép khỏi số đếm. Cả ba công thức mới đều được dùng.

| Tháp | Bài đã đặt / bài sau mở | Tỉ lệ, cần ≥10% |
|---|---:|---:|
| Nấm độc | 95/240 | 39,6% |
| Dây leo | 33/215 | 15,3% |
| Đầm lầy | 67/185 | 36,2% |

| Bọ trong lịch đợt | Bài | Lượt tối đa thường | Cố định | Giỏi |
|---|---:|---:|---:|---:|
| Tổ trứng | 94 | 2 | 2 | 3 |
| Ấu trùng | 94 | 2 | 2 | 3 |
| Bướm đêm | 82 | 2 | 2 | 3 |
| Sâu khổng lồ | 70 | 3 | 2 | 3 |

### Nghiệm thu 4043

- [x] So [máu từng đợt, thời tiết, độc, bọ và phát lại](../../packages/z_def/test/phase10_test.dart) với lịch cũ. Đối chứng giai đoạn 7 và 9 dùng đúng bảy tháp và lịch cũ. Mốc 4041 giữ 159 / 109 / 144 / 237. Giải đấu 37.274 trận vẫn đổi bộ 69/89 bài.
- [x] [Ảnh chuẩn Linux](../../packages/z_def/test/goldens/linux) cho ba tab, ba đòn, bốn bọ, năm kiểu thời tiết và [trinh sát](../../packages/z_def/test/goldens/linux/scout_elements.png). Thử lưu máy, Drive giả và phát lại có ghép cũ, ghép mới. Không đổi quyền Android hoặc đường gửi dữ liệu.
- [ ] Thử máy Android. Mở bản 4042 đã có bài, kiểm tra đợt cũ, sao và Trời đẹp. Tạo chương mới, đối chiếu bốn vị trí hiện thời tiết, bật Giảm rung và nhấp nháy rồi thử lại. Kiểm tra chấm độc, dây trói, đốt sâu và vùng bùn khi chơi ×2. Máy Linux đo bot thiếu Android SDK.
- [ ] Chờ Owner nghiệm thu. Bản lưu v4 đọc v3, v2, v1. Bài cũ giữ lịch, không đổi chiêu Đẻ trứng. Để quay lại, giữ bản sao 4042 trước khi thử và dùng lại mã 4042 với dữ liệu v3. Khóa v3 trên máy được giữ tới khi xóa tiến trình. Bản 4042 không đọc tiến trình mới v4.

### Giai đoạn 9b · 4042

[Đo Chương 12–60](../../packages/z_def/test/phase9b_campaign_test.dart) trên 245 bài. Ba bản sao độc lập từ trận thắng bài 5, mỗi lượt tính thưởng, mua nâng cấp, cập nhật ngọc, thông thạo và kháng theo đúng tiến trình. Cùng seed, số bài từng thử thách có thể khác do chủ lực, tháp bị cấm và tháp ghép đang mở khác nhau.

- Bot thường dùng bộ xoay giai đoạn 9, tính thắng ngay lượt đầu. Nếu thua, dùng lại chuỗi lượt 1, 2, 3 để đi tiếp. Bài 215 cần 5 lượt.
- Đối chứng dùng bộ đồ giai đoạn 7 với Mưa đá và Mọc rễ, gọi đúng `run(k=2, control: true)` của giai đoạn 9 ở **tất cả lượt đầu**, không đọc thử thách. Nếu thua, dùng lượt gỡ `k=3` có sẵn, lặp 2 rồi 3 để mở bài sau. Chỉ tính lượt đầu. Thử riêng `k=2` ở cả các lượt gỡ vẫn chưa vượt bài 159 sau 3.000 lượt, nên bảng dưới chưa xác nhận trường hợp giữ nguyên bộ cả khi thua.
- Bot giỏi bỏ tháp thừa, thay chủ lực, bỏ kỹ năng bị cấm, tránh Bùng sức khi cần, đổi vị trí tháp đúng nguyên tố và tập trung Kiến chúa. Kể cả khi thắng 1 hoặc 2 sao, bot vẫn thử tiếp đến đủ 3 sao hoặc hết 3 lượt. Không cộng kết quả sau lượt thứ ba.

| Thử thách | Số bài cố định / giỏi | Cố định 3 sao lần đầu | Giỏi 3 sao trong 3 lượt |
|---|---:|---:|---:|
| Chỉ mang 3 tháp | 22 / 22 | 5 | 22 |
| Không mang chủ lực | 23 / 24 | 2 | 24 |
| Không dùng Mọc rễ | 44 / 43 | 36 | 43 |
| Không dùng kỹ năng | 28 / 28 | 0 | 28 |
| Không để bọ chạm rào | 33 / 34 | 26 | 34 |
| Không dùng Bùng sức | 26 / 26 | 8 | 26 |
| Không bán hay dời tháp | 31 / 31 | 30 | 31 |
| Đánh vào điểm yếu | 31 / 30 | 8 | 23 |
| Hạ Kiến chúa trong 60 giây | 7 / 7 | 7 | 7 |
| **Tổng** | **245 / 245** | **122 (49,80%)** | **238 (97,14%)** |

Bot thường thắng ngay **157/245 (64,08%)**. Trong cả ba phép đo, luật thắng và chỉ số tháp, bọ giữ nguyên.

**Điều chỉnh duy nhất** · Đánh vào điểm yếu từ 40% xuống 30%. Ở mức 40%, bot giỏi trượt 12/30 bài (40%). Đo lại từ đầu ở 30%, bot trượt 7/30 (23,33%). Các thử thách khác không vượt 25%. Giữ Kiến chúa ở 60 giây.

**Test cũ** · [Đối chứng giai đoạn 9](../../packages/z_def/test/phase9_campaign_test.dart) dùng luật sao 4041 để kiểm lại mốc 159 lần thắng ngay của bot thường, 109 lần 3 sao thường, 144 lần 3 sao giỏi và 237 lần 3 sao có Mọc rễ. Nếu áp luật mới lên cùng phép đo, tiến trình nhận ít hạt giống và ngọc hơn, bot giỏi dùng chung tiến trình trượt bài 215 sau 3 lượt. Bảng 4042 dùng tiến trình độc lập. Giữ nguyên mã bot chuẩn và các ngưỡng cũ.

[Chiến dịch giai đoạn 7](../../packages/z_def/test/phase7_campaign_test.dart) chạy cùng mã test trên `00fcad6` và bản 4042. Thường vẫn thắng ngay 156/245, số bài 3 sao ngay giảm từ 109 xuống 84. Giỏi cùng tiến trình vẫn thắng ngay 241/245, số bài 3 sao ngay giảm từ 235 xuống 139. Luật sao mới làm đổi phần thưởng và thời điểm nâng. Giữ nguyên ngưỡng kiểm tra. Test chuyển bản 4038 ở giai đoạn 6 và 7 kiểm thêm thử thách, đối chiếu nguyên vẹn mọi trường cũ. Ảnh danh sách chương thêm hướng dẫn, ảnh trinh sát thêm mục tiêu, ảnh kết quả thêm ba dòng sao.

### Nghiệm thu 4042

- [x] Linux, Flutter 3.50.4. [Luật, bản lưu giả tạo bằng mã 4041 và phát lại](../../packages/z_def/test/phase9b_test.dart), [giao diện](../../packages/z_def/test/ui_test.dart), [ảnh chuẩn](../../packages/z_def/test/goldens/linux), 449 test ứng dụng gồm lưu máy và Drive giả, hai test Apps Script. Phân tích tĩnh Z def và thư mục lib, test của ứng dụng.
- [ ] Chưa build APK trên máy Linux này vì thiếu Android SDK. Chờ Owner thử trên điện thoại với bản sao 4041 đã giữ. So kỷ lục cũ, mở Chương 4, thử vào trận dù có cảnh báo, kiểm lý do trượt, chơi lại lấy sao mới rồi mở lại khi ngoại tuyến.
- Khi cần quay lại, giữ riêng bản sao trước khi nâng, dùng mã 4041 với số build tương thích. Bản cũ không giữ trường thử thách khi ghi lại. Không gỡ ứng dụng hay đặt lại để thử.

### Giai đoạn 9 · 4041

**Phần A** · Trước khi bắt đầu B, đã đối chiếu [139386f](https://github.com/trungtn87/ai-petserve/commit/139386f3816ed65cd10b7b041f5ece4bb84e2a6a) với c0b66f4 trên cùng Flutter 3.50.1. Bỏ dòng tiến độ của trình chạy test, sắp thứ tự các dòng in, giữ cả dòng lặp. Khớp **518/518** dòng, gồm giải đấu 37.274 trận. SHA-256 cùng bằng `daf223ed00399523fa078069ca2d7b94d3313d7bc61a558b4a07a225f45543d6`.

**Phần B** · [Bot chiến dịch](../../packages/z_def/test/phase9_campaign_test.dart) đi từ bộ thắng bài 5, giữ ngân sách, nâng bằng phần thưởng thật, gắn ngọc bậc cao trước, chọn đặc tính đầu tiên, mở công thức đầu tiên đủ điều kiện. Đo 245 bài từ Chương 12 đến 60. Bot thường xoay bốn tháp và module theo seed, thao tác mỗi 4 giây. Bot giỏi dùng cùng bộ tháp và Mưa đá, Khói xua, chọn module theo tháp, thao tác mỗi giây và dùng Bùng sức. Khi thua, đổi sang đội hình theo trinh sát có Mọc rễ. Chỉ bot thường cập nhật tiến trình chung.

| Phép đo | Kết quả |
|---|---:|
| Bot thường thắng ngay | 159/245 (64,90%) |
| Bot thường 3 sao ngay | 109/245 (44,49%) |
| Bot giỏi thắng ngay | 189/245 (77,14%) |
| Bot giỏi 3 sao ngay, chuẩn Owner chọn | 144/245 (58,78%) |
| Đối chứng cố định có Mọc rễ 3 sao ngay | 237/245 (96,73%) |
| Nhiều lượt nhất để qua một bài, thường / giỏi | 3 / 3 |

Bot thường đổi thứ tự 17 lần do kháng. Trong 4 chiến thắng ngay sau khi đổi, tháp gây nhiều sát thương nhất chuyển từ chủ lực bị kháng sang tháp chưa bị kháng. Bot đặt tháp ghép trong 183 lượt. Rễ trượt đủ mẫu ở Chương 2.

Chỉ chỉnh hệ số tăng ngưỡng thông thạo khi cân bằng. Ở 1,15 bot thường thắng ngay 165 bài và bot giỏi đạt 3 sao ngay 153 bài. Với 1,25 là 160 và 148. Chọn 1,30 cho 159 và 144. Giữ máu bọ, Mọc rễ và ngưỡng sao. Các phép thử lịch sử 4037–4038 dùng luật chiến đấu cũ qua cùng đường phát lại. Bảng dưới dùng luật mới.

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
| Gai bắn | Gai sắc | Sát thương +5% |
| Gai bắn | Lá bật | Tốc đánh +5% |
| Gai bắn | Rễ dài | Tầm +5% |
| Gai bắn | Gai thép | Sát thương lên bọ có giáp +8% |
| Gai bắn | Chồi săn | Sát thương khi bọ còn nửa máu +8% |
| Gai bắn | Gai than | Sát thương lên bọ cháy +10% |
| Đá lăn | Đá nặng | Sát thương +5% |
| Đá lăn | Dốc cao | Tốc đánh +5% |
| Đá lăn | Chấn động | Bán kính lan +8% |
| Đá lăn | Đá tảng | Sát thương lên Kiến chúa +8% |
| Đá lăn | Đá vụn mịn | Sát thương lên muỗi +8% |
| Đá lăn | Nứt băng | Sát thương lên bọ chậm +10% |
| Sương giá | Sương sâu | Sức làm chậm +5% |
| Sương giá | Lạnh dai | Thời gian giữ chậm +10% |
| Sương giá | Băng cứng | Thời gian đóng băng +10% |
| Sương giá | Sương mỏng | Tầm +5% |
| Sương giá | Nứt vỏ | Hiệu lực Giá buốt +8% |
| Sương giá | Băng sớm | Hồi Đóng băng nhanh hơn 5% |
| Gió lốc | Gió giật | Tốc đánh +5% |
| Gió lốc | Đón gió | Tầm +5% |
| Gió lốc | Cắt cánh | Sát thương lên ong +8% |
| Gió lốc | Gió sát đất | Sát thương lên bọ mặt đất +5% |
| Gió lốc | Lốc mở màn | Sát thương lên bọ đầy máu +8% |
| Gió lốc | Gió buốt | Sát thương lên bọ chậm +10% |
| Tia nắng | Nắng trưa | Sát thương +5% |
| Tia nắng | Bình minh | Tốc độ tích nắng +10% |
| Tia nắng | Nắng soi | Sát thương lên bọ có giáp +8% |
| Tia nắng | Nắng xuyên | Sát thương lên màng nhầy +10% |
| Tia nắng | Hoàng hôn | Sát thương khi bọ còn nửa máu +8% |
| Tia nắng | Nắng cháy | Sát thương lên bọ cháy +10% |
| Mây sấm | Mây dày | Sát thương +5% |
| Mây sấm | Sấm dồn | Tốc đánh +5% |
| Mây sấm | Dẫn sét | Hiệu lực Tích sấm +10% |
| Mây sấm | Choáng lâu | Thời gian Sấm rền +10% |
| Mây sấm | Sấm đàn | Sát thương lên muỗi +8% |
| Mây sấm | Tan màng | Sát thương lên màng nhầy +10% |
| Núi lửa | Lõi nóng | Sát thương +5% |
| Núi lửa | Địa chấn | Bán kính lan +8% |
| Núi lửa | Tro dày | Thời gian Tro bụi +10% |
| Núi lửa | Nhắm chúa | Sát thương lên Kiến chúa +8% |
| Núi lửa | Miệng núi | Sát thương lên bọ đầy máu +8% |
| Núi lửa | Nham lạnh | Sát thương lên bọ chậm +10% |

## Bản lưu và nghiệm thu giai đoạn 9 · 4041

Máy dùng `z_def.save.v3` với schema 3. Khi chưa có v3, đọc v2 của 2.1.0 hoặc v1, kiểm tra trước khi ghi và giữ khóa cũ cho tới khi đặt lại. Bản hỏng không bị ghi đè khi mở. Ngọc, ô đang dùng, điểm và đặc tính, công thức, sát thương 5 trận, kháng và cài đặt đi cùng tiến trình. Không cấp lại quà đã qua mốc. Bản ghi trận cũ dùng luật cũ, bản mới đánh dấu luật 9.

Sao lưu Drive giữ kết nối sẵn có, gộp thay đổi trong 5 phút và lưu khi rời game. Giữ 7 ngày và 12 tháng. Khi khôi phục cần xem trước và xác nhận. Bản hiện tại được giữ trong `before-restore.json`. Đặt lại chỉ xóa tiến trình trên thiết bị. Không thêm quyền Android, đích mạng hoặc gửi dữ liệu cho AI.

- [x] Linux, Flutter 3.50.1. Phần A có 137 test Z def đạt. Phần B có 159 test Z def đạt khi gộp các nhóm và loại hai test hiệu ứng chạy lặp. Giải đấu 37.274 trận đổi bộ ở 69/89 bài giới hạn. Bộ test ứng dụng có 448 ca đạt và một ca chụp ảnh tùy chọn đạt khi chạy riêng. Trong đó có 13 ca về lưu máy và Drive giả. Phân tích Flutter đạt ở Z def và thư mục lib, test của ứng dụng. Phân tích toàn kho còn thiếu phụ thuộc đã khóa của Z Mini trên máy chạy.
- [x] Kiểm tra [luật và phát lại](../../packages/z_def/test/phase9_test.dart), [giao diện](../../packages/z_def/test/ui_test.dart), [ảnh chuẩn Linux](../../packages/z_def/test/goldens/linux), [chuyển bản lưu](../../test/z_def_storage_test.dart) và [Drive giả](../../test/z_def_drive_test.dart).
- [ ] Owner thử trên điện thoại. Trước khi nâng, giữ riêng một bản 4040. So sao, tháp, hướng đỉnh và hạt giống sau khi mở. Thử ngoại tuyến, mở Chòi canh, vuốt tab, bật giảm hiệu ứng và xem đường bắn khi đông bọ. Đánh trùm, gắn ngọc, đổi chủ lực, kiểm tra lượt chọn sau khi mở lại. Thử khôi phục bằng dữ liệu thử.
- Khi cần quay lại, dùng mã 4040 trong bản cài tương thích có số build cao hơn và bản sao 4040 đã giữ. Tiến trình mới ở v3 không đồng bộ ngược vào v2. Không gỡ ứng dụng hoặc đặt lại để thử.

**Hoãn** âm thanh, Gemini, nguyên tố thứ chín và chế độ mới.
