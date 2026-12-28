# AI 1 · Lệnh offline trong PetServe Z

**Bàn giao độc lập 1A–1C · 2.31.0+4072 · Chờ thử trên điện thoại**

| Mục | Thông tin |
|---|---|
| Kho | `trungtn87/Ai-PetServe` |
| Nhánh cục bộ | `feature/offline-commands` |
| SHA nền | `ef6c4a6ab09a8df799ad46ad528be68be0a5f205` |
| Phạm vi đã duyệt | Sửa đường đi của lệnh điện thoại, viết và chạy kiểm thử bằng dữ liệu giả, tạo commit và bản vá cục bộ |
| Chưa thực hiện | Ghép bốn nhóm, tự động hóa, push, PR, merge, cài máy, ký bản phát hành và phát hành |

## 1A · Đường đi của câu lệnh

Trước đây, `Planner.parse` trả về sớm nếu câu chỉ có một việc và không thuộc nhóm nhắc việc hoặc công việc cục bộ. “Mở nhạc, đếm ngược 10 phút và xem báo thức” vào thẻ, còn “Đếm ngược 10 phút” đi tiếp tới lịch sử và AI. “Tạm dừng nhạc” có thể phải chờ lỗi khóa, mạng hoặc nhà cung cấp rồi mới được thử qua trình phát.

Chat và Mini Chat dùng chung `MiniChatPanel`. Sau khi bấm **Gửi**, kể cả với bản chép mic, Z kiểm tra phiên và thẻ cũ, nhận diện lệnh rồi trả kết quả trên thẻ cục bộ. Lệnh rõ không cần khóa AI. Mở thẻ kết quả không chạy lại lệnh. Người dùng có thể gửi tiếp hoặc bấm **Xong**.

| Trạng thái | Cách xử lý |
|---|---|
| Đang sửa thẻ | Giữ luồng sửa và xác nhận. Lệnh khác không âm thầm thay thẻ đang chờ. |
| Phiên dịch hoặc dịch một câu | Giữ luồng dịch, không thực hiện ví dụ. Nếu đồng thời bật Máy tính, giữ nguyên nháp và hướng dẫn tắt Máy tính để dịch. |
| Nội dung tài chính | Giữ kiểm tra của MoneyFlow trước lệnh điện thoại. Câu ghép chi tiêu vẫn cần xác nhận. |
| Máy tính | Lệnh điện thoại rõ chạy ngay trên máy. Yêu cầu chỉ đích PC tiếp tục theo luồng Z Desk. |
| Tách lệnh | Lệnh đơn vẫn hoạt động khi tắt. Câu ghép cần gửi riêng khi tắt. Khi bật, tối đa ba việc, giữ thẻ xác nhận cho thay đổi và cách đọc tự động đối với thẻ chỉ xem. |
| Phủ định, điều kiện, trích dẫn, ví dụ | Không thực thi nội dung được nhắc tới. Câu hỏi thông thường tiếp tục dùng trợ lý như trước. |
| Lỗi công cụ | Hiện lỗi cục bộ, hướng dẫn bật quyền hoặc mở PetServe nếu cần. Nếu chưa biết kết quả, kiểm tra trước khi gửi lại. Không tự thử lại hay chuyển cho AI hoặc PC. |

## 1B · Cách dùng

| Gửi cho Z | Kết quả mong đợi |
|---|---|
| “Z ơi, hẹn giờ 1 phút 30 giây” | Bắt đầu 90 giây. Nếu đang đếm, giữ nguyên bộ cũ. |
| “dem nguoc 10 phut”, “đếm ngược mười phút”, “Đếm ngược 10p” | Cùng hiểu là 600 giây. “10p” đứng riêng không phải lệnh. |
| “Đếm ngược 10”, “10 phút hay 20 phút” sau lệnh đếm | Hỏi lại. Gửi lại lệnh đầy đủ với một thời lượng rõ ràng. |
| “Bộ đếm còn bao lâu?” | Đọc trạng thái Android, kể cả khi đã đóng thẻ. |
| “Còn bao lâu?” | Chỉ dùng thẻ đếm vừa thành công trong cùng phiên, chưa hết hạn 10 phút và chưa có tin nhắn xen vào. Kiểm tra lại Android. Nếu không đủ ngữ cảnh hoặc hết giờ, hỏi lại. |
| “Hủy bộ đếm” | Đọc mã hiện tại, kiểm tra phiên trước khi hủy. Android từ chối mã cũ. Gửi riêng lệnh hủy hoặc câu hỏi rút gọn khi đang ghép nhiều việc. |
| “Xem báo thức”, “Liệt kê báo thức đang bật”, “Xem báo thức tắt” | Hiện giờ, tên và Bật/Tắt. Chỉ đọc, không đụng chuông đang reo. Đặt, sửa, tắt, xóa vẫn dùng luồng cũ. |
| “Mở nhạc”, “Tạm dừng nhạc”, “Tiếp tục nhạc”, “Dừng nhạc” | Dùng trình phát có sẵn. Tạm dừng giữ vị trí. Dừng thực hiện thao tác dừng hẳn của trình phát. |
| “Bài trước”, “Bài sau”, “Phát ngẫu nhiên”, “Tắt phát ngẫu nhiên” | Điều khiển danh sách trên máy. |
| “Phát bài Đêm Mưa” | Giữ tên gốc. Ưu tiên khớp toàn bộ, chỉ phát khi có một kết quả. Trùng tên thì hỏi lại. Tải nhạc giữ luồng cũ. |

