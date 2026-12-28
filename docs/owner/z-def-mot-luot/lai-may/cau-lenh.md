# Câu lệnh cho Codex · Z def "Lái máy mới"

Repo `trungtn87/ai-petserve`, gói `packages/z_def`. Đọc `AGENTS.md`, `docs/owner/Z-DEF.md` (mục Lái máy, Ba trùm mới, Bốn máy mỗi tầng một luật, Món ghép và chạy tiếp) và `docs/owner/DECISIONS.md` trước.

Cùng thư mục: `mau-lai-may.png` là hình mẫu, chụp từ bản thử chạy trong màn thật. `road_props.webp` là tranh dùng trong game.

**Mục tiêu:** Lái máy vẫn một ngón tay, nhưng trên đường có đồ để bắn, mỗi ván một kịch bản, trùm phải phá bộ phận rồi mới đau, và có thêm chế độ Săn trùm.

**Không làm trong bản này:** chiến dịch, Sinh tồn, Máy của khu, âm thanh, màn hướng dẫn, nút mới trong trận, đổi giá nâng máy. Không sửa `core/game.dart`, `ui/play_screen.dart`, `ui/board_painter.dart`.

Một PR nháp, ba commit: (A) đồ trên đường và cảnh; (B) trùm hai hồi; (C) Săn trùm. Tranh và giao diện đi cùng commit của phần đó.

## A · Đồ trên đường và cảnh

### Đồ vật

Là giá trị mới của `Prey`, có cờ `prop`. Đồ vật không tính là quái: không cộng `kills`, không cộng Hạ liền, không rơi pin. Máu nhân cùng hệ số với quái, trừ khối thép không phá được.

| Vật | hp | speed | span | damage | Luật |
|---|---:|---:|---:|---:|---|
| `crate` hộp đồ | 230 | .95 | 1.5 | 0 | Hiện sẵn món bên trong. Bắn vỡ thì nhận món. Qua vạch là mất |
| `drum` thùng nổ | 60 | 1 | 1.2 | 9 | Vỡ thì mọi thứ trong bán kính 1,9 ô mất máu bằng 2,6 lần máu của thùng. Thùng kéo thùng |
| `block` khối thép | không vỡ | 1.35 | 1.9 | 9 | Chặn đạn thẳng, tia và đạn máy bay con. Tên lửa, cối, sét, Đại pháo bỏ qua nó |
| `thief` kẻ trộm | 260 | 1.3 | 1.5 | 0 | Xuống hàng 4,5 rồi lượn ngang, tới giây 21 của cảnh thì chuồn. Hạ được thì nhận món nó vác |

- Đồ vật qua vạch tường không trừ giáp. Thùng và khối thép chạm vào máy thì trừ như quái.
- Món trong hộp và trên lưng kẻ trộm rút lúc sinh ra, từ `_rng`. Bỏ Vá giáp khi giáp trên 80%, bỏ Đạn xuyên và Đạn băng khi đã có 2.
- **Đứng ì:** máy không rời quá 0,9 ô trong 7 giây thì một khối thép nặng rơi đúng cột đó, chạm là mất 40% giáp tối đa. Chỉ khi chưa có trùm.

### Cửa nạp

- Mỗi cổng vẫn hai cửa, tâm ở x = 1,9 và 5,1. Máy đứng cách tâm một cửa không quá 0,9 ô khi cổng còn ở trên máy thì cửa đó nạp.
- Trong lúc nạp, vũ khí chính chỉ còn 30% sát thương. Máy bay con, tên lửa, sét, món ghép giữ nguyên.
- Nạp đủ 3,5 giây thì cửa hiện ×2: đi qua nhận **hai** món đó. Nạp dở không mất, đổi cửa thì cửa kia nạp riêng. Cửa đã đủ thì thôi hút.

### Cảnh

