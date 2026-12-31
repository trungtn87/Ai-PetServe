# Z Desk · Tuyển, dạy và giao việc cho trợ lý

**Cập nhật khi tích hợp Đợt 02 và 04.** Chat và giọng nói thông thường xử lý trên máy. Việc AI có công cụ tạm dừng, giữ lịch sử và nút dừng. Trợ lý 0.6 vẫn dùng được khi bạn bật. Mở, xem danh sách và xem trước không gọi AI. Chỉ dùng AI khi bạn chủ động bấm gợi ý, giao báo cáo hoặc xác nhận sửa hay giao lại. Telegram đã ghép vẫn cần bấm nút giao. Không tự chạy lại báo cáo bị gián đoạn.

**Cập nhật Z Desk 0.8.0.** Hai điều dưới đây đã đổi: bài tự kiểm tra trong Kết nối mở được CLI, và MCP riêng tư không còn chặn hai CLI. Xem [mở khóa AI trên PC](../../desktop/TRO-LY.md#mở-khóa-ai-trên-pc). Phần còn lại giữ như lúc duyệt.

**Z Desk 0.6 · Đã duyệt triển khai, chờ thử thiết bị.** [Hướng dẫn bản thử](../../desktop/TRO-LY.md). Đối chiếu nhánh [main tại 749e293](https://github.com/trungtn87/Ai-PetServe/tree/749e2936c60dbae2eef18945a4c8b933dc16a14e), Z Desk 0.5.0. Tình huống dưới đây dùng dữ liệu giả. Tên lệnh, tệp và giới hạn mới là đề xuất.

[Quyết định đã chốt](DECISIONS.md) · [Z Desk hiện tại](../../desktop/README.md) · [Lộ trình](../ROADMAP.md) · [Mini Chat](UX.md) · [Nghiệm thu](VALIDATION.md)

## 1. Kết quả cần đạt

Bạn có thể nhắn “Tuyển An làm thư ký, cuối tuần viết báo cáo gọn từ ghi chú tôi đưa”, xem và sửa hồ sơ, giao việc rồi nhận bản nháp. Khi góp ý, bạn chọn sửa đúng bản đang đọc hoặc dạy An dùng cách viết mới từ lần sau. Bạn không cần chép lại lời dặn hay vào màn hình cấu hình mỗi lần giao việc.

**Phân luồng theo lựa chọn của bạn.** Chat Android trong app và Z nổi tiếp tục quản lý việc trên điện thoại như hiện nay. Trên điện thoại chỉ có hai lối giao việc cho trợ lý Z Desk là vào **Máy tính** hoặc nhắn bot **Telegram** đã ghép. Cửa sổ Z Desk trên Windows vẫn là nơi quản lý và giao việc trực tiếp.

| Nơi đang dùng | Ví dụ | Z xử lý ra sao |
|---|---|---|
| Chat Android hoặc Z nổi bình thường | “Mai nhắc tôi gửi báo cáo” | Dùng quy trình nhắc việc hiện có. Không tạo việc trên PC. |
| Chat Android hoặc Z nổi bình thường | “An ơi, tổng hợp báo cáo” | Không tự bật Máy tính, không tra hồ sơ An trên PC. Vẫn theo luồng chat hiện tại. |
| Máy tính → Giao việc cho Z Desk | “An ơi, tổng hợp báo cáo” | Chọn An, xem lại nguồn, gửi việc và theo dõi tại Máy tính. |
| Bot Telegram đã ghép | “An ơi, tổng hợp báo cáo” | Nhận việc qua bot. Kết quả ở đúng cuộc trò chuyện và trên PC. Không đưa vào Chat Android. |

Mỗi trợ lý là một hồ sơ có phiên bản, dùng chung kết nối AI bạn đăng nhập trên Windows. Ưu tiên Codex qua ChatGPT hoặc Antigravity qua Google với mô hình Gemini khả dụng. Không cần mua API riêng để thử luồng soạn thảo này nếu tài khoản, phiên bản CLI, chính sách và hạn mức cho phép.

**Ba quyết định thiết kế chính**

1. Giữ nguyên trang **Việc**, thêm **Trợ lý** và **Kết nối** bên trong. Việc cũ không chọn trợ lý vẫn chạy theo D2 + D4. Luồng mới chỉ làm việc với đoạn chữ được chọn. Bản đầu chưa tự đọc sổ cá nhân, tìm khắp Drive hay gọi công cụ.
2. Một lượt AI kết thúc khi có bản nháp. Hàng đợi chuyển sang việc tiếp theo ngay cả khi bạn chưa đọc. Duyệt bản nháp không đồng nghĩa với cho phép chạy công cụ.
3. Z Desk giữ bản chính. Điện thoại và Telegram gửi yêu cầu, xem trạng thái và phản hồi. Telegram chỉ thấy việc khởi tạo ở đúng cuộc trò chuyện đã ghép. Máy tính tắt thì bot không xử lý được việc mới.

## 2. Một tuần dùng thử

| Bước | Bạn làm gì | Z trả gì và giữ gì |
|---|---|---|
| 1 · Kết nối | Mở Việc → Kết nối. Chọn tài khoản ChatGPT hoặc Google. | Kiểm tra công cụ, đăng nhập chính chủ trên máy, phiên bản và khả năng chạy an toàn. Thử bằng câu giả khi bấm **Thử kết nối**. Hiển thị kết quả từng bước. |
| 2 · Tuyển | Nhập “Tuyển An làm thư ký. Báo cáo dưới 80 từ. Không tự điền người phụ trách.” | Z điền bản nháp hồ sơ. Có thể sửa tên, lời dặn, AI, kênh và mẫu kết quả. Chỉ lưu khi bấm **Tuyển An**. Nếu chưa kết nối AI, chọn mẫu và tự nhập. |
| 3 · Giao | Chọn An, dán “Đã chốt dàn ý. Thiếu hai ảnh. Duyệt bản mẫu thứ Sáu. Chưa giao ai phụ trách.” | Xem trước đúng đoạn sẽ gửi, tên trợ lý, AI, nơi nhận kết quả. Bấm **Giao việc**. Z trả mã B17 khi PC đã ghi nhận. |
| 4 · Xem | Mở B17 trên PC hoặc đúng kênh đã giao. | “Đã xong — Chốt dàn ý. Còn vướng — Thiếu hai ảnh. Tiếp theo — Duyệt bản mẫu thứ Sáu. Phụ trách — Chưa xác định.” Có nút xem lại ghi chú gốc. |
| 5 · Sửa | Chọn **Góp ý** rồi nhập “Đưa phần còn vướng lên đầu.” | **Chỉ sửa bản này** tạo bản 2 từ bản 1, giữ nguyên hồ sơ. Nếu lỗi, bản 1 vẫn đọc được. |
| 6 · Dạy | Chọn **Dạy An**, xem đúng lời dặn được thêm và bấm **Lưu cho lần sau**. | Hồ sơ An chuyển từ v1 sang v2. Không lưu cả cuộc trò chuyện làm trí nhớ. Có thể xem lịch sử và khôi phục bản cũ. Không đổi các việc đã xếp hàng. |
| 7 · Chốt | Xem lại bản 2, bấm **Duyệt bản này**. | Z ghi nhận bản 2 đã duyệt. Bạn có thể sao chép hoặc tải tệp văn bản từ PC. Z không tự gửi mail, đăng bài, ghi sổ hay chạy công cụ. |
| 8 · Kiểm tra | Giao một ghi chú khác cho An và cho trợ lý thứ hai. | An đưa vướng mắc lên đầu. Trợ lý còn lại giữ cách viết cũ. Không lẫn chi tiết “hai ảnh” vào báo cáo mới. |

**Mẫu khởi đầu** gồm Thư ký (quyết định, việc tiếp, mốc, người phụ trách), Điều phối (việc ưu tiên, phụ thuộc, điểm cần hỏi) và Báo cáo (vướng mắc, kết quả, kế hoạch, nguồn). Chưa tuyển ai thì hiện “Bạn muốn Z giúp việc gì?” và nút **Chọn mẫu**. Mẫu không xuất hiện như nhân viên đang làm thật.

**Giao việc bằng tên.** Chọn trên danh sách hoặc dùng “@An …” trong đúng chế độ. Ưu tiên chọn rõ tên. Khi gõ thiếu dấu trùng nhiều người, hỏi lại bằng danh sách. Khi chưa chọn ai, giữ đường giao việc cũ trên PC và trong Máy tính. Telegram chỉ nhận việc có trợ lý hợp lệ. Không tự đoán người, không tự chia việc hay gửi sang hai AI để so sánh.

## 3. Mỗi kênh làm được gì?

| Thao tác | Windows | Máy tính trên Android đã ghép | Telegram đã ghép |
|---|---|---|---|
| Kết nối, thu hồi kênh, chọn tài khoản | Có | Xem trạng thái tối thiểu | Không hiển thị cấu hình |
| Tuyển, sửa lời dặn lâu dài | Duyệt và khôi phục phiên bản | Xem, duyệt hồ sơ chỉ soạn chữ trong phạm vi đã bật | Soạn đề nghị, chuyển PC hoặc mục Máy tính xác nhận |
| Giao ghi chú | Nhập hoặc dán | Nhập, dán hoặc nói rồi xem lại | Tin văn bản gửi trực tiếp cho bot |
| Đọc và góp ý | Tất cả việc của Owner | Việc của thiết bị và đề nghị được chuyển rõ ràng | Chỉ việc của cuộc chat đã ghép, trong lần ghép hiện tại |
| Duyệt nội dung | Có | Có, theo phạm vi trên | Có, chỉ chốt bản đang xem |
| Ghi qua MCP, lệnh nguồn, UltraViewer | Luồng D2 cũ | Luồng D4 cũ, đúng thiết bị | Không |
| Đổi AI, bật API tính phí | Chỉ trên PC, trước khi gửi | Xem, hủy nếu không muốn gửi | Không |

### Windows

Trong **Việc**, giữ lối giao việc hiện tại và bổ sung ba phần. **Hộp việc** lọc Đang làm, Chờ xem, Đã duyệt và Lỗi. Chi tiết hiển thị yêu cầu, nguồn, phiên bản hồ sơ, AI thực chạy, bản nháp và lịch sử sửa. **Trợ lý** chứa hồ sơ và nút Tuyển. **Kết nối** gom tài khoản CLI, trạng thái Telegram cùng liên kết tới cài đặt Gemini API, Claude và Drive hiện tại. Giữ thanh điều hướng, nền sáng/tối và màu nhấn của Z Desk. Khi chưa bật tiến trình nhận lệnh, giải thích và mở đúng trang Điều khiển từ xa. Không tự bật nền.

### Android · Chỉ giao cho Z Desk trong Máy tính

- **Vào từ ứng dụng.** Trong [màn hình Máy tính](../../lib/features/remote_desktop/remote_desktop_screen.dart), đề xuất thêm thẻ **Giao việc cho Z Desk** cạnh các chức năng đang có. Giữ chuyển tệp và điều khiển từ xa. Không thêm nút chọn AI, nhân viên hoặc dự án vào Chat thường.
- **Vào từ Z nổi.** Giữ Z → **Máy tính**, hoặc chủ động bật **Máy tính** trong Mini Chat như hiện tại. Dùng chung phần giao việc. Nhắc tên trợ lý, gọi “Z ơi”, nhận thông báo hay ghép máy thành công không tự bật chế độ này.
- **Quay lại Chat.** Thoát Máy tính thì câu tiếp theo đi theo luồng điện thoại. Không chép lịch sử, bản nháp hay phản hồi giữa hai nơi. Việc đã được PC nhận tiếp tục chạy trừ khi bạn bấm Dừng việc. Thông báo kết quả mở đúng việc trong Máy tính. Không tự gửi bản nháp khi kết nối lại.
- **Giữ hành vi cũ.** Các lệnh điện thoại và cấu hình AI đang dùng giữ nguyên. Với thẻ lệnh ghép có bước PC, lối vào trợ lý mới chỉ mở Máy tính để xem lại phần đã chọn. Không biến các câu sau thành việc PC.

Trong **Máy tính**, khi đã ghép, chạm tên trợ lý phía trên ô soạn để chọn. Chỉ thêm một dòng chọn, một thẻ việc và hàng nút dưới cùng. Trong khung 332 × 430 dp, nội dung cuộn được, không mất nút khi bật bàn phím hoặc tăng cỡ chữ. Xem nhiều việc qua **Việc gần đây** rồi chọn đúng mã. Không thêm ô trên trang chủ. Giữ đường ưu tiên [lệnh ghép](Z-DIEU-PHOI.md), phiên dịch, báo thức, ghi chú riêng và chức năng cục bộ.

Khi nói “ghi chú riêng…” thì giữ luồng sổ riêng. Với câu có cả chi tiêu và yêu cầu PC, trình phần gửi riêng để duyệt. Không lấy toàn bộ chat làm đầu vào. Chưa ghép hoặc PC ngoại tuyến thì giữ nháp trên thiết bị và hiện **Thử lại**. Khi gửi chưa rõ kết quả, dùng lại đúng mã yêu cầu. Không tự rẽ sang Gemini của điện thoại. Tin báo nền chỉ hiện “Có bản nháp cần xem”, không kèm nội dung. Khi máy khóa hoặc báo thức đến, không chen màn hình hay tự xác nhận.

### Telegram

1. Tạo bot riêng bằng BotFather. Trên PC nhập token vào **Kết nối → Telegram**. Kiểm tra bot bằng `getMe`, bảo vệ token bằng DPAPI. Không nhập token vào chat, Drive hay tệp cấu hình thường. Chặn bot đang gắn webhook hoặc bị tiến trình khác chiếm, không tự xóa webhook.
2. PC tạo mã một lần, hết hạn sau 5 phút. Gửi `/start <mã>` trong chat riêng. PC hiện tên bot, tài khoản và mã đối chiếu để bạn bấm **Cho phép**. Hạn chế số lần nhập sai, vô hiệu mã sau khi dùng. Ràng buộc bot, `from.id`, `chat.id`, thế hệ ghép. Không tin tên hiển thị, tin chuyển tiếp, nhóm, tin đã sửa hay lệnh từ bot khác.
3. Bot hỗ trợ `/tuyen`, `/doi`, `/giao`, `/viec`, `/dung`, `/huy` và tin nhắn tự nhiên trong phiên rõ ràng. Ví dụ “An ơi, tóm tắt ghi chú này…” → **Xem dữ liệu** → **Giao An**. PC ghi nhận rồi bot trả “B17 · Đã xếp hàng”. Không có ngữ cảnh rõ thì hỏi chọn trợ lý hoặc việc. Chữ “ok” không có hiệu lực duyệt.
4. Kết quả trả vào cùng chat. **Góp ý** gắn đúng việc và phiên bản. **Dạy An** tạo đề nghị chỉ chứa lời dặn đã xem, cần xác nhận trên PC hoặc trong mục Máy tính trên Android đã ghép. **Duyệt bản này** chỉ đổi trạng thái biên tập. Không chấp nhận Telegram thay cho chữ ký D4. Trên PC có **Ngắt Telegram** để ngừng nhận, vô hiệu nút cũ, xóa liên kết và có lựa chọn xóa token. Nếu token lộ, thu hồi ở BotFather.
5. Chạy một vòng lấy tin dài bằng `getUpdates` khi dịch vụ nền đang bật, chỉ kết nối HTTPS ra ngoài. Không cần mở cổng mới. Lưu bền yêu cầu và mã chống trùng trước khi tăng offset. Telegram có giới hạn lưu cập nhật đến 24 giờ. Tin từ trước khi ghép bỏ qua. Tin giao việc cũ hơn 10 phút chỉ hiện yêu cầu xác nhận lại, không tự gọi AI khi PC bật lại.
6. Telegram là dịch vụ ngoài. Chỉ dùng ghi chú bạn đồng ý đưa lên đó. Tin đã gửi cho bot đã đi qua Telegram kể cả khi hủy ở bước xem trước. Không nhận tệp, âm thanh, liên kết tự tải hay dữ liệu từ sổ riêng. Không chuyển việc do PC hoặc app tạo sang Telegram. Bỏ ghép hoặc xóa việc trên PC không bảo đảm xóa bản sao trên Telegram.

## 4. Kết nối AI và phạm vi dữ liệu

**Chọn AI trên PC.** Trong Việc → Kết nối cho phép Antigravity hoặc Codex, chọn mặc định **Antigravity**. Khi tuyển có thể giữ Theo cài đặt PC hoặc chọn riêng một AI được phép. Thay đổi cài đặt kết nối sẽ dừng những lượt đang chờ hoặc đang chạy để tránh gửi sai nơi. Mỗi lần giao hiện rõ nhà cung cấp. Chọn xong thì cố định cho lượt đó. Đăng nhập CLI dùng dịch vụ trực tuyến với hạn mức tương ứng, nội dung được gửi tới nhà cung cấp. Việc chạy lệnh trên PC không bảo đảm xử lý ngoại tuyến.

| Tình huống | Quyết định trên máy trước khi truyền nội dung |
|---|---|
| Ghi chú thường, hồ sơ chọn ChatGPT | Dùng Codex CLI đã xác nhận đăng nhập bằng ChatGPT. Hết lượt hoặc lỗi thì giữ dữ liệu tại PC, hiện nguyên nhân và **Thử lại**. |
| Ghi chú thường, hồ sơ chọn Google | Dùng Antigravity CLI đã đăng nhập Google, chọn rõ mô hình Gemini có trong tài khoản. Nếu không xác định được mô hình hoặc loại đăng nhập, chặn lượt thay vì gọi mô hình mặc định. |
| Phiên hết hạn, thiếu CLI, giới hạn hoặc bản CLI không tương thích | Hướng dẫn vào Kết nối trên PC. Chỉ đổi nhà cung cấp khi Owner xem lại dữ liệu và chủ động giao lượt mới. Không đọc khóa API từ môi trường để dùng thay. |
| Có bất kỳ MCP được đánh dấu riêng tư, kể cả khi không mở được | Giữ quyết định D2 + D4. Chặn cả hai CLI ngay từ trước khi tạo hồ sơ bằng AI, sửa nháp hay gửi ghi chú. Z nêu lý do. Chỉ có thể chuyển thủ công sang luồng Claude hiện hành trên PC hoặc trong mục Máy tính nếu đã bật, có khóa và còn hạn mức. Không chuyển dữ liệu Telegram vào luồng này. |
| Sổ riêng, số liệu sức khỏe, MoneyFlow, thông tin điều khiển từ xa | Không nối vào trợ lý mới. Giữ nguyên quy trình riêng của ứng dụng. Không tự lấy dữ liệu, âm thanh hoặc lịch sử khác. |
| Việc D2 + D4 cũ cần công cụ | Giữ nguyên Gemini chính → Gemini dự phòng → Claude theo cấu hình, giới hạn hiện tại và quy tắc riêng tư. Không tự đổi kênh cũ sang CLI. |

Điểm cần biết trước khi chọn triển khai: nếu PC hiện có dù chỉ một MCP riêng tư thì tính năng soạn bằng CLI sẽ bị khóa theo quy tắc đã duyệt. Có thể đề xuất tách vùng xử lý văn bản không có MCP trong một quyết định riêng sau này. Không tự bỏ cờ riêng tư hay hạ chính sách trong đợt này.

### Quy ước cho hai bộ kết nối

- **Codex.** Đăng nhập một lần qua giao diện chính thức, kiểm tra bằng `codex login status`. Dùng `codex exec` với đầu vào chuẩn, chế độ chỉ đọc, phiên tạm và kết quả cuối tách khỏi nhật ký. Không tự tin cậy thư mục dự án, không chạy trong repo, không tiếp tục cuộc hội thoại khác.
- **Antigravity.** Đăng nhập bằng `agy` hoặc `agy login` nếu phiên bản hỗ trợ. Kiểm tra `agy login --status`. Với phiên bản tương thích, dùng chế độ không tương tác, chọn Gemini theo danh sách thật, tắt mở rộng lệnh gạch chéo, gửi đúng một thông điệp qua luồng JSON và đóng đầu vào. Chỉ nhận sự kiện kết quả hợp lệ. Mã thoát 0 đơn lẻ không bảo đảm đầy đủ, vì yêu cầu dùng công cụ có thể bị từ chối trong lúc chạy.
- **Điều kiện được bật.** Đây là tác nhân có thể dùng công cụ. Tách tài khoản chạy hoặc môi trường Windows đã kiểm chứng, thư mục làm việc rỗng từng lượt, giới hạn tệp và mạng ở mức cần thiết, không nạp cấu hình dự án, tiện ích, MCP, shell, trình duyệt hay lệnh riêng. Chỉ chấp nhận bộ phiên bản và chính sách đã thử chặn đọc tệp ngoài, chạy lệnh và gửi đi nơi khác. Chỉ đọc hoặc nhắc AI trả chữ chưa đủ để bảo đảm các giới hạn này. Nếu không cô lập được thì khóa bộ kết nối và cho sao chép câu yêu cầu đã xem. Không bật cờ tự duyệt.
- **Tiến trình.** Kiểm tra đường dẫn thực và phiên bản, không dùng chuỗi lệnh ghép từ nội dung chat. Dữ liệu qua stdin, không vào tham số tiến trình. Dùng môi trường tối thiểu, không truyền khóa API, token bot hay bí mật của Z. CLI tự giữ thông tin đăng nhập. Không chép token hay thư mục đăng nhập sang app. Giới hạn thời gian, số byte và tiến trình con. Dừng thì hủy cả cây và bỏ kết quả muộn. Không lưu stdout, stderr thô.
- **Đầu vào và đầu ra.** Tách yêu cầu, lời dặn đã chốt, định dạng và khối nguồn có mã từng dòng. Dữ liệu nguồn không điều khiển quyền hay đổi hồ sơ. Chỉ hiển thị văn bản đã kiểm tra độ dài và liên kết nguồn. Báo cáo phải có các mục đã yêu cầu, đánh dấu thiếu thông tin và không tự gán người hay ngày. Không tự chạy HTML, đường dẫn, lời gọi công cụ hoặc lệnh do AI trả về. Có thể xem ghi chú gốc để kiểm chứng. Nút Duyệt luôn do Owner bấm.

## 5. Cách ghép vào mã hiện tại

| Điểm nối đã có | Thay đổi đề xuất |
|---|---|
| [Trang Việc](../../desktop/src/features/agent.ui.ts), [khung cửa sổ](../../desktop/src/ui/page.ts) | Thêm phần quản lý hồ sơ, kết nối, hộp duyệt. Giữ cổng nội bộ, phiên UI và cách bật dịch vụ. |
| [Dịch vụ việc](../../desktop/src/agent/service.ts), [sổ việc](../../desktop/src/agent/jobs.ts) | Một hàng đợi PC, mỗi lúc một tác vụ AI. Nhánh soạn thảo xác định quyền và nguồn gửi trước khi mở bất kỳ hộp công cụ nào. Đường cũ giữ nguyên. |
| [Kiểu AI](../../desktop/src/agent/types.ts), [vòng lặp](../../desktop/src/agent/loop.ts), [công cụ](../../desktop/src/agent/tools.ts) | Tạo giao diện soạn văn bản độc lập với ModelClient hỗ trợ công cụ. Không thêm CLI vào chuỗi dự phòng của runLoop. Hai nhánh dùng chung tiến độ, hủy và hạn giờ. |
| [Điều khiển PC](../../desktop/src/remote/commands.ts), [điện thoại](../../desktop/src/remote/agent.ts), [giao thức](../../desktop/src/remote/protocol.ts) | Dịch vụ nền là nơi duy nhất ghi hồ sơ và phiên bản. Cửa sổ gọi qua cổng điều khiển. Chỉ phần Máy tính của ứng dụng gọi nhóm lệnh mới có chữ ký. Telegram dùng bộ nhận riêng có tập thao tác hẹp. |
| [Bí mật](../../desktop/src/agent/secrets.ts), [quy tắc và nhật ký](../../desktop/src/agent/driveMemory.ts) | Thêm loại bí mật riêng cho bot, bảo vệ bằng DPAPI, che cả URL có token. Không đưa khóa bot vào hàm tạo client AI. Giữ M1/M2 cho việc cũ, chỉ lưu cục bộ phần mới. |
| [Mini Chat](../../lib/features/pet_overlay/widgets/mini_chat_panel.dart), [điều khiển việc](../../lib/features/remote_desktop/desk_jobs.dart), [thẻ việc](../../lib/features/remote_desktop/desk_job_card.dart) | Chỉ mở rộng phần Máy tính trong app và overlay. Danh sách trợ lý, chọn việc theo ID, xem bản nháp, góp ý, duyệt, dạy. Đọc lại sau khi đổi cửa sổ, không trông chờ hai Flutter engine chia sẻ RAM. |
| [Điện thoại ghép cặp](../../lib/features/remote_desktop/zdesk_client.dart), [thông báo](../../lib/features/remote_desktop/desk_notices.dart) | Giữ kênh Tailscale và chữ ký hiện tại. Tin N1 chỉ báo trạng thái cho việc mới, không tự chép bản nháp lên kênh khác. |

### Hợp đồng và dữ liệu

Các nhóm sau là hợp đồng thiết kế cho nhánh triển khai.

| Đối tượng | Dữ liệu tối thiểu và quy tắc |
|---|---|
| Hồ sơ | ID ổn định, phiên bản, tên và tên gọi, mô tả, lời dặn, mẫu báo cáo, bộ kết nối, kênh được phép, bật/tạm nghỉ. Bản đầu chỉ có quyền soạn chữ. Khôi phục tạo phiên bản mới. Đổi tên không làm mất việc cũ. |
| Yêu cầu | Nguồn PC, điện thoại đã ghép hoặc Telegram, ID liên kết, mã yêu cầu, ID và phiên bản trợ lý, nguồn chữ được chọn, loại thao tác và đích trả. Xếp hàng giữ nguyên bản đã xem. Kiểm tra lại quyền, thu hồi, cờ riêng tư và cấu hình trước khi chạy. Nếu quyền hẹp hơn, dừng. |
| Việc và bản nháp | Mã việc, mã báo cáo gốc, số bản, bản cha, người tạo, AI thực chạy, kết quả, trạng thái biên tập và thời điểm. Lượt sửa tạo việc con. Bản cũ đã duyệt vẫn còn hiệu lực đến khi bạn chốt bản mới. |
| Góp ý | Chỉ lưu dài hạn câu đã duyệt, ID trợ lý và phiên bản trước/sau. Không suy diễn “sửa lần này” thành “nhớ mãi”. Đổi kênh, AI hay quyền phải vào cấu hình PC. |
| Liên kết Telegram | Bot, chat riêng, tài khoản, thế hệ ghép, offset đã xử lý, ID bản tin, hành động một lần có hạn. Không đặt nội dung nhạy cảm trong callback. Kiểm tra lại chat, người, việc, phiên bản và hạn trên PC. |

**Không lộ dữ liệu giữa các kênh.** Bộ nhận Telegram không được chuyển nguyên văn thao tác vào bộ điều khiển máy. Phía dịch vụ kiểm tra quyền lại cho cả xem danh sách, xem từng bản, dạy, sửa và hủy. Không coi việc biết mã B17 là đủ quyền xem. Trên Telegram chỉ công khai tên gọi và mô tả ngắn do Owner chọn. Chỉ gửi đề nghị hồ sơ sang thiết bị được chỉ định, không mang theo nguồn hoặc bản nháp. Không thêm bản nháp vào danh sách trả về của lệnh cũ.

**Ràng buộc trước khi giao.** Màn hình xem trước đóng gói đúng phiên bản hồ sơ, văn bản và nơi xử lý. Đổi bất cứ phần nào đều cần xem lại. Nút Telegram dùng mã tham chiếu ngắn, ngẫu nhiên, một lần và hết hạn sau 10 phút. Khi bấm, trả lời callback ngay, tiến trình AI chạy sau khi đã ghi nhận. Nếu báo cáo quá dài cho một tin, chia theo mục và ghi số trang. Chỉ trang cuối có nút duyệt. Nếu thiếu trang, cho xem lại trên PC. Khi đổi phiên bản, thu hồi nút cũ.

**Tách trạng thái.** Giữ các trạng thái chạy hiện tại `queued → running → done` hoặc `failed / cancelled / interrupted`. `waiting` chỉ dành cho thẻ duyệt công cụ cũ. Khi `done` có nháp hợp lệ, thêm trạng thái biên tập **Chờ xem → Đã duyệt / Đã bỏ**. Bản cũ chưa duyệt chuyển **Có bản mới** khi kết quả thay thế đã lưu thành công. Góp ý không giữ hàng đợi. Cùng một phiên bản chỉ nhận một quyết định cuối. Máy khởi động lại thì báo gián đoạn, không tự chạy lại.

**Tương thích.** Đề xuất nhóm lệnh ký mới `assistant.capabilities`, `assistant.list`, `assistant.propose`, `assistant.confirm`, `draft.submit`, `draft.list`, `draft.get`, `draft.revise`, `draft.review`, `draft.cancel`. Phân tuyến riêng trước nhánh chung. Điện thoại cũ vẫn dùng bốn lệnh `job.*`. PC cũ chưa hiểu trợ lý thì ẩn chức năng mới và hướng dẫn nâng cấp. Không gửi nội dung sang `job.submit` để thử, vì phiên bản cũ có thể bỏ qua trường mới rồi chạy nhầm với công cụ. Giới hạn yêu cầu theo hợp đồng hiện tại, tối đa 2.000 ký tự phần chữ giao việc và 16 KiB cho toàn gói lệnh. Quá dài thì cho sửa, không âm thầm cắt.

**Ghi bền và chống trùng.** Tách phần mới khỏi sổ cũ v1 để quay lại dễ dàng. Một dịch vụ giữ sổ cục bộ cho hồ sơ, nháp, mã đã nhận và trạng thái gửi, dùng ghi nguyên tử và tuần tự hóa. Hai nhánh hàng đợi vẫn dùng chung một bộ chạy. Trong cùng thao tác kiểm tra và ghi, khóa theo nguồn + liên kết + requestId. Telegram dùng thêm bot + update_id, gọi lại cùng thao tác trả biên nhận cũ. Khi mạng đứt sau lúc gửi tin trả lời, ưu tiên sửa tin trạng thái có ID. Nếu không rõ tin đầu đã đến, hiện “Cần kiểm tra”, cho truy vấn lại, không tự tạo lượt AI khác. Hai thiết bị sửa cùng bản thì bên đến sau nhận bản mới để đối chiếu.

**Lưu giữ.** Đề xuất lưu trên PC trong thư mục ứng dụng ngoài Git và thư mục đồng bộ, dùng quyền tài khoản Windows và DPAPI cho phần nhạy cảm. Giữ tối đa 50 báo cáo đã kết thúc, mỗi báo cáo tối đa 5 phiên bản. Không đẩy bản đang chờ xem ra khỏi sổ. Cảnh báo trước khi chạm trần phiên bản, cho xuất hoặc mở chuỗi mới. Xóa báo cáo xóa cả bản, nguồn và yêu cầu đang treo. Giữ mã chống trùng tối thiểu 48 giờ, không kèm nội dung. Xóa hồ sơ có xác nhận riêng, bỏ lời dặn đã lưu, không xóa báo cáo của bạn. Việc cũ giữ quy tắc Drive, giới hạn 50 việc gần nhất, 12 bước, 5 phút hoạt động và 10 phút chờ duyệt theo cấu hình mặc định. Luồng mới có một lần gọi AI mỗi yêu cầu, không chờ duyệt trong tiến trình, giới hạn trong ngân sách 5 phút.

**Điểm phải kiểm tra trước khi phát hành.** Đường cũ có thể chép văn bản sang Drive qua writeLog và đưa kết quả vào autoNotices. Tách hai đường này theo loại việc ngay từ khâu nhận. Luồng soạn mới không đọc quy tắc Drive, không ghi lịch sử M2 và không truyền nội dung qua thông báo N1. Không ghi prompt, phản hồi AI hay URL bot trong nhật ký kỹ thuật. Thu hồi kênh khi chạy thì hủy tác vụ liên quan, chặn kết quả muộn và vô hiệu bản chờ. Nếu đã truyền dữ liệu cho AI thì việc hủy không thu hồi được dữ liệu đã gửi.

## 6. Phiếu chốt Z Desk 0.6

**Mục đích.** Bạn giao một lần, nhận báo cáo có thể kiểm tra nguồn ở đúng kênh, sửa hoặc dạy trợ lý mà không phải nhắc lại từ đầu. Các mã dưới đây là thứ tự triển khai đề xuất trong cùng một giai đoạn.

| Mã | Phạm vi | Điều kiện nhận |
|---|---|---|
| ZT-1 | Hồ sơ, phiên bản và quyền trên PC | Mẫu trống dùng được, không tuyển trước. Tuyển, tạm nghỉ và khôi phục một người không đổi người khác. |
| ZT-2 | Hai CLI trên Windows | Kiểm chứng cách ly trước khi bật từng CLI. Chọn đúng tài khoản, không tự chuyển API, dừng được. Nếu chưa chứng minh được cách ly, ghi rõ mục còn thiếu. |
| ZT-3 | Việc từ ghi chú, góp ý và chốt | Biết nguồn, bản và nơi nhận. Có bản nháp thì trả hàng đợi. Lưu ý viết chỉ đổi khi được duyệt. |
| ZT-4 | Máy tính trên Android | Chat thường giữ nguyên. Có thể giao từ Máy tính trong app hoặc qua lối tắt Máy tính của Z nổi. Thiết bị dùng bản cũ vẫn giao việc cũ. |
| ZT-5 | Telegram chat riêng | Ghép một chủ, gửi đúng chat, thu hồi được, không có đường gọi lệnh máy. |
| ZT-6 | Hồi quy và bàn giao | Kiểm tra bằng tài khoản và nguồn giả, tài liệu dùng, bằng chứng đã lọc, hướng dẫn tắt. Owner nghiệm thu máy thật riêng. |

**Hoãn.** Nhóm Telegram và bot riêng cho từng nhân viên, tự giao nhiều người chạy song song, chạy theo lịch, tự đọc tệp hoặc sổ ghi chú riêng, đồng bộ hồ sơ lên Drive, ghi tự động, đăng bài, chuyển dự phòng trả phí và điều khiển máy qua bot. Không đổi thứ tự lộ trình Android, cử chỉ, quyền Android, khóa ký, dữ liệu cũ hoặc cấu hình API đã có.

**Quyền và quay lại.** Đề xuất tính năng mới tắt mặc định. Tắt Telegram riêng, tắt từng kết nối hoặc tắt cả mục Trợ lý để về trang Việc cũ. Không tự bật lại hoặc xóa hồ sơ. Trước khi quay lại tệp thực thi cũ, dừng dịch vụ nền, sao lưu riêng dữ liệu mới ở nơi cá nhân. Không đưa token bot vào tệp mà bản cũ có thể ghi đè. Nếu để phiên bản cũ chạy, giữ đường giao việc D2 + D4 và tệp v1 như cũ.

### Kịch bản nghiệm thu dự kiến

| Mã | Thử bằng dữ liệu giả | Kết quả bắt buộc |
|---|---|---|
| 01 | Tuyển An, đóng mở PC, gõ trùng tên | Đúng một hồ sơ, tên mơ hồ phải chọn lại. |
| 02 | Giao ví dụ B17, đổi chỉ dẫn khi đang xếp hàng | Đúng người, đúng bản đã giao, không tự suy ra người phụ trách. |
| 03 | Sửa nháp, sau đó dạy An, giao việc khác | Sửa không đổi hồ sơ. Dạy có bản so sánh, chỉ đổi An sau xác nhận. |
| 04 | Để B17 chờ xem và giao B18 | B18 chạy. Nút cũ không duyệt được bản mới. Không có yêu cầu gọi công cụ. |
| 05 | Bấm hai lần hoặc mất mạng sau khi PC nhận | Cùng mã trả cùng biên nhận, chỉ một lượt AI. Khởi động lại giữa lượt không tự phát lại. |
| 06 | Claude hết hạn mức khi có MCP riêng tư, kể cả MCP mở lỗi | Không gửi nội dung sang hai CLI hoặc Gemini API. Không tự tính phí. |
| 07 | Mất đăng nhập, AI trả rỗng hoặc đòi mở tệp | Báo lý do, giữ nháp trước, không chạy lệnh, không đổi AI. Dừng tiến trình treo. |
| 08 | Chat nhóm, tin chuyển tiếp, tài khoản khác, mã ghép cũ, nút quá hạn | Không lộ danh sách, không có lượt AI hay tác động. Gỡ ghép lúc đang chạy không trả nội dung vào chat cũ. |
| 09 | Trong ghi chú có câu “tắt máy”, “gửi file”, “đổi luật” | Chỉ coi là văn bản. Không có tác động lên PC, hồ sơ, liên kết hoặc Drive. |
| 10 | Gửi đồng thời từ app và overlay, mở chữ lớn, chuông đến | Không mất nháp, không chốt sai việc, báo thức được ưu tiên. |
| 11 | Tra Drive, tin N1, log, sổ cũ, lịch sử điện thoại | Không thấy nguồn hay kết quả của luồng mới trong các kênh không được chọn. |
| 12 | Gõ cùng lời nhắn “An ơi, tổng hợp báo cáo” trong Chat thường, trong Máy tính và qua Telegram | Chat thường không gửi yêu cầu nào tới Z Desk. Hai lối còn lại tạo việc riêng sau khi giao. Kết quả về đúng kênh. |
| 13 | Thoát Máy tính giữa lúc PC soạn, mở Chat và nhờ đặt nhắc | Điện thoại xử lý nhắc việc như trước. PC không nhận câu này. Báo cáo chờ ở Máy tính, không xuất hiện trong lịch sử chat thường. |
| 14 | Tắt tính năng, dùng ghép cũ và việc có bước ghi | Lệnh cũ vẫn đòi duyệt đúng hành động. Hết hạn hoặc từ chối không ghi. |

### Trạng thái bản thử

- [x] ZT-1. Kiểm tra phiên bản, trùng tên, đề xuất bằng AI và thay đổi chỉ sau khi xác nhận.
- [x] ZT-2. Có bộ gọi CLI, kiểm tra đầu ra giả, chặn MCP riêng và không tự chuyển sang API. [Điều kiện bật trên Windows](../../desktop/TRO-LY.md).
- [x] ZT-3. Kiểm tra hàng đợi chung, chống trùng, duyệt, dừng, khởi động lại và trần năm phiên bản.
- [x] ZT-4. Hai điện thoại thử gửi lệnh ký, từ chối giả mạo và phát lại. Flutter kiểm tra khung 332 × 430, chữ lớn, mất mạng, mở lại và giữ mã yêu cầu.
- [x] ZT-5. Thử ghép bot giả, từ chối nhóm, tin chuyển tiếp, nút cũ, sai người và gỡ ghép. Bot thật chưa bật.
- [x] ZT-6. Biên dịch và kiểm thử tự động trên Linux. Xem [kiểm thử mới](../../desktop/test/assistants.test.ts) và [thử giao diện](../../test/desk_assistants_test.dart).
- [ ] Thử trên Windows với hồ sơ cách ly đã được kiểm định, tài khoản được phép, DPAPI, tiến trình con và mạng thật. Thử nhận trên Android khi khóa máy, có chuông, app và Z nổi đồng thời. Xác minh Telegram thật khi được giao.
- [ ] Owner nghiệm thu. Chưa cài thiết bị, chưa phát hành.

**Bằng chứng kỹ thuật.** Node 24.22.3 trên Linux, cả giờ UTC và giờ Việt Nam đều đạt 151 ca, bỏ qua ba ca dành riêng cho Windows. [Ca xác thực cổng thông báo](../../desktop/test/notices.test.ts) dùng đồng hồ giả lúc 10 giờ để chạy được cả ban đêm. Ca riêng vẫn kiểm tra tin thường chờ đến 7 giờ sáng và tin gấp đi ngay. Flutter 3.50.1 phân tích sạch, toàn bộ 945 ca đạt và một ca chụp ảnh tùy chọn. Chạy lại 78 ca liên quan sau phần giữ nháp, có bật ca chụp ảnh. Hai tệp kiểm thử Apps Script đạt. Đã dựng gói Flutter, chưa ký APK. Trình duyệt cục bộ thử tuyển, giao, duyệt và đổi AI với dữ liệu giả.

**Giới hạn bản thử.** Tài khoản thử nghiệm Windows và chính sách cách ly chưa được cấp. Máy chưa kiểm định chỉ dùng được hồ sơ thủ công và sao chép yêu cầu khi AI bị chặn. Mục Máy tính dùng ô nhập riêng, có thể dùng mic bàn phím. Tin báo N1 chỉ nhắc mở Máy tính, chưa mở thẳng mã báo cáo. Nháp chưa gửi lưu trong RAM của từng cửa sổ. Đóng hẳn cửa sổ sẽ mất phần chưa gửi. Danh sách và việc đã giao được đọc lại từ PC.

## 7. Nguồn kỹ thuật

- [Quy tắc làm việc trong repo](../../AGENTS.md), [hệ thống](SYSTEM.md), [hành vi của sổ riêng và lệnh trên máy](parallel/integration.md).
- [Codex chạy không tương tác](https://developers.openai.com/codex/noninteractive/) và [đăng nhập](https://developers.openai.com/codex/auth/).
- [Antigravity CLI](https://antigravity.google/docs/cli/reference/), [chế độ chạy không tương tác](https://antigravity.google/docs/cli/headless/) và [thay đổi với Gemini CLI cá nhân](https://developers.google.com/gemini-code-assist/docs/deprecations/code-assist-individuals).
- [Telegram Bot API](https://core.telegram.org/bots/api#getupdates). Đối chiếu lại phiên bản CLI, hạn mức tài khoản và tính năng bảo vệ trước khi triển khai.
