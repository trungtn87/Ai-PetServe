import 'config.dart';
import 'elements.dart';
import 'rng.dart';

enum ChallengeId {
  threeTowers,
  noMain,
  noRoots,
  noSkills,
  untouched,
  noBurst,
  steady,
  feared,
  queen60,
}

/// Chỉ lưu mục tiêu đã chốt. Lịch sử và danh sách tháp có thể đổi sau đó.
class Challenge {
  const Challenge(
    this.id, {
    this.main,
    this.element,
    this.boss = BossKind.queen,
  });

  final ChallengeId id;
  final String? main;
  final Element? element;

  /// Trùm phải hạ, chỉ dùng cho thử thách [ChallengeId.queen60].
  final BossKind boss;
  static const target = 30;
  static const seconds = 60;

  String get label => describe(false);
  String describe(bool mad) => switch (id) {
    ChallengeId.threeTowers => 'Chỉ mang 3 tháp',
    ChallengeId.noMain => 'Không mang ${towerLabel(main!)}',
    ChallengeId.noRoots => 'Không dùng Vá tường',
    ChallengeId.noSkills => 'Không dùng kỹ năng',
    ChallengeId.untouched => 'Không để quái chạm tường',
    ChallengeId.noBurst => 'Không dùng Bùng sức',
    ChallengeId.steady => 'Không bán hay dời tháp',
    ChallengeId.feared => 'Đánh vào điểm yếu · ${element!.label} ≥ $target%',
    ChallengeId.queen60 => 'Hạ ${boss.title(mad)} trong $seconds giây',
  };

  static String towerLabel(String name) =>
      TowerType.values.where((t) => t.name == name).firstOrNull?.label ??
      Fusion.values.byName(name).label;

  bool accepts(Set<TowerType> towers, Fusion? fusion) => switch (id) {
    ChallengeId.threeTowers => towers.length + (fusion == null ? 0 : 1) <= 3,
    ChallengeId.noMain =>
      !towers.any((t) => t.name == main) && fusion?.name != main,
    ChallengeId.feared =>
      towers.any((t) => t.damage > 0 && t.element == element) ||
          fusion?.base.element == element ||
          fusion?.other.element == element,
    _ => true,
  };

  Map<String, dynamic> toJson() => {
    'id': id.name,
    if (main != null) 'main': main,
    if (element != null) 'element': element!.name,
    if (boss != BossKind.queen) 'boss': boss.name,
  };

  factory Challenge.read(Map<String, dynamic> data) {
    final id = ChallengeId.values.byName(data['id'] as String);
    if (id == ChallengeId.noMain) {
      final key = data['main'] as String;
      towerLabel(key);
      return Challenge(id, main: key);
    }
    return Challenge(
      id,
      element: id == ChallengeId.feared
          ? Element.values.byName(data['element'] as String)
          : null,
      boss: BossKind.values.byName(data['boss'] as String? ?? 'queen'),
    );
  }

  static Challenge? draw(
    int level,
    RobotType primary,
    Set<TowerType> open,
    TowerLimit? limit,
    String? main,
    Set<Fusion> recipes, [
    BossKind boss = BossKind.queen,
    bool legacyFusion = false,
  ]) {
    if (chapterOf(level) < 4) return null;
    final weak = primary.affinity.$1;
    final allowed = open.where((t) => t != limit?.banned).toSet();

    // Chỉ dùng khi dựng lại chiến dịch đối chứng theo luật đến 12.
    final oldMain = legacyFusion
        ? Fusion.values.where((f) => f.name == main).firstOrNull
        : null;
    // Súng băng chỉ làm chậm. Kể cả Giòn lạnh tối đa cũng đóng góp
    // dưới 28% sát thương. Chất lỏng cần Bể axit hoặc tháp ghép gây sát thương.
    final feared = Challenge(ChallengeId.feared, element: weak);
    final canDamage =
        feared.accepts(allowed, null) ||
        recipes.any(
          (f) => f.allowed(limit, const []) && feared.accepts(const {}, f),
        );
    final group = limit?.group;
    final capacity = group == null
        ? allowed.length
        : allowed.where(group.members.contains).length +
              (allowed.any((t) => !group.members.contains(t)) ? 1 : 0);
    // Các biến thể hiện có chỉ cấm tháp (đã gộp vào limit), không cấm kỹ năng.
    final pool = [
      if (capacity > 3 && (limit?.cap(5) ?? 5) > 3)
        const Challenge(ChallengeId.threeTowers),
      if (main != null &&
          (oldMain?.allowed(limit, const []) ??
              allowed.any((t) => t.name == main)))
        Challenge(ChallengeId.noMain, main: main),
      const Challenge(ChallengeId.noRoots),
      const Challenge(ChallengeId.noSkills),
      const Challenge(ChallengeId.untouched),
      const Challenge(ChallengeId.noBurst),
      const Challenge(ChallengeId.steady),
      if (canDamage) feared,
      if (stageOf(level) == 5) Challenge(ChallengeId.queen60, boss: boss),
    ];
    return pool[SeededRng(level * 65537 + 31).nextInt(pool.length)];
  }
}
