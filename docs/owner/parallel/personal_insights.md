# Nhóm 4 · Phân tích cá nhân

Nhánh `feature/personal-insights` dựa trên `ef6c4a6ab09a8df799ad46ad528be68be0a5f205`, Z 2.31.0+4072. Chủ dự án đã duyệt phạm vi nhóm 3 và 4 cùng các ngưỡng dưới đây. Bản giao chạy độc lập trong widget test. AI 1 giữ phần điều hướng và phát hành.

## Nối vào Hôm nay

Chỉ mở từ thao tác bấm trong ứng dụng chính đã mở khóa. Đưa màn mới lên bằng một route riêng để hủy trạng thái khi quay lại. Không dựng trước màn này trong Z nổi, thông báo, màn khóa hay lúc báo thức đang chiếm ưu tiên.

```dart
import 'package:petserve/features/personal_insights/personal_insights_screen.dart';

// Trong onPressed của mục Phân tích cá nhân
await Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => const PersonalInsightsScreen()),
);
```

Không cần truyền dữ liệu qua engine, tạo provider MoneyFlow hay gọi hàm khởi động. Khi thử có thể truyền `now` kiểu `DateTime Function()` và `source` kiểu `InsightsSource`. Dùng cùng một mốc giờ cho mỗi lượt làm mới.

### Tệp mới

| Tệp | Nội dung |
| --- | --- |
| `lib/features/personal_insights/insight.dart` | Mã quy tắc, khoảng ngày, nội dung từng thẻ |
| `lib/features/personal_insights/spending.dart` | Chi phí, so sánh, ngân sách và trung vị |
| `lib/features/personal_insights/activity.dart` | Bước, giấc chính và chuyến đạp |
| `lib/features/personal_insights/ledger.dart` | Đọc một sổ, giao dịch có hiệu lực và ngân sách |
| `lib/features/personal_insights/source.dart` | Nguồn thật, tách tài chính và sức khỏe |
| `lib/features/personal_insights/personal_insights_screen.dart` | Màn hình, cài đặt, giải thích, làm mới |
| `packages/moneyflow/lib/insight_reader.dart` | Hàm `readExistingMoneyFlow` dùng SQLite chỉ đọc và API `MoneyStore` hiện có |
| `test/personal_insights/{ledger,activity,screen}_test.dart` | Ba bộ kiểm thử với dữ liệu giả |
| `docs/owner/parallel/personal_insights.md` | Phiếu này |

## Dùng trên điện thoại

1. Mở **Hôm nay → Phân tích cá nhân** sau khi AI 1 nối màn. Bấm **Hiện số tiền**. Nếu có nhiều sổ, chọn một sổ. Bấm **Vì sao?** để xem kỳ trước, dữ liệu mẫu và phép tính.
2. Bấm **Sức khỏe** để xem bảy ngày đã kết thúc. Biểu tượng bộ lọc cho phép ẩn từng loại nhận xét trong mục hiện tại. Dùng **Làm mới** sau khi sửa sổ, sửa đêm ngủ hay đổi quyền.
3. Bấm biểu tượng mắt để ẩn. Thử chuyển mục, ra nền rồi quay lại. Không còn số tiền, tên sổ, chi tiết hay nhãn trợ năng chứa số tiền. Chỉ đọc lại khi bấm xem.

## Cơ sở và cách tính

MoneyFlow đã có báo cáo tài sản, chi phí, so sánh tháng, công nợ, dòng tiền, tiến độ ngân sách và tóm tắt. Nhóm 4 dùng lại `businessDate`, `FinancialSummary`, các truy vấn `MoneyStore` và quy ước ngân sách của `planning.dart`. Bổ sung kỳ bảy ngày, cùng kỳ tháng trước, các danh mục tăng, dự báo, khoản cao và giải thích từng kết quả. Không gọi đường tư vấn trong `assistant.dart`.