Bốn cảnh mỗi ván, mỗi cảnh 28 giây: 22 giây đánh, 6 giây thở. Trùm vẫn ra ở giây 112. Bốn cảnh rút từ tám, theo seed của ván và tầng. Tầng có luật thì chắc chắn có cảnh hợp luật: Bầy đàn → Bầy tràn, Không quân → Không kích, Bọc thép → Tường khiên, Mưa đá → Mưa đá, Đầu đàn → Đầu đàn. Tầng Nhiều cổng thì cổng ra mỗi 6 giây.

Lịch chính xác nằm ở phụ lục cuối tệp, là bản đã đo. Giữ đúng số và thứ tự rút `_rng`, viết lại cho gọn theo phong cách repo cũng được miễn kết quả không đổi. Thay toàn bộ phần sinh quái cũ trong `_arrive`, trừ đoạn trùm.

### Số đổi theo

| Chỗ | Nay | Mới |
|---|---|---|
| Máu quái theo thời gian | `1 + giây/95` | `.68 * 1.7^(giây/28)` |
| `legHealth` | `2.4^leg` | `4^leg` |
| Máu trùm | `5200` | `5200 * 1.2` |
| Trùm bắt đầu tiến xuống | 38 giây | 48 giây |
| Máy súng | ×1 | ×1,3 sát thương đạn chính |
| Máy tia | `force` 1,02 | ×1,12 |

Bùng sức, giá máy, giáp và năm món ghép giữ nguyên. Máy được gọi ra trong Đánh tiếp của chiến dịch có số riêng, không đổi theo.

**Thưởng:** số quái trong ván ít đi, nên mỗi hộp, kẻ trộm và bộ phận trùm hạ được tính bằng 20 quái khi ra linh kiện, kể cả con số chạy trong trận. Việc hôm nay vẫn đếm quái thật.

**Chuỗi đang để dành** từ bản cũ mở tiếp được, chặng sau theo luật mới.

## B · Trùm hai hồi

- Trùm vào chỗ thì mọc hai bộ phận `pod` ở hai bên, cách tâm 1,9 ô, thấp hơn 0,4 ô, kẹp trong .7 tới 6.3, đi theo trùm. Mỗi cái 25% máu tối đa của trùm.
- Còn ít nhất một bộ phận thì thân chỉ nhận 55% sát thương. Phá bộ phận thì nhận một món.
- Máu còn một nửa thì trùm giận, một lần, có tiếng gầm (`SparkKind.roar`) và thêm chiêu:

| Trùm | Thêm khi giận |
|---|---|
| Mắt chúa | Sau tia đầu 1,8 giây có tia thứ hai quét từ mép kia: rộng .9, báo 1 giây, quét 1,1 giây. Lúc giận mỗi tia trừ 11 thay vì 16 |
| Khổng lồ độc | Sau cú đập có một vũng độc ở mép xa khe né: x = 1,2 nếu khe ở nửa phải, 5,8 nếu ở nửa trái, rộng 1,7, trễ .6, báo 1,3 giây, còn 1,2 giây |
| Chó ba đầu | Ba luồng dồn lại cách nhau .6 giây, thêm hai luồng nữa vào cột thứ hai rồi cột thứ nhất vừa phun, bắt đầu ở 1,8 giây |
| Nữ chúa | Cứ 8 giây đẻ ba trứng ở hàng 6,5, cột 1,3, 3,5 và 5,7. Trứng hp 110, sau 3,5 giây nở năm con bầy, bắn vỡ trước thì thôi |

- Chiêu nào cũng báo trước ít nhất 0,9 giây và luôn còn đường né với tốc độ máy 14 ô mỗi giây.

## C · Săn trùm

