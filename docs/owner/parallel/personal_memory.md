# Nhóm 3 · Ghi chú riêng và đọc chữ từ ảnh

Nhánh `feature/personal-memory` dựa trên `ef6c4a6ab09a8df799ad46ad528be68be0a5f205`, Z 2.31.0+4072. Chủ dự án duyệt làm cục bộ, OCR đóng gói sẵn, chỉ lưu sau xác nhận. Chưa nối điều hướng chung, phát hành hoặc thử máy thật.

## Nối vào ứng dụng chính

AI 1 giữ `lib/main.dart`, các đường điều hướng, chat và tài liệu chung. Không cần thay pubspec, manifest hay cơ sở dữ liệu cũ. Giữ `AlarmHost` ngoài navigator để báo thức luôn được ưu tiên. Chỉ cho xem sổ trong app chính đã mở khóa.

```dart
import 'package:petserve/features/personal_memory/personal_memory_screen.dart';
import 'package:petserve/features/share_capture/memory_share_host.dart';

// Trong _PetserveAppState, dùng đúng khóa của MaterialApp.
late final _privateShares = MemoryShareHost(_navigatorKey);
// Thêm _privateShares.attach() sau super.initState().
// Thêm _privateShares.dispose() trước super.dispose().

// Nút Ghi chú riêng ở màn chính
await _navigatorKey.currentState!.push<void>(
  MaterialPageRoute(builder: (_) => const PersonalMemoryScreen()),
);
```

Gắn cầu nối một lần vào engine chính. Không gắn trong overlay, engine tác vụ nền hay MoneyFlow. Kênh `petserve/private-share` lấy yêu cầu chờ sau khung hình đầu tiên và khi có sự kiện `available`. App chưa gắn cầu nối vẫn có hộp xác nhận Z Desk cũ sau sáu giây với ảnh hoặc link được hỗ trợ. Không tự xếp hàng gửi.

### Câu lệnh riêng

Kiểm tra chuỗi đầu vào gốc ở cả chat chính và Mini Chat **trước** lưu tin, log, gọi AI, đồng bộ hoặc chạy bộ xử lý lệnh chung. Đưa người dùng về app đã mở khóa khi cần. Nếu chưa chuyển được từ overlay, giữ nội dung cục bộ trong bộ nhớ và báo cho người dùng mở sổ. Không đặt nội dung vào URL, log, lịch sử, hàng đợi PC, thông báo, tệp hay bộ nhớ chung Drive. Nếu chuông đang reo, nhường chuông trước. Không đưa dữ liệu OCR vào bộ đọc lệnh.

```dart
final note = privateNoteCommand(rawText);
if (note != null) {
  // Tại app chính khi đã mở khóa và hết báo thức.
  await _navigatorKey.currentState!.push<void>(
    MaterialPageRoute(builder: (_) => PersonalMemoryScreen(
      draft: note.draft, query: note.query,
    )),
  );
  return;
}
```

- `PersonalMemoryScreen()` mở danh sách. `draft` và `query` đều là `String?`, dùng tối đa một giá trị. `draft` mở bản nháp chưa lưu, `query` điền sẵn từ khóa tìm. Cầu nối chia sẻ dùng thêm `initial`, `source` và `onClose` để chỉnh nội dung trong cùng phiên.
- `Ghi chú riêng giấy tờ ở ngăn kéo` mở bản nháp. `Tìm ghi chú giay to` và `Tìm ghi chú thay dầu` mở kết quả. Từ khóa tìm có thể không dấu. Tiền tố lệnh dùng tiếng Việt có dấu, không phân biệt hoa thường. `ghi nhớ` giữ đường Drive hiện có. Nếu AI 1 bổ sung biến thể tiền tố thì cũng phải chặn trước khi ghi chat.

## Tệp và hành vi

