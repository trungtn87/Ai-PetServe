# Câu lệnh cho Codex · Lưu số sức khỏe và đường đi lên Drive

Repo `trungtn87/ai-petserve`. Tách nhánh từ main mới nhất. PR "Hỏi Z về sức khỏe trong Chat" (#126) đã vào main tại `4e78f82`, 2.40.0+4081. Hàm đọc bước chân dùng chung là `StepData.read` trong `StepsReader.kt`, kênh chỉ đọc là `HealthChatHandler.kt`. Đọc `AGENTS.md`, `docs/owner/DECISIONS.md`, `SUC-KHOE.md`, `SYSTEM.md`, `G1-GOOGLE.md`, `VALIDATION.md` và mã liên quan.

Owner đã duyệt cả giai đoạn lúc 09:34 ngày 26/12/2026: lưu số sức khỏe lên Drive để theo dõi lâu dài, **lưu cả đường đi**. Ngày 27/12/2026 Owner bỏ công tắc và lời cảnh báo ở phần hỏi trong Chat, nên phần này cũng **không có công tắc, không có hộp hỏi**: đã đăng nhập Google trong Z thì tự lưu. Làm đúng và đủ phạm vi dưới đây.

Một PR nháp, ba commit: (1) giữ số bước và mức xem 12 tháng, (2) lưu lên Drive, (3) lấy lại từ Drive. Không tự merge, không push thẳng main.

**Mục tiêu:** gỡ Z hay đổi máy không mất lịch sử, và xem được nhiều tháng trong Z hoặc trên máy tính.

## Luật không được phá

1. Đã đăng nhập Google trong Z thì tự lưu, không hỏi. Chưa đăng nhập thì không có yêu cầu nào về sức khỏe tới Drive.
2. **Thiếu số trên máy không có nghĩa là xóa.** Chỉ xóa hay để trống trên Drive khi Owner bấm xóa trong Z.
3. Máy mới chưa lấy lại mà đã tự lưu thì số cũ trên Drive phải còn nguyên.
4. Bảng hoặc thư mục bị xóa, vào thùng rác, hay đổi tài khoản Google: báo và dừng. Không tự tạo cái mới, không chép sang tài khoản khác.
5. Không đổi nội dung gửi Gemini hay Claude. Đoạn chat sức khỏe vẫn chỉ trên máy. Không ghi số sức khỏe hay tọa độ vào nhật ký, nội dung lỗi, PR hay ảnh chụp.

## Commit 1 · Giữ số bước và xem 12 tháng

- Hiện số bước chỉ được đọc 30 ngày từ Health Connect rồi bỏ. Thêm `health_days.db` do Android nắm giữ, theo mẫu `SleepDatabase`: ngày, số bước, lần đọc cuối. Ghi ngay trong hàm đọc bước chân dùng chung, nên app và Z nổi đều ghi được.
- Đọc lỗi, mất quyền hay ngày không có trong kết quả thì **không** sửa dòng cũ. Có kết quả mới thì ghi đè, kể cả hôm nay.
- Bước chân, Giờ ngủ và Đạp xe có thêm mức **12 tháng**: 12 cột. Bước và ngủ là trung bình những ngày có số, đạp xe là tổng km. Chạm một cột thấy số và "có số X ngày". Tháng trống không vẽ cột 0. Dùng dữ liệu trên máy, xem được khi không có mạng.
- Không xin quyền đọc nền. Ghi trong `SUC-KHOE.md`: cần mở Z ít nhất một lần mỗi 30 ngày.

## Commit 2 · Lưu lên Drive

### Ở màn Sức khỏe

Cuối màn có một dòng nhỏ **Trên Drive**: "Đã lưu lúc HH:mm", hoặc lý do chưa lưu được bằng lời thường, và nút **Mở bảng**. Chưa đăng nhập Google thì dòng này là nút đi tới chỗ đăng nhập. Không có công tắc, hộp hỏi hay lời cảnh báo.

### Bố cục trên Drive

```
PetServe Z/
  Sức khỏe/
    PetServe Z sức khỏe        (Google Sheet)
    Đường đi/
      2026-12-20 1640.gpx      (mỗi chuyến một tệp)
```

- Dùng quyền `drive.file` đã có và `DriveApiClient`. **Không** dùng hay sửa `GoogleSheetsStore`, `PetServe Z dữ liệu`, `chats/`, `memory/`, `rules/`.
- Ghim tài khoản, thư mục, bảng theo mã, như `ZDefArchive` đang làm. Gắn `appProperties` riêng. Có hai mục trùng tên thì dừng.

**Trang `Theo ngày`:** Ngày, Bước, Ngủ (phút), Đi ngủ, Thức dậy, Nguồn giờ ngủ (`máy đoán` / `bạn đã sửa`), Giấc phụ, Km đạp, Số chuyến, Phút đạp, và cột ẩn cho lệch múi giờ và dấu thiếu đoạn.

**Trang `Chuyến đạp`:** Ngày, Bắt đầu, Km, Phút, Mất GPS, và cột ẩn: mã chuyến, giờ bắt đầu và kết thúc dạng mili giây, lệch múi giờ, số đoạn, mã tệp đường đi.

- Ngày và giờ ghi là giá trị ngày giờ thật có định dạng, để vẽ biểu đồ được. `DriveApiClient` đang ghi `RAW` và đọc số ngày kiểu Google Sheets, nên ghi số ngày kèm định dạng ô.
- Không có số thì để **trống**, không ghi 0. Km và số chuyến ghi 0 cho ngày Z có hoạt động mà không ghi chuyến nào. Ngày trước chuyến đầu tiên để trống.
- Giấc đêm và giấc phụ tính bằng `groupNights`. Cột Giấc phụ đủ để lấy lại đúng giờ.
- Tìm cột theo tên ở dòng đầu. Cột Owner tự thêm, thứ tự cột, màu và biểu đồ được giữ. Thiếu cột của Z thì báo tên cột và dừng, không đoán.
- Bảng dài quá số dòng mặc định thì thêm dòng trước khi ghi.

**Tệp đường đi:** GPX 1.1, mỗi đoạn một `trkseg`, đúng thứ tự điểm. Không bịa giờ cho từng điểm vì máy không lưu. Tên theo giờ địa phương lúc bắt đầu. Gói `xml` đang có sẵn gián tiếp trong `pubspec.lock`, được phép khai báo trực tiếp. Không thêm thư viện khác.

### Cách ghi

- Chỉ app chính ghi lên Drive, Z nổi không ghi. Chạy khi mở app hoặc quay lại app nếu lần trước đã quá 3 giờ, và ngay sau khi kết thúc chuyến, sửa hay xóa trong màn Sức khỏe. Không chạy nền, không thông báo. Một lượt tại một thời điểm, có lượt mới thì xếp sau.
- Trên máy giữ dấu của từng dòng lần ghi thành công gần nhất. Mỗi lượt so dữ liệu hiện tại với dấu này và chỉ ghi dòng khác. Chỉ cập nhật dấu khi Drive đã xác nhận. Cách này bắt được cả chuyến kết thúc từ thông báo lúc app đóng.
- Dòng ngày nhận theo ngày. Chuyến đạp nhận theo mã suy ra từ **giờ bắt đầu dạng mili giây**, không dùng `id` của SQLite vì đổi máy sẽ trùng. Gửi lại khi phản hồi bị mất không tạo dòng hay tệp thứ hai.
- Tìm tệp đường đi bằng mã tệp trong bảng. `DriveApiClient.list` dừng ở khoảng 1.000 tệp, nên không dựa vào danh sách thư mục để biết đủ hay thiếu.
- Đường đi: đưa lên một lần, rồi mới ghi dòng có mã tệp. Chuyến đang ghi hoặc đang chờ hỏi lưu hay bỏ thì chưa đưa lên.
- **Drive đã có số mà máy này chưa từng ghi dòng đó:** bước chân lấy số lớn hơn, giờ ngủ và chuyến đạp giữ bản trên Drive cho tới khi Owner lấy lại hoặc sửa trong Z. Máy có giá trị trống thì không ghi gì vào ô đó.

### Xóa

- Trước khi xóa trên máy, ghi lại lệnh xóa vào kho trên máy, để mất mạng vẫn xóa được sau. Chỉ lệnh này được làm trống ô hay bỏ dòng trên Drive.
- Xóa một chuyến: bỏ dòng, tính lại dòng ngày đó, đưa tệp đường đi vào thùng rác. Chỉ đụng tệp có mã trong bảng và có `appProperties` của Z. Hộp hỏi thêm câu "Bản trên Drive cũng vào thùng rác."
- Xóa một đêm: làm trống các cột ngủ của ngày đó.
- **Xóa hết giờ ngủ** khi đã đăng nhập Google: hỏi "Xóa cả trên Drive?" với hai nút **Chỉ trên máy** và **Xóa cả hai**. Chọn Chỉ trên máy thì các đêm đó không bị ghi trống, và không tự hiện lại trên máy.
- Đã đăng xuất Google rồi mới xóa: xóa trên máy và giữ lệnh xóa. Đăng nhập lại **đúng tài khoản cũ** thì xóa nốt trên Drive.

## Commit 3 · Lấy lại từ Drive

- Nút **Lấy lại từ Drive** ở màn Sức khỏe khi đã đăng nhập. Drive đã có số từ trước mà máy chưa có thì gợi ý lấy lại trước, có thể bỏ qua.
- Đọc hết và kiểm tra trước, rồi hiện: từ ngày nào tới ngày nào, bao nhiêu ngày, bao nhiêu chuyến, bao nhiêu đường đi, bao nhiêu dòng hỏng bị bỏ qua. Bấm **Chép về** mới ghi.
- Dữ liệu trên máy luôn thắng: không ghi đè ngày có bước, không chép giấc chồng giờ, không chép chuyến trùng giờ bắt đầu. Chạy hai lần không trùng.
- Giấc ngủ giữ đúng nguồn và dấu thiếu đoạn. Giấc `máy đoán` chép về phải được coi là máy đoán, nên không dùng `SleepDatabase.save` vì hàm này luôn đánh dấu tự sửa.
- Chuyến và điểm của nó ghi trong một giao dịch. Tệp đường đi mất hoặc hỏng thì vẫn chép chuyến, màn chi tiết dùng câu sẵn có "Chuyến này không có đường đi."
- Đứt mạng giữa chừng: phần đã chép vẫn đúng, chạy lại làm nốt.
- Coi mọi ô và tệp là dữ liệu ngoài: kiểm tra kiểu, khoảng giá trị, tọa độ hợp lệ, giới hạn dung lượng tệp. Không theo liên kết hay thực thể ngoài trong GPX.

## Giữ nguyên

Cách ghi chuyến, lọc GPS, đọc bước, đoán giờ ngủ, bản đồ OpenStreetMap, phần hỏi sức khỏe trong Chat, sao lưu MoneyFlow và Z def, Z Desk, Z mini. Không thêm quyền Android, phạm vi Google, dịch vụ nền hay thông báo.

## Test

Dùng Drive và Sheets giả, kiểm tra cả yêu cầu gửi đi:

- **Chưa đăng nhập:** 0 yêu cầu, kể cả sau khi ghi chuyến, sửa và xóa.
- **Lần đầu sau khi đăng nhập hoặc cập nhật app:** đủ ngày, chuyến và đường đi. Chạy lại ngay: 0 dòng ghi.
- **Mất phản hồi** ở từng bước rồi gửi lại: không trùng dòng, không trùng tệp, không mất chuyến.
- **Máy mới trống**, Drive có 400 ngày, tự lưu mà không lấy lại: mọi ô cũ còn nguyên, chỉ thêm ngày mới. Hôm nay máy mới có ít bước hơn thì giữ số lớn.
- **Đọc lỗi, mất quyền, kho máy trống:** không ô nào trên Drive bị làm trống.
- **Xóa:** từng loại, có mạng và mất mạng, hai lựa chọn của Xóa hết giờ ngủ, không đụng tệp lạ trong cùng thư mục.
- **Bảng:** đổi thứ tự cột, cột tự thêm, thiếu cột, trên 1.000 dòng, vào thùng rác, bị đổi tên, trùng tên, đổi tài khoản, hết quyền.
- **Chuyến:** kết thúc từ thông báo khi app đóng, nhiều đoạn mất GPS, qua nửa đêm, đổi múi giờ, hai chuyến một ngày, trên 1.000 chuyến.
- **Khứ hồi:** đưa lên rồi lấy về trên kho trống cho ra đúng bước, giấc đêm, giấc phụ, nguồn, km, thời gian, số đoạn và từng điểm. Lấy về rồi lưu lại: 0 dòng ghi.
- **Lấy lại:** dòng hỏng, tệp hỏng, giấc chồng giờ, đứt mạng giữa chừng, chạy hai lần.
- **12 tháng:** tháng trống, tháng thiếu ngày, tháng 2, qua năm mới. Sáng, tối, chữ lớn, 375x667.
- **AI và Drive chat:** nội dung gửi Gemini, Claude và `chats/` giống hệt trước PR này. Nhật ký không có số hay tọa độ, kể cả khi máy chủ giả chép lại chúng trong câu lỗi.
- `flutter analyze`, `flutter test`, test Android, dựng APK. Không bỏ test hay hạ ngưỡng. Chỉ dùng số và tọa độ giả, không gọi Drive thật.

## Tài liệu

- `DECISIONS.md`: thêm một dòng, ghi rõ thay phần "không Drive" của quyết định 23/12/2026 23:45 và 24/12/2026 20:24, và phần "bước chân chỉ đọc, không chép lại". Không sửa dòng cũ.
- `SUC-KHOE.md`: bảng Dữ liệu, khi nào tự lưu, cách xóa, lấy lại, checklist thử máy. `SYSTEM.md`, `UX.md`, `ROADMAP.md`.
- Sửa chữ trong app đang nói khác đi, gồm `HealthPrivacyActivity.kt`, thẻ Giờ ngủ, thẻ xin quyền bước chân, và chú thích đầu `RideDatabase.kt`, `SleepDatabase.kt`.
- Quay lại: hoàn nguyên PR rồi dựng bản có số cao hơn. Bản trên Drive và `health_days.db` còn, bản cũ bỏ qua.
- Không đánh dấu thay Owner ở mục thử máy.

## Quy tắc

- Phiên bản: lấy nấc và số build kế tiếp chưa ai dùng, tính cả các PR đang mở. Số build phải cao hơn bản đang có trên main, nếu không thì không cài đè được.
- Phải đổi phạm vi (thêm quyền, thêm nơi nhận dữ liệu, chạy nền) thì dừng phần đó và hỏi Owner.
- Báo lại: số PR, nhánh, commit, phiên bản, kết quả test, ảnh dòng Trên Drive, mức 12 tháng và màn lấy lại bằng số giả, một bảng mẫu, một tệp GPX mẫu với tọa độ giả, và điều chưa thử được trên điện thoại.
