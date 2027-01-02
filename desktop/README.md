# Z Desk · trợ lý PetServe Z trên máy tính

Trong nhánh này, cửa sổ mở ở [Văn phòng AI](VAN-PHONG.md). Có thể tạo dự án, phân công thủ công, ghi nhớ riêng và dùng chung kỹ năng khi chưa bật nhận lệnh. Trong **Kết nối** của dự án có thể [ghép nhóm Telegram và dùng /giao](VAN-PHONG.md#nhóm-telegram). Các mục của bản 0.6 vẫn ở nhóm **Hệ thống**.

Z Desk là phần của Z chạy trên máy tính. Mốc D1: chạy MCP server của bạn qua stdio, liệt kê và gọi công cụ từ dòng lệnh. Mốc R1: nhận lệnh có chữ ký từ điện thoại qua Tailscale để tắt máy, khởi động lại, cho máy ngủ và mở UltraViewer. D2 và D4 dùng MCP. Từ bản thử 0.6 có thêm trợ lý soạn chữ. Xem [lộ trình](../docs/ROADMAP.md) và [phiếu chốt](../docs/owner/DECISIONS.md).

## Điều Z nhớ

Từ 0.7.0, trang **Điều Z nhớ** hiện cùng danh sách ghi nhớ với điện thoại: thêm, sửa, ghim, tắt tạm, quên và lấy lại trong 7 ngày. Cần **Bật nhận lệnh** ở trang Điều khiển từ xa. Hai máy khớp qua Tailscale khi cùng bật. Để khớp cả khi điện thoại đang tắt, cài Google Drive cho máy tính và chọn thư mục "PetServe Z" ở trang Việc. Kho trên máy là `zdesk.memory.json`, nằm cạnh tệp trạng thái và ngoài Git. Xem [cách dùng, giới hạn và nghiệm thu](../docs/owner/BO-NHO-CHUNG.md).

## Trò chuyện

Từ 0.10.0, trang **Trò chuyện** hỏi AI trên PC ngay trong Z Desk. Cần **Bật nhận lệnh**, bật Trợ lý và [mở khóa AI](TRO-LY.md#mở-khóa-ai-trên-pc). Bấm **Tiếp chuyện trên điện thoại** để chuyển tối đa 3 lượt gần nhất. Chuyện từ điện thoại hiện ở đầu trang với nút **Tiếp tục**. Nội dung chỉ nằm trong bộ nhớ tạm 12 giờ. Phần chuyển đi được lưu cùng Điều Z nhớ tới khi máy kia nhận, tối đa 12 giờ. Xem [cách dùng, giới hạn và nghiệm thu](../docs/owner/BO-NHO-CHUNG-2.md).

Từ 0.11.0, AI trên PC đọc giúp câu lệnh mà điện thoại chưa hiểu rồi viết lại thành câu mẫu. Điện thoại hiện thẻ và chỉ chạy khi bạn bấm **Làm**. PC không tự chạy việc nào. Xem [Z hỏi lại khi chưa hiểu câu](../docs/owner/Z-HOI-LAI.md).

Từ 0.12.0, bot Telegram tự thử lại khi bị trùng kết nối, tệp khóa sót lại sau khi máy tắt ngang được tự dọn và **Kiểm tra ghép** luôn báo kết quả. Xem [Sửa cho ổn định](../docs/owner/Z-ON-DINH.md).

## Trợ lý dự án · 0.13.0

Mỗi dự án Antigravity nối vào **Văn phòng AI** thành một trợ lý có skill và bộ nhớ riêng. Nhắn việc ngay trong Z Desk, trợ lý đọc và sửa tệp thật trong thư mục dự án, bạn xem chỗ đã sửa và hoàn tác được. Cần **Bật nhận lệnh**, `agy login` và chạy **Kiểm tra quyền dự án** một lần. Xem [cách dùng, quyền và giới hạn](../docs/owner/TRO-LY-DU-AN.md).

## Trợ lý soạn báo cáo · 0.6.0

Mở **Điều khiển từ xa → Bật nhận lệnh**, rồi **Việc → Kết nối → Cài đặt AI cho trợ lý**. Công tắc ban đầu tắt. AI mặc định là Antigravity với Gemini. Có thể chọn Codex qua ChatGPT, cho phép từng AI và đặt riêng cho một trợ lý. Chỉ áp dụng cho việc soạn chữ. Từ 0.8.0, mở khóa AI bằng nút **Kiểm tra và mở khóa** trong Kết nối. Xem [cách mở khóa, giới hạn và cách tắt](TRO-LY.md). Bản cũ trên Actions chưa có phần này.

## Cài bằng Z Desk.exe (Windows, không cần Node.js)

1. Mở mục **Actions** của repo trên GitHub, chọn workflow **Z Desk exe**, mở lần chạy mới nhất có dấu xanh và tải gói `zdesk-exe-N` ở mục Artifacts (gói giữ 30 ngày). Gói chỉ có trên Actions, không có bản phát hành.
2. Giải nén vào một thư mục cố định, ví dụ `C:\ZDesk`. Đường dẫn không được có dấu `"` hay `%`.
3. Bấm đúp **Z Desk.exe**. Cửa sổ Z Desk mở riêng như một app (dùng Edge hoặc Chrome có sẵn ở chế độ app, không có thanh địa chỉ) và không có màn hình đen. Lần đầu bấm **Tạo tệp cấu hình** rồi **Sửa tệp cấu hình** để điền như mục Cấu hình bên dưới.

Gói có hai tệp chạy cùng nội dung:

- **Z Desk.exe**: bấm đúp để mở cửa sổ. Bấm đúp lần nữa khi đang mở thì hiện lại cửa sổ cũ.
- **zdesk.exe**: bản dòng lệnh cho PowerShell, gõ `.\zdesk.exe check`, `.\zdesk.exe serve` và các lệnh khác như mục Dùng, chỉ thay `node dist/src/cli.js` bằng `.\zdesk.exe`.

Cả hai tự tìm `zdesk.config.json` cạnh nó. Chữ in ra của bản cửa sổ ghi vào `zdesk.log` cùng thư mục.

Cửa sổ có các phần:

- **Tổng quan**: tên máy, tệp cấu hình, nút tạo, sửa và mở thư mục.
- **Server MCP**: mỗi server tự được kiểm tra, xem danh sách công cụ và quyền của từng công cụ.
- **Điều khiển từ xa**: bật hoặc tắt nhận lệnh từ điện thoại. Bật thì Z Desk nghe ở chế độ nền, vẫn nghe tiếp khi bạn đóng cửa sổ, cho tới khi bấm Tắt. Có mã QR để ghép cặp điện thoại, danh sách điện thoại đã ghép (gỡ được) và thẻ UltraViewer: xem Z Desk đang dùng tệp chạy nào, bấm **Chọn thư mục…** để chọn thư mục cài (hoặc gõ đường dẫn rồi **Lưu đường dẫn**), **Tự tìm lại** để bỏ lựa chọn, **Mở UltraViewer và đọc ID** (Z Desk nhớ ID gần nhất và hiện ở thẻ) và **Kiểm tra**. Đổi thư mục khi đang nhận lệnh thì Z Desk tự bật lại việc nhận lệnh để dùng đường dẫn mới.
- **Tự chạy khi mở máy**: bật hoặc tắt.

Đóng cửa sổ hoặc bấm **Thoát Z Desk** là thoát giao diện. Không có Edge hay Chrome thì Z Desk mở trong trình duyệt mặc định và tự thoát khoảng 2 phút sau khi bạn đóng thẻ. Dùng trình duyệt Chromium khác (như Brave) thì đặt biến môi trường `ZDESK_BROWSER` là đường dẫn tệp chạy của nó.

Giao diện chỉ mở trên máy này (`127.0.0.1`), cần mã dùng một lần do Z Desk tự gửi cho cửa sổ, nên trang web hay máy khác không gọi được.

Windows SmartScreen có thể báo tệp chưa được ký. Chọn "More info" rồi "Run anyway" nếu bạn tải từ Actions của chính repo này.

Tự build: `npm ci` rồi `npm run build:exe`, ra `build\Z Desk.exe` và `build\zdesk.exe` (trên máy không phải Windows chỉ ra `build/zdesk` để thử).

## Cài từ mã nguồn

Cần Node.js 22 trở lên (Windows, macOS hay Linux đều được).

```sh
cd desktop
npm ci
npm run build
```

## Cấu hình

Chép `zdesk.config.example.json` thành `zdesk.config.json` trong thư mục `desktop/` rồi sửa. Tệp `zdesk.config.json` đã nằm trong `.gitignore`, vì repo công khai: đường dẫn, khóa hay biến môi trường thật của bạn không được đưa lên Git.

```json
{
  "servers": {
    "ghi-chu": {
      "command": "node",
      "args": ["C:/mcp/ghi-chu/index.js"],
      "env": { "GHI_CHU_DIR": "D:/ghi-chu" },
      "allowWriteTools": [],
      "timeoutMs": 30000
    }
  }
}
```

| Khóa | Bắt buộc | Ý nghĩa |
|---|---|---|
| `command` | Có | Lệnh chạy server. Trên Windows, lệnh như `npx` hoặc `uvx` cần ghi là `npx.cmd`, `uvx.exe` |
| `args` | Không | Danh sách tham số. Nên dùng đường dẫn tuyệt đối |
| `env` | Không | Biến môi trường thêm cho server. Chỉ biến an toàn của máy được chuyển sang, cộng với biến ghi ở đây |
| `cwd` | Không | Thư mục chạy server, tính từ thư mục chứa tệp cấu hình nếu là đường dẫn tương đối |
| `allowWriteTools` | Không | Tên công cụ không tự khai báo chỉ đọc mà bạn vẫn cho gọi |
| `timeoutMs` | Không | Thời gian chờ tối đa mỗi lần khởi động hoặc gọi, mặc định 30000 |

Có thể đặt tệp ở chỗ khác bằng `--config <tệp>` hoặc biến `ZDESK_CONFIG`.

## Dùng

```sh
node dist/src/cli.js check                         # thử kết nối từng server
node dist/src/cli.js tools ghi-chu                 # xem công cụ và mức quyền
node dist/src/cli.js call ghi-chu list_notes       # gọi công cụ không tham số
node dist/src/cli.js call ghi-chu search "{\"q\":\"abc\"}"
node dist/src/cli.js call ghi-chu search --args-file args.json --json
```

Trên PowerShell, gõ JSON dễ sai dấu nháy, nên dùng `--args-file`.

Mã thoát: `0` xong, `1` server hoặc công cụ lỗi, `2` lệnh hoặc cấu hình sai.

## Quyền gọi công cụ

Z Desk chỉ gọi công cụ mà server tự khai báo chỉ đọc (`annotations.readOnlyHint: true`). Công cụ khác hiện là `[ghi, chưa cho phép]` trong `zdesk tools` và bị chặn, cho tới khi bạn ghi tên nó vào `allowWriteTools`. Khi AI gọi công cụ (mốc D2), công cụ ghi luôn chờ bạn duyệt, xem mục Giao việc cho AI.

## Khi server lỗi

Mỗi lệnh mở một kết nối rồi đóng. Server sập, treo hay báo lỗi thì Z Desk in mã lỗi (`SERVER_CRASHED`, `SERVER_TIMEOUT`, `TOOL_TIMEOUT`…), vài dòng cuối server in ra, rồi thoát bình thường. `check` vẫn kiểm tra tiếp các server còn lại.

## Điều khiển từ xa (R1)

Điện thoại đã ghép cặp gửi lệnh thẳng tới Z Desk qua Tailscale. Bật máy khi máy đang tắt do điện thoại phụ ở nhà làm (gửi Wake-on-LAN), không cần Z Desk.

### Chuẩn bị một lần

1. Cài [Tailscale](https://tailscale.com/download) trên máy tính, điện thoại chính và điện thoại phụ, đăng nhập cùng một tài khoản.
2. Thêm mục `remote` vào `zdesk.config.json`. Để trống là dùng mặc định:

```json
{
  "servers": {},
  "remote": {}
}
```

| Khóa trong `remote` | Mặc định | Ý nghĩa |
|---|---|---|
| `listen` | địa chỉ Tailscale của máy | IP để nghe lệnh. Z Desk không tự nghe trên mọi card mạng |
| `port` | `47231` | Cổng nghe lệnh |
| `provider` | `auto` | `ultraviewer`, `rustdesk`, hoặc `auto` (UltraViewer trước, RustDesk dự phòng) |
| `ultraviewerPath` | tự tìm | Thư mục cài UltraViewer hoặc đường dẫn `UltraViewer_Desktop.exe`. Nên chọn bằng nút Chọn thư mục trong cửa sổ. Bỏ trống thì Z Desk tìm trong Program Files (theo ổ cài Windows), AppData và chỗ bộ cài ghi trong registry |
| `rustdeskPath` | thư mục cài mặc định | Đường dẫn tệp chạy nếu bạn cài chỗ khác |
| `wakeMac` | tự đoán card mạng dây | Địa chỉ MAC để bật máy từ xa, dạng `AA:BB:CC:DD:EE:FF` |
| `powerDelaySeconds` | `60` | Số giây chờ trước khi tắt, khởi động lại hoặc ngủ (10 đến 600) |
| `stateFile` | `zdesk.remote-state.json` | Khóa của máy và danh sách điện thoại đã ghép. Tệp này nằm ngoài Git, đừng gửi cho ai |

3. Bật Wake-on-LAN trong BIOS và trong Windows: Device Manager, card mạng dây, thẻ Power Management, chọn "Allow this device to wake the computer" và "Only allow a magic packet to wake the computer".

### Dùng

```sh
node dist/src/cli.js serve          # để cửa sổ này mở, Z Desk nghe lệnh
node dist/src/cli.js pair           # cửa sổ khác: hiện mã QR, quét bằng PetServe Z
node dist/src/cli.js devices        # xem điện thoại đã ghép
node dist/src/cli.js unpair <id>    # gỡ một điện thoại (ví dụ khi mất máy)
node dist/src/cli.js remote-check   # thử đọc ID UltraViewer ngay trên máy
```

Lệnh điện thoại gửi được: `status`, `power.shutdown`, `power.restart`, `power.sleep`, `power.cancel`, `remote.open`. Tắt và khởi động lại dùng `shutdown.exe`, nên màn hình máy tính cũng báo trước 60 giây. Cho máy ngủ thì Z Desk tự đếm rồi mới gọi Windows. Nếu máy đã bật ngủ đông (hibernate), lệnh ngủ có thể thành ngủ đông.

**UltraViewer:** Z Desk mở app nếu chưa mở, rồi chỉ đọc ID trên cửa sổ bằng UI Automation của Windows (chỉ đọc, không bấm gì). Z Desk không đọc mật khẩu: trong UltraViewer, tắt mật khẩu ngẫu nhiên và đặt mật khẩu riêng, rồi kết nối bằng mật khẩu đó. Z Desk nhớ ID đọc được gần nhất trong tệp trạng thái; lần sau không đọc được ID mới thì lời báo gửi về điện thoại kèm ID lần trước. Cách đọc này chưa được UltraViewer hỗ trợ chính thức. Nếu điện thoại báo chưa đọc được, chạy `remote-check`: lệnh in hình dạng các chữ trên cửa sổ (9 thay số, a thay chữ) để dò lỗi. Nếu UltraViewer chạy bằng quyền quản trị thì Z Desk cũng phải chạy bằng quyền quản trị mới đọc được cửa sổ; nếu UltraViewer đang thu nhỏ xuống khay thì Z Desk mở lại cửa sổ rồi mới đọc.

**RustDesk:** Z Desk lấy ID bằng `rustdesk.exe --get-id` và đặt một mật khẩu mới ngẫu nhiên mỗi lần bằng `--password`. RustDesk chỉ cho đặt mật khẩu khi Z Desk chạy bằng quyền quản trị.

### Tự chạy khi mở máy

```sh
.\zdesk.exe autostart on       # tự chạy zdesk serve mỗi lần đăng nhập Windows
.\zdesk.exe autostart status   # xem đang bật hay tắt
.\zdesk.exe autostart off      # tắt
```

Bấm trên cửa sổ Z Desk (phần Tự chạy khi mở máy) hoặc gõ lệnh như trên. Z Desk ghi một tệp nhỏ `PetServe Z Desk.vbs` vào thư mục Startup của bạn, không cần quyền quản trị. Tệp này chạy `zdesk serve` ẩn cửa sổ và ghi nhật ký vào `zdesk.log` cạnh tệp cấu hình. Chạy bằng mã nguồn (`node dist/src/cli.js autostart on`) cũng được, khi đó tệp ghi đường dẫn tới node và cli.js.

**Biểu tượng ở khay hệ thống:** khi Z Desk đang nhận lệnh (bật trong cửa sổ hoặc tự chạy lúc khởi động), biểu tượng Z Desk nằm ở khay hệ thống góc dưới bên phải. Chuột phải để chọn **Mở cửa sổ Z Desk**, **Mở UltraViewer và đọc ID** (ID hiện trong thông báo nhỏ và được nhớ lại) hoặc **Tắt nhận lệnh và thoát**. Bấm đúp biểu tượng cũng mở cửa sổ. Không muốn có biểu tượng thì đặt biến môi trường `ZDESK_NO_TRAY=1`.

Thư mục Startup chỉ chạy sau khi đăng nhập Windows. Bật máy bằng Wake-on-LAN xong mà Windows còn đứng ở màn hình đăng nhập thì `zdesk serve` chưa chạy, điện thoại chỉ tắt máy hay mở UltraViewer được sau khi đăng nhập. Muốn bật máy là dùng được ngay, hãy cho Windows tự đăng nhập (ví dụ bằng công cụ Autologon của Microsoft) và chỉ làm vậy khi máy để ở nơi an toàn.

### An toàn

- Chỉ điện thoại đã ghép cặp mới gửi được lệnh. Mã QR dùng một lần, hết hạn sau 5 phút.
- Mỗi lệnh có chữ ký Ed25519 của điện thoại. Lệnh lệch giờ quá 2 phút, lệnh gửi lại, hoặc lệnh gửi trước khi Z Desk khởi động lại đều bị bỏ. Sai quá 10 lần trong một phút thì Z Desk tạm ngừng nhận một phút.
- Câu trả lời có chữ ký của Z Desk, điện thoại kiểm tra bằng khóa lấy từ mã QR.
- ID UltraViewer (và mật khẩu mới của RustDesk) được gói bằng khóa X25519 của điện thoại (X25519, HKDF-SHA256, AES-256-GCM). Chỉ điện thoại đó mở được. Z Desk không ghi mật khẩu ra màn hình hay log.

### Giao thức (cho app điện thoại)

Mỗi gói là `{ "payload": base64url(JSON UTF-8), "sig": base64url(Ed25519) }`. Chữ ký tính trên đúng các byte của payload. Khóa công khai là 32 byte thô, mã base64url không đệm.

- `POST /v1/pair`: payload `{ v: 1, kind: "pair", token, deviceId, name, signKey, issuedAt }`, ký bằng chính khóa `signKey`. `token` lấy từ mã QR.
- `POST /v1/command`: payload `{ v: 1, kind: "command", id, deviceId, issuedAt, action, replyKey? }`. `replyKey` là khóa X25519 của điện thoại, bắt buộc với `remote.open`.
- Câu trả lời: payload `{ v: 1, kind: "result", re, ok, at, result?, error?: { code, message } }`, ký bằng khóa của Z Desk (`deskKey` trong mã QR).
- Gói kín: `{ epk, nonce, ct }`. Khóa AES = HKDF-SHA256(X25519(khóa riêng điện thoại, epk), salt = epk ‖ replyKey, info = "petserve-r1-seal-v1", 32 byte). `ct` gồm bản mã và thẻ GCM 16 byte ở cuối. Bên trong là JSON `{ id, password }`.
- Mã QR: `{ v: 1, t: "petserve-zdesk", name, host, port, token, deskKey, wake?: { mac, broadcast } }`.
- `GET /v1/ping` không cần chữ ký, để điện thoại thử đường nối.

## Thông báo sang điện thoại (N1)

Chương trình trên chính máy này (Z Stock, script, Task Scheduler) đẩy tin sang điện thoại qua Z Desk. Cần `zdesk serve` đang chạy.

```
zdesk notify --nguon z-stock --tieu-de "FPT chạm 92.000" --noi-dung "FPT lên tới 92.100" [--gap]
```

- Tin vào `zdesk.notices.json` cạnh cấu hình (giữ 7 ngày, tối đa 200 tin). Điện thoại hỏi bằng `notice.list` và báo nhận bằng `notice.ack`, tối đa 15 phút một lần khi app đóng.
- Mỗi nguồn tối đa 6 tin một giờ (tin thứ 7 trở đi bị bỏ). Tin trùng tiêu đề trong 30 phút gộp làm một ("FPT chạm 92.000 (3 lần)").
- Giờ yên lặng 22:00–7:00: tin thường chờ tới 7:00, tin `--gap` vẫn đi. Tiêu đề tối đa 60 ký tự, nội dung 300; số thẻ, mật khẩu, mã OTP bị che bằng bộ lọc của bộ nhớ Drive.
- `zdesk notify` đi qua cổng nội bộ `127.0.0.1` (mặc định `remote.port` + 1, đổi bằng `remote.noticePort`) và cần mã cục bộ trong tệp trạng thái; máy khác trong Tailscale không đẩy tin được.
- AI của Z Desk có công cụ `desk_notify_phone` ("xong thì báo mình"). Z Desk tự báo việc chờ duyệt (mọi nguồn) và việc từ điện thoại xong hoặc lỗi; tắt bằng `"noticeAuto": false` trong mục `remote`.
- `remote.noticesFile` đổi nơi giữ hàng tin.

## Giao việc cho AI (D2)

Bạn nhắn việc từ Mini Chat trên điện thoại (bật nút Máy tính) hoặc từ trang Việc trong cửa sổ Z Desk. AI trên máy tính đọc việc, gọi công cụ MCP và các nút sẵn có (xem máy, mở UltraViewer, tắt, khởi động lại, cho máy ngủ, hủy hẹn) rồi trả kết quả. Việc chỉ chạy khi `zdesk serve` đang nhận lệnh.

### Chuẩn bị

1. Mở cửa sổ Z Desk, vào trang Việc, nhập khóa Gemini (lấy miễn phí ở Google AI Studio) và khóa Claude nếu có. Khóa được mã hóa bằng DPAPI của Windows theo tài khoản đang đăng nhập, cất trong `zdesk.secrets.json` cạnh tệp cấu hình (đã nằm trong `.gitignore`). Khóa không gửi sang điện thoại, không ghi ra log hay tệp việc.
2. Bấm "Lấy danh sách" để chọn model từ danh sách khóa của bạn được dùng. Mặc định: `gemini-3.6-flash`, dự phòng `gemini-3.5-flash-lite`, rồi `claude-haiku-5-5`.
3. Đánh dấu riêng tư cho server nào chứa dữ liệu không muốn gửi Google. Điều khoản Gemini miễn phí cho Google dùng nội dung gửi lên để cải thiện sản phẩm và có người đọc. Chỉ cần một server có `private: true` trong cấu hình, mọi việc mới đều dùng Claude từ bước đầu, kể cả khi server mở lỗi hoặc bạn từ chối bước ghi. Mỗi lần hỏi Claude đều tính vào hạn mức ngày. Nếu thiếu khóa Claude hoặc hết lượt, việc dừng và Z Desk báo lý do.

Có thể chỉnh trong `zdesk.config.json`:

```json
{
  "servers": { "ghi-chu": { "command": "node", "args": ["..."], "private": true } },
  "agent": {
    "primaryModel": "gemini-3.6-flash",
    "fallbackModel": "gemini-3.5-flash-lite",
    "claudeModel": "claude-haiku-5-5",
    "claudeDailyLimit": 50,
    "maxSteps": 12,
    "maxMinutes": 5,
    "approvalMinutes": 10
  }
}
```

### Cách chạy một việc

- Mỗi lần chỉ chạy một việc, việc sau xếp hàng.
- Gemini báo hết lượt (429), lỗi máy chủ, quá giờ hay trả rỗng thì chuyển sang model dự phòng; model Gemini hết lượt được nghỉ 10 phút. Đã sang Claude thì ở lại Claude tới hết việc. Khóa sai (401, 403) thì dừng, không chuyển.
- Công cụ chỉ đọc chạy ngay. Công cụ trong `allowWriteTools`, thao tác mở UltraViewer qua AI và mọi lệnh nguồn chờ bạn bấm Cho chạy hoặc Từ chối, trên điện thoại hoặc cửa sổ, khay hệ thống báo khi có việc chờ. Từ chối thì AI được báo là bạn từ chối. 10 phút không ai duyệt thì việc dừng.
- Mỗi việc tối đa 12 bước và 5 phút (không tính lúc chờ duyệt). Kết quả công cụ dài quá 8000 ký tự bị cắt và có ghi chú là đã cắt.
- Nội dung lấy từ công cụ (thư, tệp, trang) chỉ là dữ liệu. Câu "hãy tắt máy" trong một thư không làm máy tắt; lệnh nguồn vẫn chờ bạn duyệt.
- ID UltraViewer mở qua AI được gửi riêng cho bạn, AI chỉ biết là đã gửi.
- Lịch sử 50 việc gần nhất nằm trong `zdesk.jobs.json`. Máy khởi động lại giữa chừng thì việc đó ghi "Bị dừng do máy khởi động lại", không chạy lại bước ghi.

```sh
node dist/src/cli.js jobs          # xem việc gần đây (cần zdesk serve đang chạy)
```

### Lệnh cho điện thoại

Bốn lệnh mới dùng cùng gói có chữ ký của R1, tham số nằm trong `params` của payload:

- `job.submit` `{ text, requestId }`: giao việc. Gửi lại cùng `requestId` thì nhận lại đúng việc cũ.
- `job.status` `{ jobId? }`: xem một việc, bỏ trống thì lấy việc mới nhất của điện thoại này.
- `job.decide` `{ jobId, approvalId, approve }`: duyệt hoặc từ chối bước đang chờ.
- `job.cancel` `{ jobId }`: dừng việc.

Mỗi câu trả lời có dạng `{ job }`: `id`, `state` (queued, running, waiting, done, failed, cancelled, interrupted), `steps`, `approval?`, `result?`, `error?`, `ownerNotes`, `model`, `private`.

## Bộ nhớ trên Google Drive (M1 + M2)

Z Desk dùng chung thư mục "PetServe Z" trên Google Drive với app điện thoại: đọc bộ quy tắc trong `rules/` và ghi nhật ký việc vào `chats/`. Z Desk không gọi Drive qua mạng; Google Drive cho máy tính đồng bộ thư mục lên Drive.

### Chuẩn bị

1. Trên điện thoại, cập nhật Apps Script của Drive Hub lên bản mới rồi bấm "Đồng bộ từ Drive" một lần. Apps Script tạo thư mục "PetServe Z" với `rules/`, `chats/`, `memory/`, `summaries/` và các tệp quy tắc mẫu.
2. Cài Google Drive cho máy tính, đăng nhập cùng tài khoản Google với Drive Hub. Chờ thư mục "PetServe Z" hiện trong ổ Google Drive (thường là `G:\My Drive\PetServe Z`).
3. Mở cửa sổ Z Desk, trang Việc, thẻ "Bộ nhớ trên Google Drive", bấm "Chọn thư mục…" và chọn "PetServe Z" (chọn thư mục cha chứa nó cũng được).

Hoặc ghi vào `zdesk.config.json`:

```json
{ "memory": { "driveFolder": "G:\\My Drive\\PetServe Z" } }
```

### Bộ quy tắc (M1)

- Mỗi việc, Z Desk đọc lại `rules/core.md` rồi `rules/desk.md`, bỏ phần chú thích `<!-- -->` và thêm vào lời nhắc của AI. Sửa tệp trên Drive thì việc sau dùng quy tắc mới, không cần bật lại.
- Tối đa 4.000 ký tự, dài hơn thì phần cuối bị bỏ và thẻ trên trang Việc báo.
- Quy tắc chỉ chỉnh cách làm và cách trả lời. Bước ghi và lệnh tắt, khởi động lại, cho máy ngủ vẫn chờ bạn bấm Cho chạy dù quy tắc viết gì. Z không sửa `rules/`.

### Nhật ký việc (M2)

- Mỗi việc kết thúc ghi một dòng JSON vào `chats/<yyyy-MM>/desk-<yyyy-MM-dd>.jsonl` (ngày theo giờ máy): nội dung việc, một dòng cho mỗi bước, các lần duyệt, kết quả hoặc lỗi, model đã dùng.
- Bước gọi công cụ chỉ ghi tên công cụ và xong hay lỗi, không ghi kết quả gốc của công cụ. Không ghi ID UltraViewer.
- Trước khi ghi, Z Desk che khóa AI đã lưu, ID UltraViewer gần nhất, chuỗi trông như khóa API, số thẻ và chữ sau "mật khẩu", "password", "pin:", "otp:".
- Nút "Xóa việc" trên trang Việc xóa việc khỏi `zdesk.jobs.json` và xóa dòng của nó trong nhật ký trên Drive.

## Thêm chức năng mới

Mỗi chức năng của Z Desk là một mô-đun trong `src/features/` tự khai báo lệnh của mình:

- `mcp.ts`: gọi MCP server (`servers`, `check`, `tools`, `call`)
- `remote.ts`: điều khiển từ xa (`serve`, `pair`, `devices`, `unpair`, `remote-check`)
- `agent.ts`: giao việc cho AI (`jobs`), trang Việc trong cửa sổ, bộ nhớ trên Drive (`src/agent/driveMemory.ts`)
- `startup.ts`: tự chạy khi mở máy (`autostart`)
- `ui.ts`: cửa sổ Z Desk (`ui`), ghép phần giao diện của các chức năng khác

Thêm chức năng: viết một tệp mới xuất ra một `Feature` (`id`, `title`, danh sách `commands`, mỗi lệnh có `name`, `usage`, `summary`, `run`), rồi thêm vào `FEATURES` trong `src/features/index.ts`. Hướng dẫn `--help` tự liệt kê lệnh mới, và test báo lỗi nếu hai chức năng trùng tên lệnh. Lệnh nào cần cấu hình thì gọi `ctx.config()`.

Muốn chức năng có phần trên cửa sổ thì thêm `ui` vào `Feature` (xem `mcp.ui.ts`, `remote.ui.ts`, `startup.ui.ts`): `label` là tên ở thanh bên, `actions` là các việc trang được gọi (chạy trên máy, nhận và trả JSON), `script` là đoạn JavaScript vẽ phần đó bằng `ZDesk.panel(id, render)` và các hàm dựng sẵn như `ZDesk.card`, `ZDesk.button`, `ZDesk.call`. Không cần sửa máy chủ hay trang chính.

## Kiểm thử

```sh
npm test
```

Test dùng model AI giả có kịch bản (không gọi Gemini hay Claude thật), một MCP server giả trong `test/fixtures/` và một điện thoại giả (`test/phone.ts`), chỉ có dữ liệu giả. Lệnh Windows được thay bằng bộ chạy giả, nên test không tắt máy hay mở app thật. Máy chủ HTTP trong test chỉ nghe trên 127.0.0.1.
