part of 'progress.dart';

class Mastery {
  // Phần nghìn sát thương, cùng đơn vị MatchStats.
  int level = 0;
  BigInt points = BigInt.zero;
  final selected = <int>[];
  int get pending => min(6, level) - selected.length;
  BigInt get threshold =>
      BigInt.from(2000000) *
      BigInt.from(130).pow(level) ~/
      BigInt.from(100).pow(level);
  void earn(int damage, bool bonus) {
    points += BigInt.from(damage) * BigInt.from(bonus ? 3 : 2) ~/ BigInt.two;
    while (points >= threshold) {
      points -= threshold;
      level++;
    }
  }

  List<int> offers(TowerType t) {
    if (pending <= 0) return [];
    final pool = [
      for (int i = 0; i < 6; i++)
        if (!selected.contains(i)) i,
    ];
    SeededRng(617 * t.index + selected.length).shuffle(pool);
    return pool.take(3).toList();
  }

  bool choose(TowerType t, int i) {
    if (!offers(t).contains(i)) return false;
    selected.add(i);
    return true;
  }

  Map<String, dynamic> toJson() => {
    'level': level,
    'points': points.toString(),
    'selected': selected,
  };
  Mastery();
  factory Mastery.read(TowerType t, dynamic data) {
    final m = Mastery()
      ..level = data['level'] as int
      ..points = BigInt.parse(data['points'] as String);
    if (m.level < 0 ||
        m.level > 10000 ||
        m.points.isNegative ||
        m.points >= m.threshold) {
      throw const FormatException('Sai thông thạo');
    }
    for (final i in (data['selected'] as List).cast<int>()) {
      if (!m.choose(t, i)) throw const FormatException('Sai đặc tính');
    }
    return m;
  }
}

extension Advancement on Progress {
  int get sockets => unlockedChapter < 12
      ? 0
      : unlockedChapter < 22
      ? 1
      : unlockedChapter < 32
      ? 2
      : 3;
  bool equip(TowerType t, Gem g) {
    if (!owns(t) || (mounted[t]?.length ?? 0) >= sockets || !gems.remove(g)) {
      return false;
    }
    (mounted[t] ??= []).add(g);
    return true;
  }

  bool detach(TowerType t, Gem g) {
    if (mounted[t]?.remove(g) != true) return false;
    gems.add(g);
    if (mounted[t]!.isEmpty) mounted.remove(t);
    return true;
  }

  bool combine(Gem g) {
    final same = gems.where(g.matches).take(3).toList();
    if (same.length != 3) return false;
    for (final item in same) {
      gems.remove(item);
    }
    gems.add(Gem(g.kind, g.rank + BigInt.one, g.prey));
    return true;
  }

  bool hasParents(Fusion f) =>
      unlockedChapter >= Fusion.chapter &&
      apex.containsKey(f.base) &&
      apex.containsKey(f.other);

  /// Ba lõi sẽ dùng cho lần ghép tới. Lấy loại đang dư nhiều trước, chừa lại
  /// lõi còn cần để mở máy chiến đấu. Rỗng khi chưa đủ.
  Map<BossKind, int> get coreBill {
    final left = {for (final k in BossKind.values) k: cores(k)};
    final bill = <BossKind, int>{};
    int spare(BossKind k) =>
        left[k]! -
        (Rig.values.any((r) => r.core == k && !hangar.owns(r)) ? 1 : 0);
    for (var i = 0; i < Fusion.cores; i++) {
      final ready = BossKind.values.where((k) => left[k]! > 0);
      if (ready.isEmpty) return const {};
      final pick = ready.reduce((a, b) => spare(b) > spare(a) ? b : a);
      left[pick] = left[pick]! - 1;
      bill[pick] = (bill[pick] ?? 0) + 1;
    }
    return bill;
  }

  bool canLearn(Fusion f) =>
      hasParents(f) &&
      !recipes.contains(f) &&
      parts >= Fusion.price &&
      coreBill.isNotEmpty;
  bool learn(Fusion f) {
    if (!canLearn(f)) return false;
    for (final e in coreBill.entries.toList()) {
      spentCores[e.key] = (spentCores[e.key] ?? 0) + e.value;
    }
    parts -= Fusion.price;
    recipes.add(f);
    return true;
  }

