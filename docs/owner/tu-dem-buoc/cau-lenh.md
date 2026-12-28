# Câu lệnh cho Codex · Z tự đếm bước chân trên Android 13 trở xuống

Repo `trungtn87/ai-petserve`. **Chỉ bắt đầu khi PR #137 (Sức khỏe trên Drive) đã vào main**, vì cần `health_days.db` ở đó. Tách nhánh từ main mới nhất. Đọc `AGENTS.md`, `docs/owner/DECISIONS.md`, `SUC-KHOE.md`, `SYSTEM.md`, `VALIDATION.md` và mã trong `android/.../health/`, `lib/features/health/`.

Owner duyệt lúc 19:52 ngày 28/12/2026 ("Viết đi"). Một PR nháp, một commit. Không tự merge, không push main.

**Vì sao:** máy của Owner là Mi 10S, Android 13, và là bản cuối của dòng này. Z chỉ đọc bước chân từ Health Connect, mà Health Connect chỉ tự đếm từ Android 14. Nên trên máy này thẻ Bước chân luôn trống.

**Mục tiêu:** trên Android 13 trở xuống, Z có số bước theo ngày mà không cần cài thêm app, không cần dịch vụ chạy nền của Z. Màn Sức khỏe, Chat, Z nổi, Phân tích, 12 tháng và Drive cùng dùng số này.

## Nguồn đếm

Dùng Recording API trên máy của Google Play services: `com.google.android.gms:play-services-fitness:21.2.0`, `FitnessLocal.getLocalRecordingClient(context)`, `LocalDataType.TYPE_STEP_COUNT_DELTA`. Tài liệu: https://developer.android.com/health-and-fitness/recording-api. Không cần tài khoản Google. Chỉ cần `ACTIVITY_RECOGNITION`, quyền này đã có trong manifest.

Không dùng Google Fit API cũ, không thêm thư viện nào khác. Kiểm tra manifest sau khi gộp: không được thêm quyền mới.

Những điều tài liệu nói, và bắt buộc phải theo:

- Google giữ tối đa 10 ngày, và chỉ trả số khi đang có đăng ký.
- Đăng ký lại thì có thể chỉ đọc được số **từ lần đăng ký mới nhất**.
- `unsubscribe` làm mất số đã đếm. Z không gọi `unsubscribe`.
- Tài liệu không nói đăng ký có còn sau khi khởi động lại máy hay không. Coi như có thể mất.

## Đăng ký

- Chỉ dùng khi `SDK_INT < 34`. Từ Android 14 giữ nguyên cách đọc Health Connect như hiện nay.
- Kiểm tra `isGooglePlayServicesAvailable(context, LocalRecordingClient.LOCAL_RECORDING_CLIENT_MIN_VERSION_CODE)` trước.
- Quyền Hoạt động thể chất đã có sẵn (ví dụ từ Giờ ngủ) thì tự đăng ký khi mở app, không hỏi, không công tắc. Android 8 và 9 không có quyền chạy này, coi như đã có.
- Nhớ là đã đăng ký thành công. **Không đăng ký lại mỗi lần mở app.** Chỉ đăng ký lại khi: khởi động lại máy, cập nhật app, vừa được cấp lại quyền, đọc báo lỗi do chưa đăng ký, hoặc đã 24 giờ không có số mới.
- Trước mỗi lần đăng ký lại, **đọc và lưu trước, rồi mới đăng ký**. Đọc lỗi thì vẫn đăng ký.
- Khởi động máy và cập nhật app: dùng receiver riêng `exported="false"` với các action như `SleepReceiver`. `SleepReceiver` dừng sớm khi Giờ ngủ tắt nên không dùng chung được. Mọi lệnh gọi có giới hạn thời gian và luôn `finish()`.

## Lưu theo giờ

Lưu theo giờ để một lần đăng ký lại chỉ có thể làm thiếu vài phút, không làm thiếu cả ngày.

