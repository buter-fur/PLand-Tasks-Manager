import 'package:flutter/material.dart';

import '../theme.dart';

import '../../algo/planner.dart';
import '../../core/clock.dart';
import '../../data/models/batch.dart';
import '../../data/models/task.dart';
import 'day_badge.dart';

class TaskCard extends StatelessWidget {
  final PlanCard card;
  final Task task;
  final List<Batch> batches;
  final Map<String, String> stageNames;
  final DateTime Function() clock;
  final VoidCallback onOpen;
  final ValueChanged<Batch> onToggleBatch;

  TaskCard({
    super.key,
    required this.card,
    required this.task,
    required this.batches,
    required this.stageNames,
    required this.clock,
    required this.onOpen,
    required this.onToggleBatch,
  });

  @override
  Widget build(BuildContext context) {
    final now = clock();
    final names = <String>[];
    for (final batch in batches) {
      final name = stageNames[batch.stageId];
      if (name != null && name.isNotEmpty && !names.contains(name)) {
        names.add(name);
      }
    }

    final batchCount = batches.isEmpty ? card.batchCount : batches.length;
    final duration = batchCount > 1
        ? '今日合计 ${card.minutes} 分钟 · $batchCount 批'
        : '今日 ${card.minutes} 分钟';
    final stageText = names.isEmpty ? '' : ' · ${names.join(' / ')}';
    final progress = (card.score.progress * 100).round();

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Pc.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Pc.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Pc.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  DayBadge(
                    dueAt: card.dueAt,
                    now: businessDay(now),
                    overdue: task.status == TaskStatus.overdue ||
                        isOverdueAt04(card.dueAt, now),
                  ),
                ],
              ),
              SizedBox(height: 9),
              Text(
                '$duration$stageText',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Pc.brand,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              SizedBox(height: 5),
              Text(
                '进度 $progress% · 重要 ${task.importance}/5 · 复杂 ${task.complexity}/5',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Pc.muted,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              if (batches.isNotEmpty) ...[
                SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: Pc.bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent,
                      splashColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      dense: true,
                      tilePadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      childrenPadding:
                          EdgeInsets.fromLTRB(4, 0, 4, 8),
                      shape: Border(),
                      collapsedShape: Border(),
                      iconColor: Pc.muted,
                      collapsedIconColor: Pc.muted,
                      textColor: Pc.ink,
                      collapsedTextColor: Pc.ink,
                      title: Text(
                        '今天这几批 · ' +
                            batches.length.toString() +
                            ' 批 · ' +
                            card.minutes.toString() +
                            ' 分钟',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Pc.ink,
                        ),
                      ),
                      children: <Widget>[
                        for (var index = 0; index < batches.length; index++)
                          _batchRow(batches[index], index),
                      ],
                    ),
                  ),
                ),
              ],
              SizedBox(height: 13),
              Row(
                children: [
                  Icon(
                    Icons.north_east_rounded,
                    size: 16,
                    color: Pc.muted,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      card.explanation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Pc.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                dense: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.only(bottom: 8),
                shape: Border(),
                collapsedShape: Border(),
                iconColor: Pc.brand,
                collapsedIconColor: Pc.brand,
                textColor: Pc.brand,
                collapsedTextColor: Pc.brand,
                title: Text(
                  '为什么排这儿',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: RichText(
                      text: TextSpan(
                        style: TextStyle(
                          color: Pc.muted,
                          fontSize: 13.5,
                          height: 1.7,
                        ),
                        children: _reasonSpans(now),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 用一句话说清为什么排在这儿：剩几天、要多久、多重要/多复杂、今天做多少。
  List<InlineSpan> _reasonSpans(DateTime now) {
    TextStyle strong = TextStyle(
      color: Pc.ink,
      fontWeight: FontWeight.w700,
      fontSize: 13.5,
    );
    final int days =
        ((card.dueAt - now.millisecondsSinceEpoch) / 86400000).ceil();
    final String hours = (task.estMin / 60) % 1 == 0
        ? (task.estMin ~/ 60).toString()
        : (task.estMin / 60).toStringAsFixed(1);
    final List<InlineSpan> spans = <InlineSpan>[];
    if (card.dueToday) {
      spans.add(TextSpan(text: '今天到期，'));
    } else if (days <= 0) {
      spans.add(TextSpan(text: '已经到期，'));
    } else {
      spans.add(TextSpan(text: '还剩 '));
      spans.add(TextSpan(text: days.toString(), style: strong));
      spans.add(TextSpan(text: ' 天，'));
    }
    spans.add(TextSpan(text: '总共要做 '));
    spans.add(TextSpan(text: hours, style: strong));
    spans.add(TextSpan(text: ' 小时，重要度 '));
    spans.add(TextSpan(text: task.importance.toString(), style: strong));
    spans.add(TextSpan(text: '、复杂度 '));
    spans.add(TextSpan(text: task.complexity.toString(), style: strong));
    spans.add(TextSpan(text: '，今天先排 '));
    spans.add(TextSpan(text: card.minutes.toString(), style: strong));
    spans.add(TextSpan(text: ' 分钟。'));
    return spans;
  }

  Widget _batchRow(Batch batch, int index) {
    final isDone = batch.status == BatchStatus.done;
    final disabled = batch.status == BatchStatus.frozen ||
        task.status == TaskStatus.degraded;
    final stageName = stageNames[batch.stageId];
    final stageText =
        stageName == null || stageName.isEmpty ? '' : ' · $stageName';

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Tooltip(
            message: disabled
                ? '当前批次暂不能完成'
                : isDone
                    ? '撤销完成并清空本批勾选'
                    : '全勾并完成这一批',
            child: Checkbox(
              value: isDone,
              onChanged: disabled ? null : (_) => onToggleBatch(batch),
              activeColor: Pc.brand,
              checkColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '批次 ${index + 1} · ${batch.estMin} 分钟$stageText',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDone
                            ? Pc.muted
                            : Pc.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '${_batchStatus(batch)} · 查看勾选项',
                      style: TextStyle(
                        color: Pc.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: Pc.muted,
          ),
        ],
      ),
    );
  }

  String _batchStatus(Batch batch) {
    if (task.status == TaskStatus.degraded) return '需要协商';
    switch (batch.status) {
      case BatchStatus.done:
        return '已完成';
      case BatchStatus.frozen:
        return '已冻结';
      case BatchStatus.deferred:
        return '已顺延';
      case BatchStatus.skipped:
        return '已跳过';
      default:
        return '待完成';
    }
  }
}