- Vào gara, trên cùng có hai nút **Leo tầng** và **Săn trùm**. Săn trùm mở khi đã qua Tầng 4, trước đó ghi "Qua Tầng 4 để mở".
- Một ván hạ bốn trùm liền: Nữ chúa, Mắt chúa, Khổng lồ độc, Chó ba đầu. Không có màn kết quả ở giữa, nổ xong là đi tiếp. Sàn đổi theo khu của trùm đang tới.
- Vào ván có sẵn Sát thương, +1 nòng, Bắn nhanh. Món mang sang trùm sau, khiên thì không. Giữa hai trùm vá 30% giáp tối đa.
- Trước mỗi trùm có 16 giây dọn đường: một cảnh, hộp ở giây 1, cổng ở giây 2 và 8. Thanh trên chạy theo 16 giây. Trùm thứ i (từ 0) dùng cảnh thứ i của ván và mức quái `act = i`.
- **Mười bậc nguy hiểm.** Bậc `r` dùng sức quái và đòn đánh của Tầng `4r`, không có luật tầng. Máu quái nhân `.68 * 1.7^i`, máu trùm nhân `.8 * 1.5^i` thay cho 1,2.

| Bậc | Thêm |
|---|---|
| 1–3 | Không |
| 4–6 | Trùm giận từ 75% máu |
| 7–9 | Như trên, giữa hai trùm chỉ vá 15% giáp |
| 10 | Vá 15%, trùm giận từ lúc ra |

- Qua bậc `r` mới mở bậc `r + 1`, chơi lại bậc cũ được. Gara ghi "Hợp với máy cấp N trở lên", N = `1 + round((4r - 1) * 1.7)`.
- **Thưởng:** cùng công thức với Tầng `4r`, hộp và bộ phận tính bằng 10 quái. Lần đầu qua một bậc thì thêm `winBonus(4r)` và một lõi: bậc 1, 5, 9 lõi Nữ chúa; 2, 6, 10 Mắt chúa; 3, 7 Khổng lồ độc; 4, 8 Chó ba đầu. Số lõi suy từ bậc đã qua trong `coresEarned`, không lưu riêng.
- Dùng chung ba lượt thưởng đủ mỗi ngày với Leo tầng, cả ván tính một lượt. Mỗi trùm hạ được gọi `felled`. Việc "lái máy" tính một, việc "thắng" chỉ khi hạ đủ bốn. Không đụng chuỗi đang để dành.
- **Bản lưu:** mục `mech` thêm hai số không bắt buộc: `hunt` là bậc cao nhất đã qua (0–10), `hunted` là số trùm nhiều nhất đã hạ ở bậc kế tiếp (0–3). Thiếu thì bằng 0, ngoài khoảng thì kẹp lại. Giữ schema 10. Bỏ giữa chừng thì mất ván đó, không mất lượt.
- Màn kết quả: "Hạ 3/4 trùm · Bậc 4", bốn mặt trùm, con chưa hạ thì tối. Thua thì ghi trùm đang đánh còn bao nhiêu phần trăm máu.

## Tranh và giao diện

Theo `mau-lai-may.png`. Chuyển (`git mv`) `road_props.webp` vào `packages/z_def/assets/art/`, thêm đúng mục này vào `assets/art/index.json`, không ghi đè cả tệp. PR "Máy của khu" cũng thêm một mục vào đây: lúc gộp main thì giữ cả hai.

```json
{"road_props":{"road_anvil":[0,348,174,111,17,59,208,208],"road_block":[176,348,174,110,17,54,208,208],"road_crate":[0,186,134,160,37,29,208,208],"road_drum_0":[0,0,126,184,41,15,208,208],"road_drum_1":[128,0,126,184,41,15,208,208],"road_pod":[330,186,152,137,28,49,208,208],"road_thief_0":[136,186,95,154,57,14,208,208],"road_thief_1":[256,0,94,175,57,10,208,208],"road_thief_2":[233,186,95,154,57,14,208,208],"road_thief_3":[352,0,94,175,57,10,208,208]}}
```

