# Thiết kế hệ thống cho một người dùng

[Lộ trình](../ROADMAP.md) · [Kiến trúc hiện hữu](../ARCHITECTURE.md) · [Luồng trải nghiệm](UX.md) · [Quy tắc AI](../../AGENTS.md)

Đây là thiết kế đích để đưa từng khả năng vào PetServe Z. Chỉ các thành phần được ghi “hiện có” đã được đối chiếu với mã tại `61c44f3`. Tên mới minh họa trách nhiệm, chưa yêu cầu tạo sẵn tệp, bảng hay lớp trống.

## 1. Giữ nền tảng đang chạy

| Hiện có | Trách nhiệm cần bảo toàn | Điểm thay đổi theo nhu cầu |
|---|---|---|
| [App](../../lib/main.dart) và [overlay](../../lib/features/pet_overlay/overlay_entry.dart) | Hai Flutter engine, mỗi bên tạo dịch vụ riêng | Tạo cùng cách điều phối cho cả hai, không giả định biến trong RAM được chia sẻ. |
| [OverlayBridge](../../lib/core/bridge/overlay_bridge.dart) và [OverlayMessage](../../lib/core/bridge/overlay_message.dart) | Sự kiện kiểu, payload JSON, thời điểm | Thông báo dữ liệu đổi theo phiên bản, đọc lại từ kho lưu khi mất sự kiện. |
| [AiBrainProvider](../../lib/features/ai_brain/ai_brain_provider.dart) và [Gemini](../../lib/features/ai_brain/gemini_ai_brain_provider.dart) | Gemini trả lời; chuỗi dự phòng Gemini chính, Gemini dự phòng, rồi Claude nếu Owner bật (C1, xem DECISIONS.md); hiện thực thi công cụ trực tiếp | Tách khâu đề nghị hành động khỏi khâu kiểm tra và thi hành. Duy trì chat thường. |
| [SQLite chat](../../lib/features/memory/sqlite_memory_repository.dart) | `petserve.db` v5, `conversation_state.session` và lịch sử | Giữ phiên khi thêm xác nhận, nhớ dài hạn và việc cá nhân. |
| [Cầu Android](../../packages/petserve_android/android/src/main/java/com/trungtn87/petserve_android/PetserveAndroidPlugin.java) và [báo thức](../../android/app/src/main/kotlin/com/trungtn87/petserve/alarm/) | Lịch, phiên, hàng chờ, hạn và chuông do Android nắm giữ | Cùng một đường gọi từ cả hai engine. Chức năng mới không được phụ thuộc vào giao diện Flutter đang mở. |
| [Kho học](../../lib/features/alarm/data/alarm_storage.dart) và [bản tin](../../lib/features/alarm/data/briefing_repository.dart) | `z_alarm.db` v1 chứa từ đã học, phiên học, cache bản tin | Tách nguồn dữ liệu công việc. Không dùng cache làm nguồn duy nhất cho việc cá nhân. |
| [DriveHubService](../../lib/features/drive_hub/drive_hub_service.dart) và [Apps Script](../../apps_script/Code.gs) | Đọc cấu hình, nhớ chung, việc ưu tiên và ghi hàng đợi | Hub là kết nối tùy chọn. Việc có trong Sheet chưa chứng minh AI khác đã làm xong. |
| [Sức khỏe](../../lib/features/health/health_screen.dart) và [phần Android](../../android/app/src/main/kotlin/com/trungtn87/petserve/health/) | `rides.db` v1 và `sleep.db` v1 do Android nắm giữ. App và Z nổi đọc số gần đây qua `StepData.read`. Đến Android 13, Recording API trả tối đa 10 ngày. Từ Android 14 dùng Health Connect. `StepSession` chỉ tồn tại trong RAM. Lịch sử bước chỉ lưu trên Google Sheets, trang **Theo ngày**. App chính chuyển số ngày của bản cũ khi đồng bộ và chỉ chép về giấc ngủ, chuyến đạp. [Chi tiết](SUC-KHOE.md) | Cả hai engine dùng kênh chỉ đọc `petserve/health_chat`. Chat nhận câu rõ ý xem số cá nhân hoặc có tiền tố `Sức khỏe:` trước MoneyFlow. Dart tính số tổng và trung bình cho Gemini miễn phí, dự phòng Claude theo C1. Tin riêng và biên nhận chỉ ở máy, không vào Drive, ngữ cảnh thường hay nhật ký lỗi. |

