# Câu lệnh cho Codex · Chuông và màn hình cho đếm ngược, nhiều lượt, nhắc việc

Repo `trungtn87/ai-petserve`. Viết trên main mới nhất (lúc soạn là `55b4e71`, 2.38.0+4079). Đọc `AGENTS.md`, `docs/z_alarm.md`, `docs/owner/VALIDATION.md` trước.

Có ba phần, làm theo thứ tự, chung một PR nháp:

| Phần | Tệp | Hình mẫu |
|---|---|---|
| 1. Đếm ngược có màn hình và chuông | tệp này | `mau-dem-nguoc.png` |
| 2. Đếm ngược nhiều lượt, có quãng nghỉ | `lap-lai.md` | `mau-lap-lai.png` |
| 3. Nhắc việc reo chuông, bật riêng từng việc | `nhac-viec.md` | `mau-nhac-viec.png` |

Đọc hết cả ba tệp rồi mới viết, vì phần 2 và 3 dùng chung bộ đếm, dịch vụ reo và màn reo của phần 1. Phần 2 và 3 nói khác tệp này thì theo phần 2 và 3.

**Owner báo (28/12):** "Đếm ngược của z ko có giao diện, hết thời gian chỉ có thông báo mà ko có chuông". Sau đó hỏi thêm về chuông cho nhắc việc, chọn "Bật riêng từng việc", và nêu hai ví dụ: "hẹn 20p lặp lại 6 lần liên tục", "đếm ngược 5p nghỉ 30s rồi lại đếm ngược 5p. Làm 3 lượt".

**Vì sao:** `Countdown.finish()` chỉ đăng một thông báo với âm thông báo mặc định, phát nhiều nhất một lần rồi thôi. Không có dịch vụ reo, không có thông báo lúc đang đếm, không có màn hình. Đặt, hỏi và hủy chỉ có trong chat.

**Mục tiêu:** đặt và xem đếm ngược trên một màn riêng. Hết giờ thì chuông reo lặp và rung tới khi bấm Dừng, kể cả khi khóa máy hoặc đã vuốt tắt app.

**Giữ nguyên:** báo thức thật và nhiệm vụ của nó, mỗi lần một bộ đếm, câu lệnh chat đang có, `applicationId`, chữ ký, cơ chế hẹn `setExactAndAllowWhileIdle` + `ELAPSED_REALTIME_WAKEUP`.

**Không làm:** nhiều bộ đếm chạy song song, đặt tên bộ đếm, chọn nhạc chuông, ô mới ở Trang chủ, nút mới trong menu giữ Z, lệnh chat để tạm dừng hay thêm phút, quyền Android mới, thư viện mới.

Mỗi phần hai commit: Android kèm test JVM, rồi Flutter kèm test Flutter. Phiên bản: tăng minor và lấy số kế tiếp còn trống sau khi xem main và các PR đang mở. Không tự merge.

## 1. Trạng thái bộ đếm

Dùng tiếp `Countdown.kt` và kho `countdown` trong vùng device-protected. Có ba trạng thái: `running`, `paused`, `ringing`. Không có `id` là không có bộ đếm.

- Lưu thêm tổng thời lượng, phần còn lại lúc tạm dừng, giờ kết thúc và hạn reo. Bản ghi cũ chỉ có `id`, `boot`, `elapsed`, `wall`: hiểu là `running`, tổng lấy bằng phần còn lại lúc đọc lần đầu.
- `getCountdown` trả `id`, `state`, `seconds` (như nay, làm tròn lên), `remainingMillis`, `totalSeconds`, `endsAt` hoặc `endedAt` (mili giây theo đồng hồ). Không có bộ đếm thì trả null như nay.
- Kênh `com.petserve/alarm` thêm `pauseCountdown`, `resumeCountdown`, `extendCountdown` (cộng 60 giây) và `openCountdown`. Mọi lệnh đổi bộ đếm đều kèm `id`, sai `id` thì không làm gì. `startCountdown` trả về trạng thái mới để bên gọi biết `id`.
- `cancelCountdown` khi đang `ringing` nghĩa là dừng chuông.
- Tạm dừng thì gỡ lịch hẹn. Chạy tiếp thì hẹn lại từ phần còn lại. Khởi động lại máy khi đang tạm dừng thì vẫn tạm dừng.
- **Thêm 1 phút:** đang đếm hoặc tạm dừng thì cộng 60 giây vào phần còn lại và tổng. Đang reo thì hẹn xong bộ đếm mới 60 giây rồi mới tắt chuông. Hẹn lỗi thì chuông vẫn reo.
- Bắt đầu bộ đếm mới khi đang reo: hẹn bộ đếm mới xong thì tắt chuông cũ. Khi đang đếm hoặc tạm dừng thì từ chối như nay.
- Giữ `synchronized` hiện có. `finish()` phải chịu được gọi hai lần: receiver, `status()` và `restore()` có thể cùng tới.
- `BootReceiver` chạy `restore()` trên luồng nền. Gọi `AlarmMethodHandler.emit` và mọi việc giao diện phải chuyển về luồng chính.

