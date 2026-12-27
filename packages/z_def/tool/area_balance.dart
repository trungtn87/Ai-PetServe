// ignore_for_file: avoid_print
import 'package:z_def/core/area_bot.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/rng.dart';

Progress _at(int stage) {
  final p = Progress();
  final chapters = const [0, 3, 10, 45][stage];
  for (var i = 1; i <= chapters * 5; i++) {
    p.stars[i] = 2;
  }
  for (final t in TowerType.values) {
    if (towerUnlock[t]! > chapters * 5) continue;
    p.towers[t] = const [1, 4, 7, 10][stage];
    p.ammo[t] = const [1, 2, 3, 5][stage];
  }
  if (stage == 0) return p;
  for (final x in [Passive.wall, Passive.generator, Passive.battery]) {
    p.passives[x] = const [0, 1, 3, 5][stage];
  }
  for (final s in Skill.values) {
    p.skills[s] = const [1, 2, 3, 5][stage];
  }
  for (final m in Module.values) {
    if (p.owns(m.owner)) p.modules[m.name] = stage;
  }
  if (stage < 3) return p;
  p.passives[Passive.turret] = 2;
  for (final t in p.opened) {
    p.apex[t] = Apex.of(t).first;
    p.refined[t] = 20;
  }
  p.recipes.addAll(Fusion.values.where(p.hasParents));
  return p;
}

// Đảo ô ngay trước khi đánh rồi trả về đúng ô trước khi tính nước kế.
// Như vậy loại súng, module, nâng và ghép trùng với ván tính kỹ.
int scatteredScore(AreaBot bot, int seed) {
  final run = AreaRun(bot.area), shuffle = SeededRng(seed);
  while (!run.done) {
    bot.plan(run, AreaStyle.careful, SeededRng(1));
    final seats = [...bot.area.seats];
    shuffle.shuffle(seats);
    final moves = <(int, int)>[];
    for (final (i, t) in run.board.towers.indexed) {
      moves.add((t.slot, seats[i]));
      run.move(t.slot, seats[i], swap: true);
    }
    run.begin();
    while (!run.done && !run.arranging) {
      run.step();
    }
    if (run.done) break;
    for (final (a, b) in moves.reversed) {
      run.move(b, a, swap: true);
    }
    final order = bot.area.seats;
    run.board.towers.sort(
      (a, b) => order.indexOf(a.slot).compareTo(order.indexOf(b.slot)),
    );
  }
  return run.score.total;
}

// Đội chưa thể rút đủ bốn điều kiện. Kiểm cả đường tính mốc, bốc lại
// và nút Đánh với các mức mở súng đầu tiên.
void starters(int n) {
  for (final size in [3, 4, 5]) {
    final p = Progress();
    for (var w = 1; w <= (size == 3 ? 1 : size - 1); w++) {
      p.stars[w] = 2;
    }
    p.towers.addAll({TowerType.gun: 3, TowerType.cannon: 2, TowerType.ice: 3});
    final snapshot = p.encode(includeLevels: false);
    var entered = 0, cleared = 0, short = 0, retries = 0;
    for (var i = 0; i < n; i++) {
      final marks = rateArea(10000 + i, snapshot);
      if (marks.attempts > 1) retries++;
      if (marks.cleared < 8) {
        if (marks.attempts != 8) throw StateError('Chưa bốc đủ số lần');
        short++;
      }
      final a = Area(marks.seed, p), run = AreaRun(a);
      AreaBot(a).plan(run, AreaStyle.careful, SeededRng(1));
      if (a.kinds.length != size || !run.begin()) {
        throw StateError('Không vào được khu');
      }
      entered++;
      while (!run.done && !run.arranging) {
        run.step();
      }
      if (run.wave == 2) cleared++;
    }
    print(
      'weapons=$size n=$n entered=$entered firstWave=$cleared reroll=$retries short=$short',
    );
  }
}

void main(List<String> args) {
  final n = int.parse(args[1]);
  if (args.first == 'starters') return starters(n);
  final stage = int.parse(args.first);
  final region = args.length > 2 ? int.parse(args[2]) : 1;
  final boss = args.contains('boss');
  int bosses = 0, slow = 0, expired = 0, waves = 0, ticks = 0;
  final p = _at(stage);
  final snapshot = p.encode(includeLevels: false);
  int random = 0,
      careful = 0,
      slip = 0,
      three = 0,
      rerolls = 0,
      short = 0,
      score = 0,
      noFusion = 0,
      scattered = 0;
  final times = <int>[];
  final clock = Stopwatch()..start();
  for (var i = 0; i < n; i++) {
    final marks = rateArea(10000 + i, snapshot, region: region, boss: boss);
    if (marks.attempts > 1) rerolls++;
    if (marks.cleared < 8) {
      if (marks.attempts != 8) throw StateError("Thiếu lượt");
      short++;
    }
    final bot = AreaBot(
      Area.fromSnapshot(
        marks.seed,
        Progress.decode(snapshot),
        region: region,
        boss: boss,
      ),
    );
    bool pass(AreaRun r) => r.score.total >= marks.pass;
    final good = bot.play(AreaStyle.careful, 1);
    if (pass(good)) careful++;
    final randomRun = bot.play(AreaStyle.random, 3000 + i);
    if (pass(randomRun)) random++;
    final attempts = [
      for (var j = 0; j < 3; j++) bot.play(AreaStyle.slip, 5000 + i * 3 + j),
    ];
    if (pass(attempts.first)) slip++;
    if (attempts.any(pass)) three++;
    score += good.score.total;
    noFusion += bot.play(AreaStyle.careful, 1, fusion: false).score.total;
    scattered += scatteredScore(bot, 7000 + i);
    times.add(good.ticks);
    bosses += bot.bossTurns;
    slow += bot.slow;
    expired += bot.expired;
    waves += good.wave - 1;
    ticks += good.ticks;
    if (region != 1 || boss || args.contains("details")) {
      print(
        'v=$region boss=$boss turns=$bosses slow=$slow expired=$expired waves=$waves ticks=$ticks pass=${marks.pass} silver=${marks.silver} random=${randomRun.score.total} careful=${good.score.total} three=${attempts.map((r) => r.score.total).reduce((a, b) => a > b ? a : b)}',
      );
    }
    if ((i + 1) % 10 == 0 || i + 1 == n) {
      times.sort();
      print(
        'stage=$stage n=${i + 1} random=$random careful=$careful slip=$slip three=$three reroll=$rerolls short=$short score=$score noFusion=${noFusion / score} scattered=${scattered / score} median=${(times[i ~/ 2] + times[(i + 1) ~/ 2]) / hz / 240} seconds=${clock.elapsed.inSeconds}',
      );
    }
  }
}
