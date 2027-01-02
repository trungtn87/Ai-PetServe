# Kiến trúc Petserve (v1)

> Tài liệu này ghi lại nền tảng và các mốc 0–5. Khi lập kế hoạch mới, đọc [lộ trình cá nhân V1.1–V2.0](ROADMAP.md), [thiết kế mở rộng](owner/SYSTEM.md) và [quy tắc AI](../AGENTS.md). Đối chiếu mã nguồn với [luồng báo thức](z_alarm.md) trước khi sửa. Lộ trình không cấp quyền triển khai.

Tài liệu này mô tả bộ khung kiến trúc của **Petserve** — ứng dụng trợ lý cá nhân dạng Pet nổi trên màn hình Android tích hợp AI (**Z**). Mọi tính năng mới đều phải bám sát ranh giới giữa các lớp để mở rộng qua từng mốc mà không phải đập đi xây lại.

---

## 1. Kiến trúc 4 lớp độc lập

```text
+-------------------------------------------------------------------+
|                        Control Panel (App)                        |
|      Cài đặt, quyền hệ thống, điều phối AI, Drive Hub & Memory   |
+-------------------------------+-----------------------------------+
                                | OverlayBridge (2-way JSON stream)
+-------------------------------v-----------------------------------+
| 1. Overlay Layer              | 2. Pet State Engine               |
|    PetOverlayView,            |    PetState, PetMood,             |
|    MiniChatPanel ("Z"),       |    chuyển trạng thái & phản xạ    |
|    PetAvatarRenderer          |                                   |
+-------------------------------+-----------------------------------+
| 3. AI Brain Layer             | 4. Memory & Hub Layer             |
|    AiBrainProvider,           |    MemoryRepository,              |
|    GeminiAiBrainProvider      |    SqliteMemoryRepository (WAL),  |
|    (+ Function Calling Tools) |    DriveHubService & Storage      |
+-------------------------------+-----------------------------------+
```

1. **Overlay Layer (`lib/features/pet_overlay/`)**:
   - Chịu trách nhiệm hiển thị cửa sổ nổi trên màn hình Android (`PetOverlayView`), nhận tương tác chạm/chạm đúp/nhấn giữ/kéo và ủy quyền phần vẽ nhân vật cho `PetAvatarRenderer`.
   - Giao diện `MiniChatPanel` (`PetServe • Z`, "Pet thò đầu", 2 theme Sáng/Tối) được tái sử dụng cho cả Overlay (`332×430` dp với `OverlayFlag.focusPointer`) và Control Panel (bottom sheet dự phòng).
   - Khi thu gọn Mini Chat, Overlay lập tức trả cờ về `OverlayFlag.defaultFlag` và resize về `96×96` dp (`petSize = 84` dp, `debugFrame = false`) để không chặn cảm ứng ứng dụng bên dưới.

2. **Pet State Engine (`lib/features/pet_overlay/state/`)**:
   - Quản lý trạng thái bất biến `PetState` (`mood`, `statusText`, `isVisible`) và tập `PetMood` (`idle`, `listening`, `thinking`, `speaking`, `happy`, `sleeping`).
   - Mọi thay đổi biểu cảm/hành vi của Pet đều đi qua `PetState` để đảm bảo UI và bộ renderer đồng bộ.

