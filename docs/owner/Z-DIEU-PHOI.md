# Z điều phối nhiều việc trong một câu

**1.3.4+4019 · Đã triển khai và kiểm tra kỹ thuật, chờ thử trên điện thoại**

Áp dụng cho chat trong ứng dụng và cửa sổ nổi. Bản chép giọng nói đi cùng đường xử lý sau khi người dùng bấm gửi. Tất cả ví dụ là dữ liệu giả.

## Trải nghiệm cần đạt

> Anh đổ xăng 100k và mai 8 giờ sáng nhắc anh bảo dưỡng xe.

Giả sử hôm nay là ngày 12/08/2026. Z hiển thị hai mục trong cùng một thẻ tại Mini Chat. Z không mở liên tiếp hai màn hình và không buộc người dùng nhập lại lời nhắc.

| Mục | Nội dung và thao tác |
|---|---|
| Ghi chi | 100.000 ₫ · Xăng xe · 12/08. Chọn nguồn tiền nếu chưa rõ. Có thể sửa số tiền, ngày, sổ, nguồn và danh mục. |
| Nhắc một lần | Bảo dưỡng xe · 08 giờ sáng ngày 13/08 theo giờ máy. Có thể sửa nội dung và giờ. |
| Cuối thẻ | Mỗi mục có ô chọn và nút Sửa. Nút chính ghi đúng số việc đã chọn. Bỏ chọn một mục để làm riêng mục kia. Hủy bỏ toàn bộ phần chưa chạy. |

Chỉ cho xác nhận khi mọi mục được chọn đều đủ dữ liệu. Nếu thiếu nguồn tiền, hiện ngay các nguồn hợp lệ của đúng sổ. Không tự lấy nguồn đầu tiên. Nếu nói “8 giờ” chưa rõ buổi, hỏi “8 giờ sáng hay tối?” ngay trên dòng nhắc. Không tự sửa thời điểm đã qua thành ngày khác. Tính “mai” theo ngày gửi và hiển thị ngày cụ thể, kiểm tra lại nếu múi giờ đổi.

**Sửa bằng câu tiếp theo** — “Sửa tiền xăng thành 120k, còn lại giữ nguyên” cập nhật bản nháp cũ. “Chỉ nhắc thôi” bỏ chọn mục ghi chi. Câu sửa chỉ áp dụng khi còn một thẻ liên quan trong phiên. Nếu có hai khoản cùng loại thì cho chọn. “Ừ”, “ok” hay bản chép từ mic không tự xác nhận ghi.

**Khi chạy** — Sau một lần bấm xác nhận, mỗi mục hiện kết quả riêng. Ví dụ “Đã ghi 100.000 ₫ vào Ví tiền mặt” và “Chưa đặt nhắc vì thông báo đang tắt”. Nút tiếp theo chỉ tác động tới lời nhắc. Không tự xóa khoản chi đã ghi. Nếu bỏ dở hoặc thu gọn, giữ thẻ trong phiên, không hiện nội dung trên dải Z nép cạnh.

## Phạm vi bản đầu

| Nhóm | Làm trong bản đầu | Giữ luồng riêng hoặc hoãn |
|---|---|---|
| Tài chính | Tạo khoản thu hoặc chi thông thường qua logic ghi của MoneyFlow. Chọn sổ và nguồn ngay trên thẻ. | Chuyển tiền, công nợ, xóa dữ liệu, khôi phục Drive và thao tác hàng loạt vẫn dùng màn hình chuyên biệt. |
| Nhắc việc | Bổ sung nhắc cá nhân một lần trên máy, có nhãn và thời điểm. Hiển thị lịch vừa tạo để hủy hoặc sửa. | Danh sách công việc, lặp phức tạp và Google Calendar để giai đoạn sau. Không thay thế báo thức nhiệm vụ hoặc lịch nhắc nợ. |
| Nhạc và thời gian | Ghép lệnh phát, tạm dừng, chuyển bài, xem báo thức, đọc thời gian còn lại hoặc bắt đầu đếm ngược. | Nếu đã có bộ đếm, yêu cầu quyết định riêng trước khi thay thế. Không hủy chuông đang reo. |
| Máy tính, Drive, trí nhớ | Nhận ra phần việc cần chuyển và hiện nút mở đúng luồng. | Không tự giao việc cho Z Desk, tự ghi trí nhớ dài hạn, đổi cấu hình hay tự đồng ý thao tác đặc biệt. |
| Trò chuyện | Giữ chat thường, phiên dịch và chuỗi AI dự phòng hiện có. | Chưa dùng mô hình trực tuyến để suy luận lệnh ghép có dữ liệu riêng. |