- **Hôm nay** tính chi ròng của một sổ bằng đồng Việt Nam theo UTC+7. Cộng ghi nợ trừ ghi có của tài khoản chi phí. Khoản hoàn làm giảm chi. Chuyển tiền, vay và trả gốc không làm tăng chi. Phí chuyển và lãi vay tính theo bút toán thực tế. Bỏ cặp giao dịch cũ và bút toán đảo, chỉ lấy bản sửa có hiệu lực. Tách chi tiết theo danh mục và đếm một giao dịch tách dòng đúng một lần.
- **week** so bảy ngày kết thúc hôm qua với bảy ngày liền trước. **month** so từ đầu tháng đến hết phần đã qua của hôm nay với cùng số ngày tháng trước, cắt ở ngày cuối tháng ngắn. Hiện tối đa ba danh mục tăng nhiều nhất. Khi kỳ trước không dương chỉ tính chênh lệch bằng tiền. Báo thiếu lịch sử nếu sổ bắt đầu muộn.
- **budget** tách phần đã chi đến hôm nay khỏi ước tính cuối tháng. Chỉ dự báo ngân sách tháng khi có tối thiểu bảy ngày trọn vẹn, giao dịch có hiệu lực đầu tiên của sổ vào hoặc trước đầu tháng và chi ròng trọn ngày không âm. Lấy chi ròng đến hết hôm qua chia số ngày trọn vẹn rồi nhân số ngày trong tháng. Giả định nhịp chi không đổi. Lịch sử sổ không chứng minh người dùng đã nhập đủ từng khoản. Ngân sách tùy kỳ chỉ tính đã dùng. Không cộng các ngân sách chồng lấn. Đưa ngân sách có tỷ lệ thực chi hoặc dự báo cao nhất lên trước. Không có ngân sách thì bỏ thẻ.
- **unusual** xét bảy ngày đến hôm nay. Mỗi khoản dương phải lớn hơn ba lần trung vị của ít nhất năm khoản dương cùng sổ, cùng danh mục trong 90 ngày liền trước ngày chi. Loại toàn bộ ngày đang xét để không lẫn chính khoản đó và các khoản chưa rõ thứ tự. Đây là gợi ý để đối chiếu, không kết luận gian lận.
- **steps** dùng `StepsStore.read/goal` của Health Connect, tính trung bình và tỷ lệ đạt mục tiêu trên ngày có số liệu, kể cả số 0 thật. Ngày thiếu ngắt chuỗi đã xác nhận. Hiện chuỗi đạt dài nhất trong kỳ.
- **sleep** dùng `SleepStore.read` và `groupNights`. Mỗi ngày thức dậy chọn giấc dài nhất. Loại giấc phụ và đêm có đoạn thiếu. Tách nguồn máy ước đoán và chỉnh tay. Mỗi lần làm mới đều đọc lại để phản ánh sửa hoặc xóa.
- **rides** chỉ lấy `RideStore.list` gồm các chuyến đã lưu. Cộng quãng đường và thời gian đã ghi, đếm ngày bắt đầu riêng biệt, nêu đoạn ngắt GPS. Không suy ra người dùng không vận động từ ngày trống. Chuyến ngắn đang chờ lưu không nằm trong danh sách.

Cả ba mục sức khỏe dùng bảy ngày lịch địa phương kết thúc hôm qua. So trung bình bước và giấc chính khi cả hai kỳ đều đủ bảy ngày. Liệt kê tần suất và quãng đường đã ghi ở hai kỳ đạp xe. Không chẩn đoán hay khuyến nghị y khoa. PR sức khỏe #120, #126 là bản nháp khi đối chiếu, không ghép thay đổi về gửi dữ liệu cho AI.

## Riêng tư, lỗi và giới hạn

- Lúc mở chỉ nạp cài đặt hiển thị. MoneyFlow giữ cờ ẩn riêng trong engine của nó. Màn mới luôn bắt đầu ẩn và yêu cầu chủ động hiện tiền. Đổi mục, ẩn hoặc mất trạng thái hoạt động sẽ bỏ kết quả và vô hiệu hóa lần đọc cũ. Không có biểu đồ hay bản tóm tắt tiền ở Hôm nay. Không đổi hành vi của hai engine, báo thức hoặc cử chỉ.
- Không dùng `MoneyStore.onDevice` khi xem báo cáo vì hàm đó có thể tạo, chuyển đổi hoặc sao lưu sổ. Bộ đọc mở tệp hiện có với `OpenMode.readOnly`, tắt migration, kiểm tra phiên bản và dùng một giao dịch đọc nhất quán trong isolate. Nếu vắng tệp, sai phiên bản hoặc không mở được, hướng dẫn kiểm tra trong MoneyFlow. SQLite có thể quản lý các tệp phụ của WAL khi đọc. Không sửa sổ, schema, cài đặt hay hàng đợi đồng bộ.
- Chỉ gọi cầu nối sức khỏe cho loại đang bật khi chọn Sức khỏe. Không xin quyền, bật theo dõi, đọc điểm GPS, lưu kết quả hay chép lịch sử. Hiện trạng thái riêng khi nguồn tắt, thiếu quyền, cần cài đặt, không hỗ trợ, lỗi hoặc không có bản ghi. Không đưa chi tiết ngoại lệ lên màn hình.
- Chỉ ghi mã quy tắc ẩn sau khi bấm **Áp dụng**, vào `SharedPreferences` với khóa `personal_insights.hidden_rules`. Không ghi sổ được chọn hoặc trạng thái hiện tiền. Nếu không lưu được, báo trên màn và giữ lựa chọn trong phiên. Không thêm quyền, phụ thuộc, phí API, mạng, AI, Drive, Z Desk, log, thông báo hay tự động hóa.
- Tối đa ba thẻ mỗi lượt, ưu tiên khoản cao hoặc ngân sách vượt. Loại trùng theo mã và hai ngày đầu cuối của kỳ. Nút xem tiếp dành cho thẻ thứ tư. **Vì sao?** mở chi tiết ngay trên thẻ.

## Đối chiếu bằng dữ liệu giả