## 1C · Tệp và giao diện ghép

| Tệp | Vai trò |
|---|---|
| `lib/features/actions/plan.dart` | `Planner.parse` giữ chữ ký. `Plan.immediate` mặc định false cho thẻ cũ. Thêm `Kind.cancelCountdown`, `Stage.clarify` và `Stage.failed`. |
| `lib/features/actions/offline_commands.dart` | Phần mới thuộc `plan.dart`. `OfflineCommands.read(String)` trả `StepDraft?`, không tự thực thi. Dùng chung với câu ghép và sửa lệnh nhạc. |
| `lib/features/actions/coordinator.dart` | `ActionRunner.runImmediate(plan, previous, enabled: …, lastMessageId: …)` trả thẻ kết quả hoặc null khi không còn quyền thực hiện. Dùng chung công cụ điện thoại với thẻ ghép. |
| `lib/features/actions/action_card.dart` | Kiểm tra lệnh nhạc khi sửa và hiển thị câu hỏi cục bộ. |
| `lib/features/pet_overlay/widgets/mini_chat_panel.dart` | Định tuyến trước lịch sử, PC và mô hình. Giữ ngoại lệ tải nhạc ở luồng xử lý lỗi AI. |
| `lib/features/alarm/domain/countdown_tool.dart` | `CountdownTool.inactive` và kiểm tra mã bộ đếm. Không đổi kênh Android. |
| `lib/features/music/music_commands.dart` | `parseMusicCommand(text, preserveTitle: true)` cho lệnh trên máy. Mặc định giữ giao diện đã có. Trả `NO_PLAYER` khi chưa mở trình phát. |
| `lib/features/music/local_music.dart` | Kiểm tra khớp duy nhất trước khi phát theo tên. |
| `test/mini_chat_regressions_test.dart` | Kiểm tra lỗi Claude với câu trò chuyện cần AI. Các ca mới kiểm tra tạm dừng trước AI và đường dự phòng tải nhạc. |
| `test/offline_commands/commands_test.dart` | Bộ đọc, SQLite, dữ liệu giả của Android, trình phát và đổi phiên. |
| `test/offline_commands/chat_test.dart` | Hai cấu hình cửa sổ, mic, giả lập đồng hồ, kênh Android, AI, Drive, PC và cầu nhạc. |
| `docs/owner/parallel/offline_commands.md` | Phiếu này, dùng làm đầu vào cập nhật tài liệu chung. |

### Quyền và dữ liệu

Không thêm quyền, dịch vụ, thư viện, bảng dữ liệu, khóa hay chi phí API cho lệnh trên máy. Không thay nhà cung cấp, hạn mức, giao thức PC, mic, menu giữ Z, manifest, mã phiên bản hoặc khóa ký. Không gọi AI, Drive, Z Desk hay tài khoản thật khi kiểm thử.

Khi bật Tách lệnh, nội dung và kết quả thẻ có thể gồm tên bài hoặc nhãn báo thức. Thẻ dùng ô SQLite cục bộ `action_slot` có sẵn, hết hiệu lực sau 10 phút. Khi tắt, thẻ chỉ ở bộ nhớ cửa sổ. Không đưa lệnh và kết quả vào lịch sử hay nhật ký đồng bộ. Bộ đếm thật do Android quản lý riêng. Đóng thẻ không hủy bộ đếm.

Chặn bấm lặp tại cửa sổ, khóa theo phiên qua `IsolateNameServer` khi đang chạy và đối chiếu bản thẻ SQLite trước khi ghi khi tách đang bật. Kiểm tra lại phiên, phiên dịch và mã tin cuối. Nếu một tác động đã tới Android rồi mới đổi phiên, Z không tự hoàn tác hay chạy lại.