3. **AI Brain Layer (`lib/features/ai_brain/`)**:
   - Đóng gói qua interface `AiBrainProvider`, nhận `prompt` + `contextMemories` và trả về `AiResponse` (`text`, `suggestedMood`, `modelUsed`, `isFallbackUsed`, `isError`, `errorCode`, `metadata`).
   - `GeminiAiBrainProvider` gọi thẳng Gemini REST API (`POST /v1beta/models/{model}:generateContent`) với header `x-goog-api-key` (lưu an toàn trong `FlutterSecureKeyStorage`), timeout 15 giây, và tự động fallback 1 lần từ `primaryModel` (`gemini-3.6-flash`) sang `fallbackModel` (`gemini-3.5-flash-lite`) khi gặp HTTP `429` hoặc `503`.
   - Khi Google Drive Hub đã cấu hình, `GeminiAiBrainProvider` đính kèm `tools` (`functionDeclarations`: `add_drive_task`, `save_drive_memory`) và thực thi `functionCall` trực tiếp qua `DriveHubService`.
   - Cấu hình model, `systemPrompt`, `quickChips`, cache `memoryCore` và `lastSyncedAt` đọc động qua `AiConfigStore` (`shared_preferences`, hỗ trợ `reload` giữa 2 Isolate).
   - Từ 2.52.0, phần ghi nhớ lấy từ [Điều Z nhớ](owner/BO-NHO-CHUNG.md) (`lib/features/shared_memory/`): `GeminiAiBrainProvider` gọi `recall` để lấy tối đa 2.000 ký tự liên quan và ghi mã các mục đã dùng vào `metadata`. `memoryCore` chỉ còn dùng một lần để xem lại ghi nhớ cũ. Câu hỏi sức khỏe không gọi `recall`.
   - Từ 2.53.0, Chat và giọng nói dùng `AiRouter` để chọn [ba ngả](owner/BA-NGA.md). `GeminiAiBrainProvider` chạy với `textOnly`, không gửi công cụ nào.
   - Từ 2.54.0, câu trả lời có thể kèm một đề xuất ghi nhớ. `extractProposal` tách nó ra, `judgeProposal` xét lại tại máy, `ChatQuestion` lưu và ghi mã vào `sent_note`. Chuyện chuyển giữa hai máy nằm trong `MemoryBook.talk` và `inbox`. Xem [Bộ nhớ chung · Đợt 2](owner/BO-NHO-CHUNG-2.md).
   - Từ 2.56.0, lời nhắc kèm `commandGuide` (`lib/features/actions/guess.dart`). `Guess.read` tách câu lệnh mẫu hoặc câu hỏi lại, `Planner` đọc câu mẫu tại máy, `ActionRunner.propose` đặt thẻ chờ bấm Làm. `PhraseBook` lưu cách nói đã học trong `shared_preferences`. Xem [Z hỏi lại](owner/Z-HOI-LAI.md).
   - Từ 2.57.0, `Days` (`reminder_days.dart`) đọc ngày trong câu nhắc, `AgendaSpan` (`agenda.dart`) tính việc theo khoảng ngày, `AlarmCommands` đọc lệnh bật, tắt, xóa báo thức. `ActionRunner` đọc lại danh sách báo thức trước khi báo xong. Xem [Sửa cho ổn định](owner/Z-ON-DINH.md).

4. **Memory & Hub Layer (`lib/features/memory/`, `lib/features/drive_hub/`)**:
   - **Local Memory**: `SqliteMemoryRepository` lưu vào `petserve.db` bảng `chat_messages` với `PRAGMA journal_mode = WAL;` và `PRAGMA busy_timeout = 3000;` trong `onConfigure` (dùng `rawQuery` trên Android) để an toàn khi Main App Isolate và Overlay Isolate cùng truy cập. Mọi transaction DB đều ngắn gọn, không giữ lock DB trong lúc chờ HTTP.
   - **Google Drive Hub**: `FlutterDriveHubStorage` lưu `webhookUrl` và `secretToken` cục bộ bằng `flutter_secure_storage` (tuyệt đối không đồng bộ lên Drive); `DriveHubService` yêu cầu HTTPS, chuyển `301`/`302`/`303` sang GET không body/token và chỉ giữ method/body qua `307`/`308` cùng origin. `get_config` chỉ ghi đè các trường cấu hình không rỗng; riêng `memoryCore` có chuỗi rỗng sẽ xóa cache, còn thiếu trường hoặc request thất bại sẽ giữ cache.

---