| Tệp | Vai trò |
| --- | --- |
| `lib/features/personal_memory/note_store.dart` | SQLite riêng, giao dịch, khóa tìm chuẩn hóa, kiểm tra trùng và phiên bản |
| `lib/features/personal_memory/personal_memory_screen.dart` | Mở danh sách, lọc, tìm, đọc lệnh riêng và mở nháp |
| `lib/features/personal_memory/note_editor.dart` | Thêm, xem, sửa, xóa có xác nhận, cập nhật mục trùng hoặc giữ cả hai |
| `lib/features/share_capture/memory_share_host.dart` | Nhận yêu cầu Android, xem, hủy, sửa và lưu |
| `lib/features/share_capture/image_selection.dart` và `receipt.dart` | Vùng chọn theo tỉ lệ và gợi ý hóa đơn |
| `android/app/src/main/kotlin/com/trungtn87/petserve/` | `MainActivity.kt` nhận intent, `MemoryShares.kt` kiểm soát phiên, `NoteImage.kt` đọc ảnh và OCR, `TransferFiles.kt` dùng lại quy tắc link và đường chuyển cũ |
| `android/app/build.gradle.kts` | Kho JitPack giới hạn theo module, phụ thuộc OCR bản standard |
| `android/app/src/main/assets/personal_memory/` | `tessdata/vie.traineddata`, `NOTICE.txt` và `LICENSE.txt` |
| `test/personal_memory/` | `note_store_test.dart` và `screen_test.dart` |
| `android/app/src/test/kotlin/com/trungtn87/petserve/MemoryShareTest.kt` | Kiểm thử ảnh, phiên chia sẻ và đường Z Desk |
| `docs/owner/parallel/personal_memory.md` | Phiếu ghép và bằng chứng |

### Sổ trên máy

`z_private_notes.db` nằm trong thư mục cơ sở dữ liệu riêng của ứng dụng, schema 1, không có mã hóa riêng. Không sao lưu tự động, không đồng bộ. Gỡ app hoặc xóa dữ liệu app làm mất sổ. Không tuyên bố chống trích xuất trên máy đã root. Không sửa `petserve.db`, MoneyFlow hay dữ liệu Drive. Bật `secure_delete` cho kết nối của sổ. Việc xóa không bảo đảm xóa vật lý khỏi mọi lớp lưu trữ của thiết bị.

Hỗ trợ ghi chú, đường dẫn, vị trí đồ vật, tài sản, bảo hành và bảo dưỡng. Lưu nguyên nội dung, tiêu đề, nhãn, loại, nguồn, ngày ghi nhận, hạn, km, ID, bản sửa và thời điểm tạo/sửa. Không tự hẹn giờ. Tìm bằng `foldVietnamese`, khớp tất cả từ, ưu tiên tiêu đề rồi nhãn, nội dung, thời điểm sửa. Có chỉ mục loại, thời điểm và tiền tố nội dung để dò trùng. Dùng tham số SQL. Tìm chuỗi con vẫn cần quét văn bản. Đã thử 1.000 mục ngắn, chưa đo với kho lớn toàn văn bản dài.

Một thao tác tạo dùng lại một ID. Nội dung trùng sau chuẩn hóa sẽ hỏi trước. Cập nhật và xóa kiểm tra phiên bản, không phục hồi mục đã bị xóa. Danh sách kiểm tra thay đổi từ kết nối khác mỗi hai giây khi đang xem và nạp lại khi trở lại app. Mục đã xóa biến mất, bản chỉnh sửa cũ không thể ghi đè bản mới.

### Chia sẻ và OCR ngoại tuyến