## 2. Một đường xử lý cho mọi cách gọi Z

```mermaid
flowchart TD
  A["Chat trong app hoặc overlay"] --> I["Chuẩn hóa yêu cầu và gắn phiên"]
  B["Bản chép đã chọn gửi"] --> I
  C["Ảnh hoặc chữ được chia sẻ"] --> V["Xem trước và chọn phạm vi"]
  V --> I
  I --> R{"Hiểu chính xác trên máy?"}
  R -->|"Có"| P["Đề xuất hành động"]
  R -->|"Thiếu dữ kiện"| Q["Hỏi đúng phần còn thiếu"]
  Q --> I
  R -->|"Cần AI và được phép"| M["Chọn ngữ cảnh tối thiểu"]
  M --> G["Gemini"]
  G -->|"Câu trả lời"| U["Trả kết quả đúng phiên"]
  G -->|"Đề nghị công cụ"| P
  P --> K{"Còn đúng phiên, quyền và phạm vi?"}
  K -->|"Không"| X["Hủy hoặc giải thích"]
  K -->|"Cần Owner"| F["Thẻ xác nhận cụ thể"]
  F -->|"Đồng ý"| K
  F -->|"Hủy"| X
  K -->|"Đủ điều kiện"| E["Thi hành một lần theo mã yêu cầu"]
  E --> D["Android, SQLite hoặc kết nối đã chọn"]
  D --> U
```

Một xác nhận chỉ có hiệu lực cho đúng hành động, đối tượng, tham số và phiên đang hiển thị. Ghi nhận chấp thuận rồi kiểm tra lại trước khi thực hiện. Khi sửa giờ hoặc đổi đích, yêu cầu xác nhận cũ mất hiệu lực. Câu trả lời thường cũng phải qua kiểm tra phiên khi hiển thị hoặc lưu.

## 3. Hợp đồng tối thiểu giữa các phần

Áp dụng dần bằng kiểu dữ liệu Dart trong ứng dụng. Chỉ chuyển thành dữ liệu JSON khi qua bridge hoặc dịch vụ ngoài. Không cần máy chủ điều phối.

| Đối tượng đề xuất | Trường tối thiểu | Ý nghĩa khi xử lý lỗi |
|---|---|---|
| Yêu cầu | `requestId, session, source, createdAt, locale, zone, hubRevision?` | Sinh mã khi Owner gửi. Thử lại giữ nguyên mã. Câu mới có mã mới, dù cùng nội dung. |
| Hành động | `actionId, kind, targetId?, arguments, expectedRevision?, risk` | Một yêu cầu nhiều việc có nhiều mã con. Chỉ nhận loại được đăng ký, kiểm tra kiểu, giới hạn và đối tượng. |
| Xác nhận | `actionId, session, targetRevision, argumentsDigest, expiresAt` | Hết hạn, sai tham số, đã dùng hoặc đổi phiên thì hủy. Không lưu văn bản riêng vào nhật ký. |
| Kết quả | `actionId, status, externalId?, changedRevision?, reason?` | Trạng thái phân biệt đã làm, đang chờ, bị hủy, thất bại, chưa biết kết quả. Đừng hiển thị thành công khi chưa có bằng chứng. |
| Thông báo giữa hai engine | `type, revision, entityId?, requestId?` trong phong bì hiện có | Sự kiện có thể tới trễ, lặp hoặc thất lạc. Không gửi khóa, nội dung nhớ, âm thanh hoặc ảnh qua kênh này. |

