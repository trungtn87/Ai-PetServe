// ignore_for_file: avoid_print
// dart run tool/pilot_measure.dart [gun|ray|mortar|fire]
import 'dart:math';

import 'package:z_def/core/pilot.dart';

const seeds = 12;
const huntSeeds = 48;
String fmt(double n) => n.toStringAsFixed(2);

void play(PilotRun run, int skill, int seed) {
  final bot = PilotBot(run, skill, seed + 2);
  while (!run.over) {
    bot.think();
    run.step();
    if (run.totalSeconds > 500) {
      throw StateError('Ván không kết thúc, seed $seed');
    }
  }
}

void climb(Rig rig, int skill, {bool weak = false}) {
  int wins = 0, n = 0, parts = 0, legs = 0, longest = 0;
  double time = 0;
  for (final floor in [3, 4, 5, 6, 7, 8, 12, 15, 20]) {
    final level = max(1, 1 + ((floor - 1) * 1.7).round() - (weak ? 4 : 0));
    for (int seed = 1; seed <= seeds; seed++) {
      var run = PilotRun(floor: floor, level: level, seed: seed, rig: rig);
      play(run, skill, seed);
      n++;
      parts += Hangar.reward(
        floor: floor,
        kills: run.rewardKills,
        first: false,
        full: true,
      );
      if (run.won) {
        wins++;
        time += run.seconds;
      }
      if (skill != 1 || weak) continue;
      while (run.won) {
        if (run.leg > 15) throw StateError('Chuỗi quá dài, seed $seed');
        run = PilotRun.follow(
          MechChain.after(run, full: true),
          level: level,
          seed: seed + run.leg + 1,
        );
        play(run, 1, seed + run.leg);
      }
      legs += run.leg;
      longest = max(longest, run.leg);
    }
  }
  final label = weak
      ? 'thiếu 4 cấp'
      : const {-1: 'đứng yên', 0: 'tay mơ', 1: 'thường', 2: 'giỏi'}[skill];
  print(
    [
      rig.label,
      label,
      '$wins/$n (${fmt(100 * wins / n)}%)',
      if (wins > 0)
        '${fmt(time / wins)} s, trùm ${fmt(time / wins - bossSecond)} s',
      '${fmt(parts / n)} linh kiện',
      if (skill == 1 && !weak)
        'chuỗi ${fmt(legs / n)} chặng thắng, dài nhất $longest',
    ].join(' · '),
  );
}

void main(List<String> args) {
  final rigs = args.isEmpty ? Rig.values : args.map(Rig.values.byName).toList();
  for (final rig in rigs) {
    for (final skill in [1, 2, 0, -1]) {
      climb(rig, skill);
    }
    climb(rig, 1, weak: true);
  }
  for (int rank = 1; rank <= 10; rank++) {
    final wins = <int>[];
    for (final rig in rigs) {
      int count = 0;
      for (int seed = 1; seed <= huntSeeds; seed++) {
        final run = PilotRun.hunt(
          rank: rank,
          level: Hangar.recommended(rank),
          seed: seed,
          rig: rig,
        );
        play(run, rank == 10 ? 2 : 1, seed);
        if (run.won) count++;
      }
      wins.add(count);
    }
    print(
      'Bậc $rank · $wins · ${fmt(100 * wins.reduce((a, b) => a + b) / (rigs.length * huntSeeds))}%',
    );
  }
}
