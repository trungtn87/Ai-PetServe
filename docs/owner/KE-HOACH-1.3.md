# PetServe Z · Ổn định dữ liệu, ưu tiên xử lý trên máy

**Kế hoạch 1.3 · 28/12/2026 · Đã duyệt triển khai Đợt 04**

Nền 2.42.0+4084. [Đợt 01](https://github.com/trungtn87/Ai-PetServe/commit/68ec926) và [Đợt 02](https://github.com/trungtn87/Ai-PetServe/commit/523d63c) đã có trên nhánh `feat/z-memory-1-3`, dựa trên `749e293` có giọng nói V1–V3. Vẫn chờ thử máy. Phiếu 1.2 của hai đợt đầu được giữ làm hồ sơ. Đợt 03 hoãn vì ít dùng dịch và rút gọn. Đợt 04 mở rộng theo yêu cầu bộ nhớ thống nhất. Đợt 05 và 06 chưa duyệt.

> **Ưu tiên bảo vệ dữ liệu và xử lý lệnh trên máy.** Sau Đợt 02, mục tiêu là 0 lượt gọi AI tạo sinh từ các luồng đã nâng cấp. Nếu thiếu thông tin, Z hỏi lại. Khi cần hỗ trợ chuyên sâu, bạn tự mở ứng dụng AI trên điện thoại.

## 1. Z xử lý những việc nào sau Đợt 02?

| Bạn muốn làm gì | PetServe Z sẽ xử lý thế nào | Lượt gọi AI tạo sinh |
|---|---|---:|
| “Đếm ngược 15 phút”, “Hôm nay có việc gì?”, tìm ghi chú hoặc phát bài trên máy | Dùng bộ nhận lệnh, lịch, SQLite và trình phát hiện có | 0 |
| “Nhắc mua thuốc lúc 8 giờ tối”, ghi một khoản chi 45.000 đồng | Tạo thẻ xác nhận trên máy, xác nhận theo quy tắc đang có. Ghi và kiểm tra kết quả trên máy | 0 |
| “Nhắc mình trả tiền” nhưng thiếu giờ | Hỏi giờ hoặc mở biểu mẫu đã điền phần biết chắc. Không nhờ AI đoán | 0 |
| Hỏi bước chân, giờ ngủ, quãng đường, thu chi hoặc hạn trả nợ | Điện thoại tính toán, hiển thị kết quả và phần còn thiếu. Không chuyển hồ sơ sang model | 0 |
| Làm nhiệm vụ tiếng Anh khi báo thức reo | Dùng bài ngoại tuyến đã có. Không cần khóa hay kết nối AI để hoàn thành | 0 |
| Dịch đoạn ngắn, rút gọn tiêu đề hoặc nội dung | Ngoài phạm vi nâng cấp. Z không thêm nút AI hoặc tự chuyển văn bản đi | 0 |
| Nghiên cứu, tư vấn chuyên sâu, phân tích hồ sơ hoặc làm việc nhiều bước bằng AI | Bạn tự mở ứng dụng AI và quyết định cung cấp nội dung gì | 0 từ Z |
| Câu lạ, nhiều nghĩa hoặc lỗi mạng | Hỏi lại, gợi ý thao tác thủ công hoặc dừng, giữ nội dung để bạn sửa | 0 |

**Ví dụ.** Khi bạn nhập “Nhắc mua thức ăn cho mèo lúc 8 giờ tối mai”, Z xác định ngày, giờ và nội dung trên máy, cho bạn kiểm tra rồi đặt lịch qua Android. Nếu bạn chỉ gõ “Nhắc mua thức ăn cho mèo”, Z hỏi thời điểm cần nhắc. Nếu vẫn chưa đủ thông tin, Z mở biểu mẫu để bạn bổ sung và chưa tạo lịch.

**Ba giới hạn cần hiểu rõ**

- “Trên máy” ưu tiên quy tắc, phép tính, tìm kiếm và API Android sẵn có. Không cài thêm mô hình ngôn ngữ trên máy, không thuê máy chủ để phân loại câu hỏi và không dùng AI để quyết định có cần gọi AI.
- “0 lượt AI” đo các yêu cầu tới dịch vụ model từ Z và Z Desk trong phạm vi đã nâng cấp. Sao lưu Drive, đồng bộ Sheets, điều khiển PC, bản đồ và mic Google có thể cần mạng riêng. Không tự tắt sao lưu. Nhận dạng giọng nói và OCR có thể dùng công nghệ học máy. Kế hoạch chưa thay bộ nhận giọng và không cam kết mic chỉ chạy ngoại tuyến. Có thể gõ nếu muốn tránh dịch vụ giọng nói.
- Z không tự mở ứng dụng AI khác, sao chép vào clipboard, đính kèm hồ sơ, chuyển lịch sử hay đọc câu trả lời từ ứng dụng ngoài. Nội dung yêu cầu chuyên sâu bị từ chối ngay trong luồng đề xuất sẽ không tự đưa vào nhật ký Drive. Lịch sử đã có tiếp tục theo quy tắc hiện hành.

## 2. Thứ tự và ngân sách

| Đợt | Kết quả sử dụng | So với review | Giờ công |
|---|---|---|---:|
| **01** | Bảo vệ nhật ký, giữ nháp, hẹn lại sao lưu MoneyFlow | T1–T3 | **7–12** |
| **02** | Tác vụ bình thường chạy không cần AI, bỏ các đường gọi ngầm trên điện thoại và Z Desk | Thay trọng tâm T5–T6 cũ | **10–17** |
| **03 · Hoãn** | Dịch ngắn và rút gọn văn bản ít dùng. Chưa đầu tư tích hợp AI tùy chọn | Gác phần còn lại của T5 và T6a | 0 |
| **04** | Bộ nhớ của Z, ưu tiên lưu tại máy, tự cập nhật bản Drive và khôi phục có chọn lọc | T7, T8 và 04C–04G | **28–47** |
| **05** | Cảnh báo Android chưa hẹn được chuông đếm ngược | T4 | **3–5** |
| **06** | Giảm thời gian chờ kiểm tra và cập nhật tài liệu | T9 | **2–4** |

- **Ưu tiên 01 → 02, tổng 17–29 giờ.** Bảo vệ nhật ký và sổ tài chính trước, sau đó xử lý các lệnh thường dùng trên máy. Có thể dừng ở đây khi đã đáp ứng nhu cầu.
- **Đến hết Đợt 04, 45–76 giờ.** Dự toán cũ 7–13 giờ của Đợt 04 chỉ gồm game và GPS. Phần tăng gồm kho mới, giao diện, bảo mật ghi chú và kiểm tra tích hợp.
- **Cả 5 đợt, 50–85 giờ.** Đây là dự toán công kỹ thuật, chưa phải thời gian thực tế hay chi phí dịch vụ.

Khoảng công dành cho người đã quen dự án, gồm sửa và kiểm thử hồi quy tập trung. Chưa tính chờ CI, thử máy cá nhân, ký hay phát hành. Giờ công nhân đơn giá thực tế nếu thuê ngoài. **Dự kiến tăng 0 đồng/tháng tiền hạ tầng cố định** nếu tài khoản và thiết bị hiện có đáp ứng. Mục tiêu sau Đợt 02 là không phát sinh phí API AI tạo sinh từ các luồng đã nâng cấp. Mạng, dung lượng Drive, bản ứng dụng cũ và ứng dụng AI bạn dùng riêng vẫn có thể phát sinh chi phí. Chưa có hóa đơn để quy đổi tiết kiệm thành tiền.

## 3. Cách duyệt và giới hạn quyền


Mỗi đợt đang được đề xuất có một phiếu riêng. Đợt 03 đã hoãn, không có phiếu triển khai. Các mốc 01–06 là mã kế hoạch trên nền 2.42.0+4084. Chưa đổi số phiên bản APK. Nếu nhánh chính thay đổi trước khi làm, kiểm tra lại phần liên quan và loại trừ việc đã được sửa. Khi khác biệt làm thay đổi phạm vi, báo lại trước khi làm phần đó.

**“Duyệt kế hoạch”** chỉ chốt hướng đi. **“Duyệt triển khai Đợt 01 theo phiếu 1.2”** mới cho phép làm mã của Đợt 01. Một lần duyệt bao gồm các việc đã ghi trong phiếu đó, không hỏi lại theo từng tệp hay ca thử.

- **Quyền đề xuất khi duyệt triển khai một đợt.** Tạo nhánh cục bộ, sửa đúng phần ghi trong phiếu, viết và chạy test bằng dữ liệu giả, chạy phân tích, dựng bản debug cục bộ nếu cần và cập nhật tài liệu kiểm tra liên quan. Chỉ thực hiện đợt được nêu đích danh.
- **Chưa bao gồm** dùng khóa thật, gọi AI hoặc Drive thật để thử, thao tác dữ liệu hay lịch thật, cài lên máy cá nhân, tạo commit, đẩy nhánh, mở PR, merge, ký hay phát hành. Các hành động này có thể được giao rõ cùng phiếu nếu bạn muốn.
- **Giữ nguyên** tài khoản, quyền Android, chữ ký, nơi gửi dữ liệu, cử chỉ, giao diện ngoài các thông báo và điều khiển được nêu. Chỉ Đợt 02 đề xuất thay đổi cách gọi AI hiện có. Không tự bật lại dự phòng cũ, không xóa khóa đã cất hoặc chuyển nội dung riêng sang nhà cung cấp khác. Không mua dịch vụ mới.
- **Bàn giao từng đợt.** Nêu hành vi thay đổi, danh sách tệp, kết quả kiểm thử giả, các mục chưa thử máy, rủi ro còn lại và cách quay lại. Tách trạng thái “đã kiểm tra kỹ thuật” khỏi “bạn đã nghiệm thu”. Không tự chuyển sang đợt sau.

Căn cứ [quy tắc làm việc](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/AGENTS.md#L3-L21) · [phiếu chốt](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/docs/owner/DECISIONS.md#L19-L33) · [cách kiểm tra](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/docs/owner/VALIDATION.md#L7-L34).

## 4. Đợt 01 · Bảo vệ chat và sổ tài chính

**Đã viết · 7–12 giờ · Nên làm đầu tiên**

Kết quả mong muốn là bạn có thể gõ tiếp, đóng app hoặc mất mạng mà vẫn phân biệt được tin chưa lưu, tin đã nằm trên máy và bản đã lên Drive. Đợt này không thay mô hình AI, không đổi định dạng sổ hoặc tệp chat và không tự sửa dữ liệu hỏng.

### T1 · Bảo toàn nhật ký Drive, 3–5 giờ

1. Trước khi gộp và ghi lại tệp của một phiên, kiểm tra toàn bộ dòng có nội dung, kể cả tệp đã gắn nhãn đúng phiên. Phân biệt tệp cũ hợp lệ, dòng hỏng và ID trùng nhưng nội dung khác nhau. Chỉ gộp trùng khi đủ căn cứ là cùng một tin.
2. Nếu phát hiện lỗi, giữ nguyên tệp gốc và các bản cùng phiên. Không ghi đè hoặc chuyển bản nào của phiên đó vào thùng rác trong quá trình gộp. Hiển thị lý do ngắn và số dòng tại Lịch sử chat, tránh đưa nội dung vào log.
3. Tách kết quả theo phiên. Chỉ đánh dấu đã gửi cho ID được xác nhận. Bỏ qua phiên lỗi trong lượt hiện tại để các phiên tốt tiếp tục, kể cả khi 50 tin đầu đều thuộc phiên hỏng. Không để vòng gửi lặp vô hạn.
4. Nếu không đọc được danh sách cần che từ kho khóa, tạm hoãn toàn bộ lượt tải tin mới. Vẫn xử lý riêng yêu cầu xóa đã được người dùng xác nhận, đúng tài khoản và đúng phiên. Khi đọc lại được thì thử tiếp theo cơ chế hiện có. Thay đổi này ưu tiên riêng tư và có thể làm nhật ký Drive chậm hơn. Phải cập nhật ca thử cũ đang chủ đích cho phép gửi khi kho khóa lỗi.

Đối chiếu [đọc tệp theo phiên](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/google_drive/google_drive_backend.dart#L387-L405) · [ghi lại JSONL](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/google_drive/google_drive_backend.dart#L290-L343) · [hàng đợi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/chat_log/chat_log_sync.dart#L136-L184) · [hành vi cũ khi kho khóa lỗi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/test/drive_memory_test.dart#L497-L523).

### T2 · Giữ nháp trong app và cửa sổ nổi, 2–3 giờ

1. Giữ văn bản và mã phiên trong RAM cho đến khi SQLite xác nhận đã lưu tin do người dùng gửi. Nếu lưu thành công, chỉ xóa phần nhập còn khớp với yêu cầu đó.
2. Nếu đang lưu A mà bạn đã gõ B, giữ B. Nếu bên kia xóa hoặc đổi phiên, giữ nháp tách khỏi phiên mới và cho phép sao chép hoặc bỏ. Không tự gửi lại.
3. Khi lưu thất bại, báo “Chưa lưu được tin. Bạn có thể thử lại.” Khi AI lỗi sau khi đã lưu, cho biết tin đã được ghi và không chèn thêm một bản. Giữ nguyên đường đi của ghi chú riêng, MoneyFlow, phiên dịch, chat sức khỏe và lệnh cho PC.

**Giới hạn.** Nháp chưa lưu chỉ được giữ trong phiên đang hoạt động. Khôi phục nháp sau khi Android hủy tiến trình cần lưu bền vững, làm phát sinh quyết định riêng tư khác và nằm ngoài đợt này.

Đối chiếu [ô nhập và thứ tự gửi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/pet_overlay/widgets/mini_chat_panel.dart#L837-L888) · [nhánh lỗi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/pet_overlay/widgets/mini_chat_panel.dart#L955-L995) · [kiểm tra phiên khi ghi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/memory/sqlite_memory_repository.dart#L328-L345).

### T3 · Sao lưu MoneyFlow khi Drive trả 429, 2–4 giờ

1. Phân biệt 429 tạm thời với thiếu quyền, hết xác thực và xung đột. Dùng JobScheduler hiện có. Đề xuất tối đa **3 lần thử lại do 429** sau lượt đầu cho cùng lần sao lưu, khoảng chờ tối thiểu 1, 2 và 4 phút. Tôn trọng thời gian chờ lâu hơn do máy chủ cung cấp khi đọc được. Android có thể chạy muộn hơn.
2. Mỗi lần thử lại đều kiểm tra đúng tài khoản, công tắc tự lưu và trạng thái sổ. Nếu phản hồi bị mất sau khi Drive đã ghi, đối chiếu bản từ xa trước khi ghi tiếp. Không ghi đè bản khác và không tạo thêm bản trùng.
3. Tại phần kiểm tra sao lưu hiện có, hiển thị riêng lần xác nhận thành công gần nhất và lần lỗi mới nhất. Khi hết số lần thử, báo chưa lưu được và cho dùng lệnh sao lưu thủ công hiện có. Trạng thái cục bộ chỉ gồm mốc thời gian, mã lỗi rút gọn và số lần thử. Giữ nguyên giới hạn 15 MiB, bản ngày, bản tháng và bản dự phòng trước khôi phục.

Đối chiếu [xử lý tác vụ nền](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/google_drive/money_backup_view.dart#L13-L34) · [hẹn lại trên Android](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/android/app/src/main/kotlin/com/trungtn87/petserve/MoneyBackupJob.kt#L19-L35) · [đối chiếu trước khi lưu](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/google_drive/money_backup.dart#L350-L393).

### Nghiệm thu Đợt 01

| Ca | Tình huống với dữ liệu giả | Phải quan sát được |
|---|---|---|
| 01A | Tệp có dòng lỗi giữa hai tin tốt, thêm tin mới | Tệp giữ nguyên từng byte, không xóa bản phụ, tin mới còn chờ. Sau khi thay bằng tệp giả hợp lệ, mỗi ID đúng một lần |
| 01B | 50 tin đầu thuộc phiên lỗi, còn tin của phiên khác | Phiên tốt được gửi, phiên lỗi không bị xác nhận nhầm, không lặp vô hạn |
| 01C | Kho khóa không đọc được, sau đó phục hồi | Không tải lên tin mới trong lúc lỗi. Sau phục hồi, chuỗi giả cần che không xuất hiện trong dữ liệu gửi |
| 01D | Xóa phiên lúc mạng đang ghi hoặc đổi tài khoản | Không khôi phục tin đã xóa, không đẩy hàng chờ sang tài khoản mới |
| 01E | Lỗi lưu, gõ B trong khi gửi A, đổi phiên ở cửa sổ kia | Giữ đúng nháp, không gửi sang phiên mới. Cả chat chính và pet nổi đều đạt |
| 01F | SQLite đã ghi nhưng AI trả lỗi | Chỉ có một tin người dùng, không tự gọi lại AI hay thực hiện hành động lần hai |
| 01G | Drive trả 429 rồi 200, sau đó thử chuỗi 429 liên tiếp | Tự phục hồi ở ca đầu. Ca sau dừng đúng trần, không đổi giờ thành công cũ |
| 01H | Tắt tự sao lưu giữa chừng, đổi tài khoản, 403 do quyền hoặc xung đột sổ | Dừng ghi, sổ máy và bản Drive không bị thay sai. Mở lại app vẫn biết việc chưa xong |
| 01I | Nâng bản trên bộ dữ liệu cũ rồi khởi động lại | Số giao dịch, số dư từng tài khoản, ID tin, cờ riêng tư và hàng chờ khớp kỳ vọng |

**Quay lại.** Nếu xuất hiện ghi sai hoặc báo thành công giả, dừng đường ghi bị ảnh hưởng, giữ sổ và hàng chờ. Hoàn tác phần thay đổi trên nhánh, kiểm tra lại với bộ giả trước khi cho phép ghi. Không bật lại cơ chế bỏ qua dòng hỏng để xử lý tệp đang có vấn đề.

**Phiếu duyệt 01** — Làm T1–T3 và ca 01A–01I, cho phép đổi thông báo lỗi tại màn hiện có. Chấp nhận hoãn tải tin khi kho khóa lỗi, giữ nháp trong RAM và tối đa ba lần thử lại 429. Các đợt còn lại nằm ngoài phiếu này. Đợt 01 chưa thay cách gọi AI trong bản đang chạy. Quyền theo mục 3.

> Duyệt triển khai Đợt 01 theo phiếu 1.2. Chỉ làm T1–T3, kiểm thử bằng dữ liệu giả và dừng sau khi bàn giao.

## 5. Đợt 02 · Việc làm được tại máy thì Z tự xử lý

**Đã viết · 10–17 giờ · Sau đợt này có thể dùng các chức năng chính mà không cần khóa AI**

**Những thay đổi cần bạn duyệt rõ.** Bản hiện tại có thể chuyển từ Gemini chính sang Gemini dự phòng rồi Claude. Một số câu hỏi sức khỏe gửi số tổng cho AI, nhiệm vụ tiếng Anh có chấm bằng Gemini, Z Desk có thể làm nhiều bước bằng model. Yêu cầu mới thay hướng đó. Đề xuất dừng gọi AI tạo sinh trên các đường này, vẫn giữ nguyên khóa và cấu hình cũ để tránh mất thiết lập. Không dùng lại cấu hình cũ để tự gọi ngầm sau khi nâng cấp.

### 02A · Nút Gửi thông thường luôn đi qua xử lý trên máy, 3–5 giờ

1. Dùng chung quy tắc cho app và pet nổi. Xử lý lệnh riêng trước khi ghi lịch sử, gửi Drive hay chuyển PC. Tái sử dụng bộ phân tích lệnh hiện có cho nhắc việc, lịch âm, thu chi, đếm ngược, nhạc và các tác vụ đã hỗ trợ.
2. Khi đủ thông tin, chạy chức năng tại máy theo quyền hiện có. Khi thiếu giờ, nguồn tiền hay đối tượng, hỏi đúng phần còn thiếu hoặc mở màn có sẵn. Ví dụ nếu chưa phân tích chắc lịch báo thức lặp, mở biểu mẫu báo thức và để bạn chọn ngày.
3. Hiện `Planner.parse` có thể trả về rỗng khi mọi bước đều lạ và chat có đường gọi model. Đổi kết quả mặc định thành chưa nhận diện, giữ nội dung để sửa. Không dùng AI làm đường lui. Với yêu cầu hỗn hợp, tách phần làm được để bạn chọn. Không chạy phần mơ hồ, không tự gửi cả câu đi.
4. Câu không hỗ trợ và yêu cầu chuyên sâu dừng trước bước tạo tin đồng bộ hoặc chuyển PC. Không tự mở ứng dụng khác. Một câu chứa chỉ dẫn trong tài liệu hay kết quả AI không phải lệnh mới của người dùng.

Đối chiếu [bộ phân tích hiện có](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/actions/plan.dart#L855-L883) · [lệnh tại máy](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/actions/offline_commands.dart#L159-L218) · [điểm chuyển AI](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/pet_overlay/widgets/mini_chat_panel.dart#L885-L933).

### 02B · Sức khỏe, tài chính và ngữ cảnh, 2–4 giờ

- Trả trực tiếp số tổng, trung bình và tình trạng thiếu dữ liệu từ phần tổng hợp sức khỏe hiện có. Giữ cờ tin riêng. Nếu thiếu quyền, chỉ dẫn mở đúng cài đặt. Không chẩn đoán hay tự đưa dữ liệu sang AI.
- Dùng báo cáo và gợi ý thu chi theo quy tắc ở MoneyFlow. Đề xuất ẩn nút xin gợi ý từ Gemini trong chế độ mới. Giữ nguyên công thức, số dư và quy tắc sao lưu.
- Dừng gắn lịch sử, MemoryCore, quy tắc Drive và danh sách công cụ vào yêu cầu AI thường ngày. Không xóa dữ liệu gốc. Ghi chú riêng và chữ nhận từ ảnh tiếp tục theo đường hiện tại, không tự gửi đi để phân tích.

Đối chiếu [số liệu đã tính tại máy](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/health/health_chat.dart#L79-L96) · [phân tích MoneyFlow](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/packages/moneyflow/lib/assistant.dart#L82-L135) · [điểm gọi gợi ý](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/main.dart#L81-L105).

### 02C · Báo thức và các lối gọi ngoài chat, 3–5 giờ

- Lịch bật nhiệm vụ tiếng Anh vào thẳng phương án ngoại tuyến hiện có, gõ từ và làm phép tính. Không cần thử Gemini rồi chờ lỗi. Thay đổi này bỏ bước tự chấm câu tự do bằng AI. Lịch chỉ đổ chuông vẫn giữ nguyên.
- Giữ phiên báo thức đang reo, quy tắc tạm im, giới hạn thời gian, lối thoát khẩn cấp và lịch sử học. Kiểm thử chuyển trạng thái giữa Flutter và Android trước khi đề xuất dùng hằng ngày.
- Tạm tắt các nút lấy danh sách model, thử khóa và phiên dịch trực tuyến. Không gửi yêu cầu kể cả khi một phiên cũ đang mở. Giữ cài đặt đã có và giải thích tính năng đang tắt.

Đối chiếu [chấm và bài ngoại tuyến](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/alarm/domain/alarm_state.dart#L177-L224) · [dịch vụ chấm riêng](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/alarm/domain/z_vocab_grader.dart#L83-L118) · [thử model](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/ai_brain/model_catalog.dart#L208-L258) · [thử khóa](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/control_panel/widgets/ai_settings_card.dart#L311-L345).

### 02D · Z Desk và tác vụ máy tính, 2–3 giờ

- Chặn việc chuyển câu chat không hiểu sang tác nhân AI trên PC. Tạm ngừng nhận việc AI mới và không tự khởi động lại việc AI cũ qua Z Desk trong chế độ này. Giữ lịch sử và hiển thị việc chờ xử lý, không tự chạy lại khi mở ứng dụng.
- Giữ các chức năng trực tiếp đã có như ghép thiết bị, chuyển tệp và điều khiển theo lệnh cụ thể. Không cấp thêm quyền và không bỏ xác nhận thao tác ghi hay lệnh nguồn. Không chuyển MCP riêng tư sang Gemini.
- Khi app điện thoại đã nâng cấp nhưng PC vẫn chạy bản cũ, chỉ bảo đảm được những yêu cầu do điện thoại mới phát ra. Các luồng PC độc lập cần được kiểm tra trên bản Z Desk tương ứng. Không tự cập nhật máy thật.

Đối chiếu [nhánh giao việc PC](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/pet_overlay/widgets/mini_chat_panel.dart#L837-L848) · [vòng gọi model Z Desk](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/desktop/src/agent/loop.ts#L120-L190) · [phê duyệt công cụ](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/desktop/src/agent/loop.ts#L204-L235).

### Nghiệm thu Đợt 02

| Ca | Phải đạt trước khi nhận bản |
|---|---|
| 02.1 | Chạy 20 tình huống giả ở cả app và overlay, mỗi nơi thử có và thiếu khóa. 80 lượt xử lý phải có 0 yêu cầu tới Gemini, Claude hoặc tác nhân AI trên PC. Dùng bộ ghi nhận HTTP giả, không chỉ dựa vào nhãn hiển thị |
| 02.2 | Bộ 20 tình huống gồm 8 lệnh rõ, 4 thiếu dữ kiện, 3 câu về số sức khỏe hoặc thu chi, 3 yêu cầu ngoài phạm vi (dịch ngắn, rút gọn nội dung, phân tích chuyên sâu) và 2 câu hỗn hợp. Từng ca ghi trước kết quả mong đợi. Không ghi tiền, xóa, đổi lịch hoặc chuyển tệp sai |
| 02.3 | Có khóa giả và cấu hình dự phòng cũ đang bật. Khởi động lại, quay lại từ nền, mở Cấu hình AI và khôi phục phiên dịch cũ đều không phát sinh yêu cầu đến nhà cung cấp AI. Kiểm tra nút thử khóa và thử model đã tắt |
| 02.4 | Báo thức bật nhiệm vụ hoàn tất được khi không mạng và không khóa. Lịch tắt nhiệm vụ vẫn dừng đúng cách. Không tự bỏ qua bài, không kẹt ở trạng thái chấm và không cộng điểm hai lần |
| 02.5 | Thử PC có và không có MCP riêng tư, việc cũ đang chờ và đề nghị mới. Không có vòng AI tự chạy. Chuyển tệp, lệnh trực tiếp và bước xác nhận cũ vẫn hoạt động |
| 02.6 | Kiểm tra riêng nội dung gửi Drive. Tin sức khỏe riêng, nháp chưa gửi và yêu cầu chuyên sâu vừa bị từ chối không xuất hiện trong nhật ký tải lên. Sao lưu được phép vẫn hoạt động |

**Quay lại.** Nếu một nhánh nhận sai, tắt nhánh đó và cho mở biểu mẫu thủ công. Giữ việc chặn gọi tự động kể cả khi hoàn tác phần giao diện. Nếu luồng nhiệm vụ không an toàn, chưa bàn giao bản cho máy dùng hằng ngày. Không bật lại AI trả phí để chữa lỗi.

**Phiếu duyệt 02** — Chốt bốn thay đổi 02A–02D, bao gồm dừng chat AI mở, phiên dịch trực tuyến liên tục, chấm câu tự do bằng AI và tác nhân AI nhiều bước trên PC. Giữ các chức năng trực tiếp, lịch sử, khóa và quyền cũ. Không thêm tính năng AI mới. Quyền theo mục 3.

> Duyệt triển khai Đợt 02 theo phiếu 1.2. Z xử lý trên máy, không tự gọi AI. Dùng nhiệm vụ ngoại tuyến và giữ chức năng PC trực tiếp.

## 6. Đợt 03 · Hoãn tích hợp AI tùy chọn

**Không tính giờ công và không cần duyệt đợt này.** Hai việc từng được đề xuất là dịch đoạn ngắn và rút gọn tiêu đề hoặc nội dung. Bạn hiếm khi dùng cả hai, nên kế hoạch bỏ phần triển khai và các hạng mục đi kèm như chọn model, đặt hạn mức, đếm token và lưu thống kê sử dụng.

Đợt 02 vẫn giữ khóa và cấu hình đã lưu. Hoãn Đợt 03 không đồng nghĩa với việc xóa tích hợp cũ. Nếu sau này có một thao tác đơn giản, lặp lại thường xuyên mà quy tắc trên máy chưa xử lý tốt, mình sẽ đề xuất riêng bước AI có ích, dữ liệu cần gửi và chi phí để bạn duyệt. Z vẫn chịu trách nhiệm kiểm tra quyền và thực thi trên thiết bị.

## 7. Đợt 04 · Bộ nhớ thống nhất của Z

**Đã duyệt cả giai đoạn · 28–47 giờ dự toán.** Phạm vi gồm 04A (T7), 04B (T8), 04C–04G. Các mã nghiệm thu 04A–04F cũ ở hai mục T7 và T8 dưới đây thuộc phiếu 1.2.

### Cách dùng

1. Dữ liệu vẫn nằm trong kho gốc của từng tính năng. Việc lưu tại máy hoàn thành độc lập với Drive. Không chuyển dữ liệu thành lời nhắn cho AI. Không tạo bản SQLite tổng hợp chứa mọi thứ.
2. Mở **Cài đặt → Bộ nhớ Drive → Bộ nhớ của Z**. Xem nhóm nào chỉ có trên máy, chờ gửi, có bản Drive cần xem hoặc gặp lỗi. Có thể đồng bộ ngay, tạm dừng phần mới và xem trước từng nhóm để khôi phục.
3. Sau khi kết nối đúng Google Drive, ứng dụng chính kiểm tra thay đổi khi mở, trở lại và định kỳ khi đang dùng. Đọc lại kho cục bộ sau khi mất mạng hoặc thoát giữa chừng. Việc phát sinh từ Z nổi trong lúc ứng dụng chính đóng được kiểm tra khi mở lại. Không cần dịch vụ chạy thường trực.
4. Khi đổi máy, mở cùng tài khoản. Xem thông tin bản lưu trước khi chọn nhóm và xác nhận. Khôi phục từng nhóm độc lập. Không tự kích hoạt chuông hay thay dữ liệu có xung đột. Giữ máy cũ cho đến khi đối chiếu xong.
5. Giữ quy tắc riêng của MoneyFlow, nhật ký chat, MemoryCore, sức khỏe và game. Truy cập các chức năng này từ màn chung, giữ giới hạn, lệnh xóa, tùy chọn và quyền hiện hữu. Không tự tạo lại tin đã xóa. Không đưa tin sức khỏe, mẫu giọng, bản nháp, khóa API, token, thông tin ghép nối, lệnh đang chạy hay phiên chuông lên Drive qua kho mới.

### Cơ chế bảo vệ

- Tự cập nhật từ máy lên Drive. Đọc xuống cần người dùng xác nhận. Ghim tài khoản và thư mục, kiểm tra trước khi ghi, kiểm tra lại sau khi tải. Đổi tài khoản, mất tệp đã biết, bản sai định dạng, có nhiều bản cùng tên hay thay đổi ngoài dự kiến đều phải dừng.
- Nhóm mới có dấu nội dung, phiên bản và một bản liền trước. Dữ liệu không đổi thì bỏ qua ghi. Không ghi bản trống của máy mới lên bản có sẵn. Mất phản hồi thì đọc lại trước khi thử tiếp. Giữ thông tin chờ trên máy, không báo thành công nếu chưa xác minh. Khôi phục dựa trên bản vừa xem, kiểm tra lại cả hai đầu trước khi áp dụng.
- Dùng Drive riêng hiện có với quyền `drive.file`. Dữ liệu thông thường như tên báo thức và nội dung việc nằm trên Drive của người dùng. Chỉ ghi chú riêng được bổ sung mã hóa bằng mật khẩu cá nhân. Không có dịch vụ trả phí, không gọi API AI. Mục tiêu là một người đổi máy tuần tự. Không cam kết xử lý hai máy cùng ghi đồng thời.

### T7 · Giữ cả hai bản tiến trình Z def, 4–7 giờ

Đối chiếu ba giá trị trước khi tự ghi bất kỳ bản ngày, tháng hoặc hiện tại nào. Ba giá trị gồm tiến trình trên máy, bản Drive hiện tại và dấu của lần cuối máy này xác nhận với Drive. Tách nội dung tiến trình khỏi thời điểm lưu để tránh xung đột giả. Kiểm tra lại tài khoản trước khi ghi.

| Tình huống | Hành vi đề xuất |
|---|---|
| Máy và Drive giống nhau | Xác nhận đã đồng bộ, không tạo thêm bản do mất phản hồi |
| Drive chưa đổi so với mốc đã biết, máy có tiến trình mới | Cho phép lưu theo cơ chế hiện có và đọc lại xác nhận |
| Máy mới chưa có mốc nhưng Drive có bản khác, hoặc Drive thay đổi ngoài dự kiến | Dừng tự ghi, giữ cả hai, mở được phần so sánh hiện có. Bạn chọn có lấy bản Drive hay để sau |
| Cả hai bên chưa có bản Drive trước đó và thư mục đúng | Cho phép tạo bản đầu. Nếu từng có bản nhưng nay tệp mất, báo cần kiểm tra trước khi ghi |
| Bản Drive lỗi, sai tài khoản hoặc không đọc được | Giữ bản cục bộ và dấu chờ. Không dọn bản cũ hay tự chọn theo giờ máy |

Trường hợp bạn chủ động đặt lại game phải giữ được bản ngày đã bảo vệ. Không dùng tiến trình ít hơn, số ngọc hoặc thời gian máy làm căn cứ tự chọn bản thắng. Phạm vi nhắm đến một người đổi máy lần lượt. Hai máy cùng ghi đúng một lúc vẫn cần giải pháp đồng bộ riêng.

**Nghiệm thu 04A–04C.** Thử máy mới chơi trước khi lấy lại, máy cũ ngoại tuyến nối mạng sau máy mới, mất phản hồi giữa các lần ghi và đặt lại game. Xung đột phải giữ nguyên cả ba loại bản trên Drive. Mở lại hai lần không tạo thêm tiến trình. Đối chiếu lịch sử ngày, tháng và bản an toàn trước khôi phục.

Đối chiếu [tự gửi](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/z_def/drive_backup.dart#L73-L111) · [ghi các bản trên Drive](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/z_def/archive.dart#L195-L215) · [đọc lại khi khôi phục](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/z_def/drive_backup.dart#L134-L159).

### T8 · Bù đúng đường GPS bị thiếu, 3–6 giờ

- Phân biệt số chuyến và số đường đi tìm thấy trên Drive với số thực tế đã chép. Báo riêng đã thêm, đã có, thiếu GPX và xung đột. Dùng kết quả từ Android để tính.
- Chỉ cho chép thêm đường khi người dùng chọn “Chép về”, tài khoản đúng, mã chuyến và các trường ổn định khớp theo độ chính xác của dữ liệu lưu, chuyến đã kết thúc, trên máy chưa có điểm nào và không có lệnh xóa chờ. Nếu nhận diện chưa chắc chắn, bỏ qua có thông báo.
- Kiểm tra lại điều kiện trong giao dịch ghi điểm. Giữ nguyên giờ, quãng đường, thời lượng, tổng ngày và dữ liệu đang có. Không tự sửa đường dở, không tạo chuyến thay thế và không ghi ngược lên Drive trong thao tác chép về.

**Nghiệm thu 04D–04F.** Lần một tệp GPX giả bị thiếu, vẫn lấy được thông tin chuyến. Lần hai tệp hợp lệ, chỉ thêm đường đi. Lần ba không thêm điểm trùng. Thử lỗi giữa giao dịch, tệp sai chuyến và lệnh xóa đang chờ. Số chuyến và tổng quãng đường trên máy phải giữ nguyên.

Đối chiếu [đọc GPX](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/health/drive/restore.dart#L72-L94) · [chép chuyến](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/lib/features/health/drive/restore.dart#L210-L237) · [xử lý trùng trên máy](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/android/app/src/main/kotlin/com/trungtn87/petserve/health/RideDatabase.kt#L81-L96).

**Quay lại.** Nếu phát hiện ghép nhầm, dừng bù GPX và dừng tự ghi game ở phần lỗi tương ứng. Giao dịch chưa xong phải hoàn tác. Không xóa điểm, thay tiến trình hay phục hồi toàn máy tự động sau một giao dịch đã xong. Chỉ đối chiếu và đề xuất khắc phục riêng.

### 04C · Lịch báo thức, công việc và nhắc việc · 6–10 giờ

Lưu giờ, lịch lặp, nhãn, lựa chọn nhiệm vụ và trạng thái lịch. Công việc giữ mã, tiêu đề, ghi chú, hạn, trạng thái, quy tắc lịch, múi giờ và các lượt nhắc cần thiết. Bỏ trạng thái đăng ký riêng của Android. Không sao chép chuông đang reo. Chỉ khôi phục vào kho lịch hoặc việc trống sau xác nhận. Lịch báo thức lấy lại ở trạng thái tắt để kiểm tra giờ và quyền trước khi bật. Nhắc việc dùng bộ lập lịch hiện có, nêu rõ trước khi khôi phục. Thử lịch âm, đổi máy, trùng mã, lỗi giữa chừng và cảnh báo thiếu quyền.

### 04D · Tiến độ từ vựng · 2–3 giờ

Chỉ lưu tiến độ học theo mã từ và lịch sử học đã ghi trong bảng tiến độ, không lấy phiên đang chấm, cache bản tin hoặc lời nhắc. Kiểm tra kiểu dữ liệu, số lượt, trùng mã và phục hồi trong giao dịch. Không cộng lượt học khi khôi phục lại.

### 04E · Cấu hình an toàn · 2–4 giờ

Dùng danh sách cho phép gồm thiết lập giao diện, pet, giọng đọc và mục tiêu bước chân có trong ứng dụng. Không quét toàn bộ tùy chọn. Loại khóa, mật khẩu, quyền, liên kết PC, mẫu giọng, trạng thái bật mic, cấu hình gọi AI, bộ nhớ tạm và cờ đã đồng bộ. Thử giá trị lạ, khởi động lại và hủy khi thay đổi giữa xem và chép.

### 04F · Ghi chú riêng · 4–7 giờ

Mặc định chỉ trên máy. Chỉ đưa bản mã lên Drive khi người dùng bật và đặt mật khẩu. Dùng thư viện mã hóa đã có, salt ngẫu nhiên và xác thực dữ liệu. Khóa cục bộ nằm trong kho bảo mật, không gửi mật khẩu lên Drive. Máy khác phải nhập lại mật khẩu. Tắt thì dừng cập nhật, bản mã cũ vẫn ở Drive. Quên mật khẩu có thể không lấy lại được. Thử sai mật khẩu, sửa dữ liệu và kiểm tra nội dung thực gửi. Giữ ghi chú cũ nếu kho đích đang có dữ liệu.

### 04G · Điều phối, giao diện và kiểm thử · 7–10 giờ

Ưu tiên làm cơ chế đối chiếu chung, rồi các kho 04C–04F, nối với 04A và 04B. Hiển thị thời điểm xác nhận theo nhóm, trạng thái chờ hoặc lỗi và đường tới phần chuyên biệt. Thử mất mạng, sai tài khoản, mở lại hai lần, thao tác đồng thời, đổi phiên, màn nhỏ và chữ lớn. Dùng Drive, dữ liệu và tài khoản giả. So trước và sau, không ghi nội dung riêng vào nhật ký.

**Nghiệm thu và quay lại.** Từng nhóm cần có bằng chứng gửi, đọc lại, hủy, khôi phục và bảo toàn dữ liệu khi có lỗi. Khi có lỗi, tạm dừng phần đồng bộ mới, giữ nguyên kho gốc, không tự xóa bản Drive hoặc hạ phiên bản. Không cài lên máy cá nhân. Thử tích hợp trên thiết bị là bước độc lập. Báo kết quả và dừng trước 05.

**Quyền bổ sung của 1.3.** Owner đã yêu cầu triển khai và đẩy mã hoàn tất lên GitHub. Chỉ commit và đẩy nhánh riêng. Không nhập nhánh chính, mở PR, ký, phát hành, thay dữ liệu thật hoặc dùng khóa thật.

## 8. Đợt 05 · Đếm ngược đáng tin cậy

**Chờ duyệt · T4 · 3–5 giờ · Có thể đưa lên sớm**

**Mục đích.** Khi máy khởi động lại hoặc bộ đếm sang lượt nghỉ tiếp theo, phân biệt còn thời gian chạy với đã có lịch đánh thức trong Android.

**Thực hiện.** Kiểm tra kết quả đăng ký ở cả hai đường phục hồi và chuyển lượt. Nếu hẹn thất bại, giữ đúng mốc hết giờ và hiện “Chưa hẹn được chuông” tại màn đếm ngược và nơi đang hiển thị trạng thái. Dùng lại hướng dẫn cấp quyền, khôi phục khi cấp lại quyền và loại thông báo cũ theo ID. Không tự dời giờ, không tự đổi sang hẹn gần đúng. Giữ ưu tiên báo thức chính và cách dừng chuông. Không thay cách làm nhiệm vụ đã được duyệt ở thời điểm đó.

**Nghiệm thu 05A–05C.** Thử ba lượt có nghỉ, thu quyền giữa chừng, cấp lại trước hạn. Chỉ một lần hẹn tại mỗi mốc hợp lệ. Thử khởi động lại, đổi giờ máy, khóa màn hình và báo thức chính xen vào. Xác nhận tiếng chuông đúng trên thiết bị thử là bước nghiệm thu riêng. Tránh thử bằng lịch thật.

**Quay lại.** Hoàn tác phần hiển thị hoặc xử lý đăng ký bị lỗi, không xóa lịch và không tự hẹn lại các mốc đã hết hạn.

Đối chiếu [quyền báo thức](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/android/app/src/main/kotlin/com/trungtn87/petserve/alarm/Countdown.kt#L106-L116) · [khôi phục](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/android/app/src/main/kotlin/com/trungtn87/petserve/alarm/Countdown.kt#L220-L233) · [chuyển lượt](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/android/app/src/main/kotlin/com/trungtn87/petserve/alarm/Countdown.kt#L249-L271).

**Phiếu duyệt 05** — Chỉ làm T4, không đổi quyền Android và chính sách báo thức. Quyền theo mục 3.

> Duyệt triển khai Đợt 05 theo phiếu 1.3. Giữ nguyên giờ và báo rõ nếu Android chưa hẹn được chuông.

## 9. Đợt 06 · Rút ngắn thời gian kiểm tra

**Chờ duyệt · T9 · 2–4 giờ · Tùy chọn**

**Căn cứ.** [Lượt CI số 133](https://github.com/trungtn87/Ai-PetServe/actions/runs/52315149201) có job kiểm tra chính khoảng 36 phút 14 giây, trong đó Z def báo 22 phút 18 giây. Đây là số của một lượt. Tách job có thể giảm thời gian đợi và tăng tổng phút sử dụng máy chạy.

**Thực hiện.** Đề xuất tách Z def thành job bắt buộc chạy song song. Giữ đủ test, kiểm tra JVM, giả lập, lint và xác minh chữ ký. Đảm bảo job ký chỉ chạy sau khi mọi kiểm tra bắt buộc thành công. Sửa README về bộ nhận giọng Google, Drive trực tiếp, vai trò Apps Script cũ và lệnh test các gói. Không thay logic sản phẩm hay yêu cầu nâng gói CI.

**Nghiệm thu 06A–06C.** Kiểm tra phụ thuộc job trên cấu hình và dùng kịch bản kiểm tra thất bại, không cho phép ký khi Z def lỗi. Khi có quyền chạy CI, lấy ba lượt tương đương để so thời gian chờ, số ca và tổng phút máy chạy. Không chạy ba lượt tốn phí riêng chỉ để lấy số. Nếu phát sinh tiền hoặc mất kiểm tra bắt buộc, giữ quy trình cũ và chỉ nhận phần tài liệu.

**Quay lại.** Hoàn tác riêng cấu hình workflow, giữ bộ test và thay đổi hướng dẫn còn đúng. Đo trên GitHub chỉ sau khi được phép đẩy nhánh hoặc khi có lượt chạy phù hợp.

Đối chiếu [kiểm tra Android](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/.github/workflows/android-check.yml#L52-L86) · [điều kiện build ký](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/.github/workflows/android-apk.yml#L9-L23) · [hướng dẫn hiện tại](https://github.com/trungtn87/Ai-PetServe/blob/a3c16bd9f463d72d117a21c35a7f697ce11ad1f9/README.md#L15-L47).

**Phiếu duyệt 06** — Cho phép sửa cục bộ workflow kiểm tra và README cho T9, giữ mọi điều kiện trước ký. Quyền theo mục 3.

> Duyệt triển khai Đợt 06 theo phiếu 1.3. Chỉ chuẩn bị workflow và tài liệu trên nhánh cục bộ.

## 10. Bàn giao và quyết định tiếp tục

- **Trước khi làm** — Đối chiếu nhánh, mốc phiên bản, quyết định đã có, thay đổi dở và test phù hợp. Mỗi ca của đợt được gắn với một kết quả kỳ vọng trong tài liệu này.
- **Trong đợt đã duyệt** — Dùng dữ liệu giả và máy chủ giả để kiểm tra lỗi mạng, khởi động lại, thao tác lặp và thay đổi từ hai cửa sổ khi liên quan. Chạy bộ test hiện có kèm ca hồi quy mới. Giữ nguyên ngưỡng kiểm tra, chỉ cập nhật kỳ vọng khi chính hành vi đó đã được phê duyệt thay đổi.
- **Khi có lỗi ảnh hưởng dữ liệu hoặc chi phí** — Dừng đường ghi hoặc đường gọi AI có vấn đề. Nêu rõ bản nào còn an toàn và việc nào chưa hoàn thành. Không hạ phiên bản cơ sở dữ liệu, không gỡ app, không tự lấy bản Drive đè lên dữ liệu mới hơn.
- **Khi kết thúc** — Trả bản so sánh trước và sau, thời lượng thực tế, kết quả từng ca, mục chờ thử máy và đề xuất giữ, chỉnh hoặc hoãn. Chưa tự đánh dấu bạn đã nghiệm thu, chưa chuyển tiếp hay phát hành.

**Điểm dừng** · Bàn giao Đợt 04 để Owner xem xét. Đợt 05 và 06 cần duyệt riêng.