## 2. Quy tắc giao tiếp 2 Isolate qua `OverlayBridge` & `OverlayMessage`

Trên Android, `flutter_overlay_window` chạy **Main App** và **Overlay Window** trên **2 Flutter Isolate tách biệt** (không dùng chung bộ nhớ RAM / state).

- **Kênh duy nhất**: Mọi giao tiếp giữa App chính và Overlay phải đi qua contract `OverlayBridge` (`FlutterOverlayBridge` bọc `BasicMessageChannel` của `flutter_overlay_window` với broadcast stream).
- **Thông điệp chuẩn hóa**: Mọi dữ liệu gửi qua bridge phải được bọc trong `OverlayMessage`:
  - `type` (`OverlayMessageType`): `ping`, `pong`, `petTapped`, `moodChanged`, `setPetState`, `userPrompt`, `aiReply`, `hideOverlay`, `themeChanged`, `chatUpdated`, `configUpdated`, `custom`.
  - `payload` (`Map<String, dynamic>`): Dữ liệu thuần JSON-serializable, không truyền object Dart phức tạp hoặc callback.
  - `timestamp` (`DateTime` UTC): Thời điểm phát sinh thông điệp.
- **Đồng bộ Theme & Cấu hình**: `ThemeModeStore` và `AiConfigStore` lưu qua `shared_preferences`. Khi App chính đổi theme (`system`/`light`/`dark`), App gửi `themeChanged` qua `OverlayBridge` để Overlay đổi theme ngay lập tức; khi đồng bộ Drive hoặc lưu cấu hình AI, App gửi `configUpdated` để Overlay cập nhật ngay `quickChips` và `reload: true` khi gọi AI. Khi mở App chính, nếu Hub đã cấu hình, App tự đồng bộ ngầm 1 lần (mất mạng vẫn dùng cache `shared_preferences`). `FlutterSecureKeyStorage` và `FlutterDriveHubStorage` đọc trực tiếp từ Android Keystore cục bộ dùng chung giữa 2 Isolate.
- **Entrypoint bắt buộc**: Hàm `@pragma('vm:entry-point') void overlayMain()` được khai báo trực tiếp tại `lib/main.dart` và gọi `runPetOverlay()` từ `overlay_entry.dart` để đảm bảo Android release/debug build luôn tìm thấy entrypoint của overlay isolate.

---

## 3. Quy ước hiển thị 2D/giả 3D qua `PetAvatarRenderer`

- `PetOverlayView` và `MiniChatPanel` **không** phụ thuộc trực tiếp vào thư viện animation cụ thể. Toàn bộ phần render đi qua interface:
  ```dart
  Widget build(BuildContext context, PetState state);
  ```
- **Ưu tiên nhẹ pin & hiệu năng**:
  - `AnimatedPetRenderer` chỉ chạy hiệu ứng thở (1.04x) khi `PetMood.idle` và dừng hoàn toàn ở các mood khác để tiết kiệm pin.
  - Kích thước cửa sổ overlay theo 3 chế độ: mặc định `96×96` dp (`petSize = 84` dp), bong bóng local `190×170` dp, và Mini Chat `332×430` dp.
- **Hỗ trợ gói nhân vật 12 con giáp theo năm**:
  - Mỗi gói nhân vật (ví dụ `ZodiacPetPack.goat2027`) ánh xạ asset theo `PetMood` và fallback an toàn về `idle.png` -> placeholder.
  - Việc chuyển đổi skin/con giáp không làm thay đổi `PetState` hay `OverlayBridge`.

---

## 4. Quy ước tầng AI (`AiBrainProvider`)

- **Phản xạ đơn giản xử lý local**:
  - Chạm 1 lần (Tap) vào Pet xử lý local tức thì (`PetBehaviorController`, xưng `Z`), không tốn quota API và không cần mạng.