**Từ V1.1.** Dùng kiểm tra phiên hiện có, danh sách hành động cho phép và một điểm thi hành chung. Trước mỗi lần ghi, xác thực lại phiên chat, phiên bản cấu hình và quyền. Xóa chat làm mất hiệu lực mọi đề nghị chưa bắt đầu. Ghi từ xa đã gửi có thể hoàn tất, không hứa hoàn tác. Khi nhiều thao tác đi cùng nhau, liệt kê riêng phần đã làm và phần lỗi, chỉ thử lại phần chưa xong.

**Từ V1.4.** Nếu cần khôi phục sau khi tiến trình bị dừng, lưu trạng thái tác vụ đang dở cùng thay đổi cục bộ trong một transaction ngắn. Dành quyền xử lý bằng cập nhật có điều kiện theo mã hành động duy nhất. Gọi Android hoặc HTTP ngoài transaction. Khi mở lại, đối chiếu mã với bên nhận trước khi gửi tiếp. Nếu bên nhận không hỗ trợ kiểm tra hoặc chống lặp, hỏi Owner khi kết quả chưa rõ. Không xây hàng đợi mạng cho chức năng chỉ đọc.

## 4. Dữ liệu nào thuộc về đâu?

| Dữ liệu | Nguồn quyết định | Nguyên tắc |
|---|---|---|
| Lịch báo thức, phiên đang reo | Android, `z_alarm` và AlarmManager | Đối chiếu lịch đã lưu với lần hẹn hệ thống. Flutter hiển thị bản chụp trạng thái. Không có bản sao lịch có quyền ghi độc lập trong SQLite. |
| Sức khỏe | Bước chân trên Sheets. Giờ ngủ và chuyến đạp có SQLite trên Android, bảng và GPX riêng trong PetServe Z/Sức khỏe | App chính dùng DriveApiClient với drive.file, ghim tài khoản và mã thư mục, bảng. Nhận ngày theo ngày lịch và chuyến theo mili giây bắt đầu. Chỉ xác nhận dấu sau ghi thành công. Giữ lệnh xóa khi mất mạng. Bước chân lấy số cao hơn giữa máy và bảng từng ngày, chỉ app chính ghi bảng. Giấc ngủ và chuyến đạp chép về sau xác nhận, ưu tiên máy. |
| Phiên chat, tin nhắn | `petserve.db` | Xóa chat tăng phiên trong transaction. Không tự xóa điều Owner lưu riêng hoặc lịch. Giải thích ranh giới trước khi xóa. |
| Tiến độ học | `z_alarm.db` | Tính một lần theo UUID phiên. Tắt khẩn cấp không cộng điểm. |
| Cấu hình, khóa | Tùy chọn cục bộ và kho khóa bảo mật hiện có | Tách giá trị do Owner nhập với giá trị đồng bộ. Thay Hub tăng phiên bản, vô hiệu hóa dữ liệu cũ ở cả hai engine. |
| Ghi nhớ, việc cá nhân và lịch nhắc mới | Bảng riêng trong SQLite khi giai đoạn tương ứng được duyệt | Mỗi mục có mã ổn định và phiên bản. Giữ việc cục bộ khi ngắt Hub. Xóa thật theo lựa chọn, chỉ giữ dấu xóa tối thiểu khi cần đồng bộ. |
| Task Hub hoặc dữ liệu từ ứng dụng khác | Nguồn ngoài tương ứng | Khóa theo nguồn và mã gốc, kèm thời điểm lấy. Chỉ coi là bản sao cục bộ. Không gộp theo tiêu đề và không tự chép ngược. |
| Giọng nói và ảnh vừa xem | Bộ nhớ tạm trong phiên thao tác | Dọn khi hủy hoặc kết thúc. Chỉ nội dung Owner chọn lưu mới chuyển sang kho lâu dài. |

**Đổi cấu trúc dữ liệu.** Trước mỗi lần thay schema, xác định phiên bản trên máy, chụp bản sao thử an toàn, ưu tiên thêm bảng hoặc cột, thử nâng cấp từ bản cũ có dữ liệu và từ cài mới. Thử mở đồng thời hai engine, gián đoạn giữa chừng và nâng cấp lại. Giữ đường đọc cũ trong giai đoạn chuyển tiếp. Không hạ phiên bản database bằng cách xóa dữ liệu.