  Map<String, int> get totals {
    final sum = <String, int>{};
    for (final row in victories) {
      for (final e in row.entries) {
        sum[e.key] = (sum[e.key] ?? 0) + e.value;
      }
    }
    return sum;
  }

  void wonBattle(MatchStats stats, {required bool earn}) {
    final past = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final leaders = past.take(2).map((e) => e.key).toSet();
    final credits = {...stats.damage};
    for (final e in stats.fused.entries) {
      final f = Fusion.values.byName(e.key);
      for (final t in [f.base, f.other]) {
        credits[t] = (credits[t] ?? 0) + e.value ~/ 2;
      }
    }
    if (earn) {
      for (final e in credits.entries) {
        if (e.value > 0) {
          (mastery[e.key] ??= Mastery()).earn(
            e.value,
            victories.length == 5 && !leaders.contains(e.key.name),
          );
        }
      }
    }
    victories.add({
      for (final e in stats.damage.entries)
        if (e.value > 0) e.key.name: e.value,
      ...stats.fused,
    });
    if (victories.length > 5) victories.removeAt(0);
    if (victories.length < 5) return;
    final sum = totals;
    final total = sum.values.fold<int>(0, (a, b) => a + b);
    for (final key in {...sum.keys, ...resistance.keys}) {
      final high = total > 0 && (sum[key] ?? 0) * 5 >= total * 2;
      final next = ((resistance[key] ?? 0) + (high ? 1 : -1)).clamp(0, 3);
      if (next == 0) {
        resistance.remove(key);
      } else {
        resistance[key] = next;
      }
    }
  }

  Map<String, dynamic> get advancedSave => {
    if (gems.isNotEmpty) 'gems': gems,
    if (mounted.isNotEmpty)
      'mounted': {for (final e in mounted.entries) e.key.name: e.value},
    if (mastery.isNotEmpty)
      'mastery': {for (final e in mastery.entries) e.key.name: e.value},
    if (recipes.isNotEmpty) 'recipes': recipes.map((f) => f.name).toList(),
    if (victories.isNotEmpty) 'victories': victories,
    if (resistance.isNotEmpty) 'resistance': resistance,
  };
  void readAdvanced(Map<String, dynamic> data) {
    gems.addAll((data['gems'] as List? ?? []).map(Gem.read));
    for (final e in (data['mounted'] as Map? ?? {}).entries) {
      final t = TowerType.values.byName(e.key as String);
      final list = (e.value as List).map(Gem.read).toList();
      if (!owns(t) || list.length > sockets) {
        throw const FormatException('Sai ô ngọc');
      }
      mounted[t] = list;
    }
    for (final e in (data['mastery'] as Map? ?? {}).entries) {
      final t = TowerType.values.byName(e.key as String);
      mastery[t] = Mastery.read(t, e.value);
    }
    if (sockets == 0 && (gems.isNotEmpty || mastery.isNotEmpty)) {
      throw const FormatException('Chưa mở chương 12');
    }
    for (final id in (data['recipes'] as List? ?? []).cast<String>()) {
      final f = Fusion.values.byName(id);
      if (!hasParents(f) || !recipes.add(f)) {
        throw const FormatException('Sai công thức');
      }
    }
    final ids = {
      for (final t in TowerType.values) t.name,
      for (final f in recipes) f.name,
    };
    Map<String, int> checked(dynamic row, {bool ranks = false}) {
      final values = Map<String, int>.from(row as Map);
      if (!ids.containsAll(values.keys) ||
          values.values.any((v) => v < 0 || ranks && (v < 1 || v > 3))) {
        throw const FormatException('Sai lịch sử kháng');
      }
      return values;
    }

    for (final row in data['victories'] as List? ?? []) {
      victories.add(checked(row));
    }
    resistance.addAll(checked(data['resistance'] ?? {}, ranks: true));
    if (victories.length > 5) throw const FormatException('Quá 5 trận');
  }
}
