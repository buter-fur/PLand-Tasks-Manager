/// 节奏问卷的题目模型。
/// 位置固定为 7 个槽：开始习惯 / 单批长度 / 掉队反应 / 反向核验 / 日产能 / 权重倾向 / 介入强度。
/// 槽位决定参数映射，题目文案可由模型按用户过往任务重新生成，但选项数量必须与槽位一致。
class PcQuestion {
  const PcQuestion(this.title, this.subtitle, this.options);

  final String title;
  final String subtitle;
  final List<PcOption> options;
}

class PcOption {
  const PcOption(this.title, [this.detail]);

  final String title;
  final String? detail;
}

/// 各槽位的固定选项数量，用于校验模型输出。
const List<int> kPcSlotOptionCounts = <int>[3, 4, 4, 3, 5, 3, 3];

const List<PcQuestion> defaultQuestions = <PcQuestion>[
  PcQuestion(
    '一篇论文布置后，你通常什么时候开始？',
    '这会影响任务的提前量与默认安排模式。',
    <PcOption>[
      PcOption('布置当天就先做一点', '尽早建立进度，再持续推进'),
      PcOption('分摊到截止前的几天', '按剩余时间比较均匀地完成'),
      PcOption('临近截止再集中完成', '把主要工作放到最后一段完整时间'),
    ],
  ),
  PcQuestion(
    '状态普通的一天，你更能接受哪种学习批次？',
    '一次坐 2 小时，还是约 30 分钟就切换？这决定单批上限。',
    <PcOption>[
      PcOption('约 2 小时', '喜欢一次推进一大段'),
      PcOption('约 45–60 分钟', '完整但不至于太疲劳'),
      PcOption('约 30 分钟', '半小时左右需要换一换'),
      PcOption('约 15–25 分钟', '小段任务最容易开始'),
    ],
  ),
  PcQuestion(
    '如果某一天完全没写，你希望第二天怎么处理？',
    '这用于调整掉队后的缓冲与恢复方式。',
    <PcOption>[
      PcOption('把余量拆小，摊到后续几天', '尽量保持原范围，平滑补上'),
      PcOption('提醒我砍掉不重要的部分', '先保住重点，不硬塞所有欠量'),
      PcOption('只留一个最小步骤', '先恢复节奏，再逐渐增加'),
      PcOption('留到完整时间段集中补上', '减少切换，用一次冲刺追回'),
    ],
  ),
  PcQuestion(
    '如果下周有一场重要考试，你会怎么准备？',
    '换一种情境反向核验你的开始时间，不作人格判断。',
    <PcOption>[
      PcOption('至少提前一周开始复习'),
      PcOption('按剩余几天均匀安排'),
      PcOption('考前一晚通宵突击'),
    ],
  ),
  PcQuestion(
    '在不影响休息的情况下，你每天能稳定投入多少时间？',
    '请按长期可持续的时间估计，这会作为日产能。',
    <PcOption>[
      PcOption('约 1 小时'),
      PcOption('约 2 小时'),
      PcOption('约 3 小时'),
      PcOption('约 4 小时'),
      PcOption('约 6 小时'),
    ],
  ),
  PcQuestion(
    '三天后要交的重要作业，和明早必须寄出的普通快递，你先安排哪个？',
    '这用于权衡截止紧迫度与事情重要度。',
    <PcOption>[
      PcOption('先做作业', '事情本身更重要，快递再找短空档处理'),
      PcOption('先处理快递', '明早就是硬截止，先解除最近的时间压力'),
      PcOption('各留一段时间', '截止与重要度都照顾，不做极端取舍'),
    ],
  ),
  PcQuestion(
    '计划乱了以后，你希望 PLand 介入到什么程度？',
    '这会影响预留缓冲；实际变更仍由你确认。',
    <PcOption>[
      PcOption('只告诉我哪里乱了', '给我事实，我自己决定怎么改'),
      PcOption('给我几个处理选项', '让我选择砍范围、降标准或延期'),
      PcOption('先给一版可执行的新安排', '优先恢复秩序，再由我确认'),
    ],
  ),
];