- Thêm `road_props` vào `mechSheets`. Trùm là Nữ chúa thì thêm `mob_larva`. Săn trùm nạp tấm của trùm đang tới, và nạp trước trùm kế tiếp lúc trùm này còn nửa máu.
- Cỡ vẽ tính bằng ô: hộp 2,2; thùng 1,9 (đổi `road_drum_0/1` mỗi 15 nhịp); khối thép 2,55 (`road_block`, khối nặng là `road_anvil`); kẻ trộm 2,6 (4 khung, 7 nhịp một khung); trứng dùng `hatch_h0..3` cỡ 1,9.
- Hộp và kẻ trộm luôn hiện huy hiệu tròn có biểu tượng món, cộng tên món dưới hộp. Huy hiệu vẽ **sau** quái để không bị che.
- Khối nặng có vệt đỏ và dấu cảnh báo từ khi nó qua hàng 4.
- Cửa có vạch nạp ở đáy, đủ thì hiện ×2.
- Bộ phận trùm: Khổng lồ độc và Chó ba đầu dùng tranh sẵn có (`left`, `right` của `BossLook.paint` theo bộ phận còn sống), Nữ chúa và Mắt chúa dùng `road_pod` cỡ 2,1. Bộ phận nào cũng có vòng cam và thanh máu. Trùm giận thì ánh đỏ sau lưng, đứng yên khi bật Giảm rung.
- Tên cảnh hiện hai giây đầu mỗi cảnh, dưới chỗ của chữ Hạ liền, không đè nhau.
- Đạn tím và vệt báo của trùm luôn nằm trên mọi đồ vật.
- `BossKind.dodge` giữ nguyên, thêm một câu ngắn lúc trùm ra: "Phá hai bộ phận bên hông trước".

## Người máy

`PilotBot` hiểu thêm: ưu tiên hộp và kẻ trộm khi còn trên hàng 10 (điểm 2,2), trứng 2,0, bộ phận 0,95, thùng 0,1 với người thường và 0,25 cho mỗi quái quanh thùng với người giỏi, bỏ qua khối thép. Người thường và giỏi đứng nạp cửa khi không có quái nào dưới hàng 6,5 (giỏi: 8). Tính khối thép dưới hàng 8,6 là nguy hiểm.

## Phải đạt

Đo ở Tầng 3, 4, 5, 6, 7, 8, 12, 15, 20, máy vừa cấp `1 + round((tầng - 1) * 1.7)`, ít nhất 12 ván mỗi tầng. Bản thử ra như sau, nay là bản 2.31.0:

| Thắng | Súng nay → mới | Tia | Cối | Lửa | Mốc |
|---|---:|---:|---:|---:|---|
| Thường | 99 → 97 | 96 → 97 | 97 → 98 | 98 → 100 | từ 90% |
| Giỏi | 98 → 98 | 98 → 99 | 100 → 99 | 98 → 99 | không dưới thường quá 3 điểm |
| Thường, máy thiếu 4 cấp | 64 → 75 | 66 → 84 | 63 → 80 | 88 → 89 | 60–92% |
| Tay mơ | 64 → 47 | 71 → 40 | 55 → 60 | 59 → 69 | từ 35% |
| Đứng yên | 0 → 0 | 0 → 0 | 1 → 0 | 0 → 0 | 0% |

- Ván thắng 120–140 giây, trận trùm 14–25 giây.
- Chuỗi người thường trung bình 2 tới 3,5 chặng, có hồi kết.
- Linh kiện một ván lệch không quá 10% so với nay.
- 50 tầng liền cùng một seed có ít nhất 40 bộ cảnh khác nhau.
- Săn trùm, người thường hạ đủ bốn: bậc 1–3 từ 80%, bậc 4–6 từ 40%, bậc 7–9 từ 30%, bậc 10 người giỏi ít nhất 10%. Bản thử ra 90–93%, 47–83%, 37–77% và 10–40%.
- Bảng người máy chiến dịch và Sinh tồn trùng từng số với main.
- Trận đông nhất dưới 900 lệnh vẽ, một nhịp luật trung bình dưới 0,5 ms trên CI.

Số lệch khỏi mốc thì chỉnh hệ số máu quái, máu trùm hoặc sức máy trước, báo rõ đã chỉnh gì. Không hạ mốc.

## Test

