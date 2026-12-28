# Phần 2 · Đếm ngược nhiều lượt, có quãng nghỉ

**Owner nêu (28/12):** "Z chưa cho đếm ngược lặp lại đúng ko? Ví dụ mình giao việc hẹn 20p lặp lại 6 lần liên tục" và "Hoặc giao đếm ngược 5p nghỉ 30s rồi lại đếm ngược 5p. Làm 3 lượt".

**Hiện nay:** `Countdown` chỉ chạy một lần. Câu có số lần hoặc quãng nghỉ bị `OfflineCommands._seconds` coi là thời lượng không hợp lệ nên Z hỏi lại thời lượng.

**Mục tiêu:** đặt một lần, các lượt tự chạy nối nhau, có hoặc không có quãng nghỉ. Hết mỗi đoạn có chuông, không chờ người bấm. Hình mẫu: `mau-lap-lai.png`.

## 1. Luật

Một chuỗi gồm các đoạn: lượt, nghỉ, lượt, nghỉ, … lượt. **Không nghỉ sau lượt cuối.** Nghỉ bằng 0 thì các lượt nối liền.

- "Lặp lại 6 lần" và "làm 6 lượt" đều là **tổng cộng 6 lượt**: 20 phút × 6 = 2 giờ. 5 phút, nghỉ 30 giây, 3 lượt là 5 + 0:30 + 5 + 0:30 + 5 = 16 phút.
- Số lượt từ 1 đến 99, mặc định 1. Bằng 1 thì không có nghỉ và mọi thứ y như phần 1.
- Từ 2 lượt: mỗi lượt ít nhất 10 giây, nghỉ bằng 0 hoặc từ 5 giây đến 1 giờ. Tổng thời lượng không vượt giới hạn hiện có của `start()`.
- **Mốc tính từ lúc bắt đầu,** không cộng dồn độ trễ. Báo trễ vài giây ở một mốc không làm các mốc sau trễ theo.

**Chuông:**

| Mốc | Chuông | Tự tắt |
|---|---|---|
| Hết lượt giữa | Reo và rung như phần 1 | Sau 1 phút hoặc nửa đoạn kế tiếp, lấy số nhỏ hơn |
| Hết nghỉ, vào lượt mới | Reo ngắn, rung hai nhịp | Sau 3 giây |
| Hết lượt cuối | Đúng như phần 1 | Sau 5 phút |

- Đoạn sau vẫn đếm trong lúc reo. Chuông của mốc trước chưa tắt mà tới mốc sau thì thay bằng chuông của mốc sau.
- **Dừng chuông** ở giữa chuỗi chỉ tắt tiếng, chuỗi vẫn chạy. **Hủy** thì bỏ hết phần còn lại và tắt chuông.
- **Tạm dừng** đứng cả chuỗi, cả khi đang nghỉ. Chạy tiếp thì các mốc sau dời theo đúng khoảng đã dừng. Tạm dừng lúc đang reo thì tắt luôn chuông.
- **+1 phút** cộng vào đoạn đang chạy, kể cả đoạn nghỉ. Các mốc sau dời theo, độ dài các đoạn sau không đổi.
- Hẹn mỗi lần một mốc gần nhất. Đến mốc thì chuyển đoạn, hẹn mốc kế, rồi mới reo.
- Báo trễ hoặc khởi động lại máy mà đã qua nhiều mốc: nhảy thẳng tới đoạn đúng theo giờ, báo một lần cho mốc mới nhất, không reo dồn. Đã qua hết thì xử lý như hết giờ lúc máy tắt ở phần 1.
- **Cách hẹn:** Android giới hạn số lần `setExactAndAllowWhileIdle` khi máy ngủ sâu, nên chuỗi có đoạn nào ngắn hơn 10 phút thì dùng `setAlarmClock` cho mọi mốc, và hẹn lại khi đổi giờ. Chuỗi khác và bộ đếm một lượt giữ cách hẹn hiện nay.

## 2. Dữ liệu

- Kho `countdown` thêm số lượt, độ dài một lượt, độ dài nghỉ, vị trí đoạn hiện tại và cờ đang reo giữa chuỗi. Bản ghi không có các trường này là 1 lượt.
- Đang reo giữa chuỗi thì `state` vẫn là `running`, kèm `chiming: true`. `ringing` chỉ dùng cho lượt cuối.
- `getCountdown` thêm `round`, `rounds`, `roundSeconds`, `restSeconds`, `phase` (`work` hoặc `rest`), `chiming`, `allEndsAt`. `seconds`, `remainingMillis`, `endsAt` là của đoạn đang chạy. Lúc nghỉ, `round` là lượt vừa xong.
- `startCountdown` nhận thêm `rounds` và `restSeconds`. Thêm `silenceCountdown` để chỉ tắt tiếng. `cancelCountdown` hủy cả chuỗi.

## 3. Giao diện