## 2. Thông báo lúc đang đếm

- Kênh mới `z_countdown_running`, `IMPORTANCE_LOW`, không âm, không rung.
- Dùng đồng hồ lùi của hệ thống: `setUsesChronometer(true)`, `setChronometerCountDown(true)`, `setWhen(giờ kết thúc)`. Không chạy dịch vụ nền và không cập nhật từng giây.
- Tiêu đề "Đếm ngược 10 phút", dòng dưới "Hết giờ lúc 11:32". Tạm dừng thì bỏ đồng hồ chạy, ghi "Còn 08:24, đang tạm dừng".
- Ba nút: **Tạm dừng** hoặc **Chạy tiếp**, **+1 phút**, **Hủy**. Chạm thông báo thì mở màn Đếm ngược.
- `setOngoing(true)`, `setOnlyAlertOnce(true)`, hiện trên màn khóa. Android 14 trở lên cho vuốt bỏ; vuốt rồi thì bộ đếm vẫn chạy, chỉ đăng lại khi trạng thái đổi.
- Đổi giờ hoặc múi giờ thì `restore()` đăng lại với giờ kết thúc đúng.

## 3. Chuông khi hết giờ

Tệp mới `RingService.kt`, dịch vụ nổi trước kiểu `mediaPlayback`, `directBootAware`, `stopWithTask="false"`. Dùng chung cho đếm ngược và nhắc việc, mỗi thứ đang reo là một mục trong danh sách (xem `nhac-viec.md`). Tách khỏi `AlarmForegroundService`, không gộp và không tái cấu trúc dịch vụ báo thức.

- `CountdownReceiver` giữ wake lock chuyển tiếp 10 giây như `AlarmReceiver`, ghi trạng thái `ringing` trước, rồi mới gọi `startForegroundService`.
- Phát lặp bằng `MediaPlayer`, `USAGE_ALARM`. Thử lần lượt: chuông báo thức mặc định của máy, rồi `raw/z_alarm`. Máy chưa mở khóa lần đầu sau khởi động thì dùng thẳng `raw/z_alarm`. Âm nào lỗi thì chuyển sang âm sau, kể cả lỗi giữa chừng.
- Rung lặp `0, 600, 400`.
- **Âm lượng:** lúc bắt đầu reo, nếu âm lượng báo thức dưới 50% thì nâng lên 50% một lần. Người dùng vặn nhỏ sau đó thì tôn trọng. Dừng chuông thì trả mức cũ, trừ khi mức hiện tại đã bị người dùng đổi.
- Xin `AUDIOFOCUS_GAIN_TRANSIENT` để nhạc tạm dừng, trả lại khi dừng chuông. Không xin được vẫn reo.
- Gọi `VoiceBridge.interrupt()` như báo thức. Không ẩn Z nổi.
- Đang có cuộc gọi (`AudioManager.mode` khác `MODE_NORMAL`): chỉ rung và hiện thông báo. Hết cuộc gọi mà chưa quá hạn reo thì phát chuông.
- **Tự tắt sau 5 phút.** Để lại thông báo "Hết giờ lúc 11:32. Chuông đã reo 5 phút rồi tự tắt."
- `START_STICKY`. Tiến trình bị giết rồi dựng lại thì đọc trạng thái, còn hạn thì reo tiếp, hết hạn thì dừng. Luôn vào foreground trước khi tự dừng.
- Wake lock có thời hạn, nhả ở mọi đường ra.

**Thông báo khi reo:** kênh `z_countdown_ring`, `IMPORTANCE_HIGH`, im lặng vì dịch vụ đã phát chuông. Tiêu đề "Hết giờ", dòng dưới "Đếm ngược 10 phút". Hai nút **Dừng chuông** và **Thêm 1 phút**. `setFullScreenIntent` mở màn ở mục 4.

**Khi không chạy được dịch vụ** (`RuntimeException` lúc khởi động): đăng thông báo trên kênh `z_countdown_fallback` có âm `raw/z_alarm`, `USAGE_ALARM`, rung, cờ `FLAG_INSISTENT` để lặp, `setTimeoutAfter` 5 phút, cùng hai nút và toàn màn hình.

**Hết giờ lúc máy tắt:** `boot` khác lần khởi động hiện tại và đã quá giờ thì không khởi động dịch vụ, vì Android chặn `mediaPlayback` từ `BOOT_COMPLETED`. Đăng "Đếm ngược đã hết giờ lúc 11:32, khi máy đang tắt." Cùng lần khởi động mà báo trễ tới 10 phút thì vẫn reo, trễ hơn thì chỉ đăng thông báo.

