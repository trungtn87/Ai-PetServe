# Z Desk · trợ lý PetServe Z trên máy tính

Z Desk là phần của Z chạy trên máy tính. Mốc D1: chạy MCP server của bạn qua stdio, liệt kê và gọi công cụ từ dòng lệnh. Mốc R1: nhận lệnh có chữ ký từ điện thoại qua Tailscale để tắt máy, khởi động lại, cho máy ngủ và mở UltraViewer. Chưa có AI. Xem [lộ trình](../docs/ROADMAP.md) và [phiếu chốt](../docs/owner/DECISIONS.md).

## Cài lần đầu

Cần Node.js 20 trở lên (Windows, macOS hay Linux đều được).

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

Z Desk chỉ gọi công cụ mà server tự khai báo chỉ đọc (`annotations.readOnlyHint: true`). Công cụ khác hiện là `[ghi, chưa cho phép]` trong `zdesk tools` và bị chặn, cho tới khi bạn ghi tên nó vào `allowWriteTools`. Mức quyền chi tiết hơn và thẻ duyệt thuộc mốc D2.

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
| `ultraviewerPath`, `rustdeskPath` | thư mục cài mặc định | Đường dẫn tệp chạy nếu bạn cài chỗ khác |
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
node dist/src/cli.js remote-check   # thử đọc ID và mật khẩu UltraViewer ngay trên máy
```

Lệnh điện thoại gửi được: `status`, `power.shutdown`, `power.restart`, `power.sleep`, `power.cancel`, `remote.open`. Tắt và khởi động lại dùng `shutdown.exe`, nên màn hình máy tính cũng báo trước 60 giây. Cho máy ngủ thì Z Desk tự đếm rồi mới gọi Windows. Nếu máy đã bật ngủ đông (hibernate), lệnh ngủ có thể thành ngủ đông.

**UltraViewer:** Z Desk mở app nếu chưa mở, rồi đọc ID và mật khẩu trên cửa sổ bằng UI Automation của Windows (chỉ đọc, không bấm gì). Cách đọc này chưa được UltraViewer hỗ trợ chính thức. Nếu điện thoại báo chưa đọc được, chạy `remote-check`: lệnh in hình dạng các chữ trên cửa sổ (9 thay số, a thay chữ) để dò lỗi mà không lộ mật khẩu.

**RustDesk:** Z Desk lấy ID bằng `rustdesk.exe --get-id` và đặt một mật khẩu mới ngẫu nhiên mỗi lần bằng `--password`. RustDesk chỉ cho đặt mật khẩu khi Z Desk chạy bằng quyền quản trị.

### An toàn

- Chỉ điện thoại đã ghép cặp mới gửi được lệnh. Mã QR dùng một lần, hết hạn sau 5 phút.
- Mỗi lệnh có chữ ký Ed25519 của điện thoại. Lệnh lệch giờ quá 2 phút, lệnh gửi lại, hoặc lệnh gửi trước khi Z Desk khởi động lại đều bị bỏ. Sai quá 10 lần trong một phút thì Z Desk tạm ngừng nhận một phút.
- Câu trả lời có chữ ký của Z Desk, điện thoại kiểm tra bằng khóa lấy từ mã QR.
- ID và mật khẩu UltraViewer hay RustDesk được gói bằng khóa X25519 của điện thoại (X25519, HKDF-SHA256, AES-256-GCM). Chỉ điện thoại đó mở được. Z Desk không ghi mật khẩu ra màn hình hay log.

### Giao thức (cho app điện thoại)

Mỗi gói là `{ "payload": base64url(JSON UTF-8), "sig": base64url(Ed25519) }`. Chữ ký tính trên đúng các byte của payload. Khóa công khai là 32 byte thô, mã base64url không đệm.

- `POST /v1/pair`: payload `{ v: 1, kind: "pair", token, deviceId, name, signKey, issuedAt }`, ký bằng chính khóa `signKey`. `token` lấy từ mã QR.
- `POST /v1/command`: payload `{ v: 1, kind: "command", id, deviceId, issuedAt, action, replyKey? }`. `replyKey` là khóa X25519 của điện thoại, bắt buộc với `remote.open`.
- Câu trả lời: payload `{ v: 1, kind: "result", re, ok, at, result?, error?: { code, message } }`, ký bằng khóa của Z Desk (`deskKey` trong mã QR).
- Gói kín: `{ epk, nonce, ct }`. Khóa AES = HKDF-SHA256(X25519(khóa riêng điện thoại, epk), salt = epk ‖ replyKey, info = "petserve-r1-seal-v1", 32 byte). `ct` gồm bản mã và thẻ GCM 16 byte ở cuối. Bên trong là JSON `{ id, password }`.
- Mã QR: `{ v: 1, t: "petserve-zdesk", name, host, port, token, deskKey, wake?: { mac, broadcast } }`.
- `GET /v1/ping` không cần chữ ký, để điện thoại thử đường nối.

## Kiểm thử

```sh
npm test
```

Test dùng một MCP server giả trong `test/fixtures/` và một điện thoại giả (`test/phone.ts`), chỉ có dữ liệu giả. Lệnh Windows được thay bằng bộ chạy giả, nên test không tắt máy hay mở app thật. Máy chủ HTTP trong test chỉ nghe trên 127.0.0.1.