| Tình huống | Kết quả |
| --- | --- |
| Tuần 1.000.000 → 1.250.000 ₫ | Tăng 250.000 ₫, 25%, đúng ba nhóm tăng cao nhất. Kỳ trước 0 không hiện tỷ lệ |
| Tháng 30 ngày, chi 1.000.000 ₫ qua 10 ngày, hôm nay thêm 500.000 ₫ | Đã dùng 60% hạn mức 2.500.000 ₫, ước tính 3.000.000 ₫. Thiếu ngày hoặc lịch sử đầu tháng thì không dự báo |
| Mẫu 10, 10, 20, 25, 30 | Trung vị 20. Khoản 60 không đánh dấu, 61 được đánh dấu. Thử đủ 90 ngày, ngoài 90 ngày, chỉ bốn mẫu và số mẫu chẵn |
| Sửa, hủy, tách dòng, hoàn, phí chuyển giữa hai sổ, vay, trả nợ, lãi | Khớp `FinancialSummary(await store.totals(...))`. Ngày 31/3/2024 chi 195 ₫, cả tháng 275 ₫. So với tháng 2 đủ 29 ngày được 100 ₫. Kiểm thử biên 17 giờ UTC |
| Tệp vắng, sổ cũ, giao dịch đang ghi và thử ghi | Không tạo sổ vắng, không nâng phiên bản cũ hay tạo bản chuyển đổi. Chỉ thấy dữ liệu đã chốt từ kết nối khác. SQLite chặn lệnh INSERT trực tiếp vì kết nối chỉ đọc. Nội dung tệp không đổi từng byte |
| Bước và giấc ngủ | 4/5 ngày đạt, 80%, trung bình 8.000 bước, hai ngày thiếu. Hai giấc cùng ngày chỉ lấy giấc chính. Hai đêm hợp lệ 8 và 6 giờ cho trung bình 7 giờ. Bỏ đêm thiếu, thử sửa và xóa |
| Đạp xe, quyền và dữ liệu | Ba chuyến, hai ngày, 10,8 km, một giờ, một chuyến ngắt GPS. Cầu nối giả chỉ nhận `steps/read`, `sleep/read`, `rides/list`. Không tạo HTTP client trong kiểm thử nguồn sức khỏe, không ghi thêm tùy chọn sức khỏe |
| Giao diện | Đổi sổ, ẩn và hiện, trợ năng, chữ lớn trên màn 320, nền tối, lỗi và thử lại, hai lượt làm mới về ngược thứ tự, thu hồi quyền, ẩn nguồn và mở lại |

## Lệnh kiểm tra

Đã chạy trên Linux với Flutter 3.50.1 và dữ liệu giả, sau bước lấy gói theo quy trình Android của dự án. Các ảnh thử nằm trong thư mục build cục bộ, không đưa vào mã nguồn.

| Lệnh | Kết quả |
| --- | --- |
| `flutter analyze --no-pub` | Không có vấn đề |
| `Z_INSIGHTS_PREVIEW=build/insights flutter test --no-pub -j 1 test/personal_insights` | 17/17 đạt, gồm chụp giao diện ở ba trạng thái. Tạo thư mục ảnh trước khi chạy |
| `flutter test --no-pub -j 2 test/health_test.dart test/sleep_test.dart` | 32/32 đạt |
| `flutter test --no-pub -j 2 packages/moneyflow/test` | 115 đạt. Ca chụp có điều kiện chạy riêng đạt 1/1 với `MONEYFLOW_CAPTURE_DIR` và `MONEYFLOW_CAPTURE_FONT` theo CI |
| `Z_ACTION_PREVIEW=build/insights/action-preview.png flutter test --no-pub -j 2` | Toàn bộ 526/526 đạt, gồm các ca nhóm 4. Ca chụp giao diện nhóm 4 chạy thêm trong lượt riêng |
| `dart format --output=none --set-exit-if-changed` cho mười tệp Dart mới và `git diff --check` | Đạt, kiểm tra cả tệp mới |

## Bàn giao và quay lại

Dừng hiển thị bằng cách bỏ điểm vào màn ở Hôm nay. Có thể hoàn nguyên riêng bản vá nhóm 4 sau khi gỡ điểm vào. Khóa tùy chọn cũ sẽ bị bỏ qua. Không cần chuyển hoặc xóa dữ liệu. Chưa cài lên máy, chưa sửa Android, chưa ghép điều hướng, chưa push hoặc phát hành.

**Cần thử trên điện thoại sau ghép**. Dùng dữ liệu thử khi mất mạng, đối chiếu sổ trong MoneyFlow, đổi quyền Health Connect và kiểm tra lại sau sửa giấc ngủ. Kiểm tra màn hình ứng dụng gần đây, khóa máy và báo thức chen ngang trên thiết bị thật. Chưa có kiểm chứng ảnh xem trước do Android tạo ở thời điểm hệ điều hành chuyển trạng thái.

**Nội dung để AI 1 tổng hợp**. Hôm nay có lối mở Phân tích cá nhân khi máy đã mở khóa. Tài chính mặc định ẩn, cho chọn từng sổ và xem chi ròng, biến động, dự báo ngân sách, khoản cao. Sức khỏe tổng hợp bước, giấc chính và chuyến đạp đã lưu. Nhận xét tính trên máy khi bấm xem, có giải thích và tùy chọn ẩn từng loại. Không tự bật thu thập hay gửi dữ liệu cho AI.
