import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

// Cố định nhãn báo cáo CI theo 1f39136. Các giá trị vẫn lấy từ từng trận.

extension TowerTypeReport on TowerType {
  String get botLabel => switch (this) {
    TowerType.gun => 'Súng máy',
    TowerType.cannon => 'Pháo',
    TowerType.ice => 'Băng',
    TowerType.antiAir => 'Phòng không',
    TowerType.beam => 'Tia',
    TowerType.coil => 'Cuộn sét',
    TowerType.mortar => 'Súng cối',
    TowerType.spore => 'Nấm độc',
    TowerType.vine => 'Dây leo',
    TowerType.swamp => 'Đầm lầy',
    TowerType.seer || TowerType.jar || TowerType.kennel => label,
  };
}

extension TowerGroupReport on TowerGroup {
  String get botLabel => switch (this) {
    TowerGroup.kinetic => 'Động năng',
    TowerGroup.explosive => 'Nổ',
    TowerGroup.energy => 'Năng lượng',
  };
}

extension RobotTypeReport on RobotType {
  String get botLabel => switch (this) {
    RobotType.engineer => 'Kỹ sư',
    RobotType.shielder => 'Tạo khiên',
    RobotType.digger => 'Đào ngầm',
    RobotType.soldier => 'Kiến lính',
    RobotType.runner => 'Gián chạy',
    RobotType.heavy => 'Bọ hung giáp',
    RobotType.swarm => 'Đàn muỗi',
    RobotType.flying => 'Ong vò vẽ',
    RobotType.breaker => 'Mối phá rào',
    RobotType.nest => 'Tổ trứng',
    RobotType.larva => 'Ấu trùng',
    RobotType.moth => 'Bướm đêm',
    RobotType.worm => 'Sâu khổng lồ',
  };
}

extension ApexReport on Apex {
  String get botLabel => switch (this) {
    Apex.rapid => 'Liên thanh',
    Apex.through => 'Nòng xuyên',
    Apex.heavy => 'Pháo nặng',
    Apex.doubleShot => 'Song pháo',
    Apex.linger => 'Băng lâu',
    Apex.shatter => 'Băng vỡ',
    Apex.homing => 'Tên lửa dò',
    Apex.net => 'Lưới chặn',
    Apex.flame => 'Cối cháy',
    Apex.focus => 'Hội tụ',
    Apex.sweep => 'Tia quét',
    Apex.storm => 'Bão sét',
    Apex.arc => 'Sét xích',
    Apex.range => 'Cối xa',
    Apex.cap => 'Mũ tím',
    Apex.colony => 'Tản nấm',
    Apex.bind => 'Rễ sâu',
    Apex.whip => 'Roi gai',
    Apex.marsh => 'Ao rộng',
    Apex.mire => 'Bùn lún',
    _ => label,
  };
}

extension TacticReport on Tactic {
  String get botLabel => switch (this) {
    Tactic.energy => 'Tiếp năng lượng',
    Tactic.barrier => 'Khiên khẩn cấp',
    Tactic.mend => 'Sửa nhanh',
    Tactic.focus => 'Hỏa lực tập trung',
    Tactic.power => 'Tăng công suất',
    Tactic.discharge => 'Xả tụ',
    Tactic.refresh => 'Tái kích hoạt',
    Tactic.scout => 'Trinh sát sâu',
  };
}

extension ComboReport on Combo {
  String get botLabel => switch (this) {
    Combo.blast => 'Băng + Pháo',
    Combo.ramp => 'Băng + Tia',
    Combo.burn => 'Pháo Cháy + Súng máy',
    Combo.ion => 'Cuộn sét + Tia Ion',
  };
}

extension LimitReport on TowerLimit {
  String get botLabel => banned != null
      ? 'Cấm ${banned!.botLabel}'
      : group != null
      ? 'Chỉ ${group!.botLabel} + 1 tháp tự chọn'
      : 'Chỉ mang 3 tháp';
}
