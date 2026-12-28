import 'dart:math';

import 'config.dart' show RobotType;

/// Trùm của từng khu, dùng chung cho chiến dịch, Sinh tồn và Lái máy.
enum BossKind {
  queen('Nữ chúa', 'Phá hai túi trứng trước'),
  eye('Mắt chúa', 'Đánh mạnh nhất lúc nó mở mắt'),
  giant('Khổng lồ độc', 'Vỡ bình độc là nổ lan cả bầy'),
  hound('Chó ba đầu', 'Hạ hai đầu bên để tắt lửa và hở đầu giữa');

  const BossKind(this.label, this.tip);
  final String label, tip;

  bool isMad(int chapter) =>
      this == queen && chapter >= 12 && zone(chapter) == 0;
  String title(bool mad) => mad ? 'Cỗ máy điên' : label;
  String advice(bool mad) => mad ? 'Phá hai cụm máy ở hai bên trước' : tip;
  int blockPercent(bool mad) => this == queen && !mad ? 20 : 23;
  String attack(bool mad) => mad
      ? 'Húc tường'
      : switch (this) {
          queen => 'Đẻ rộ',
          eye => 'Tia khóa tháp',
          giant => 'Mưa độc',
          hound => 'Biển lửa',
        };

  /// Luật của trùm, viết đủ trong phần đọc kỹ ở màn trinh sát.
  String get guide => switch (this) {
    queen => 'Dùng Tập trung phá hai túi trứng. Nữ chúa có màng nhầy khi còn 70% máu và lộ bụng dưới 35%.',
    eye => 'Mắt chúa mở mắt 5 giây rồi nhắm 3 giây. Lúc mở nhận gấp rưỡi sát thương, lúc nhắm chỉ nhận một phần tư. Còn 70% máu thì sáu mắt con rụng ra.',
    giant => 'Khổng lồ độc đeo hai bình độc ở cột 3 và 5. Bình vỡ là nổ mất 60% máu quái đứng gần. Cứ 6 giây nó ném vũng độc khóa một tháp trong 4 giây, từ hồi 2 khóa hai tháp.',
    hound => 'Chó ba đầu phun lửa vào tường mỗi 6 giây, từ hồi 2 mỗi 5 giây, mỗi đầu một luồng. Còn đầu bên thì đầu giữa chỉ nhận nửa sát thương, nên hạ hai đầu bên trước.',
  };

  /// Cách né trong Lái máy.
  String get dodge => switch (this) {
    queen => 'Né những viên đạn tím',
    eye => 'Tia quét tới thì chạy sang nửa bàn bên kia',
    giant => 'Đứng vào khe giữa hai vệt đỏ',
    hound => 'Ba luồng lửa rơi lần lượt, né từng luồng',
  };

  /// Gặp ở đâu.
  String get home => switch (this) {
    queen => 'Nhà máy · Hang nữ chúa',
    eye => 'Kho lạnh',
    giant => 'Khu nhiễm độc',
    hound => 'Lò luyện',
  };

  /// Máu ở chiến dịch so với Chương 1–3 và Sinh tồn, phần trăm. Phần cộng
  /// thêm vào dần từ Chương 4 tới Chương 8 theo sức đội. Mỗi mười chương từ
  /// Chương 12 trùm có thêm chiêu và quái mạnh lên nên phần đó lại giảm dần, để
  /// đội mạnh không kẹt ở chương xa.
  int campaignHp(int chapter) {
    if (chapter < 4) return 100;
    final near = min(100, 40 + 15 * (chapter - 4));
    final far = chapter < 12 ? 0 : min(5, 1 + (chapter - 12) ~/ 10);
    final extra = switch (this) {
      queen => 80 - 15 * far,
      eye => 50 - 5 * far,
      giant => 60 - 8 * far,
      hound => 80 - 10 * far,
    };
    return 100 + extra * near ~/ 100;
  }

  /// Chia [hp] cho thân và mỗi bộ phận bên hông.
  ({int body, int side}) parts(int hp) => switch (this) {
    queen => (body: hp, side: hp ~/ 8),
    eye => (body: hp, side: 0),
    giant => (body: hp * 6 ~/ 5, side: hp ~/ 7),
    hound => (body: hp * 54 ~/ 100, side: hp * 24 ~/ 100),
  };

  /// Trùm gọi loài nào ở Sinh tồn và chiến dịch. Nữ chúa đổi loài theo chặng.
  RobotType brood({required bool air}) => switch (this) {
    eye when air => RobotType.flying,
    hound => RobotType.runner,
    _ => RobotType.soldier,
  };

  /// Khu của chương, đếm từ 0: Nhà máy, Kho lạnh, Khu nhiễm độc, Lò luyện,
  /// Hang nữ chúa. Từ Chương 12 quay vòng.
  static int zone(int chapter) => switch (chapter) {
    < 4 => 0,
    < 6 => 1,
    < 8 => 2,
    < 11 => 3,
    11 => 4,
    _ => (chapter - 12) % 5,
  };
  static BossKind of(int chapter) => at(zone(chapter));
  static BossKind at(int zone) =>
      const [queen, eye, giant, hound, queen][zone % 5];
}
