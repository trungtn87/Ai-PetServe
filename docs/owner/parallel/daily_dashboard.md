# AI 2 · Hôm nay và bản tin

Nhánh `feature/daily-dashboard` từ `ef6c4a6ab09a8df799ad46ad528be68be0a5f205`, giữ PetServe Z `2.31.0+4072`. Phạm vi đã duyệt gồm 2A–2C và phần tối thiểu của plugin Android. Bàn giao cục bộ cho AI 1. Chờ thử máy và Owner nhận. Chưa push, mở PR, ghép, cài máy hay phát hành.

## Thử nhanh và cách tắt

1. Trong **Cài đặt → Menu giữ Z**, bật **Hôm nay**. Mục này mặc định tắt và đứng sau các nút chính. Nếu cần, bật thêm **Hiện số hạn MoneyFlow trên Z**. Tùy chọn này mặc định tắt.
2. Khi đang ở ứng dụng khác, **giữ Z → chạm Hôm nay**. Có 2 thao tác sau khi đã bật, không cần mở Chat. Xem tối đa ba lượt, tổng còn lại và số ngoài bảng. Chạm dấu kiểm để xong hoặc biểu tượng hoãn để hoãn 15 phút. Kéo tiêu đề để di chuyển. Dấu × trả Z về chỗ cũ.
3. **Xem tất cả trong Việc → biểu tượng lịch “Bảng Hôm nay”** mở bảng đầy đủ. **Tổng kết tối** cho xem cả ngày. Từ 20 giờ theo máy, mục này mở ở đầu bảng. Tắt **Đưa tổng kết lên đầu từ 20 giờ** để luôn tự mở bằng tay. Chọn một việc một lần, xem giờ ngày mai và múi giờ, rồi **Giữ nguyên** hoặc **Xác nhận dời**. Lặp lại cho từng việc khác.
4. Sau báo thức nhiệm vụ, xem kết quả học, ba việc trên máy và mục Drive riêng. Nếu có chuông khác, hoàn tất chuông trước. Mất mạng vẫn xem được việc trên máy.
5. Tắt từng công tắc trong cùng mục cài đặt. Muốn gỡ cả lối vào trong Việc và bản tin mới, hoàn nguyên commit AI 2 bằng `git revert <SHA-AI-2>` trên nhánh tích hợp rồi kiểm tra lại. Không xóa dữ liệu. Hoàn nguyên mã không đảo các thao tác Xong, Hoãn hay dời đã được người dùng xác nhận.

## Nguồn dữ liệu và giới hạn

- Trước đợt này, Việc đã đọc `loadTasksSnapshot`, bản tin đọc bản lưu Drive rồi làm mới, thẻ chat dùng `listReminders` cùng các hạn nhiều ngày. Đợt này dùng chung ảnh chụp Android cho Việc, Z, bảng đầy đủ và buổi sáng. Thẻ chat chờ AI 1 nối theo mục dưới.
- Một lượt được xác định bằng ID và `scheduled_at` gốc, có thể dùng `one_shot_missed_at` khi Android trả kèm dòng đại diện việc đã lỡ. Ưu tiên dòng đã lỡ, giữ riêng những lượt lặp và các việc trùng tên. Hạn thực tế lấy `fire_at`, thiếu mới lấy `due_at`. Việc đã lỡ hoặc quá giờ đứng trước, sau đó đến việc hôm nay. Trong từng nhóm, xếp giờ tăng dần, rồi ID và giờ gốc. Ba dòng đầu lấy từ hai nhóm này. Lượt đã xong, hủy, bỏ qua và sắp tới không cộng vào số còn lại. Màn Việc vẫn có mục Nhắc đã lỡ riêng.
- **Số đã xong** là số lượt có giờ nhắc thực tế thuộc hôm nay ở múi giờ nguồn và đã hoàn tất. Cơ sở dữ liệu không có giờ bấm Xong cho từng lượt. Vì vậy một việc quá hạn từ hôm qua được hoàn thành hôm nay sẽ rời số còn lại nhưng không tăng con số này.
- `DailySource.change` đọc lại lượt và phiên bản, kiểm tra cửa sổ, khóa và chuông ngay trước khi gọi `changeTask` hoặc `putReminder`. Android vẫn kiểm tra phiên bản khi ghi. Bỏ qua lượt đã đổi hoặc đã xong, tải lại sau thao tác. Nếu quyền nhắc bị chặn hoặc không xác định được lượt, mở Việc. Lượt lặp bị lỡ chỉ cho Xong theo khả năng Android hiện có. Không dời chuỗi lặp. Ngày mai là ngày lịch kế tiếp ở nơi tạo, giữ giờ và phút đang hiển thị, theo quy tắc giờ mùa hè của Android.
- MoneyFlow đọc riêng bằng `moneyAgenda`, dùng ngày nghiệp vụ UTC+7 kể cả khi nhắc tắt. Bảng đầy đủ chỉ hiện loại trang và ngày để giữ kín tên, số tiền và ghi chú. Bấm mở đúng trang, không tạo thao tác việc. Z chỉ đếm hôm nay khi bật riêng. Việc hiện trước nếu sổ chậm, lỗi đọc được ghi riêng.
- Z không truy cập Drive. Bảng đầy đủ chỉ đọc bản lưu `hub_briefing` theo kết nối. Buổi sáng giữ luồng đồng bộ Drive đã cấu hình, tách giờ cập nhật và báo bản cũ nếu khác ngày. Kiểm tra lại kết nối trước khi dùng kết quả. Không ghi dữ liệu lên Drive. Không gửi việc, sổ hay ghi chú vào chat.
- Ba khóa tùy chọn trên máy là `daily_menu`, `daily_money_count`, `daily_evening`. Giữ nguyên thứ tự menu cũ. Không thêm kho việc, quyền, thư viện, dịch vụ nền, lịch thông báo, khóa ký hay phí API. Đọc ảnh chụp vẫn chạy bước chuẩn bị nhắc sẵn có của Android. Plugin nghe thay đổi màn hình và thời gian khi có bảng, tách theo từng engine. Khi khóa, chưa rõ hoặc có chuông, ẩn dữ liệu và chặn ghi.