## 5. Quyền hành động dự kiến của Z

| Yêu cầu | Phản hồi đề xuất |
|---|---|
| Xem lịch, xem việc, dịch nội dung đã chọn | Trả ngay khi có quyền đọc cần thiết. Hỏi nếu nội dung phải gửi ra ngoài mà Owner chưa cho phép. |
| Tạo việc, nhắc một lần có giờ rõ | Thực hiện theo lựa chọn đã chốt, hiện kết quả và đường sửa. Mơ hồ thì hỏi lại. |
| Tắt, xóa hoặc thay nhiều lịch, quên dữ liệu, ghi vào dịch vụ khác | Xem trước mục tiêu và tác động, xác nhận theo phạm vi. Không dùng câu AI tự sinh làm xác nhận. |
| Nội dung xuất phát từ ảnh, Sheet, tài liệu và câu trả lời từ model | Chỉ là thông tin để đọc. Muốn chuyển thành hành động phải có yêu cầu riêng của Owner. |
| Phiên báo thức đang reo | Lịch bật nhiệm vụ chỉ kết thúc khi hoàn thành hoặc thoát khẩn cấp. Lịch chỉ đổ chuông cho phép tắt một chạm sau khi Android đối chiếu mã phiên và chế độ. Chưa mở quyền cho chat hay kết nối khác. |

## 6. Mở rộng theo chiều sâu

1. Thêm khả năng đầu tiên ngay cạnh tính năng đang dùng. Tách giao diện chung khi có ít nhất hai nơi cần chung hành vi. Không dựng hệ thống plugin tải mã động.
2. Thêm một nguồn đầu vào bằng cách trả về yêu cầu chuẩn. Thêm một công cụ bằng cách khai báo tham số, quyền, ví dụ, điều kiện chạy, khả năng hoàn tác và cách kiểm tra kết quả. Giao diện không gọi API mới một cách riêng lẻ.
3. Khi thêm model khác, dùng cùng bộ kiểm tra câu trả lời và đề nghị hành động. Không đổi nhà cung cấp hoặc đưa dữ liệu sang nơi khác khi hết hạn mức nếu chưa được chốt. Riêng chuyển sang Claude khi Gemini lỗi đã được chốt ở C1.
4. Nếu muốn thêm nhân vật, giữ `PetState`, `PetAvatarRenderer` và [gói ảnh](../../lib/features/pet_overlay/renderer/zodiac_pet_pack.dart) độc lập. Thử thiếu ảnh và giảm chuyển động. Chỉ làm khi Owner muốn.
5. Với kết nối mới, dùng [quy trình V2.0](V2.0.md). Tắt riêng từng nguồn, thử với dữ liệu mô phỏng rồi mới xem xét quyền đọc thật. Không yêu cầu thay kho dữ liệu chính, đăng nhập chung hoặc dịch vụ chạy liên tục.

## 7. Vận hành trên máy cá nhân

- Khi mở app, khi trở lại và khi có sự kiện, đọc lại phiên bản liên quan. Chỉ cập nhật đếm ngược khi có phiên báo thức. Duy trì cơ chế phục hồi mất sự kiện, kiểm tra hành vi khi overlay hoạt động độc lập.
- Khi mất mạng, việc cục bộ vẫn chạy. Báo trạng thái cũ trên dữ liệu ngoài, giữ nháp cho yêu cầu AI, không tự gửi nội dung chờ khi kết nối lại nếu chưa chốt.
- Khi khóa màn hình, ẩn nội dung riêng theo lựa chọn đã chốt. Khi có chuông, dừng mic và đọc giọng nói, ưu tiên màn hình báo thức. Trở lại bằng thao tác của Owner.
- Đo tại máy bằng số lượt gọi, thời gian, số lần lỗi hoặc thử lại và số ký tự gửi. Chỉ ghi khi cần chẩn đoán, có cách xóa, không thu hành vi từ xa. Đối chiếu bằng [kịch bản nghiệm thu](VALIDATION.md).