**Báo thức thật luôn được ưu tiên:**

- Hết giờ khi báo thức thật đang reo hoặc đang xếp hàng (`AlarmForegroundService.hasAlarm`): không phát chuông, chỉ đăng thông báo "Hết giờ".
- Báo thức thật bắt đầu khi đếm ngược đang reo: đếm ngược dừng chuông, rung, trả âm lượng và đóng màn **trước** khi báo thức đọc âm lượng cũ. Để lại thông báo. Chỗ gọi là một dòng trong `AlarmForegroundService.onStartCommand`, cạnh `VoiceBridge.interrupt()`. Ngoài dòng này, không sửa `AlarmForegroundService`.

**Kênh cũ:** xóa `z_countdown`. Android giữ nguyên cài đặt âm của kênh đã tạo, nên sửa âm trên kênh cũ không có tác dụng với máy đã cài. Chuyển phần kiểm tra trong `start()` sang kênh mới và giữ kiểm tra quyền Thông báo, Báo thức chính xác.

## 4. Màn hết giờ khi khóa máy

`RingActivity`, giao diện Android thuần như `LockedAlarmActivity` để hiện được khi máy khóa và khi Flutter chưa chạy. Theo hình 4.

- `showWhenLocked`, `turnScreenOn`, `directBootAware`, không vào danh sách gần đây, `taskAffinity` riêng, một bản duy nhất, sáng màn khi đang reo.
- Nền `#111315`, nhấn `#E6B800`. Phông BeVietnamPro nạp từ `flutter_assets/assets/fonts/`, lỗi thì dùng phông máy.
- Từ trên xuống: giờ hiện tại, "Hết giờ", "quá 00:12" đếm tăng, "Đếm ngược 10 phút", nút **DỪNG CHUÔNG** cao ít nhất 64 dp, nút **Thêm 1 phút**.
- Bấm một lần là xong, không đòi mở khóa máy.
- Quay lại chỉ đóng màn, chuông và thông báo vẫn còn. `volumeControlStream` là luồng báo thức.
- Tự đóng khi bộ đếm không còn `ringing`, dù dừng từ đâu.
- Không dùng `MainActivity` cho màn này và không đổi `updateAlarmWindow`.

Máy đang mở khóa thì Android hiện thông báo nổi trên cùng với hai nút. Đó là hành vi đúng, không tự bật màn đè lên ứng dụng khác.

## 5. Màn Đếm ngược trong app

`lib/features/alarm/presentation/countdown_screen.dart`, dùng `alarmTheme()`. Theo hình 1 và 2.

- **Chưa có bộ đếm:** ba cột cuộn giờ (0–23), phút, giây; sáu nút nhanh 1, 3, 5, 10, 15, 30 phút; nút **BẮT ĐẦU**. Chạm nút nhanh thì điền vào ba cột, chưa chạy. Mặc định là lần đặt gần nhất, lần đầu là 5 phút. Bằng 0 thì nút Bắt đầu mờ.
- **Đang đếm:** vòng tròn vơi dần, số to, "Hết giờ lúc 11:32" (khác ngày thì ghi thêm ngày), tổng thời lượng, nút **TẠM DỪNG** hoặc **CHẠY TIẾP**, **+1 phút**, **Hủy**. Từ 1 giờ trở lên hiện `1:08:24`. Hủy một chạm, không hỏi lại.
- **Đang reo:** cùng màn đổi sang "Hết giờ", nút **DỪNG CHUÔNG** và **Thêm 1 phút**.
- Thiếu quyền Báo thức chính xác, Thông báo, Hiện toàn màn hình, hoặc Không làm phiền đang chặn cả báo thức: hiện một dòng cho từng quyền **đang thiếu**, kèm nút Cài đặt, dùng lại `checkRequiredPermissions` và `requestPermission`. Đủ quyền thì không hiện gì.
- Số chạy bằng đồng hồ trong app tính từ `remainingMillis`, không hỏi Android mỗi giây. Hỏi lại khi mở màn, khi quay lại app và khi có sự kiện `onCountdownChanged`. Số trên màn, trong chat và trên thông báo lệch nhau không quá 1 giây.
- `AlarmPlatform` tách sự kiện đếm ngược khỏi `events`, để `AlarmHost` không nhận nhầm.
- Không phải Android thì ghi rõ là chỉ có trên Android.
- Chữ lớn 200%, máy rộng 320 điểm và xoay ngang đều không tràn. Nút cao ít nhất 48 dp. Trình đọc màn hình đọc được thời gian còn lại nhưng không đọc mỗi giây.

**Lối vào:**