- **Đặt giờ:** hai hàng mới có nút − và +, giữ nút thì tăng nhanh. "Số lượt" từ 1. "Nghỉ giữa lượt" chỉ hiện khi từ 2 lượt, các mức Không, 10, 15, 20, 30, 45 giây, 1, 2, 3, 5, 10 phút; chạm vào số thì nhập mức khác. Bên dưới ghi "3 lượt × 5 phút, nghỉ 30 giây" và "Tổng 16 phút, xong hết lúc 11:26".
- **Đang chạy:** thêm "Lượt 2/3", dải vạch cho từng lượt (từ 13 lượt trở lên thì dùng một thanh liền) và "Xong hết lúc 11:26". Nút Hủy đổi thành **Hủy hết**.
- **Đang nghỉ:** chữ "Nghỉ" và vòng tròn màu xanh `#5BC8AF`, dòng "Sắp vào lượt 2/3".
- **Thông báo lúc đang đếm:** "Lượt 2/3 · 5 phút" hoặc "Nghỉ · sắp vào lượt 2/3", dòng dưới "Xong hết lúc 11:26".
- **Màn reo khi hết lượt giữa:** "Hết lượt 1/3", dòng dưới là "Nghỉ, còn 00:27" hoặc "Lượt 2 đang chạy, còn 19:48", nút **DỪNG CHUÔNG** và **Hủy các lượt còn lại**. Không có Thêm 1 phút. Có quãng nghỉ thì màn ở lại đếm nốt quãng nghỉ, hiện "Vào lượt 2/3" rồi tự đóng. Không nghỉ thì tự đóng khi hết tiếng.
- **Thông báo khi reo giữa chuỗi:** "Hết lượt 1/3" hoặc "Vào lượt 2/3", nút **Dừng chuông** và **Hủy hết**. Hết tiếng thì thông báo đang đếm trở lại, không để lại thông báo cũ của từng lượt.
- **Lượt cuối:** "Xong cả 3 lượt", nút như phần 1. Thêm 1 phút ở đây tạo bộ đếm mới 1 lượt.
- **Thẻ chat:** thêm "Lượt 2/3" hoặc "Nghỉ".

## 4. Trong chat

Nhận trên máy, không cần mạng, trong `OfflineCommands`:

| Câu | Hiểu là |
|---|---|
| "đếm ngược 20 phút lặp lại 6 lần" | 6 lượt × 20 phút, không nghỉ |
| "hẹn 20p lặp lại 6 lần liên tục", "hẹn giờ 20p lặp 6 lần" | 6 lượt × 20 phút, không nghỉ |
| "đếm ngược 25 phút x4", "đếm ngược 25 phút 4 lượt" | 4 lượt × 25 phút, không nghỉ |
| "đếm ngược 5p nghỉ 30s làm 3 lượt" | 3 lượt × 5 phút, nghỉ 30 giây |
| "đếm ngược 5p nghỉ 30s rồi lại đếm ngược 5p. Làm 3 lượt" | Như trên |
| "đếm ngược 5 phút, nghỉ 30 giây, lặp lại 3 lần" | Như trên |
| "đếm ngược 20 phút lặp lại", "đếm ngược 5p nghỉ 30s" | Hỏi lại số lượt |
| "đếm ngược 5p nghỉ 30s rồi đếm ngược 10p, làm 3 lượt" | Hỏi lại, vì hai lượt dài khác nhau |
| "lặp lại 0 lần", "lặp lại 200 lần" | Hỏi lại số lượt, từ 1 đến 99 |

- Câu có dấu phẩy, dấu chấm hoặc chữ "rồi" như trên **không được** bị `Planner` tách thành nhiều việc. Nhận cả câu trước khi tách. "Mở nhạc rồi đếm ngược 5 phút" vẫn là hai việc như nay.
- Số lượt nhận chữ số và chữ ("ba lượt"), có dấu và không dấu, các chữ "lần", "lượt", "vòng", "hiệp", "set".
- "Hẹn 20p…" không có chữ "giờ" chỉ được nhận khi cả câu là thời lượng cộng số lượt hoặc nghỉ. "Hẹn 3 giờ chiều gặp Lan" không được thành bộ đếm.
- `manage_countdown` thêm `rounds` và `rest_seconds`, mô tả rõ `rounds` là tổng số lượt.
- Z trả lời đủ để thấy ngay nếu hiểu sai: "Đã bắt đầu 3 lượt, mỗi lượt 5 phút, nghỉ 30 giây giữa lượt. Xong hết lúc 11:26."
- "Còn bao lâu": "Lượt 2/3 còn 3 phút 10 giây. Xong hết lúc 11:26." hoặc "Đang nghỉ, còn 12 giây là vào lượt 2/3."
- "Tắt chuông đếm ngược" ở giữa chuỗi chỉ tắt tiếng. "Hủy đếm ngược", "dừng đếm ngược", "tắt đếm ngược" hủy cả chuỗi, trả lời "Đã hủy bộ đếm khi đang ở lượt 2/3."

## 5. Test

**JVM:** 6 × 20 phút và 3 × 5 phút nghỉ 30 giây đúng từng mốc dù mỗi lần báo trễ 3 giây; không nghỉ sau lượt cuối; luôn chỉ có một mốc đang hẹn; thời gian reo của ba loại mốc, kể cả nghỉ 5 giây; dừng chuông không đụng chuỗi; hủy giữa lúc reo và giữa lúc nghỉ; tạm dừng, chạy tiếp, thêm phút ở cả lượt và nghỉ dời đúng các mốc sau; trễ qua ba mốc chỉ reo một lần và nhảy đúng đoạn; khởi động lại giữa lượt và giữa nghỉ; đổi giờ máy khi dùng `setAlarmClock`; báo thức thật chen vào giữa chuỗi thì tắt chuông nhưng chuỗi vẫn chạy; bản ghi cũ là 1 lượt.

**Flutter:** bảng câu ở mục 4 cộng các câu không được nhận nhầm; các màn đặt, đang chạy, đang nghỉ; ảnh chuẩn cho ba màn đó.
