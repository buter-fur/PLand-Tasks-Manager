# PLand

**只说今天做多少，不说几点做。**
*Tell me how much to do today — not when.*

PLand 是给在校大学生用的任务规划器。它不排日程、不接课程表、不要求填工时，只回答一个问题：**今天做多少就够了**。当人掉队时，它先降级目标，而不是继续加压。

Android · macOS · Windows 三端同源（Flutter），数据全部存在本机。

![今日页](docs/screenshots/home.png)

---

## 为什么不是日历

用户的原始吐槽：

> 日历，它不能帮我找到我最应该做的，往往到了 ddl 发现做不完。

日历记的是**时间占用**，待办清单记的是**事情**，两者都不回答：还剩几天、总共还剩多少活、今天该动多少。于是人不是在推进最重要的事，而是在救最近的那把火；「写论文」这样一坨的长任务，永远开始不了。

PLand 换了个目标函数：把「几点做」换成「今天做多少、做不完怎么办」。

## 它怎么工作

**1. 给配额，不给时间表。** 每天最多 5 张卡，一张卡写着「近代史论文 · 72 分钟 · 2 批」，展开能看到这一批具体做什么。勾掉批次就是进度，不用记工时。

**2. 先拆阶段，再切批次。** 长任务按阶段拆开，再切成 25–120 分钟的批次——批次是唯一可执行单位，也是卡片上的那一行。

**3. 掉队先降级。** 没勾的批次第二天均摊回去，总量不加；连续两次没动才协商：砍范围 / 降标准 / 延后 / 放弃，四个选项都写清后果。这一条决定了它和大多数待办工具不同。

**4. 排序说得清。** 优先分由「剩余工作量 ÷ 有效天数」再叠重要度、复杂度得出，界面上不出现公式，每张卡一句话说明为什么排在这儿。

**5. 参数自己长。** 日产能先由七道情境题估一个值，之后按实际完成情况校准在 0.7–1.3 倍之间；连续三天没开始，判成意愿问题而不是能力问题，不降能力值，直接谈降级；周一多给 15%，试探上限。

## 功能

- 七题情境引导，每题只对应一个规划参数，不产人格标签，可跳过
- 五种规划模式：DDL 型 / 均匀分配 / 一鼓作气 / 零敲碎打 / 先冲后拖
- 任务与阶段拆解、批次勾选、日终结算
- 掉队均摊 + 降级协商
- AI 导入：粘贴、截图、PDF、DOCX；长文档分段识别，截止时间与阶段时间自动补齐
- 小组分工快照（.pland 包，无需服务器）
- 备份导出 / 恢复，深浅色跟随系统

## 下载

在 [Releases](https://github.com/buter-fur/PLand-Tasks-Manager/releases) 取最新版本：

| 平台 | 文件 | 说明 |
|---|---|---|
| macOS | `PLand-macOS.zip` | 解压得到 `pland.app`，双击运行 |
| Windows | `PLand-Windows-x64.zip` | 解压后双击 `pland.exe`（exe 必须和 dll、data 目录放在一起） |
| Android | `PLand-Android.apk` | 传到手机安装 |

三个包都没有做代码签名，首次打开会被系统拦：

- **macOS**：系统设置 → 隐私与安全性 → 「仍要打开」；或 `xattr -dr com.apple.quarantine /Applications/pland.app`
- **Windows**：SmartScreen → 「更多信息 → 仍要运行」
- **Android**：允许「来自此来源的应用」

## 自己构建

需要 Flutter 3.50.1（Dart 3）。

```bash
flutter pub get
flutter test                    # 62 个单元测试
flutter run -d macos            # 或 windows / chrome / 真机
```

打包：

```bash
flutter build macos --release   # build/macos/Build/Products/Release/pland.app
flutter build windows --release # 需在 Windows 上
flutter build apk --release     # build/app/outputs/flutter-apk/app-release.apk
```

三个平台都由 GitHub Actions 构建，见 [`.github/workflows/build.yml`](.github/workflows/build.yml)。

## 项目结构

```text
lib/
  core/        # 时钟与日界（本地 04:00）
  data/        # 模型、仓储、SQLite 建表与迁移
  algo/        # 优先分、配额、拆解、结算、校准（纯函数 + 单测）
  ai/          # 模型调用、提示词、JSON 校验、文档提取、分段识别
  ui/          # 页面与组件（主题、断点、滑块、卡片）
  state/       # provider 状态
test/          # 62 个单元测试
tool/          # 行为模拟脚本（56 天画像回放）
```

## 技术栈

| 层 | 选择 |
|---|---|
| 框架 | Flutter 3.50.1（单代码库 → Android / macOS / Windows） |
| 状态 | provider + ChangeNotifier |
| 存储 | SQLite（sqlite3 + sqlite3_flutter_libs），手写 SQL，无代码生成 |
| 网络 | http，仅用于 AI 导入 |
| 密钥 | flutter_secure_storage，失败时退回仅本人可读的本地文件 |

算法全部是纯函数，改动前会用 56 天的模拟行为数据回放三种典型画像，确认不会把突击型用户误判成拖延型。

## 数据与隐私

- 全部数据存在本机 SQLite，不需要账号，不上传服务器
- 只有点「AI 读取」时才会把作业文本发给你自己配置的接口
- API Key 存系统钥匙串，读不到时落本机文件（0600）

## 已知限制

- 三个安装包都没有签名/公证，首次运行需要手动放行
- Android 包名仍是 `com.example.pland`，上架前要改
- 没有云同步与实时协作，小组场景靠 .pland 快照包
- PDF 只抽文本，扫描件需要截图或粘贴

## 许可

代码仅供学习交流，未声明开源许可；如需引用或二次分发，请先联系作者。