## Kết quả kỹ thuật trên nhánh riêng

Dùng Flutter 3.50.1, Dart 3.14.0 và bộ phụ thuộc ngoại tuyến theo tệp khóa. Dữ liệu kiểm thử đều là dữ liệu mẫu. Số ca ở từng nhóm có thể nằm trong bộ tổng, không cộng dồn.

| Ca 1A–1C | Quan sát |
|---|---|
| 10 cách viết thời lượng | Đạt. 90 giây, 600 giây, 1.500 giây, 3.723 giây và 65 giây đúng theo câu nhập, có dấu và không dấu. |
| Thiếu, lặp, đảo đơn vị, số âm, thập phân, tràn số hoặc nhiều lựa chọn | Đạt. Không có bước được chọn để chạy. |
| Câu thường, số viết tắt đứng riêng, chỉnh báo thức, đích PC, tải nhạc | Đạt. Không bị lấy làm lệnh điện thoại mới. |
| Phủ định, điều kiện, trích dẫn, phiên dịch, câu có tiền và giới hạn ba việc | Đạt. Không có tác động trực tiếp ngoài ý muốn. Chi và mở nhạc cần xem lại trên thẻ. |
| Phát, tạm dừng, tiếp tục, dừng, trước/sau, ngẫu nhiên, tên gốc | Đạt. Tên còn dấu, không tự chọn bài đầu khi trùng, thông báo nếu không tìm thấy. |
| Hai bộ điều phối dùng cùng SQLite | Đạt. Một lần bắt đầu, từ chối thẻ cũ, giữ nguyên 600 giây khi tạo thêm. Đổi mã A sang B ngay trước hủy giữ được B. Không có tin nhắn hoặc dòng chờ đồng bộ. |
| Đổi phiên lúc chờ Android, bật và tắt Tách lệnh | Đạt. Không tạo bộ đếm hay lưu kết quả sang phiên mới. |
| Chat và Mini Chat × có/thiếu khóa × có/mất mạng, Máy tính bật | Đạt 8 tổ hợp. Bấm hai lần chỉ có một lần tạo, một lần hủy. Sau 15 giây còn 75 giây. Mỗi lượt cục bộ có 0 lần đọc khóa, gọi mô hình, truy cập Drive, gửi PC, ghi chat hay báo đồng bộ. Việc PC riêng được chuyển đúng một lần. |
| Mic giả trên cả hai cửa sổ khi tắt Tách lệnh | Đạt. Bản chép chờ Gửi, chạy một lần, không ghi thẻ vào SQLite. Câu ghép yêu cầu gửi riêng. |
| Thiếu quyền thông báo hoặc báo thức chính xác, chưa mở trình phát | Đạt. Thông báo cụ thể trên thẻ, không chuyển câu cho mô hình. |
| Ba việc và sửa thẻ đang chờ | Đạt. Có nút xác nhận ba việc. Gõ lệnh mới không tự chạy hoặc ghi đè. |
| Phiên dịch, dịch một câu và trò chuyện | Đạt. Yêu cầu dịch không có công cụ nhạc hay đếm. Không đưa nhãn báo thức sang AI. Khi bật Máy tính, giữ bản nháp dịch. |
| Đổi cửa sổ và hết giờ | Đạt. Hiện kết quả cũ một lần, đọc lại trạng thái, hỏi lại khi bộ đếm đã hết. |
| Hỏi rõ thời gian còn lại và lọc báo thức | Đạt. Chỉ gọi getCountdown và listAlarms, không gọi lệnh tắt chuông. |
| Bấm đôi qua cầu nhạc giả | Đạt. Tên chính xác, tên mơ hồ, tạm dừng và tải nhạc đều nhận đúng một yêu cầu. Chỉ tải nhạc còn dùng đường dự phòng sau lỗi thiếu khóa. |

### Lệnh kiểm tra và bằng chứng

