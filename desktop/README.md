# Z Desk · trợ lý PetServe Z trên máy tính

Z Desk là phần của Z chạy trên máy tính. Ở mốc D1, Z Desk chỉ làm một việc: chạy MCP server của bạn qua stdio, liệt kê công cụ và gọi công cụ từ dòng lệnh. Chưa có AI, chưa nối với điện thoại. Xem [lộ trình](../docs/ROADMAP.md) và [phiếu chốt](../docs/owner/DECISIONS.md).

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

## Kiểm thử

```sh
npm test
```

Test dùng một MCP server giả trong `test/fixtures/`, chỉ có dữ liệu giả, không chạm tệp thật hay mạng.