## Ghép cho AI 1

Màn Việc đã có lối vào độc lập. Nếu cần thêm lối vào từ bảng điều khiển, đăng ký trong `lib/features/app_routes.dart` và gọi ở `control_panel_screen.dart` theo luồng điều hướng chính khi người dùng bấm. Kiểm tra ưu tiên báo thức như các đường mở khác. Dùng `lib/features/daily_dashboard/daily_dashboard_screen.dart`. Hai tham số là `WidgetBuilder?`. Truyền hàm dựng thật tại nơi ghép hoặc bỏ tham số khi nhóm tương ứng chưa sẵn sàng. Không truyền cho Z nổi.

```dart
Widget buildDaily({WidgetBuilder? memory, WidgetBuilder? insights}) =>
    DailyDashboardScreen(memoryBuilder: memory, insightsBuilder: insights);
```

Kênh `petserve/daily` của plugin có `watch`, `unwatch`, `unlocked`, `times`, `openTasks`. Chỉ chuyển giờ, múi giờ và cờ loại việc qua `times`. `openTasks` nhận cờ boolean cho danh sách đã lỡ, dùng intent `com.petserve.OPEN_TASKS` và hàm `_openTasksFromNotification` đã có ở `lib/main.dart`. Không cần thêm đường nhận intent.

Đối với “Hôm nay còn việc gì?”, nhập `lib/features/daily_dashboard/daily_data.dart` vào `lib/features/actions/coordinator.dart` khi ghép. Trong `ActionRunner._execute`, nhánh `Kind.tasksToday`, thay bước lấy `listReminders` bằng `DailySource(platform: platform).tasks()`. Giữ kiểm tra kế hoạch hiện hành. Dùng tất cả `remaining` cho thẻ, chỉ bảng gọn và bản tin mới dùng `firstThree`. Dùng sổ mà bộ điều phối đang quản lý, giữ nhánh bắt lỗi đọc sổ và kiểm tra rỗng sau khi có kết quả. Đoạn sau minh họa nhánh đọc thành công trong hàm này.

```dart
final source = DailySource(platform: platform);
final tasks = await source.tasks();
final lines = [for (final t in tasks.remaining) '${t.title} · ${t.label}'];
final dues = await _money((db) => readDailyMoney(source.clock(), ledger: db));
d['moneyDues'] = [
  for (final due in [...dues.today, ...dues.upcoming])
    {'date': due.date, 'name': due.name, 'page': due.page.path},
];
if (lines.isEmpty && dues.today.isEmpty && dues.upcoming.isEmpty) {
  lines.add('Hôm nay bạn không còn việc nào.');
}
s.result = lines.join('\n');
```

Giữ hạn ngày mai đến hết ngày thứ bảy cả khi không có việc. Chỉ đưa các dòng này vào thẻ cục bộ theo cài đặt ẩn tiền. Không đưa vào nội dung hội thoại đồng bộ, đầu vào mô hình hay danh sách đích Xong. Chưa chỉnh bộ điều phối, Mini Chat, các tệp chung hoặc mã những nhóm khác.

## Bằng chứng kiểm tra