- Tệp mới `pilot_road_test.dart`, `pilot_boss_test.dart`, `pilot_hunt_test.dart`: từng đồ vật, thùng nổ dây chuyền, bốn máy với khối thép, cửa nạp đủ và nạp dở, đứng ì, kịch bản lặp lại đúng theo seed, luật tầng có cảnh hợp, bộ phận che thân, bốn chiêu giận, trứng nở, bậc và lõi, lượt thưởng, bản lưu thiếu và sai số, chuỗi cũ.
- Test đường né: giữ trùm ở 95% và 40% máu trong 60 giây, 12 seed mỗi trùm. Tập cột tới được với tốc độ 14 ô mỗi giây không bao giờ rỗng.
- Bốn test cũ sẽ đổi vì luật mới, sửa đúng chỗ, không bỏ: `phase15` "Đi bên nào nhận món bên đó" (cổng ra ở giây khác), `phase16` "Chiêu nào cũng báo trước" (lọc đá của cảnh ra khỏi chiêu trùm), `phase18` "Mỗi luật đổi đúng thứ nó nói", `phase19a` "Từng món ghép làm đúng việc của nó" (Máy súng mạnh hơn nên số đo nền đổi).
- Ảnh chuẩn cho sáu màn: hộp và cửa nạp, thùng nổ, hẻm thép, trùm giận, gara Săn trùm, kết quả Săn trùm. Thêm cỡ 360×640 chữ 1,3 lần.
- `flutter analyze` sạch, chạy đủ test của gói.

## Khi xong

- Phiên bản: xem `pubspec.yaml` trên main và các PR đang mở, lấy nấc minor kế tiếp và số build kế tiếp chưa ai dùng.
- Cập nhật `Z-DEF.md`, `ROADMAP.md`, `DECISIONS.md`. Ghi "chưa thử điện thoại".
- PR nháp vào main, không tự merge.
- Báo lại: số PR, commit, phiên bản, các bảng trên, số đã chỉnh, test đã sửa, ảnh sáu màn, điều chưa đạt.

## Phụ lục · Lịch cảnh đã đo

Bản thử, tham khảo để ra đúng số. `armed`, `raging`, `rageAt`, `hunt`, `script`, `_spot`, `_since`, `boxes` là trường của `PilotRun`; `load`, `door` của `GiftGate`; `gift`, `age` của `PreyUnit`. `_health` đã nhân hệ số máu ở mục A và C. `_take(món, x, y)` là phần nhận món đang có trong `_collect`, `_loot()` rút một món theo luật ở trên.