- `health_days.db` lên phiên bản 2, thêm bảng `hours`: giờ bắt đầu (mili giây, khóa chính), ngày địa phương, số bước. Viết `onUpgrade` giữ nguyên bảng `days`.
- Đọc từ 00:00 địa phương của 9 ngày trước tới bây giờ, gộp theo 1 giờ. Ngày của mỗi khoảng tính theo múi giờ lúc đọc và giữ nguyên về sau.
- Khoảng không có điểm dữ liệu thì bỏ qua, không ghi 0. Mỗi giờ giữ **số lớn hơn** giữa số cũ và số mới. Bỏ số âm và số vô lý (trên 30.000 bước một giờ).
- Số của ngày là tổng các giờ của ngày đó. Ghi vào `days` cũng theo **số lớn hơn**, nên ngày thứ 10 bị Google bỏ dần không làm giảm số đã lưu.
- Giữ `hours` 15 ngày rồi xóa. `days` giữ mãi như hiện nay.
- Máy có cả Health Connect đã cấp quyền: mỗi ngày lấy số lớn hơn giữa hai nguồn, không cộng. Health Connect lỗi hay thiếu quyền không được chặn nguồn này.

## Đọc

- Mọi nơi vẫn đi qua `StepData.read`. Đếm được thì trả `ok`, kể cả khi máy chưa cài Health Connect.
- `days` trả về lấy từ `health_days.db` trong khoảng được hỏi, để biểu đồ 30 ngày và Chat không bị cắt ở 10 ngày. Từ Android 14 vẫn đọc Health Connect như hiện nay, chỉ thêm mục **Khi lên Android 14** dưới đây.
- Z nổi đọc bằng application context, không cần Activity. Đọc từ hai engine cùng lúc không làm hỏng số.
- Đọc quá 5 giây thì trả số đã lưu. Không ghi số bước vào nhật ký hay nội dung lỗi.

## Khi lên Android 14

Owner có thể đổi sang máy mới, hoặc máy được nâng lên Android 14. Z tự chuyển nguồn, không phải làm lại và không mất số cũ.

- Từ Android 14 dùng Health Connect, không đăng ký Recording API nữa. Thẻ hỏi quyền Health Connect như hiện nay.
- Ngày Health Connect không có số thì lấy từ `health_days.db`, để biểu đồ 7 và 30 ngày và Chat liền mạch. Gồm cả số chép về từ Drive.
- Ngày đã có số do Z tự đếm hoặc chép về từ Drive thì giữ số lớn hơn, không để số thiếu của ngày chuyển máy ghi đè.

## Thẻ Bước chân trên Android 13 trở xuống

Không nhắc tới Health Connect. Không thêm công tắc, hộp hỏi hay lời cảnh báo.

| Tình huống | Chữ | Nút |
|---|---|---|
| Chưa có quyền | "Cho Z đếm bước chân trên máy này." | **Bật đếm bước** |
| Đã từ chối, Android không hỏi nữa | "Z chưa có quyền Hoạt động thể chất nên chưa đếm được." | **Mở cài đặt** |
| Google Play services thiếu hoặc cũ | "Cần cập nhật Google Play services để đếm bước." | **Cập nhật** |
| Vừa bật, chưa có số | "Đang đếm. Đi vài bước rồi mở lại." | |
| Ngày đầu tiên | Số bước, và dòng nhỏ "Z đếm từ hôm nay nên số có thể thiếu." | |

- "Bật đếm bước" hỏi quyền xong là đăng ký ngay. Cấp quyền này không tự bật Giờ ngủ, và ngược lại.
- Lệnh `request`, `settings`, `install` của kênh `petserve/steps` phải làm đúng việc theo nguồn đang dùng.
- Sửa câu tương ứng trong Chat (`health_summary.dart`) và Phân tích (`activity.dart`) để không bảo Owner cài hay mở Health Connect trên máy này.

## Giữ nguyên

Cách xin quyền và đọc Health Connect từ Android 14, Giờ ngủ, chuyến đạp, bảng và cách ghi lên Drive, nội dung gửi Gemini và Claude ngoài số bước nay đã có, Z def, Z Desk, Z mini. Không dịch vụ nền, không thông báo, không WorkManager.

