// ignore_for_file: avoid_print
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/game.dart';

import '../test/helpers.dart';
import 'area_balance.dart';

({List<int> plans, int tick, int kills, int wall, int parts}) campaignSample(
  int stage,
) {
  final p = sampleTeam(stage)..chapter = 3;
  p.prepare(loadTemplates(paths: true), loadChapter().last);
  const level = 11;
  final d = Deputy(p, p.battle(level)!.campaign(level), level);
  final plans = d.plans.map(d.rehearse).toList();
  final plan = d.plans[plans.indexOf(plans.reduce((a, b) => a > b ? a : b))];
  final g = d.open(plan), c = Deputy.command(g, plan)..think();
  g.start();
  while (!g.over) {
    c.think();
    g.step();
    if (g.phase == Phase.choice) c.think();
  }
  final pay = p.finish(
    level: level,
    earnedStars: g.phase == Phase.won ? 2 : 0,
    killsReward: g.partsFromKills,
    waves: g.durations.length,
  );
  return (
    plans: plans,
    tick: g.tick,
    kills: g.killed,
    wall: g.wall,
    parts: pay.parts,
  );
}

void main() {
  for (var stage = 1; stage <= 3; stage++) {
    final g = campaignSample(stage);
    print(
      'stage=$stage deputy=${g.plans} tick=${g.tick} kills=${g.kills} wall=${g.wall} parts=${g.parts} rate=${g.parts * hz * 120 / g.tick}',
    );
  }
}
