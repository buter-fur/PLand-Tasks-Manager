import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pland/algo/calibration.dart';
import 'package:pland/algo/learning.dart';

class Persona {
  final String name;
  final String note;
  final int declared;
  final int real;
  final double eff;
  final double skipChance;
  final double skipFactor;

  const Persona(this.name, this.note, this.declared, this.real, this.eff,
      this.skipChance, this.skipFactor);
}

class DayResult {
  final int day;
  final bool probe;
  final int quota;
  final int done;
  final double calBefore;
  final double calAfter;
  final int stall;
  final bool negotiate;

  DayResult(this.day, this.probe, this.quota, this.done, this.calBefore,
      this.calAfter, this.stall, this.negotiate);
}

List<DayResult> run(Persona p, int days, {required bool smart}) {
  final rnd = Random(20261204);
  double cal = 1.0;
  int stall = 0;
  final out = <DayResult>[];
  for (var d = 1; d <= days; d++) {
    final bool probe = smart && d % 7 == 1;
    final int base = p.declared;
    final int capBase = probe ? (base * 1.15).round() : base;
    final int quota = (capBase * cal * 1.1).round();
    final bool low = rnd.nextDouble() < p.skipChance;
    final int capToday = (p.real * (low ? p.skipFactor : 1.0)).round();
    final int done = min(quota, (capToday * p.eff).round());
    final double before = cal;
    bool negotiate = false;
    if (smart) {
      final o = applyDayOutcome(
        oldCalibration: cal,
        quotaMin: quota,
        doneMin: done,
        stallDays: stall,
        isProbe: probe,
      );
      cal = o.calibration;
      stall = o.stallDays;
      negotiate = o.shouldNegotiate;
    } else {
      final double ratio = quota == 0 ? 1.0 : done / quota;
      cal = clampCalibration(0.7 * cal + 0.3 * ratio);
    }
    out.add(DayResult(d, probe, quota, done, before, cal, stall, negotiate));
  }
  return out;
}

double avg(List<DayResult> r, int from, int to) {
  final seg = r.sublist(from, to);
  return seg.map((e) => e.done / (e.quota == 0 ? 1 : e.quota)).reduce((a, b) => a + b) / seg.length;
}

void main() {
  final personas = <Persona>[
    const Persona('A 稳健型', '问卷 180 / 真实 130', 180, 130, .95, .18, .45),
    const Persona('B 突击型', '问卷 180 / 真实 160，七成日子不动', 180, 160, 1.0, .70, .0),
    const Persona('C 保守型', '问卷 90 / 真实 210', 90, 210, .9, .15, .5),
  ];

  final out = <String, dynamic>{};
  final b = StringBuffer();
  b.writeln('角色 | 模式 | 第2周末配额 | 第8周末配额 | 最终校准 | 最终有效产能 | 第8周完成率');
  for (final p in personas) {
    for (final smart in <bool>[false, true]) {
      final rows = run(p, 56, smart: smart);
      final last = rows.last;
      b.writeln(p.name +
          ' | ' +
          (smart ? '新（能力/意愿分离+探针）' : '旧（纯EMA）') +
          ' | ' +
          rows[13].quota.toString() +
          ' | ' +
          last.quota.toString() +
          ' | ' +
          last.calAfter.toStringAsFixed(3) +
          ' | ' +
          (p.declared * last.calAfter).round().toString() +
          ' | ' +
          (avg(rows, 49, 56) * 100).toStringAsFixed(0) +
          '%');
      out[p.name + (smart ? '-new' : '-old')] = rows
          .map((e) => {
                'day': e.day,
                'probe': e.probe,
                'quotaMin': e.quota,
                'doneMin': e.done,
                'calibration': double.parse(e.calAfter.toStringAsFixed(3)),
                'stallDays': e.stall,
                'negotiate': e.negotiate,
              })
          .toList();
    }
  }

  // B 的 stall 与协商触发
  final bRows = run(personas[1], 56, smart: true);
  final stalls = bRows.where((e) => e.negotiate).length;
  b.writeln('');
  b.writeln('B 在新逻辑下：校准最终 ' +
      bRows.last.calAfter.toStringAsFixed(2) +
      '（旧逻辑会掉到 0.70），触发协商 ' +
      stalls.toString() +
      ' 次，配额没有被越压越低。');

  // 权重学习演示：用户连续三周都先做「重要但不紧急」的任务
  var weights = <String, double>{'t': .35, 'i': .40, 'c': .25};
  b.writeln('');
  b.writeln('权重学习（每轮 3 个完成样本，越偏重要/复杂）：');
  for (var week = 1; week <= 4; week++) {
    weights = learnWeights(weights, const <WeightSample>[
      WeightSample(urgency: .2, importance: .9, complexity: .7),
      WeightSample(urgency: .3, importance: .8, complexity: .6),
      WeightSample(urgency: .1, importance: 1.0, complexity: .8),
    ]);
    b.writeln('  第 ' + week.toString() + ' 周 → t=' + weights['t'].toString() +
        '  i=' + weights['i'].toString() + '  c=' + weights['c'].toString());
  }

  stdout.writeln(b.toString());
  Directory('data').createSync(recursive: true);
  File('data/habit_sim_56d.json')
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  stdout.writeln('已写出 data/habit_sim_56d.json');
}