Dùng `flutter pub get --offline --enforce-lockfile` cho ứng dụng, Z Mini, Z def và PetServe Station. Không có thay đổi tệp khóa. Các lệnh Flutter sau đó chạy với `--no-pub` và giới hạn số tiến trình để tiết kiệm RAM.

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze` | Không phát hiện vấn đề. |
| `flutter test test/offline_commands` | 37/37 đạt. Trong đó có 17 ca đọc lệnh và thực thi, 20 ca widget. |
| Sáu tệp hồi quy bên dưới | 112/112 đạt. |
| `Z_ACTION_PREVIEW=… flutter test` | 547/547 đạt. Đã xem ảnh thẻ mẫu ở chiều rộng 332 dp. |
| `flutter test packages/moneyflow/test` | 115 đạt. Ca chụp giao diện mặc định bỏ qua đã chạy riêng và đạt với `MONEYFLOW_CAPTURE_DIR` và `MONEYFLOW_CAPTURE_FONT`. Tổng 116 ca. Có cảnh báo debug của Drift về nhiều đối tượng MoneyStore trong bộ thử. |
| `node --test apps_script/*.test.cjs` | 17/17 đạt bằng dữ liệu thử. |
| Android, ứng dụng | 16/16 đạt, gồm CountdownTest 4, AlarmMethodHandlerTest 2 và VoiceBridgeTest 10. |
| Android, cửa sổ nổi | 17/17 đạt sau khi nạp Mockito từ đầu, gồm EdgePolicyTest 5, FlutterOverlayWindowPluginTest 3 và OverlayServiceTest 9. Kết quả XML cuối cùng của cả 6 bộ có 33 ca, 0 lỗi, 0 bỏ qua. |
| APK debug ARM64 | Đạt. Đã kiểm tra gói. Không cài thiết bị. |
| APK debug mặc định cho nhiều kiến trúc | Chưa đạt. Sau khi giải phóng dung lượng và có bản ARM64, lần thử lại bằng `flutter build apk --debug --no-pub` dừng với lỗi `Gradle build daemon disappeared unexpectedly`. Chưa xác định chính xác nguyên nhân. Cần chạy lại trên môi trường có đủ tài nguyên trước khi kết luận cho ARMv7 và x86_64. |
| Git | Kiểm tra khoảng trắng, tệp thêm mới và áp dụng trên checkout sạch đúng SHA nền. So sánh cây Git sau khi áp dụng và kiểm tra đảo bản vá. |

Sáu tệp hồi quy được chạy cùng nhau bằng lệnh sau.

```sh
flutter test --no-pub --concurrency=1 test/actions_test.dart test/mini_chat_regressions_test.dart test/alarm_test.dart test/music_commands_test.dart test/tasks_test.dart test/tasks_moneyflow_test.dart
```

### Môi trường Android và cách chạy lại

Dùng JDK 21, Gradle 9.5.0 và Android SDK 35/36. Kiểm thử Android với Robolectric dùng API 34. Kho phụ thuộc tạm thời không phản hồi khi tải `androidx.test:monitor:1.8.0`. Chạy lại sau khi khôi phục kết nối. Các thiết lập mạng, chứng chỉ môi trường, SDK và bộ nhớ đệm chỉ phục vụ kiểm thử, không đi kèm bản vá.

Trong môi trường thử, JVM không cho Mockito tự gắn vào tiến trình. Lần đầu chạy được bộ overlay có 5 ca đạt và 12 ca lỗi khởi tạo MockMaker. Để tái hiện cách chạy lại, dùng tệp khởi tạo Gradle tạm ngoài kho, thay đường dẫn bên dưới bằng JAR Mockito 5.21.0 từ chính bộ phụ thuộc thử. Tệp này chỉ cấu hình tiến trình kiểm thử overlay. Giữ nguyên toàn bộ kiểm tra và mã sản phẩm.

```groovy
allprojects {
  if (path == ':flutter_overlay_window') {
    tasks.withType(org.gradle.api.tasks.testing.Test).configureEach {
      jvmArgs "-javaagent:/path/to/mockito-core-5.21.0.jar"
    }
  }
}
```

```sh
(cd android && ./gradlew :app:testDebugUnitTest --tests '*CountdownTest*' --tests '*AlarmMethodHandlerTest*' --tests '*VoiceBridgeTest*' :flutter_overlay_window:testDebugUnitTest -I ../../test-mockito.gradle)
flutter build apk --debug --no-pub
```

Bản debug ban đầu thiếu chỗ cho thư viện gốc và thiếu CMake 3.22.1 trong SDK thử. Đã tách thư mục trung gian, sử dụng bản CMake 3.22.1 có sẵn rồi chạy `flutter build apk --debug --no-pub --target-platform android-arm64` thành công. Đã kiểm tra tính toàn vẹn ZIP, mã phiên bản 4072, tên phiên bản 2.31.0 và hai thư viện Flutter, SQLCipher cho ARM64. Đây là kiểm tra gói, chưa khởi chạy trên điện thoại. Các cảnh báo plugin Kotlin/Gradle cũ và Java trong dự án không được xử lý ở đợt này.

## Ghép sau khi được duyệt riêng

Mốc đối chiếu bên trên chỉ chứa mã đã có trên main tại thời điểm giao việc. Lúc rà soát, #126 và #120 là PR nháp đang mở. Không lấy mã của hai PR vào bản này. Khi ghép, kiểm tra lại main, trạng thái PR và phần giao nhau ở Mini Chat, định tuyến AI, bộ nhớ và bảo vệ dữ liệu sức khỏe.

1. Chờ đủ bốn kết quả và phê duyệt ghép. Tạo nhánh cục bộ `integration/petserve-parallel` trên checkout riêng từ đúng SHA nền. Áp dụng theo thứ tự **1 → 2 → 3 → 4**.
2. Với nhóm 1, dùng `git cherry-pick` nếu đã có đối tượng commit trong cùng Git. Nếu chuyển giữa hai môi trường, đặt bản vá bên ngoài kho và dùng hai lệnh dưới đây từ thư mục gốc sạch. Chọn một cách để tránh áp dụng hai lần.
3. Khi nhóm 2–4 đã có mã, đối chiếu điểm vào Hôm nay, Ghi chú riêng và Thống kê. Chặn nội dung riêng trước lịch sử, AI, Drive và PC. Giữ thứ tự bảo vệ dữ liệu, trình dịch, luồng tài chính và các thẻ dở. Không nhập màn hình hoặc thư viện của nhóm khác vào bản độc lập.
4. Chạy lại kiểm tra toàn bộ trên nhánh ghép, gồm MoneyFlow, Android, hai engine, các đường dẫn mới và khả năng xử lý ngoại tuyến. Ghi riêng kết quả bản ghép.

```sh
git apply --check --binary ../01-offline_commands.patch
git am ../01-offline_commands.patch
```

SHA gốc của bản giao nằm ở dòng đầu của tệp patch. Sau `git am`, dùng SHA của commit vừa tạo trong kho đích để hoàn tác.

## Tắt hoặc quay lại

Tắt Tách lệnh chỉ tắt xử lý câu ghép. Lệnh đơn vẫn hoạt động theo phiếu duyệt. Đóng thẻ kết quả bằng **Xong** trước khi quay lại bản cũ, hoặc đợi thẻ hết hạn. Dùng `git revert <SHA-commit-1>` trên nhánh cần hoàn tác. Nếu mới áp dụng vào thư mục làm việc bằng `git apply` và chưa commit, kiểm tra bằng `git apply -R --check ../01-offline_commands.patch` rồi mới đảo bản vá. Không xóa dữ liệu, đặt lại kho, gỡ ứng dụng hay thay khóa ký. Bộ đếm Android có sẵn vẫn độc lập với thẻ.

## Đề nghị cập nhật tài liệu chung khi ghép

- **ROADMAP và DECISIONS** · 1A–1C đã được duyệt và triển khai độc lập trên 2.31.0+4072. Đợi thử máy và phản hồi của chủ dự án. Chưa duyệt tự động hóa hay tích hợp.
- **SYSTEM và Z-DIEU-PHOI** · Lệnh điện thoại được kiểm tra cục bộ trước khi ghi chat, gửi qua Z Desk hoặc gọi AI. Không tự gọi lại khi chưa biết kết quả. Tiếp tục bảo vệ dữ liệu tài chính và các nguồn riêng.
- **UX, V1.2 và V1.4** · Chạm đúp Z để mở Mini Chat, gõ hoặc đọc rồi bấm Gửi. Phân biệt tạm dừng với dừng nhạc. Dùng câu hỏi rõ về bộ đếm khi không còn ngữ cảnh.
- **VALIDATION** · Giữ các ca kiểm tra hai cửa sổ, bấm đúp, sai mã, thiếu quyền, ngắt mạng, thẻ đang sửa, phiên dịch và hàng đợi trống. Bổ sung đối chiếu thiết bị sau khi có quyền thử.

## Chờ thử trên điện thoại

Chưa cài APK hoặc chạy kiểm thử tích hợp có thể làm chuông thật reo. Hai cấu hình widget và hai bộ điều phối dùng chung SQLite chưa thay thế kiểm tra hai engine Android thật. Cần thử mở lạnh, thu nhỏ rồi mở lại, khóa màn hình, đổi cửa sổ, khởi động lại, cấp hoặc từ chối từng quyền, báo thức chen ngang, bản chép mic, trình phát và dữ liệu sẵn có. Chỉ dùng máy thử được phép. Chưa xác nhận độ trễ, pin hoặc nghiệm thu của chủ dự án.

**Thử nhanh** · Trên máy thử có bản vá và đã cấp quyền, tắt mạng, chạm đúp Z, gửi “Đếm ngược 1 phút” → “Còn bao lâu?” → “Hủy bộ đếm”. Kiểm tra chỉ có một bộ đếm, thời gian giảm và lệnh hủy thành công.