- Văn bản tối đa 50.000 ký tự, URL web đơn được nhận diện là đường dẫn. Một ảnh dùng URI `content://` tạm do Android cấp. Không mở thư viện hay đọc clipboard nền. Nhiều tệp tiếp tục dùng Z Desk. Đường Desk chỉ nhận bản gốc sau thao tác rõ ràng của người dùng, độc lập với lưu ghi chú.
- Kiểm tra loại ảnh, tối đa 12 MiB, 80 triệu điểm ảnh nguồn, thu nhỏ theo lũy thừa hai về cạnh dài khoảng 2.400 px, chỉnh hướng EXIF. Khoanh vùng hoặc bấm **Chọn cả ảnh** trước khi đọc. Làm tròn vào trong, đưa ảnh cắt vào Tesseract. Không có tệp ảnh tạm. Bản xem trước ở RAM, giải phóng khi đóng. Nếu có lỗi, hủy hoặc bị ngắt, không tự gửi hay ghi. Ảnh gốc không thay đổi.
- Hỗ trợ yêu cầu đến khi mở lạnh hoặc app đã chạy, cấp mã phiên và nhận một lần. Khi đang xử lý, yêu cầu khác có thông báo để chia sẻ lại. Xoay máy giữ vùng chọn dưới dạng tỉ lệ. Báo thức thu hồi phiên và đóng cả hộp thoại của phiên đó. Nếu hệ điều hành kết thúc tiến trình, bản nháp chưa lưu mất đi. Không phát lại tự động.
- OCR dùng `cz.adaptech.tesseract4android:tesseract4android:4.9.0` của [Tesseract4Android](https://github.com/adaptech-cz/Tesseract4Android/tree/4.9.0) tải khi build và mô hình [tessdata_fast 4.1.0](https://github.com/tesseract-ocr/tessdata_fast/blob/4.1.0/vie.traineddata). Apache 2.0. Android SDK tối thiểu của thư viện 21, Z vẫn 26. Chỉ mô hình được chép từ APK vào `noBackupFilesDir/tess-fast-4.1.0/tessdata/` khi cần. Tệp mô hình 531.275 byte, SHA-256 `79df64caf7bcfb2a27df5042ecb6121e196eada34da774956995747636d5bfa1`.
- Trong APK debug đã đo, bốn thư viện native mỗi kiến trúc và ba tệp tài nguyên OCR chiếm tổng 21.411.463 byte cho ARMv7, ARM64 và x86-64. Riêng ARM64 cộng tài nguyên chiếm khoảng 7,95 MB. Các tệp native lưu không nén nên lớn hơn dự kiến 13 MB nén. Đây là dung lượng tệp OCR trong APK debug, chưa đo chênh lệch bản phát hành. Manifest đã gộp giữ `allowBackup=false`. Manifest OCR chỉ khai báo SDK 21, không thêm quyền. Z có sẵn quyền mạng cho các phần cũ. Mã sổ và OCR không có bước tải trên máy người dùng hoặc gọi dịch vụ ngoài.
- Nếu điểm tin cậy trung bình của Tesseract dưới 75/100, hiển thị cảnh báo, không đề xuất trường. Đây là quy tắc của giao diện. Điểm này không cho biết xác suất chính xác. Chỉ gợi ý tên, ngày hợp lệ và tổng khi rõ và duy nhất. Kiểm tra lại từng số. Không tự tạo giao dịch, việc, lệnh hay báo thức. Chỉ ghi sau nút **Lưu trên máy**.

## Kiểm tra bằng dữ liệu giả

Flutter 3.50.1, Dart 3.14.0, JDK 21. Đã cài phụ thuộc phục vụ kiểm tra trên máy phát triển. Không chạy dịch vụ thật hoặc cài APK lên thiết bị.

| Phép thử | Kết quả |
| --- | --- |
| Sổ SQLite với 1.000 mục | Cùng bốn kết quả đúng thứ tự. Trung vị chín lần ở lượt riêng trên Linux là 0,949 ms cho `thay dầu` và 0,908 ms cho `thay dau`. Số đo thay đổi theo tải máy |
| Tiếng Việt, dữ liệu cũ | Hoa thường, dấu tổ hợp, đ/d, nhiều dấu cách, từ lặp, ký tự SQL, bộ lọc đều đạt. Mở tệp chat bằng kho hiện hữu và kiểm tra hội thoại, hàng đồng bộ, xóa chat độc lập |
| Đồng thời | Hai kết nối, cập nhật phiên bản cũ, xóa cũ, lưu hai lần, chọn mục trùng, xác nhận xóa, đóng mở lại |
| Giao diện thử | Bản nháp, hủy, nhập tay, chia sẻ lạnh/ấm, nhận lặp, đồng ý chuyển Desk riêng, mất quyền, ngắt do báo thức, khoanh vùng, xoay màn hình, cảnh báo mờ, hủy và chỉ lưu chữ sửa. Kênh Android được mô phỏng trong các ca Flutter |
| OCR thật ngoài Android | Tesseract 5.5.0 trên Linux, `-l vie --psm 6` với chính mô hình trong APK. Ảnh hóa đơn giả 1.150 × 600, cắt từ y = 130 đến 560. Đọc đúng ba dòng “CỬA HÀNG MẪU”, “Ngày 20/10/2026”, “Tổng tiền 125.000 đ”. Không có dấu thử `NGOAI-VUNG-XYZ`. Ảnh làm mờ sigma 6 đọc sai ngày, tổng thành 125 009 đ. Theo dõi `strace -f -e trace=network` không thấy lệnh gọi mạng của lần đọc mẫu rõ trên Linux. Chưa kiểm tra thư viện JNI trên điện thoại |
| Phân tích tĩnh và hồi quy | `flutter analyze --no-pub` sạch. `flutter test --no-pub -j 3` đạt 517 ca, ca chụp Mini Chat có điều kiện chạy ở lượt ghép. `node --test apps_script/*.test.cjs` đạt 17/17 |
| Sổ tay và hồi quy liên quan | `Z_NOTES_PREVIEW=build/notes flutter test --no-pub test/personal_memory test/memory_repository_test.dart test/drive_memory_test.dart test/desk_background_test.dart` đạt 32 ca gồm 9 ca nhóm 3. Tạo thư mục ảnh trước |
| Ghép thử mã hai nhóm trên mốc sạch | Phân tích tĩnh các tệp mới sạch. `Z_ACTION_PREVIEW=build/previews/action.png flutter test --no-pub test/personal_memory test/personal_insights test/action_preview_test.dart` đạt 25/25, gồm ca chụp Mini Chat. Chưa thay tệp điều hướng của AI 1 |
| Kiểm thử Android | Robolectric API 34 đạt 5/5. `./gradlew :app:testDebugUnitTest --tests '*MemoryShareTest' --tests '*TransferJobTest' -Ptarget-platform=android-arm64` trong `android`. Thử nhận đúng một lần, link thường và Desk, nhiều tệp, tệp trống hoặc quá cỡ, URI không đọc được, mô hình đóng gói, ảnh JPEG xoay 90°, dấu thử bên ngoài không lọt vào ảnh cắt và ảnh gốc không đổi |
| Build | `flutter build apk --debug --no-pub` thành công. Kiểm tra ba kiến trúc trong APK, SHA-256 mô hình, SDK tối thiểu, quyền và cờ sao lưu. Không phát hành hoặc cài lên thiết bị. |

### Sau khi AI 1 ghép

1. Thử ở chế độ máy bay ngay lần đầu trên máy thử đã được phép. Mở **Ghi chú riêng**, nhập “Đã thay dầu xe ở 15.000 km”, chọn Bảo dưỡng và lưu. Tìm `thay dau`, sửa, xóa rồi mở lại. Xóa cuộc trò chuyện phải giữ sổ. Kiểm tra không lộ nháp hoặc truy vấn trong log, AI, chat, đồng bộ, Z nổi và hàng chuyển PC.
2. Chia sẻ văn bản, link thường, link YouTube, một ảnh và nhiều tệp khi app đóng và khi đang mở. Hủy rồi kiểm tra sổ và hàng chờ. Dùng ảnh dọc bị xoay, khoanh vùng hóa đơn có dòng đánh dấu bên ngoài, thử sai quyền, xoay màn hình, mất tiến trình, báo thức và màn khóa. Đối chiếu chữ với ảnh trước khi lưu. Không dùng báo thức đang phục vụ người dùng.
3. Để tắt, bỏ điểm mở, lệnh riêng và cầu nối. Để quay lại hoàn toàn, gỡ các điểm ghép của AI 1 rồi hoàn nguyên riêng bản vá nhóm 3. Sổ riêng đã tạo và mô hình cục bộ có thể nằm lại trong vùng app. Không xóa dữ liệu và không gỡ app để thử quay lại.

**Đề nghị cập nhật tài liệu chung**. Z có sổ riêng ngoài chat và ghi nhớ Drive. Tìm không dấu, sửa và quên từng mục. Chia sẻ chữ hoặc một ảnh từ Android để đọc ngoại tuyến, kiểm tra rồi mới lưu. Hạn bảo hành và số km chỉ là thông tin. Giữ Z Desk cho bản gốc do người dùng chọn gửi. Đánh dấu chờ ghép và thử máy, chưa nghiệm thu sử dụng hằng ngày.