Z xử lý tối đa **ba việc độc lập** trong một lượt. Nếu có bốn việc, hoặc câu có điều kiện như “nếu đã nhận lương thì…”, hiển thị phần chưa hỗ trợ và yêu cầu tách câu. Không tự chạy ba việc đầu. Với yêu cầu mở luồng riêng, nêu rõ “Chưa thực hiện” và giữ các mục khác cho người dùng chọn. Chỉ ghi kết quả khi có phản hồi từ nơi thực hiện.

## Mini Chat và các tình huống dễ nhầm

- Dùng chung thẻ trong ứng dụng và cửa sổ nổi 332 × 430 dp. Khi bàn phím mở hoặc chữ lớn, cho cuộn phần nội dung. Giữ hàng nút xác nhận nhìn thấy, giữ cử chỉ thu gọn và không làm Z tự nép khi đang xử lý trên thẻ.
- Giữ lệnh đơn đã có. Khi nhận ra nhiều việc, xem tất cả trước khi chạy. Chỉ đọc dữ liệu trên máy thì trả lời ngay. Ghi sổ, đặt nhắc hay điều khiển trong thẻ ghép đều chờ bấm xác nhận. Mỗi mục trong lần bấm vẫn có xác nhận riêng gắn với nội dung đã hiển thị.
- Nhận diện câu trích dẫn, phủ định và câu hỏi trước khi định tuyến. “Dịch câu ‘mua xăng 100k’ sang tiếng Anh” không tạo giao dịch. Với câu dịch chứa phần tài chính, hỏi trước khi gửi nội dung được chọn ra ngoài. “Đừng ghi tiền xăng, chỉ nhắc bảo dưỡng xe” chỉ cho xem lời nhắc.
- Khi đang bật Máy tính, câu có cả chi tiêu và việc cho máy tính phải được tách trên điện thoại trước. Chỉ chuyển đoạn đã xem trước cho Z Desk khi người dùng chọn gửi. Nếu chưa tách chắc chắn thì giữ nguyên trên máy, hỏi lại. Không gửi nhầm cả câu sang dịch vụ dự phòng.
- Khi chưa hiểu một phần, đánh dấu trực tiếp phần đó để sửa hoặc bỏ. Không coi việc phân tích sai là quyền chuyển cả câu sang chat trực tuyến.

## Điểm nối và dữ liệu

Ở bản trước (c9d33fe), [Mini Chat](../../lib/features/pet_overlay/widgets/mini_chat_panel.dart) kiểm tra MoneyFlow trước Z Desk và chat. [Bộ đọc lệnh tài chính](../../packages/moneyflow/lib/command.dart) xử lý một hành động mỗi lần. [openMoney](../../lib/features/money.dart) chỉ xác nhận mở màn hình. [Gemini](../../lib/features/ai_brain/gemini_ai_brain_provider.dart) đã có thể gọi nhiều công cụ. Bản 1.3.4 dùng [bộ tách lệnh](../../lib/features/actions/plan.dart) và [bộ điều phối](../../lib/features/actions/coordinator.dart) trước khi chuyển sang các luồng cũ.

1. Trước khi lưu chat hoặc gửi mạng, nhận dạng chế độ, dữ liệu riêng, câu sửa và các cụm hành động trên máy. Không cắt máy móc theo dấu phẩy hoặc từ “và”. Giữ số, đơn vị và thời gian gắn với đúng cụm. Ưu tiên chuẩn hóa tiếng Việt như “100k”, “một trăm nghìn”, “tám rưỡi sáng”.
2. Mỗi bộ xử lý trả về đề xuất có kiểu, đối tượng, tham số, phần còn thiếu và yêu cầu xác nhận. Dùng hợp đồng trong [SYSTEM](SYSTEM.md). Chỉ nhận công cụ có tên và tham số hợp lệ. AI chỉ được đề xuất khi tham gia luồng này. Không gọi lại đường thi hành cũ trên cùng lượt.
3. Tách bộ xử lý tài chính khỏi lệnh chỉ mở màn hình. Ghi khoản chi và mã hành động trong cùng giao dịch của sổ. Đọc lại mã giao dịch trước khi báo thành công. Dùng cơ chế sao lưu MoneyFlow hiện có. Nếu sổ đang chuyển đổi, vừa khôi phục hoặc nguồn bị xóa, phải chọn lại.
4. Nhắc một lần là phần mới lấy từ [V1.4](V1.4.md). Dùng lịch cục bộ có mã riêng, kiểm tra quyền thông báo, khả năng hẹn giờ và phục hồi lịch sau khởi động lại. Kiểm tra lịch thực nhận trước khi báo “Đã đặt”. Cho biết nếu Android chỉ cho phép nhắc gần giờ. Không tự xin thêm quyền hoặc chuyển thành báo thức.
5. Trước khi chạy, kiểm tra phiên, hạn đề xuất, quyền, đích và phiên bản dữ liệu. Đổi tham số làm mất xác nhận cũ. Đề xuất hết hạn sau 10 phút, cho xem lại trước khi xác nhận mới. Xóa chat hủy phần chưa chạy. Dùng mã hành động và cập nhật có điều kiện trong kho cục bộ dùng chung để chống bấm đúp hoặc hai cửa sổ cùng ghi. Nếu tiến trình chết, đối chiếu mã tại nơi nhận. Kết quả chưa rõ thì hiện “Cần kiểm tra”, không tự gửi lại.
6. Thẻ và nội dung nhạy cảm tách khỏi lịch sử chat đồng bộ. Chỉ giữ nháp cục bộ đến khi hủy, hết hạn hoặc kết thúc phiên. Giữ mã và trạng thái tối thiểu phục vụ đối chiếu. Không lưu âm thanh, câu gốc nhạy cảm hoặc số dư vào log. Không sao chép sổ vào bộ nhớ AI. Cầu nối giữa hai cửa sổ chỉ phát mã và phiên bản. Giọng nói vẫn phụ thuộc dịch vụ nhận giọng Android đã chọn.
7. Mặc định bật trong **Cài đặt → AI · Xử lý nhiều việc**. Khi tắt, dừng đề xuất mới, hủy phần chưa chạy và giữ dữ liệu đã ghi. Với câu ghép có dữ liệu riêng, yêu cầu tách câu trước khi chuyển luồng. Không thêm máy chủ hoặc chi phí AI cho lệnh ghép cục bộ.