```dart
part of 'pilot.dart';

/// Một ván gồm bốn cảnh, mỗi cảnh 28 giây: 22 giây đánh rồi 6 giây thở.
const sceneSeconds = 28, _busy = 22;

enum Scene {
  flood('Bầy tràn'),
  convoy('Đoàn xe'),
  canyon('Hẻm thép'),
  raid('Không kích'),
  thief('Kẻ trộm'),
  wall('Tường khiên'),
  rocks('Mưa đá'),
  chief('Đầu đàn');

  const Scene(this.label);
  final String label;

  static Scene? of(FloorRule rule) => switch (rule) {
    FloorRule.swarm => flood,
    FloorRule.air => raid,
    FloorRule.armor => wall,
    FloorRule.hail => rocks,
    FloorRule.elite => chief,
    _ => null,
  };

  static List<Scene> pick(FloorRule rule, SeededRng rng) {
    final all = [...values];
    rng.shuffle(all);
    final must = of(rule);
    final four = all.take(4).toList();
    if (must != null && !four.contains(must)) four[rng.nextInt(4)] = must;
    return four;
  }
}

extension Road on PilotRun {
  Scene get scene => script[hunt ?? math.min(3, tick ~/ (sceneSeconds * pilotHz))];

  /// Nhịp thứ mấy trong cảnh, tính từ [from] giây rồi cứ [gap] giây một lần.
  bool _beat(double gap, double from) {
    final t = tick % (sceneSeconds * pilotHz) - (from * pilotHz).round();
    return t >= 0 && t % (gap * pilotHz).round() == 0;
  }

  void _road() {
    final act = hunt ?? math.min(3, tick ~/ (sceneSeconds * pilotHz));
    final t = tick % (sceneSeconds * pilotHz);
    // Đứng ì một chỗ quá lâu thì có khối thép nặng rơi đúng cột đó.
    if ((x - _spot).abs() > .9) {
      _spot = x;
      _since = tick;
    } else if (tick - _since >= 7 * pilotHz) {
      _since = tick;
      prey.add(PreyUnit(_id++, Prey.block, x, _entry, 1, elite: true));
    }
    if (t >= _busy * pilotHz) return;
    if (hunt != null ? _beat(6, 2) && t < 10 * pilotHz : rule == FloorRule.gates ? _beat(6, 4) : _beat(9, 6)) _offer();
    if (_beat(100, 1)) _prop(Prey.crate, _column(), gift: _loot());
    if (_beat(8, 2)) _prop(Prey.drum, _column());
    if (rule == FloorRule.hail && scene != Scene.rocks && _beat(8, 5)) _rock(_rng.nextInt(3));
    if (_beat(2.4, .5)) _squad(act);
    switch (scene) {
      case Scene.flood when _beat(2.2, 1):
        final c = _column();
        for (var i = 0; i < 12; i++) {
          _spawn(Prey.swarm, c + (_rng.nextDouble() - .5) * 3, _rng.nextDouble() * 2);
        }
      case Scene.convoy when _beat(7, 1):
        final c = const [1.3, 3.5, 5.7][_rng.nextInt(3)];
        for (var i = 0; i < 4; i++) {
          _spawn(i == 1 && act > 1 ? Prey.heavy : Prey.breaker, c, i * 1.7);
          _prop(Prey.drum, c, behind: i * 1.7 + .85);
        }
      case Scene.canyon when _beat(5, 1):
        // Khe không bao giờ trùng cột máy đang đứng.
        final mine = (x / (pilotWidth / 3)).floor().clamp(0, 2);
        final gap = (mine + 1 + _rng.nextInt(2)) % 3;
        for (var i = 0; i < 3; i++) {
          if (i != gap) _prop(Prey.block, 1.2 + i * 2.3);
        }
        for (var i = 0; i < 4; i++) {
          _spawn(Prey.runner, 1.2 + gap * 2.3 + _rng.nextDouble() - .5, 1.5 + i * .8);
        }
      case Scene.raid when _beat(3.2, .6):
        for (var i = 0; i < 5; i++) {
          _spawn(Prey.flying, .9 + i * 1.3, (i - 2).abs() * .5);
        }
        if (_beat(6.4, .6)) {
          _spawn(Prey.moth, 1.4, 1.5);
          _spawn(Prey.moth, 5.6, 2);
        }
      case Scene.thief:
        if (_beat(100, 1)) _prop(Prey.thief, 3.5, gift: _loot());
        if (_beat(4, 2)) {
          for (var i = 0; i < 4; i++) {
            _spawn(Prey.soldier, 1 + i * 1.6);
          }
        }
      case Scene.wall when _beat(6, 1):
        final weak = _rng.nextInt(4);
        for (var i = 0; i < 4; i++) {
          _spawn(i == weak ? Prey.soldier : Prey.shielder, 1 + i * 1.65);
        }
      case Scene.rocks:
        if (_beat(3, 1)) {
          // Luôn chừa ít nhất một cột trong ba.
          final free = _rng.nextInt(3);
          _rock((free + 1) % 3);
          if (act > 1) _rock((free + 2) % 3);
        }
        if (_beat(4, 2)) {
          for (var i = 0; i < 3; i++) {
            _spawn(Prey.runner, _column(), i * .8);
          }
        }
      case Scene.chief when _beat(100, 1):
        prey.add(PreyUnit(_id++, Prey.heavy, pilotWidth / 2, _entry,
            _health(Prey.heavy) * (1.6 + .6 * act), elite: true));
      default:
        break;
    }
  }

  void _squad(int act) {
    final themed = rule.theme(seconds);
    final pool = themed.isNotEmpty && _rng.nextInt(10) < 4 ? themed : switch (act) {
      0 => const [Prey.swarm, Prey.soldier],
      1 => const [Prey.soldier, Prey.runner, Prey.flying],
      _ => const [Prey.soldier, Prey.shielder, Prey.breaker, Prey.moth],
    };
    final kind = pool[_rng.nextInt(pool.length)], c = _column();
    final n = switch (kind) { Prey.swarm => 8, Prey.soldier || Prey.runner || Prey.flying => 3, _ => 1 };
    for (var i = 0; i < n; i++) {
      _spawn(kind, kind == Prey.swarm ? c + (_rng.nextDouble() - .5) * 2 : c + (i - 1) * 1.1, i * .35);
    }
  }

  void _prop(Prey kind, double x, {double behind = 0, MechGift? gift}) => prey.add(
    PreyUnit(_id++, kind, x.clamp(.8, pilotWidth - .8), _entry - behind, _health(kind), gift: gift));

  void _rock(int column) => hazards.add(Hazard(BossKind.giant, const [1.2, 3.5, 5.8][column], 1.5,
      shown: tick, from: tick + 78, to: tick + 94, rock: true));

  /// Kẻ trộm lượn ngang ở nửa trên, hết giờ thì chuồn.
  double _flee(PreyUnit e) {
    e.x = pilotWidth / 2 + math.sin((tick + e.id * 40) / 50) * 2.6;
    if (tick % (sceneSeconds * pilotHz) == 21 * pilotHz) e.hp = 0;
    return e.y < 4.5 ? 1.3 : 0;
  }

  /// Đồ vỡ: thùng nổ lan, hộp và kẻ trộm trả món, bộ phận trùm rơi món.
  void _broke(PreyUnit e) {
    switch (e.kind) {
      case Prey.drum:
        _spark(SparkKind.blast, e.x, e.y, radius: 1.9);
        for (final q in [...prey]) {
          final dx = q.x - e.x, dy = q.y - e.y;
          if (q.hp <= 0 || dx * dx + dy * dy >= 1.9 * 1.9) continue;
          _hit(q, _health(Prey.drum) * 2.6);
        }
      case Prey.crate || Prey.thief || Prey.pod:
        boxes++;
        _spark(SparkKind.blast, e.x, e.y);
        _take(e.gift ?? _loot(), e.x, e.y);
      default:
        _spark(SparkKind.splat, e.x, e.y, radius: e.radius);
    }
  }

  /// Đứng thẳng cửa thì cửa hút nửa hỏa lực chính để lên bậc.
  double _charge() {
    for (final g in gates) {
      if (g.taken != null || g.y < .3) continue;
      for (var i = 0; i < 2; i++) {
        if ((x - GiftGate.door[i]).abs() > .9 || g.load[i] >= 3.5) continue;
        g.load[i] += 1 / pilotHz;
        return .3;
      }
    }
    return 1;
  }

  void _guard(PreyUnit e) {
    if (!armed && e.y > 1.5) {
      armed = true;
      for (final side in const [-1.0, 1.0]) {
        prey.add(PreyUnit(_id++, Prey.pod, side, e.y, e.maxHp * .25));
      }
    }
    for (final q in prey) {
      if (q.kind != Prey.pod) continue;
      q.x = (e.x + q.lane * 1.9).clamp(.7, pilotWidth - .7);
      q.y = e.y + .4;
    }
    if (raging || e.hp > e.maxHp * rageAt) return;
    raging = true;
    _spark(SparkKind.roar, e.x, e.y);
  }

  void _lay(PreyUnit e) {
    for (final c in const [1.3, 3.5, 5.7]) {
      prey.add(PreyUnit(_id++, Prey.egg, c, 6.5, _health(Prey.egg)));
    }
  }

  void _hatch(PreyUnit e) {
    if (++e.age < 3.5 * pilotHz) return;
    e.hp = 0;
    for (var i = 0; i < 5; i++) {
      prey.add(PreyUnit(_id++, Prey.swarm, (e.x + (i - 2) * .4).clamp(.6, pilotWidth - .6), e.y + (i % 2) * .4, _health(Prey.swarm)));
    }
  }
}
```
