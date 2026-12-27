# Câu lệnh cho Codex · Z def "Sinh tồn mới", PR b: bản đồ khu, xếp hạng, khu trùm

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Main hiện là `050309f` (2.29.0+4070), đã có PR a (#122). Đọc `AGENTS.md`, `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md` trước.

Owner duyệt cả thiết kế lúc 09:36 ngày 26/12/2026: "Duyệt, thay hẳn", và bảo giao tiếp phần này lúc 11:59 ngày 27/12/2026. Làm một PR nháp vào main. Tách nhánh mới từ `docs/z-def-sinh-ton-moi-b`, tức là main `050309f` cộng thêm tệp này và hình mẫu. Main có gì mới thì cập nhật vào nhánh trước khi mở PR. **Không merge cho tới khi Owner chơi thử rồi nói merge**, vì PR này gỡ hẳn Sinh tồn cũ.

Tệp này đủ để làm, thay cho phần PR b của câu lệnh trước. Hình mẫu của màn bản đồ và bảng xếp hạng nằm cùng thư mục: `docs/owner/z-def-sinh-ton-moi/mau-1-ban-do-va-xep-hang.jpg`.

**Mục tiêu:** mở Sinh tồn là thấy bản đồ. Chọn khu, xem trước đường và súng, đánh đủ điểm thì mở khu bên cạnh. Mỗi khu có bảng xếp hạng riêng.

**Làm thành ba commit, commit sau chỉ bắt đầu khi commit trước đã xanh:**

1. Luật: khu trùm, vùng 2 trở đi, mốc theo vùng, bảng đo.
2. Bản lưu, thưởng, bản đồ, xếp hạng, ván dở.
3. Chuyển người chơi cũ sang và gỡ Sinh tồn cũ.

**Không làm:** âm thanh, hướng dẫn người mới, quái theo khu của bản 1A trong chế độ này (`herdShare` vẫn 0), tranh mới, đổi luật ghép, đổi tháp, đổi chiến dịch.

---

# Commit 1 · Khu trùm và các vùng sau

## 1. Vùng

`v` là số vùng, đếm từ 1. Khu thường và mọi công thức của PR a giữ nguyên.

| Vùng | Có thêm |
|---|---|
| 2 trở đi | Thời tiết: một nửa số khu trời đẹp, nửa còn lại chia đều cho mưa, nắng gắt, gió mạnh, sương mù |
| 3 tới 5 | 1 đột biến |
| 5 trở đi | Mỗi loài quái ra sớm hơn 2 đợt (PR a đã có) |
| 6 trở đi | 2 đột biến |

- Thời tiết và đột biến rút từ luồng `SeededRng` riêng, không làm lệch bản đồ, túi súng, quái của khu.
- Có đột biến Màng nhầy thì không cho ra `shielder`, như `SiegeRun.spawns` đang làm.
- Máu quái **không** tăng theo vùng. Độ khó tăng bằng mức qua khu.

**Mức qua khu:** 65% mốc Bạc ở vùng 1, mỗi vùng thêm 3 điểm phần trăm, tối đa 75%. Khu trùm luôn 55%. Vàng 120%.

## 2. Khu trùm

- Bàn rộng: một trong 6 `MapLayout`, chọn theo hạt giống.
- Phát sẵn **6 súng** thay cho 4. Sau đó như khu thường.
- Máu quái **không** nhân hệ số 1,6 của bản đồ đường.
- Trùm ra ở đợt 6, 12, 18 và cứ thế. Đợt đó `bossHp: 50` và ngân sách quái còn một nửa.
- Loại trùm là `BossKind.at(v)`: vùng 1 Mắt chúa, vùng 2 Khổng lồ độc, vùng 3 Chó ba đầu, vùng 4 và 5 Nữ chúa. Đổi khu cũng không đổi loại trùm.
- Hạ trùm 1.200 điểm, `AreaScore.kill` đã có.
- **Không gộp** khi trong các đợt đó có đợt trùm. Nút Gộp chỉ cho chọn số đợt hợp lệ.
- Giữ màn ra mắt trùm hiện có (`BossIntro`). Trong lúc ra mắt, trận đứng yên.
- Thử thật luật 180 và 300 giây ở đợt trùm. In số lượt trùm chạm mốc 180 giây. Quá 5% thì ghi rõ trong PR.

## 3. Chỗ phải mở rộng trong code PR a

- `Area.map` đang luôn là `LaneMap`. Khu trùm cần `MapLayout`, nên `health`, `_turn`, `AreaGame.coverage` và `AreaBot` phải chạy được cả hai loại.
- `AreaBot._range` và `_value` đang đếm theo `map.lanes`. Trên bàn rộng thì coi mỗi cột là một đường, bỏ ô đá.
- `Game._area` đang ghi cứng `mutations = const []`, và `Area._turn` chưa truyền thời tiết hay trùm.
- `rateArea` đang bỏ qua `region`. Mốc, đột biến, thời tiết phải theo đúng vùng, và khu trùm dùng 55%.
- Số súng đầu ván đang ghi cứng 4.
- **Bẫy:** `level: 60` quyết định luật và cả hình nền. Muốn đổi hình nền theo vùng thì truyền khu hình riêng, **đừng đổi `level`**, vì đổi là lệch luồng ngẫu nhiên và lệch luật.
- `BoardPainter` đang giấu nhãn thời tiết với `AreaGame`. Vùng 2 trở đi phải hiện lại.

---

# Commit 2 · Bản đồ, xếp hạng, bản lưu, thưởng

## 4. Bản đồ các khu

- Dải lục giác rộng 3 ô, chỉ vuốt dọc, đi từ dưới lên. Mỗi vùng có 4 hàng gồm 2, 3, 2, 3 khu, rồi một khu trùm rộng cả dải. Không có vùng cuối.
- **Giáp nhau:** hai khu cạnh nhau cùng hàng; và ở hai hàng liền nhau, khu thứ `i` của hàng 2 khu giáp khu `i` và `i + 1` của hàng 3 khu. Đếm từ 0.
- **Mở khu:** đầu vùng mở sẵn 2 khu hàng một. Qua một khu thì mở mọi khu giáp nó. Qua bất kỳ khu nào ở hàng bốn thì mở khu trùm. Qua khu trùm thì mở vùng sau.
- Khu của vùng cũ vẫn đánh được để lấy hạng.
- Số khu đếm liên tục từ dưới lên, trái sang phải, khu trùm cũng có số. Số trong hình chỉ để minh họa.
- **Trên ô đã mở:** hình đường đi, quái chính, huy chương và điểm cao nhất. Chưa qua thì ghi điểm cần để qua. Khu chưa mở là dấu hỏi.
- **Chạm ô:** bảng dưới hiện tên kiểu đường, quái chính, thời tiết, đột biến, 5 súng, ba mốc, nút **Vào khu** và **Đổi khu**.
- **Đổi khu:** bốc bản đồ, súng, quái và mốc mới. Miễn phí, không giới hạn. Khu đã qua thì không đổi được. Khu có ván đang dở thì phải chốt ván trước.
- Mở màn thì cuộn sẵn tới khu mới mở gần nhất. Khu đang có ván dở có nút **Chơi tiếp** ở ngay dưới.
- Hình nền theo 5 khu sẵn có rồi quay vòng theo vùng. Chỉ tải tranh đang cần.

**Khi nào máy tính mốc:** một khu chỉ được tạo khi vừa mở, vì sức quái chốt lúc đó. Tính trước các khu giáp khu đang đánh ngay khi vào khu, nhưng nếu lúc mở thật mà cấp tháp đã đổi thì tính lại. Chưa xong thì ô ghi "Máy đang đánh thử" và chưa vào được. Lỗi thì có nút Thử lại. Mỗi lúc chỉ một khu, khu người chơi đang chờ được tính trước.

## 5. Xếp hạng

- Mỗi khu giữ 5 ván điểm cao nhất kèm ngày. Bằng điểm thì ván cũ đứng trên.
- Bảng trộn với bốn dòng máy: Mốc Vàng, Máy tính kỹ (mốc Bạc), Mốc qua khu, Máy xếp cho có. Tất cả xếp theo điểm từ cao xuống. Ván vừa đánh sáng lên. Vừa đánh mà không vào 5 ván tốt nhất thì vẫn hiện một dòng riêng "Ván này".
- Bảng có ở màn kết quả và khi chạm **Xếp hạng** trên bản đồ.
- **Huy chương:** Đồng là qua khu, Bạc, Vàng.
- Màn kết quả giữ phần "Điểm từ đâu", thêm "Mở thêm N khu" kèm kiểu đường và quái chính. Nút: Đánh lại cùng súng, Về bản đồ.
- Khu được tính là đã qua ngay lúc đủ điểm giữa ván, không chờ ván kết thúc. Khu bên cạnh mở luôn.

## 6. Bản lưu

Giữ schema 10 và khóa `z_def.save.v10`. Thêm một khóa cấp cao nhất **không bắt buộc**, tên `areas`. Thiếu thì coi như chưa chơi.

**Mỗi khu đã mở:** vị trí, hạt giống, 5 loại súng, sức quái đã chốt, điểm máy tính kỹ, điểm máy xếp cho có, 5 ván tốt nhất, đã qua chưa, số luật. Bản đồ, quái, thứ tự phát tính lại từ hạt giống.

- Lưu 5 loại súng và sức quái là bắt buộc: người chơi mở thêm tháp hay nâng cấp thì khu cũ vẫn phải y nguyên.
- **Số luật:** ghi 1. Bản sau đổi công thức thì khu cũ vẫn chơi theo số cũ, để bảng xếp hạng còn đúng.

**Một ván đang dở:**

- Khu nào, đợt mấy, đã phát bao nhiêu súng, lượt nâng còn lại, ba phần điểm (trên vạch, dưới vạch, giữ tường), thời gian đã đánh.
- **Máu từng cổng**, không chỉ tổng máu tường.
- Súng trên sân: ô, loại, cấp, module, loại đã ghép vào.
- **Súng trong khay cũng lưu đủ cấp, module, loại đã ghép vào**, vì đổi chỗ có thể đưa súng cấp 3 hay súng đã ghép về khay.
- Điểm đang là số lẻ. Lưu sao cho mở lại rồi đánh hết ván ra đúng tổng điểm như khi không thoát.
- Tháp ghép hiếm dựng lại theo công thức đã học lúc ghép, không theo lúc mở lại. Học thêm công thức giữa chừng không được biến súng ghép thường thành ghép hiếm.

**Khi nào lưu:** đầu mỗi đợt, khi bấm Đánh, và khi ứng dụng chuyển xuống nền lúc đang xếp. Bấm Đánh thì lưu cả số đợt gộp. Thoát giữa lúc đánh rồi mở lại thì đánh lại lượt đó từ đầu với đúng cách xếp đã bấm, không được xếp lại.

- Vỡ tường hoặc chốt ván thì xóa ván dở và ghi điểm, thưởng trong **cùng một lần ghi**.
- Nút quay lại nay không hỏi "Bỏ ván này?" nữa: ván đã lưu, về bản đồ luôn.
- Vào khu khác khi có ván dở: hỏi một lần, "Chốt ván ở khu 5 với 4.331 điểm?".
- Không đưa ngăn `areas` vào bản chép mà `Game` và máy đánh thử dùng (`includeLevels: false`).
- **Đọc phải kiểm tra:** loại súng có thật, cấp 1 tới 3, chỉ súng cấp 3 mới có module hay súng ghép, ô không trùng và có trong bản đồ, khay không quá số được phép (lúc xếp có thể hơn 3 súng: khu thường phát sẵn 4, khu trùm 6; chỉ lúc bấm Đánh mới phải còn tối đa 3), điểm, lượt nâng, máu cổng không âm và không quá mức tối đa. Ván dở hỏng thì bỏ ván dở. Một khu hỏng thì bỏ khu đó. Không bao giờ làm hỏng cả tiến trình.
- Nhớ tốc độ ×1, ×2, ×3 lần trước cho chế độ này. PR a mới nhớ trong một lần mở ứng dụng.
- Sao lưu Drive tự có phần này. Bản sao cũ vẫn mở được.

## 7. Thưởng

- 3 lượt thưởng đầy mỗi ngày như cũ, dùng chung bộ đếm của `Siege`. Hết lượt thì một phần ba.
- Mỗi đợt đã qua 15 linh kiện. Qua khu lần đầu thêm 60, và phần 60 này luôn nhận đủ.
- Chưa qua đợt nào thì không thưởng, không mất lượt.
- Qua mỗi khu trùm lần đầu được 1 lõi của trùm đó. Lõi suy ra từ các khu trùm đã qua, như cách `coresEarned` đang làm, không ghi thêm số đếm riêng.
- Đo linh kiện mỗi phút so với Sinh tồn cũ và một trận chiến dịch, in vào PR. Lệch quá 30% so với Sinh tồn cũ thì báo, đừng tự chỉnh.

---

# Commit 3 · Chuyển sang và gỡ phần cũ

## 8. Giữ gì cho người chơi cũ

| Phần cũ | Xử lý |
|---|---|
| `siege.best` | Giữ, từ nay không đổi. Bản đồ hiện một dòng "Kỷ lục kiểu cũ: N đợt" khi lớn hơn 0 |
| Lõi | `coresEarned` vẫn tính mốc theo `siege.best` cũ, cộng thêm khu trùm đã qua. Lõi đã tiêu hay đang lắp không đổi |
| Ván cũ đang dở | Lần đầu vào Sinh tồn mới thì chốt và trả thưởng đúng như nút "Chốt ván", báo một dòng. Đúng một lần, kể cả khi tắt ứng dụng giữa chừng |
| Lượt thưởng trong ngày | Dùng tiếp, không cho thêm lượt vì đổi chế độ |
| Huy hiệu Trụ vững | Tính theo số khu đã qua: 5, 20, 50. Bậc đã đạt theo đợt cũ (10, 20, 30) không mất |
| Việc "Qua 10 đợt" | Giữ. Đợt gộp tính đủ từng đợt |
| Việc "Hạ 120 quái" | Thành 400 |
| Việc "Hạ 1 trùm" | Thành "Phá kỷ lục một khu". Ván đầu ở khu mới có điểm cũng tính. Giữ tên `slay` trong bản lưu |
| Số lần hạ trùm (`felled`) | Vẫn ghi khi hạ trùm |
| Cửa Sinh tồn ở căn cứ | "Đang chơi dở", hoặc "Vùng 2 · Đã qua 14 khu", hoặc "Đi mở từng khu" khi chưa chơi |

## 9. Gỡ và giữ

**Gỡ:** nút tạm "Đánh thử khu mới", 22 thẻ, 4 bộ thẻ, ngã rẽ, đường hiểm, vào thẳng đợt, nút máy chỉ huy trong Sinh tồn, `SiegeGame`, `SiegeScenario`, `siege_screen.dart`, `siege_play.dart` và phần vẽ riêng cho `SiegeGame` trong `board_effects.dart`.

**Không được gỡ:** `SiegeCommander` và `SiegeRun.team`. "Máy đánh giúp" (`deputy.dart`) đang dùng cả hai. Chuyển sang tệp có tên hợp hơn, không đổi hành vi. `SiegeRun._cost` đang được khu dùng, chuyển theo. Giữ phần đọc ván cũ vừa đủ để chốt và trả thưởng.

**Test cũ:**

- `phase15b` và `phase19b`: test về thẻ, bộ thẻ, ngã rẽ, vào thẳng thì gỡ cùng tính năng. Test về thưởng theo ngày, lõi từ mốc cũ, `SiegeRun.team`, ván hỏng thì giữ hoặc chuyển.
- `phase16`, `phase17`, `phase17b`, `phase20b`, `battle_modules`, `herds`, `ui`: đang mượn ván Sinh tồn để thử trùm, tháp, lõi, module. Chuyển sang trận khu hoặc `Game` thường, giữ nguyên điều đang kiểm tra.
- Liệt kê trong PR từng test đã gỡ và lý do.

---

# Đo

Số của bản thử trước khi viết code, luật ghép viết gọn, 30 khu trùm mỗi mức, mốc 55%. Chỉ để so:

| Khu trùm, qua ngay lần đầu | Chương 3 | Chương 10 | Chương 45 |
|---|---:|---:|---:|
| Đặt bừa | 3% | 17% | 27% |
| Hay sai | 50% | 67% | 70% |
| Tính kỹ | 83% | 83% | 83% |

**Phải đạt, ít nhất 60 khu mỗi mức đội:**

- Khu trùm: đặt bừa không quá 30%, tính kỹ ít nhất 75%.
- Khu thường vùng 3 và vùng 6: hay sai sau 3 lần ít nhất 70%, đặt bừa không quá 30%.
- Không ghép thì mất ít nhất 5% điểm, sai chỗ thì mất ít nhất 20%, ở vùng 3, vùng 6 và khu trùm.
- Ván giữa bảng 3 tới 5 phút ở ×2.
- Không khu nào hiện ra mà máy trụ dưới 8 đợt, trừ khi đã bốc đủ 8 lần. In số khu rơi vào trường hợp này.
- **Bảng vùng 1 của PR a phải ra đúng từng số cũ** (`dart tool/area_balance.dart 1 60`, rồi 2 và 3). Khác thì có chỗ mở rộng đã làm lệch luật.

**Được chỉnh trong ±30%, ghi lại từng số:** mức qua khu của vùng 2 trở đi và khu trùm, `bossHp`, ngân sách đợt trùm, số súng đầu khu trùm, linh kiện mỗi đợt. Không chỉnh số của vùng 1, luật ghép, tháp, máu gốc. Cần hơn thế thì dừng và báo trong PR.

# Test

- Khu giáp nhau, mở khu, qua khu trùm, sang vùng, đổi khu, khu đã qua không đổi được. Đi thẳng mỗi vùng 4 khu rồi khu trùm thì sang được vùng sau.
- Cùng hạt giống, vùng, túi súng, sức quái ra cùng khu và cùng mốc, qua isolate cũng vậy. Thêm tháp mới hay nâng tháp không đổi khu đã lưu.
- Khu trùm: 6 súng, trùm đúng loại và đúng đợt, không gộp qua đợt trùm, điểm trùm.
- Vùng 2, 3, 6: tỷ lệ thời tiết, số đột biến, Màng nhầy không đi cùng `shielder`.
- **Ván dở:** lưu rồi mở lại ở đầu đợt, lúc đang đánh, sau khi gộp, sau khi ghép, khi khay có súng cấp 3 và súng đã ghép, khi một cổng đã mất máu. Đánh tiếp phải ra đúng tổng điểm như không thoát.
- Người chơi chỉ có 3, 4 hay 5 tháp vẫn mở được khu trùm và vùng 2, không treo khi tính mốc.
- Tắt ứng dụng ngay lúc vỡ tường: chỉ được thưởng một lần.
- Bản hỏng từng phần. Bản sao Drive cũ. Bản lưu 2.29.0 thật có ván Sinh tồn cũ đang dở, lõi từ mốc cũ, huy hiệu, lượt trong ngày: đủ linh kiện, lõi, huy hiệu.
- "Máy đánh giúp" ra cùng kết quả như trước khi gỡ phần cũ: chụp kết quả ít nhất 20 bài trước khi gỡ rồi so.
- Cỡ bản lưu sau 100 khu, tăng không quá 30 KB.
- Việc hôm nay, huy hiệu, cửa ở căn cứ.
- Ảnh chuẩn 360 × 640 và 390 × 844, chữ 1,3: bản đồ đầu vùng, giữa vùng, bảng xem trước khu, khu trùm, bảng xếp hạng, kết quả có mở khu, ván dở. Nút cao ít nhất 44 điểm.
- Vuốt bản đồ có 5 vùng: không dựng lại khu ngoài màn hình.

# Quy tắc

- PR nháp. Không push thẳng vào main, không tự merge.
- Phiên bản: 2.30.0+4071. PR #120 về sức khỏe cũng đang cần số mới, nên xem lại main trước khi mở PR và lấy số kế tiếp chưa ai dùng.
- Không thêm quyền Android, gọi mạng, thư viện, âm thanh. Không sửa Gradle.
- Chữ trong game là tiếng Việt, câu ngắn. Tên game giữ "Z def", tên chế độ giữ "Sinh tồn".
- Không đưa thông tin riêng của Owner vào Git, PR hay tài liệu.
- Cập nhật `docs/owner/Z-DEF.md`, `docs/owner/DECISIONS.md`, `docs/ROADMAP.md`. Ghi cách quay lại bản trước và điều gì sẽ mất khi quay lại.
- Owner có thể gửi thêm ý kiến sau khi chơi thử 2.29.0. Nhận thì sửa trong cùng PR này.
- Trước khi báo xong: phân tích sạch, mọi test xanh, Android check xanh. Lỗi tải Maven 429 thì chạy lại việc hỏng, không sửa Gradle.
- Báo lại: số PR, nhánh, commit, phiên bản, các bảng đo, số đã chỉnh, test đã gỡ, kết quả test, cỡ bản lưu, cách thử trên điện thoại, và điều gì chưa đạt. Phần chưa thử trên máy thật thì ghi là chưa thử.