Môi trường Flutter 3.50.1, Dart 3.14.0 và JDK 21. Dữ liệu giả, SQLite trong bộ nhớ, kênh Android và Drive mô phỏng ở các ca Flutter. Không dùng tài khoản hay dịch vụ AI thật.

| Ca | Kết quả |
|---|---|
| 1 quá hạn, 3 trong ngày, 1 đã xong | Còn 4, hiện 09 giờ quá hạn rồi 13 giờ và 15 giờ, còn 1 ngoài bảng |
| Trùng tên, âm lịch, lặp, trùng dòng đã lỡ, hoãn qua nửa đêm | Giữ đúng lượt, loại dòng đại diện trùng, lượt hoãn sang ngày mai giữ khóa gốc |
| Hạn hôm nay, +1, +7, +8, sổ chậm và tắt nhắc | 1 hôm nay, 2 sắp tới, loại +8, không chặn việc. Đã thử sổ giả qua mốc 17 giờ UTC và ba đường mở MoneyFlow |
| Khóa, chưa rõ, mở khóa lại, thu quyền | Không đọc khi không được phép xem. Mở lại lấy dữ liệu mới. Chặn nhắc hoặc thiếu lượt thì chuyển sang Việc |
| Hai cửa sổ cùng Xong | Hai nguồn dùng chung máy giả, chỉ ghi 1 lần. Lượt khác đã xong trong lúc xem trước bị bỏ qua |
| Buổi tối | Xem trước, hủy, xác nhận, thay ngày và tắt ưu tiên. Không dời lịch lặp hoặc khoản tiền |
| Drive lỗi, cũ, rỗng, đổi kết nối giữa lúc chờ | Việc và câu sửa vẫn hiện khi chờ. Báo giờ bản cũ, không giữ kết quả tài khoản trước |
| Hai chuông liên tiếp | Mô phỏng hai lần kết thúc trên cùng tuyến báo thức, chỉ phiên cuối đọc việc một lần. Kiểm tra riêng kết quả học |
| Bảng nổi | Giữ Z rồi chạm Hôm nay, thu về vị trí cũ. Đã thử 332 × 430, 265 × 380, 430 × 265 dp, sáng, tối, chữ 165%, tiêu đề dài |
| Lối vào ghép nhóm | Hai builder giả trên màn đã mở khóa. Không hiện khi bị khóa hoặc khi không truyền builder |

### Lệnh và kết quả

- `flutter analyze --no-pub` đạt, không có cảnh báo.
- `flutter test --no-pub test/daily_dashboard` đạt 23/23, gồm 8 ca dữ liệu, 11 ca bảng và menu, 4 ca bản tin. Có thể đặt `DAILY_CAPTURE` trỏ tới một thư mục có sẵn để xuất ba PNG từ widget giả ở tỷ lệ điểm ảnh 2×.
- `flutter test --no-pub test/pet_quick_menu_test.dart test/tasks_screen_test.dart test/tasks_moneyflow_test.dart test/alarm_test.dart test/tasks_test.dart` đạt 100/100.
- `Z_ACTION_PREVIEW=/tmp/daily-action.png flutter test --no-pub -j 2` đạt 533/533 trên ứng dụng gốc, đã bao gồm các ca trên. Phụ thuộc lấy từ bản khóa của dự án. Các lệnh Flutter chạy với `--no-version-check`.
- Android JVM đạt 170/170, không bỏ qua ca nào. Trong `android/` chạy các tác vụ Gradle `:petserve_android:testDebugUnitTest` (20), `:flutter_overlay_window:testDebugUnitTest` (17), `:app:testDebugUnitTest` (133, trong đó 37 ca TaskReminders và 6 ca AlarmForegroundService). Ba ca DailyDashboardBridgeTest kiểm tra chặn khi khóa và chuyển màn, hai engine đăng ký độc lập, đổi ngày ở Việt Nam và ngày 23 giờ ở New York. Đây là kiểm thử JVM và Robolectric, chưa chạy trên điện thoại.
- Trên máy chạy thử, Gradle từng thoát giữa chừng, còn Mockito không tự gắn được vào JVM. Lượt đạt dùng một worker, heap 1.300 MB và nạp `mockito-core-5.21.0.jar` đã có bằng `-javaagent` cho tác vụ test của flutter_overlay_window. Có thể chạy lại bằng `./gradlew --max-workers=1 --init-script /duong-dan/mockito.gradle :petserve_android:testDebugUnitTest :flutter_overlay_window:testDebugUnitTest :app:testDebugUnitTest`. Tệp khởi tạo bên ngoài repo chỉ gọi `jvmArgs "-javaagent:/duong-dan/mockito-core-5.21.0.jar"` cho các tác vụ Test của module này. Giữ nguyên tiêu chí và tệp kiểm thử có sẵn.
- `flutter build apk --debug --no-pub` đạt. Đã kiểm tra APK bằng `aapt dump badging`, đúng `com.trungtn87.petserve`, mã 4072, phiên bản 2.31.0. Khi chạy lại cần có Android SDK 35 và 36, NDK 28.2.13676358 và CMake 3.22.1. Các lượt đầu thiếu CMake, tiến trình Gradle dừng và hết chỗ ghép thư viện native. Đã bổ sung công cụ, giảm số worker và chuyển NDK sang vùng tạm. Không sửa cấu hình build của dự án, không giao hay cài APK.
- `git diff --cached --check` và `git diff --check` được dùng cho cả tệp mới và tệp đã sửa. Bản vá tạo bằng `git diff --binary --full-index` từ đúng SHA nền, không kèm đầu ra build hoặc PNG minh họa. Đối chiếu trên bản sạch bằng `git apply --check --index`, `git apply --index` rồi so `git write-tree` với cây commit AI 2.