## Tiêu chí nghiệm thu bằng dữ liệu giả

| Tình huống | Dấu hiệu đạt |
|---|---|
| Gõ câu mẫu khi mất mạng, chọn ví rồi xác nhận | Một khoản chi, một lịch nhắc. Ngày mai và số tiền được tách đúng. |
| “Mua bánh và sữa 70k” hoặc “chi 1,5 triệu” | Một khoản duy nhất, giữ đúng số tiền. |
| Sửa 100k thành 120k, đổi giờ rồi bỏ chọn ghi chi | Chỉ một lịch theo giờ mới, sổ không đổi. |
| Nhấn hai lần, xác nhận cùng thẻ từ hai cửa sổ, hoặc đóng ứng dụng sau khi đã ghi | Tối đa một giao dịch cho một mã. Hai yêu cầu mới giống nhau vẫn có mã khác nhau. |
| Tắt thông báo, thu gọn, mở lại và thử riêng phần nhắc | Kết quả ghi chi còn nguyên. Thử lại không tạo khoản chi thứ hai. |
| Đang phiên dịch, bật Máy tính, câu phủ định, câu bốn việc | Không ghi ngoài ý muốn. Kiểm tra nội dung giả ở cầu nối, AI, nhật ký và Drive. |
| Xóa chat hoặc khôi phục sổ trên cửa sổ khác trước khi bấm | Lệnh cũ mất hiệu lực. Không ghi vào dữ liệu mới. |
| Chữ lớn, bàn phím, mic, Z nép cạnh, báo thức xen vào | Không mất nháp, không che nút, ưu tiên báo thức, không tự chạy khi quay lại. |

## Trạng thái bản thử 1.3.4

- [x] Đã triển khai thẻ dùng chung, sửa bằng câu tiếp theo, chọn từng mục, xác nhận một lần và xử lý lỗi từng mục. Thẻ hết hiệu lực sau 10 phút. Z dọn thẻ hết hạn khi đọc lại. Lời nhắc đã đặt và khoản đã ghi vẫn còn khi đóng thẻ.
- [x] Đã kiểm tra bằng dữ liệu giả. 106 kiểm thử liên quan đạt, gồm xác nhận đồng thời, thử lại khi chưa đặt được nhắc, bỏ chọn khoản chi, khôi phục sổ, mở lại Mini Chat và hiển thị ở 332 × 430 dp. Flutter Analyze không báo lỗi. APK debug ARM64 có cùng chữ ký và danh sách quyền với bản thử 1.3.3.
- [ ] Thử trên thiết bị thật cả hai cửa sổ, bàn phím, cỡ chữ lớn, nhận giọng, quyền thông báo, độ trễ lúc máy ngủ, đổi giờ và khởi động lại. Chờ Owner nghiệm thu.

Trong **Cài đặt → AI · Xử lý nhiều việc**, chạm một lời nhắc để sửa hoặc chọn biểu tượng thùng rác để hủy. Android có thể chỉ cho phép nhắc gần giờ đã chọn. Lịch nhắc cá nhân chỉ nằm trên máy. Tắt **Tách lệnh trong Mini Chat** để quay lại luồng cũ và bỏ thẻ chờ.

Bộ tách lệnh nhận dạng theo mẫu tiếng Việt. Khi Z hiểu thiếu, sửa hoặc tách câu trước khi xác nhận. Lệnh máy tính, sao lưu, khôi phục và ghi nhớ vẫn cần thao tác riêng. Khoản thu chi đã ghi dùng cơ chế sao lưu hiện có của MoneyFlow.