- Màn Báo thức có một dòng "Đếm ngược" ở trên cùng, trên phần quyền. Đang chạy thì dòng đó hiện thời gian còn lại.
- Chạm thông báo hoặc gọi `openCountdown` đi qua `tasksRoute` với tên `countdown`, như Sức khỏe. Màn đã mở sẵn thì quay về nó, không mở chồng. Báo thức thật đang reo thì không mở đè lên.

## 6. Trong chat

- Thẻ của lệnh đếm ngược vừa đặt hiện số đang chạy, thanh tiến độ và ba nút **Tạm dừng**, **+1 phút**, **Mở**, theo hình 3. Dùng cho cả chat trong app và chat nổi vì chung `ActionCard`.
- Lưu `id` bộ đếm vào dữ liệu của bước. Bộ đếm hiện tại khác `id` đó hoặc đã hết thì thẻ trở về chữ tĩnh. Thẻ cũ không được điều khiển bộ đếm mới.
- **Mở** gọi `openCountdown`. Từ chat nổi phải đưa được app lên trước rồi vào đúng màn.
- Hỏi thời gian: đang tạm dừng thì "Bộ đếm còn 8 phút 24 giây, đang tạm dừng."; đang reo thì "Đã hết giờ, chuông đang reo."
- "Tắt đếm ngược", "dừng hẹn giờ" và các câu hủy đang có khi chuông đang reo thì tắt chuông, trả lời "Đã tắt chuông đếm ngược.", không hỏi lại. Nhận thêm "tắt chuông đếm ngược" và "tắt chuông hẹn giờ". Câu "tắt chuông" đứng một mình giữ như nay, để không động tới báo thức.
- Đặt bộ đếm mới bằng chat khi đang reo thì được. Hiện `ActionRunner._phone` và `Countdown.start` đều chặn mỗi khi `getCountdown` khác null.

## 7. Test

**JVM (Robolectric), giữ bốn test cũ của `CountdownTest`, sửa phần kênh và nội dung thông báo:**

1. Đúng hạn thì vào dịch vụ, `MediaPlayer` lặp, có rung, có toàn màn hình. Gọi `finish` hai lần chỉ reo một.
2. Dừng từ thông báo, từ màn khóa và từ kênh Flutter đều: tắt âm, tắt rung, nhả wake lock, trả âm lượng, gỡ thông báo, xóa trạng thái.
3. Tự tắt đúng 5 phút và để lại thông báo.
4. Tạm dừng, chạy tiếp, thêm phút, kể cả thêm phút lúc đang reo và lúc hẹn lại bị lỗi.
5. Khởi động lại máy: đang đếm, đang tạm dừng, đã quá giờ. Trường hợp cuối không khởi động dịch vụ.
6. Dịch vụ bị chặn thì có thông báo dự phòng lặp.
7. Báo thức thật reo trước, và báo thức thật tới giữa lúc đếm ngược reo. Âm lượng gốc phải về đúng sau cả hai.
8. Đang gọi điện thì chỉ rung, hết gọi thì reo.
9. Bản ghi kiểu cũ vẫn chạy sau khi cập nhật app. Kênh `z_countdown` bị xóa.
10. Nút trên thông báo cũ với `id` cũ không đổi bộ đếm mới.

**Flutter:** ba trạng thái của màn, chuyển trạng thái khi có sự kiện, quyền thiếu, mở từ thông báo khi app lạnh và khi màn đã mở, thẻ chat với `id` cũ, câu trả lời khi tạm dừng và khi reo, tắt chuông bằng chat. Ảnh chuẩn cho ba trạng thái ở 390 × 844 và một ảnh chữ lớn. Cập nhật `alarm_list` vì có dòng mới, ghi rõ trong PR. Không hạ ngưỡng hay bỏ test cũ.

Chạy `flutter analyze`, `flutter test`, test JVM của app và build APK debug. CI phải xanh.

## 8. Tài liệu và bàn giao

- `docs/z_alarm.md` thêm mục "Đếm ngược", `docs/ROADMAP.md` thêm một dòng, `docs/owner/DECISIONS.md` ghi quyết định 28/12. Trạng thái là chờ thử máy.
- Trong PR ghi: điều đã đổi, điều giữ nguyên, lệnh đã chạy và kết quả, điều chưa thử được.
- Bài thử trên điện thoại để Owner làm sau khi cài:
  1. Đặt 1 phút, khóa máy: màn sáng lên, chuông reo tới khi bấm Dừng.
  2. Đặt 1 phút, mở ứng dụng khác: thông báo đếm lùi, hết giờ hiện nút Dừng chuông.
  3. Đặt 1 phút, vuốt tắt PetServe: vẫn reo.
  4. Để điện thoại ở chế độ im lặng: vẫn reo.
  5. Đang phát nhạc: nhạc tạm dừng, dừng chuông thì phát tiếp.