## Test

Bọc `LocalRecordingClient` sau một giao diện nhỏ như `SleepSource` để dùng nguồn giả. Viết test trước.

- **Đăng ký:** mở app 20 lần chỉ đăng ký một lần. Khởi động lại máy, cập nhật app, cấp lại quyền: đọc, lưu, rồi mới đăng ký, đúng thứ tự.
- **Đăng ký lại giữa ngày:** sáng 3.000 bước, đăng ký lại, chiều nguồn chỉ trả 2.000 bước kể từ lúc đó. Số của ngày là 5.000 khi hai phần khác giờ. Khi đăng ký lại giữa một giờ thì chỉ thiếu trong giờ đó.
- **Hết 10 ngày:** ngày cũ bị trả thiếu hoặc không trả thì số đã lưu không giảm. Biểu đồ 30 ngày và 12 tháng vẫn đủ.
- **Không có số:** không ghi 0, không xóa dòng cũ. Lỗi, mất quyền, quá thời gian: trả số đã lưu hoặc đúng trạng thái trong bảng trên.
- **Nâng cấp kho:** bản 1 có dữ liệu lên bản 2, đủ ngày. Số chép về từ Drive không bị giảm.
- **Hai nguồn:** Health Connect nhiều hơn, ít hơn, lỗi, chưa cài.
- **Android 14, kho trống:** kết quả, chữ và lệnh gọi giống hệt trước PR này, không đăng ký Recording API.
- **Lên Android 14, kho đã có số:** 30 ngày liền mạch, ngày chuyển máy giữ số lớn hơn, chưa cấp quyền Health Connect thì số cũ vẫn còn trong 12 tháng.
- **Nửa đêm, đổi múi giờ, ngày 23 và 25 giờ.**
- **Hai engine** đọc cùng lúc. Z nổi có số khi màn Sức khỏe chưa mở.
- **Giao diện:** từng dòng của bảng trên, sáng, tối, chữ lớn, 375x667.
- `flutter analyze`, `flutter test`, test Android, dựng APK, kiểm tra manifest đã gộp. Không bỏ test, không hạ ngưỡng, chỉ dùng số giả.

## Tài liệu

- `DECISIONS.md`: thêm một dòng, ghi thay phần "bước chân chỉ đọc từ Health Connect" cho Android 13 trở xuống. Không sửa dòng cũ.
- `SUC-KHOE.md`: cách đếm, số chỉ có từ lúc bật, trên máy này cần mở Z ít nhất mỗi **10 ngày** (không phải 30). `ROADMAP.md`, `SYSTEM.md`.
- Checklist thử máy, để trống cho Owner:
  - Cài đè, bấm Bật đếm bước, đi 100 bước, mở lại và so số.
  - Khóa máy, bỏ túi, đi 10 phút rồi xem.
  - Khởi động lại máy, đi thêm, xem số có tiếp tục tăng không.
  - Hỏi "hôm nay mình đi bao nhiêu bước" trong Chat và Z nổi.
- Quay lại: hoàn nguyên PR rồi dựng bản có số cao hơn. Bản trước PR này mở kho phiên bản 2 sẽ báo lỗi, nên bản quay lại phải kèm `onDowngrade` giữ nguyên bảng `days`. Ghi rõ điều này.

## Quy tắc

- Phiên bản: lấy nấc và số build kế tiếp cao hơn main, chưa PR nào đang mở dùng. Kiểm tra lại ngay trước khi push, vì main và các PR đang mở đổi số thường xuyên.
- Tên lớp hay hằng số trong thư viện khác với câu lệnh này thì theo thư viện, và ghi lại chỗ khác.
- Phải thêm quyền, dịch vụ nền, thông báo hoặc nguồn đếm khác thì dừng phần đó và hỏi Owner.
- Báo lại: số PR, nhánh, commit, phiên bản, kết quả từng nhóm test, ảnh năm trạng thái của thẻ, kết quả GitHub, và điều chưa thử được trên điện thoại.
