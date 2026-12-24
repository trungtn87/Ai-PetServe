/// Trùm của từng khu. Chiến dịch chỉ có Nữ chúa; Sinh tồn và Lái máy đổi trùm
/// theo khu, đi vòng qua năm khu.
enum BossKind {
  queen('Nữ chúa', 'Phá hai túi trứng trước'),
  eye('Mắt chúa', 'Đánh mạnh nhất lúc nó mở mắt'),
  giant('Khổng lồ độc', 'Vỡ bình độc là nổ lan cả bầy'),
  hound('Chó ba đầu', 'Hạ hai đầu bên để tắt lửa và hở đầu giữa');

  const BossKind(this.label, this.tip);
  final String label, tip;

  /// Cách né trong Lái máy.
  String get dodge => switch (this) {
    queen => 'Né những viên đạn tím',
    eye => 'Tia quét tới thì chạy sang nửa bàn bên kia',
    giant => 'Đứng vào khe giữa hai vệt đỏ',
    hound => 'Ba luồng lửa rơi lần lượt, né từng luồng',
  };

  /// Gặp ở đâu.
  String get home => switch (this) {
    queen => 'Bài 5 mỗi chương · Nhà máy · Hang nữ chúa',
    eye => 'Kho lạnh trong Sinh tồn và Lái máy',
    giant => 'Khu nhiễm độc trong Sinh tồn và Lái máy',
    hound => 'Lò luyện trong Sinh tồn và Lái máy',
  };

  /// Khu đếm từ 0: Nhà máy, Kho lạnh, Khu nhiễm độc, Lò luyện, Hang nữ chúa.
  static BossKind at(int zone) =>
      const [queen, eye, giant, hound, queen][zone % 5];
}