## Thử máy còn chờ

- [ ] Trên bản tích hợp có chữ ký phù hợp, tạo dữ liệu giả, bật Z nổi và Hôm nay. Mở ứng dụng khác, giữ Z, chạm Hôm nay, kéo, xoay máy, thu gọn rồi chạm đúp Z và kiểm tra nháp cũ. Thử cả lúc Z nép cạnh, có và không có nhạc.
- [ ] Khóa khi bảng đang mở, mở khóa lại, thử thu quyền thông báo và quyền nổi. Kiểm tra Z không hiện tiêu đề lúc khóa và mở đúng Việc kể cả khi app chưa chạy.
- [ ] Mở hai cửa sổ, Xong cùng lượt, hoãn qua nửa đêm, đổi múi giờ, khởi động lại. Kiểm tra lịch và khay thông báo của Android không nhân đôi. Thử báo thức thật nối tiếp ở chế độ máy bay với dữ liệu giả.
- [ ] Sau 20 giờ, xem trước và dời một việc. Xong ở cửa sổ khác ngay trước xác nhận. Kiểm tra giờ và số còn lại. Thử mở ba trang MoneyFlow từ sổ thử và kết nối lại Drive bằng môi trường thử được phép.

## Đề nghị AI 1 cập nhật tài liệu chung

- **ROADMAP và V1.5** ghi 15-C và phần dời từng việc của 15-F đã có mã và kiểm tra kỹ thuật trong nhánh AI 2, chờ ghép và thử máy. 20 giờ chỉ đổi vị trí phần tổng kết khi xem bảng. Chưa triển khai phát bản tin ngoài bảng, theo dõi thói quen hoặc thông báo tự động.
- **UX và SYSTEM** ghi đường mở hai thao tác, ba công tắc, quy tắc ngày nguồn, phần Drive riêng, chế độ chỉ mở trang hạn tiền và cách đếm lượt đã xong. Giữ luồng chuông, kho việc, cơ chế xác nhận phiên bản và giao diện giữa hai engine.
- **VALIDATION và DECISIONS** ghi phạm vi phê duyệt AI 2, các kết quả trên và phần còn chờ máy. Chưa đánh dấu Owner nghiệm thu.

## Tệp trong bản vá

- `docs/owner/parallel/daily_dashboard.md`
- `lib/features/alarm/data/briefing_repository.dart`
- `lib/features/alarm/presentation/alarm_host.dart`
- `lib/features/alarm/presentation/morning_briefing_screen.dart`
- `lib/features/daily_dashboard/daily_board.dart`
- `lib/features/daily_dashboard/daily_dashboard_screen.dart`
- `lib/features/daily_dashboard/daily_data.dart`
- `lib/features/daily_dashboard/daily_gate.dart`
- `lib/features/daily_dashboard/drive_section.dart`
- `lib/features/pet_overlay/pet_menu_items.dart`
- `lib/features/pet_overlay/pet_menu_settings.dart`
- `lib/features/pet_overlay/pet_overlay_view.dart`
- `lib/features/pet_overlay/widgets/pet_quick_menu.dart`
- `lib/features/tasks/tasks_screen.dart`
- `packages/petserve_android/android/src/main/java/com/trungtn87/petserve_android/DailyDashboardBridge.java`
- `packages/petserve_android/android/src/main/java/com/trungtn87/petserve_android/PetserveAndroidPlugin.java`
- `packages/petserve_android/android/src/test/java/com/trungtn87/petserve_android/DailyDashboardBridgeTest.java`
- `test/daily_dashboard/board_test.dart`
- `test/daily_dashboard/capture.dart`
- `test/daily_dashboard/data_test.dart`
- `test/daily_dashboard/fixtures.dart`
- `test/daily_dashboard/morning_test.dart`
