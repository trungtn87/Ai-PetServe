# Bàn giao thay đổi PetServe ngày 11/12/2026

Mã nguồn được sửa trực tiếp tại `D:\Petserve\v1`. Thư mục này không có Git nên không có branch, SHA commit, remote hay PR để đồng bộ. Bản sao trước khi sửa nằm tại `D:\Petserve\backups\v1-before-20261211`; APK arm64 dùng đối chiếu được giữ ở `baseline-arm64-release.apk` trong thư mục đó. Không sửa mã nguồn trong `D:\11Ship-main`.

## Phạm vi đã triển khai

1. Mini Chat dùng `PopupMenuButton` chuẩn Flutter, thứ tự `Vào app`, `Xóa hội thoại`, đứng trước nút thu gọn. Chat trong app chỉ có mục xóa. Vùng kéo nằm riêng ở phần tiêu đề. Overlay giữ controller bản nháp khi thu gọn. Plugin Android cục bộ được đăng ký cho cả hai Flutter engine; đưa task có sẵn lên trước hoặc mở launcher khi chưa có task. Chỉ trả thành công sau khi MainActivity resume; lỗi hoặc hết thời gian chờ 4 giây giữ chat mở.
2. Tổng quan có một nút toàn hàng, đổi nhãn Hiện/Ẩn và nhãn đang xử lý, chặn gọi lặp. Dùng lại luồng xin quyền. Đọc trạng thái Android trước/sau thao tác, chờ service dừng khi ẩn và đọc lại khi app resume.
3. Drive phân biệt thiếu `memoryCore` với chuỗi rỗng. Chuỗi rỗng xóa cache; request thất bại hoặc thiếu trường giữ cache. Các trường cấu hình còn lại giữ quy tắc merge trước đây. Cả app và overlay reload cấu hình trước request Gemini.
4. Các điểm xóa gọi chung `ConversationEvents.clear`. SQLite nâng từ schema 1 lên 2 bằng cách thêm bảng phiên, không xóa bảng lịch sử. Xóa tin và tăng phiên nằm trong cùng transaction. Ghi phản hồi cũng kiểm tra phiên và insert trong cùng transaction. Bridge và stream cục bộ cập nhật chat đang mở; kiểm tra SQLite mỗi 500 ms khi chat mở giúp khôi phục nếu mất thông báo. Request thuộc phiên cũ không khóa lượt gửi mới và không được ghi lại.
5. Webhook và đích redirect phải HTTPS. 301/302/303 chuyển sang GET không body/token. 307/308 giữ method/body hiện tại chỉ khi cùng scheme, host và port; sau GET không chuyển lại thành POST. Chặn đích không hợp lệ trước request tiếp theo.
6. Apps Script ghi riêng ô nội dung task/memory bằng rich text và định dạng văn bản, giữ nguyên kiểu dữ liệu các cột khác. Không triển khai Apps Script trong tác vụ này.
7. Hai repository có `countMessages()`. Nhãn trong Tổng quan và Cài đặt dùng tổng thực; danh sách chat vẫn giới hạn 50 tin.
8. Giữ release ký Android Debug như cấu hình có sẵn. Application ID vẫn là `com.trungtn87.petserve`. Build number tăng lên `4011` vì các APK cũ có versionCode lần lượt 10 (universal), 1010 (armeabi-v7a), 2010 (arm64-v8a), 4010 (x86_64).

## Bằng chứng kiểm tra

- `flutter analyze`: PASS, không có issue.
- `flutter test`: PASS, 60 test, gồm 51 tin rồi xóa hết, migration giữ lịch sử, hai isolate truy cập SQLite, gửi A → xóa → gửi B → A về muộn, hai UI chat đồng bộ, menu ở 332 dp, vùng kéo riêng, giữ bản nháp, lỗi mở app, từ chối quyền, bấm nhanh và trạng thái native trả chậm.
- `node --test apps_script/text_content.test.cjs`: PASS, 3 test với Sheets mock, kiểm tra đọc lại nội dung nguyên văn, không công thức và giữ cột Active là boolean.
- Gemini, Drive và Android channel trong test dùng mock; không gọi dịch vụ thật.
- Log kiểm tra nằm trong `build/flutter-analyze-validation.log`, `build/flutter-test-validation.log`, `build/apk-build-validation.log`. Danh sách SHA-256 mã nguồn nằm trong `build/source-validation-sha256.json`.
- Build local dùng `flutter build apk --release`, với biến môi trường chỉ cho lần chạy `GRADLE_OPTS=-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process` để tránh lỗi cache incremental Kotlin trên máy này. Không nới test hoặc guard. Dependency Windows được liên kết bằng junction trong thư mục ephemeral của Flutter; không đổi thiết lập Developer Mode.

## Chữ ký và APK

Chứng thư APK arm64 cũ và khóa debug dự kiến có cùng SHA-256:

`A2:D8:22:35:3A:0E:0B:85:D1:C5:4E:3D:AE:E2:FC:CB:69:69:B8:BD:98:55:A6:EC:15:F3:AE:32:F2:2B:84:98`

APK bàn giao: `D:\Petserve\v1\build\app\outputs\flutter-apk\app-release.apk`, versionName `1.0.0`, versionCode `4011`. Chứng thư và metadata bản cuối được kiểm tra bằng `apksigner` và `aapt`.

Build cuối PASS; `apksigner verify` PASS và chứng thư bản mới trùng fingerprint ở trên. SHA-256 của file APK: `BA260215F857E0CE2AB9BD325CA39F2B8FE88E9F6AE2E56D2C3ED357D20E60D5`. Postflight xác nhận 58 fingerprint tệp mã nguồn không đổi sau lượt kiểm tra cuối. Các APK split cũ trong thư mục outputs không phải bản bàn giao của tác vụ này.

Chưa trích xuất APK/chứng thư trực tiếp từ điện thoại, nên đối chiếu ở đây dựa trên APK cũ có sẵn trong dự án. Không đổi khóa, không gỡ ứng dụng, không cài APK, không xóa dữ liệu điện thoại, không phát hành, không ghi Drive thật.

## Cần thử trên điện thoại Android

- Đang ở Cài đặt/Nhật ký, ra Home rồi dùng `Vào app` từ overlay: quay lại đúng tab, chat thu thành pet và bản nháp còn khi mở lại. Khi task chính đã đóng, mở mới vào Tổng quan.
- Kiểm tra launcher/đưa task lên trước và giới hạn hoạt động nền của Android/OEM. Nếu không resume được, khung chat phải còn sau thời gian chờ.
- Thử menu, vùng kéo, bàn phím và bố cục 332 dp thực tế; kiểm tra hai vùng nút ⋮ và × không kéo cửa sổ.
- Từ chối rồi cấp quyền overlay, bấm nút Hiện/Ẩn liên tiếp, trở lại app sau thay đổi quyền hoặc service dừng; đối chiếu pet thật với nhãn nút.
- Với Gemini mock hoặc môi trường kiểm thử phù hợp, gửi A từ overlay, xóa ở app, gửi B rồi cho A trả muộn; kiểm tra cả hai UI chỉ giữ lượt B.
- Cài đè và giữ dữ liệu chưa được thực hiện. Nếu APK trên máy không phải APK cùng chứng thư đã đối chiếu, cần xác minh fingerprint trước khi cài. Test Apps Script chỉ dùng mock; chưa kiểm chứng trên Sheets thật theo giới hạn tác vụ.