- **Fallback khi gặp lỗi `429`/`503` hoặc mất mạng**:
  - `GeminiAiBrainProvider` tự động thử lại 1 lần bằng `fallbackModel` khi `primaryModel` trả `429` hoặc `503`.
  - Mọi lỗi (thiếu key, `401`/`403`, mất mạng, timeout 15s, lỗi Drive Hub) đều trả về câu thoại giữ tính cách `Z` (`isError = true`) và ghi mã lỗi thật vào Bridge Log (`aiError`), tuyệt đối không làm treo overlay hoặc crash app.
- **Function Calling an toàn**:
  - Chỉ đính kèm `tools` (`add_drive_task`, `save_drive_memory`) khi `DriveHubStorage` đã cấu hình đủ `webhookUrl` và `secretToken`.
  - Nếu người dùng ra lệnh giao việc / ghi nhớ khi chưa cấu hình Hub, `Z` nhắc lịch sự mở app chính để dán cấu hình Apps Script Webhook.
- **Tách biệt ngữ cảnh**:
  - `AiBrainProvider` chỉ nhận `prompt` và danh sách `contextMemories` (tối đa 10 tin gần nhất dạng `user:` / `model:`), không tự đọc trực tiếp SQLite.

---

## 5. Lộ trình 6 mốc (Mốc 0 -> Mốc 5) & Nguyên tắc phạm vi

| Mốc | Tên mốc | Phạm vi chính |
| :--- | :--- | :--- |
| **Mốc 0** | Nền móng & Bộ khung kiến trúc | Cấu trúc 4 lớp, quyền & service Android, `OverlayBridge`, `PetAvatarRenderer` placeholder, `MockAiBrainProvider`, `InMemoryRepository`, tài liệu kiến trúc. |
| **Mốc 1** | Overlay & Tương tác Pet cơ bản | Kéo thả mượt, chạm/nhấn giữ mở menu nhanh, bong bóng thoại tối giản, đồng bộ trạng thái App <-> Overlay trên máy thật. |
| **Mốc 2** | Avatar 2D/giả 3D & Gói 12 con giáp | Tích hợp renderer tối ưu pin (`AnimatedPetRenderer`), gói nhân vật theo `PetMood`, thu gọn cửa sổ mặc định `96×96` dp nền trong suốt. |
| **Mốc 3** | Não AI thật, SQLite 2-Isolate & Mini Chat | `GeminiAiBrainProvider` (REST + fallback 429/503), `FlutterSecureKeyStorage`, `AiConfigStore`, `SqliteMemoryRepository` (WAL), `MiniChatPanel` "Pet thò đầu" 2 theme Sáng/Tối đồng bộ App <-> Overlay. |
| **Mốc 4** | Trợ lý Z, Google Drive Hub & Function Calling | Đổi tên trợ lý sang **Z**, cập nhật model mặc định (`gemini-3.6-flash` / `gemini-3.5-flash-lite`), `DriveHubService` (Apps Script Webhook + xử lý `302`), Gemini Function Calling (`add_drive_task`, `save_drive_memory`), thẻ `Kết nối Google Drive Hub` trên Control Panel. |
| **Mốc 5** | Đồng bộ Cấu hình & `AI_Memory_Core` từ Drive | Mở rộng `AiConfig` (`quickChips`, `memoryCore`, `lastSyncedAt`), `DriveHubService.fetchConfig()`, nạp `AI_Memory_Core` vào `systemInstruction`, Quick Chips động trên `MiniChatPanel`, nút **Đồng bộ từ Drive** + đồng bộ ngầm khi mở app (`OverlayMessageType.configUpdated`). |

### Nguyên tắc thực hiện
- **Chỉ làm đúng phạm vi từng mốc**: Luôn giữ ranh giới 4 lớp và kiểm chứng đầy đủ.
- **Kiểm chứng cuối mỗi mốc**: Luôn chạy `flutter analyze`, `flutter test` và build APK kiểm tra trước khi chốt mốc.
