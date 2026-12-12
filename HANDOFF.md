# 琉璃账本（LumiLedger）工程交接文档

## v1.2.1 接手指南

更新于 2026-12-12。客户端版本为 `1.2.1+4`，基于 `1.2.0+3`。代码见 [PR #1](https://github.com/huangxinrui156/just-a-bill1123/pull/1)，测试对应提交 [6e0d417](https://github.com/huangxinrui156/just-a-bill1123/commit/6e0d417b37b989a2799e90e3ca7b96467d579d6f)。

**下一步在测试手机验证 Android 覆盖升级。** 本地已生成包含扁平图标与手势改动的候选包 `release/LumiLedger-v1.2.1-icons.apk`，尚未发布。本次没有修改 Workers、D1 表结构或本地 SQLite 表结构，升级客户端无需重新部署后端。实际发布状态见 [Releases](https://github.com/huangxinrui156/just-a-bill1123/releases)。

### 代码改动与维护要点

| 场景 | 实现位置 | 后续修改时要保留的行为 |
| --- | --- | --- |
| 余额校准 | [账本仓库](lib/data/repositories/ledger_repository.dart)、[演示数据](lib/data/demo_seeder.dart) | 校准时记录演示交易的净影响。清理和首次上传共用 `adjustmentFor`，只撤销校准之后的演示变动，保留真实收支。 |
| 同步时继续记账 | [云同步服务](lib/data/sync/cloud_sync_service.dart) | 在同一事务读取队列和首次上传快照。合并响应时保护待提交交易的新旧关联账户和转账双方。队列未清空时暂缓推进拉取游标，下一轮重新取回跳过的数据。 |
| 自动重试与冲突 | [账本状态](lib/state/ledger_provider.dart) | 自动同步期间写入会安排下一轮同步。离线或服务端临时失败时，重试间隔从 5 秒翻倍到最多 160 秒。部分操作被拒绝时仍刷新已写入的数据，并保留冲突记录。 |
| 配置迁移 | [安全存储](lib/data/storage/settings_store.dart)、[设置页](lib/features/settings/settings_page.dart) | 首次读取旧 AI 和云同步配置时，写入安全存储并回读核对，再移除旧偏好设置。读取失败时仍可使用本地账本。Android 备份和换机迁移排除了偏好设置，换机需重新填写密钥。 |

### 已完成的验证

在 Flutter 3.50.2、Dart 3.14.2 下，静态分析无问题，全部 30 项测试通过。其中 [7 项新增回归测试](test/maintenance_test.dart) 覆盖校准、配置迁移、同步中转账和补同步、部分冲突、删除、改账及离线退避。云端请求与安全存储均使用模拟实现，尚未验证真实设备密钥库或线上 D1。

在仓库根目录执行以下命令。合并前请先切换到 `fix/v1.2.1`。

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub test/maintenance_test.dart
flutter test --no-pub
```

### 图标和概览交互（2026-12-12）

- 64 个图标的 SVG 和审稿页在 `design/lumi-icons/`。应用使用 `assets/LumiIcons.ttf`，编码映射见 `lib/theme/ledger_icons.dart`。设置中可点消费分类左侧图标切换。手动选择以 `lumi:` 前缀保存，自动匹配沿用原分类数据。
- 概览顶部整行上下拖动 12 逻辑像素即可切换，每次手势只响应一次。测试覆盖慢拉、反向移动、从「回到今天」起拖和轻点。
- 静态分析通过，32 项 Flutter 测试通过。新候选包 SHA-256 为 `0ef54574bdd8dd9fd8df44ee21a9f3a77261bad1b22b038added1e6c48c18cd8`，签名与 v1.2.0 一致，已核验包内 64 个码位。真机验收由用户自行完成。

### 早期候选包本地验收记录（72e90b5）

- Flutter 分析和 30 项测试、服务端类型检查和 7 项测试均通过。候选 APK 的 SHA-256 为 `21a61b0c46294148e9bbdc4eade1935ac611abe80fa4fd6aedb33bc6e6df0dec`。
- 本地旧包与 GitHub v1.2.0 发布附件的 SHA-256 一致。两版包名均为 `com.lumiledger.lumi_ledger`，最低 API 24，versionCode 从 3 升至 4。两版证书 SHA-256 均为 `828a8661d3e81d083386e27f6122888bf61f2c1f5eab84e8bc581e407712a8c1`。
- 临时联调使用 Flutter 内存账本、本仓库 Worker 与 Miniflare 本地 D1。校准 1000 元、支出 20 元、清理演示数据、重新初始化仓库并同步两次后，两端余额均为 980 元，仅一笔交易。同步中转账 25 元到余额 50 元的账户，模拟服务端处理后丢失回包，再记 5 元支出并重试，两端余额为 950 和 75 元，共三笔交易，队列已清空。
- ADB 未检测到设备。仍需验证 Android SQLite 持久化、密钥库迁移和独立测试环境的网络恢复。

### 发布前检查清单

- [x] 在原打包环境运行 `flutter doctor -v`，确认 Android 工具链可用，再执行 `flutter build apk --release --no-pub`。产物位于 `build/app/outputs/flutter-apk/app-release.apk`。
- [x] [Gradle 配置](android/app/build.gradle.kts) 目前使用 debug 签名。分别对旧版和新版 APK 执行 `apksigner verify --print-certs`，对比签名证书 SHA-256。不同机器的默认调试证书可能不同。若不一致，请找回原签名，避免卸载旧版导致本地账本丢失。
- [ ] 在测试手机安装 v1.2.0，保存测试用 AI、同步和 MCP 配置，录入真实类型的测试账单。用 `adb install -r build/app/outputs/flutter-apk/app-release.apk` 覆盖升级，重启两次，核对账单、余额及配置可用性。不要将密钥或含凭证的截图提交到仓库。
- [ ] 用独立演示账本将现金校准为 1000 元，再记 20 元真实支出。清空演示数据后应剩 980 元，重启和首次同步后仍应为 980 元。
- [ ] 连接测试用 Workers 和 D1，开启自动同步，在弱网同步期间转账，再断网记账并恢复网络。核对转出和转入余额、交易数量与待同步队列，确认没有重复记账。
- [ ] 验收后基于合并后的代码复测并发布 `v1.2.1`。发布说明应提醒用户，旧版已发生的余额偏差无法自动还原，请核对实际金额后重新校准。

---

## 历史资料与架构参考

以下第 1 至 7 节保留 2026-12-08 的 v1.2.0 交接记录。路径、安装包、代码行数、配置存储方式和测试数量均为当时的记录。v1.2.1 的差异与验证结果见上文。

## 1. 项目概览与交付状态

**琉璃账本 (`LumiLedger`)** 是一款基于 **Flutter 3.50.2** 打造的 Android 个人记账应用（同时支持 Web 端本地缓存预览以便快速 UI 验收）。应用以 **Liquid Glass（动态环境渐变 + 液态磨砂玻璃 + 票据美学）** 为核心视觉语言，内置 **OpenAI 兼容协议 + Tool Calling** 对话式 AI 记账助手，并在底层数据模型和工具协议中完整预留了二期云同步与远程 MCP Server（支持接入 DSH Go、Dot、Muse 等外部 Agent）的扩展能力。

### 当前可交付产物
| 产物 | 路径 / 链接 | 大小 / 状态 |
| :--- | :--- | :--- |
| **最新 Android 正式安装包** | `release/LumiLedger-v1.2.0.apk` | `55.57 MB`（含云同步 & 远程 MCP 设置，已通过全量测试） |
| **初代 / 1.1 安装包** | `release/LumiLedger-v1.0.0.apk` / `v1.1.0.apk` | 对应历史 Release 产物 |
| **GitHub 源码仓库** | `https://github.com/huangxinrui156/just-a-bill1123` (`main`) | 已同步至 `1c5c62e`（保留原仓库 `LICENSE`） |
| **项目说明文档** | `README.md` | 已更新至 `v1.1.0` |

> **注**：`.gitignore` 中已配置 `/release/*.apk` 忽略本地 APK 二进制，避免 Git 仓库膨胀；所有发布安装包均通过 GitHub Releases 分发。

---

## 2. 本机开发环境与国内镜像配置

工作前本机仅安装了 Node.js 与 Python，现已将完整的 Flutter Android 构建环境部署至 **`D:\dev\`**（不占用 C 盘空间），并全部配置了国内镜像源与持久化的 Windows 用户环境变量：

### 2.1 工具链安装位置
| 组件 | 版本 | 安装路径 | 来源镜像 |
| :--- | :--- | :--- | :--- |
| **Flutter SDK** | `3.50.2` (Dart `3.14.x`) | `D:\dev\flutter` | `https://storage.flutter-io.cn` |
| **Temurin JDK** | `17.0.21.1+2` | `D:\dev\jdk17` | 清华大学 TUNA 镜像 (`mirrors.tuna.tsinghua.edu.cn/Adoptium`) |
| **Android SDK** | Platform `35` / `36`, Build-Tools `35.0.0` / `36.0.0`, `platform-tools` | `D:\dev\android-sdk` | Google SDK 仓库 + 腾讯云镜像 |
| **Android NDK** | `28.2.13676358` (`r28c`) | `D:\dev\android-sdk\ndk\28.2.13676358` | 腾讯云国内镜像 (`mirrors.cloud.tencent.com/AndroidSDK/`) |
| **安装包缓存** | 下载压缩包备份 | `D:\dev\downloads\` | 后续不用可手动清理省出 ~2.7 GB 空间 |

### 2.2 已写入的持久化 User 环境变量
- `PUB_HOSTED_URL=https://pub.flutter-io.cn`
- `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`
- `ANDROID_HOME=D:\dev\android-sdk`
- `ANDROID_SDK_ROOT=D:\dev\android-sdk`
- `JAVA_HOME=D:\dev\jdk17`
- `Path` 已追加：`D:\dev\flutter\bin`、`D:\dev\jdk17\bin`、`D:\dev\android-sdk\platform-tools`、`D:\dev\android-sdk\cmdline-tools\latest\bin`

### 2.3 Android Gradle 构建镜像与 Windows 避坑配置
- **`android/settings.gradle.kts` & `android/build.gradle.kts`**：在 `google()` / `mavenCentral()` 之前加入了阿里云 Maven 镜像（`maven.aliyun.com/repository/google`、`public`、`gradle-plugin`）。
- **`android/gradle/wrapper/gradle-wrapper.properties`**：`distributionUrl` 指向腾讯云 Gradle 镜像 `https\://mirrors.cloud.tencent.com/gradle/gradle-9.5.0-all.zip`。
- **`android/gradle.properties`**：添加了 `kotlin.incremental=false` 与 `kotlin.compiler.execution.strategy=in-process`，用于绕过 Kotlin 2.x 在 Windows 下编译插件时的增量缓存 `.tab` 文件锁报错。
- **`android/build.gradle.kts`**：添加了 `allprojects { tasks.configureEach { if (name.startsWith("lint")) { enabled = false } } }`，避免 AGP 9.3.1 自带的 `lintVital` 在 JDK 17 上触发 `NoSuchMethodError: java.util.List.removeLast()`（代码质量校验统一由 `flutter analyze` 承担）。
- **`android/app/build.gradle.kts`**：当前 `release` 构建使用默认 `signingConfig = signingConfigs.getByName("debug")`，可直接侧载安装到个人安卓手机；如需上架应用商店，后续需替换为正式 keystore 签名配置。
- **`android/app/src/main/AndroidManifest.xml`**：已配置 `android:label="琉璃账本"` 与 `<uses-permission android:name="android.permission.INTERNET" />`。

---

## 3. 产品需求梳理与两轮迭代演进

### 3.1 第一轮 `/grill-me` 锁定的产品蓝图（v1.0.0 基线）
1. **全局导航与结构**：
   - 底部悬浮 Liquid Glass 胶囊导航固定为 **3 个 Tab**：`概览` / `日历` / `钱包`（按用户要求不制作「报告」Tab，取消右下角独立搜索圆钮）。
   - **概览页左上角**放置 **「检索」** 玻璃按钮（取代参考图中的 `6 天后 / 周四·12月10日`）。
   - **三个主页面右上角**均保留 **AI 记账** 入口。
2. **概览页（首界面）**：
   - **扇形票据堆 × 时间刻度尺**双向联动，刻度尺在每周一使用加长刻线标出周分界并附带触觉反馈。
   - **下方磨砂玻璃汇总面板**与刻度尺选中日期联动，严格按两行卡片排版：
     - **第一行（整行大卡）**：`当日饮食支出`（汇总所有 `isFood == true` 分类的支出）。
     - **第二行（并排两小卡）**：左侧 `当日总支出`，右侧 `当日其他支出`（`isFood == false`）。
3. **日历页**：冷静雾灰渐变背景，月度统计 + 每日消费热力网格 + 右上角 `年` 全年 12 个月总览切换 + 下方全月票据风明细滚动列表。
4. **钱包页**：总余额总览 + 资金存放账户卡（支持新增、校准余额、账户互转）+ **三模式目标存款**（`totalBalance` 总余额联动 / `linkedAccount` 绑定单卡 / `manual` 独立存钱罐支持手动存入）+ 设置页入口。
5. **全屏透明磨砂玻璃 AI 助手**：
   - 覆盖在当前主界面之上的透明磨砂浮层（可透出底层界面），底部透明输入框支持 **文字 + 上传支付截图/小票（Base64 `image_url`）**。
   - **对话确认制（不做无感自动记账）**：只读查账工具自动执行，所有写操作（增/删/改账单、调整储蓄目标）生成**交互式票据确认卡**，用户点击 `[确认执行]` 后才原子写入本地数据库并实时刷新底层页面。
6. **分期策略**：一期专注人民币本地 SQLite（底层预留 `UUID`、`updatedAt`、`deletedAt`、`syncStatus`、`currency`、`originalAmount`、`originalCurrency` 字段及独立 `LedgerToolExecutor`），预置近 30 天演示数据（`source = 'seed'` / `isSeed = true`），支持设置页一键安全清空演示数据。

### 3.2 第二轮体验评审 + 真机反馈后的全面打磨（v1.1.0）
针对另一位 AI 的源码与截图评审文档以及用户实际安装 `v1.0.0` 后的真机截图反馈，完成了以下 4 大类升级：
1. **Bug 修复与防误删安全加固**：
   - 修复 `DefaultCategories`（`restaurant`、`local_cafe`、`eco`、`directions_transit` 等）与 `DemoSeeder`（`credit_card`、`payments` 等）的 `iconKey` 未在 `lumiIconForKey()` 中映射导致分类与银行卡全退化成小票图标的 Bug。
   - 为 **删除账户**、**删除存款目标**、**一键清空演示数据** 全部增加二次确认弹窗。
   - 统一扇形卡片与检索列表的收支标识：收入显示绿色 `+¥`，转账显示蓝灰 `⇄ ¥`；历史空白日显示 `M月d日 暂无消费记录`。
   - AI 聊天未配置 API Key 时直接给出友好中文配置提示，不再抛出 `HTTP 401`。
2. **概览页大票据卡、下拉小黑条与震动交互**：
   - 放大扇形票据卡（普通态高达 `266px`，收起下方汇总后放大至 `340px`），改为 **有边界线性滑动**（消除只有 2 笔时循环露卡重复的问题），底部增加 `1 / N` 序号与指示点，每次切卡触发 `HapticFeedback.lightImpact()` 轻脆震动。
   - 汇总面板顶部「**小黑条**」支持**下拉/上滑手势及点击收起/展开**：收起后隐藏「当日饮食/总/其他支出」三张卡片仅保留简洁底栏，让上方大票据卡片充分居中舒展；展开态增加 `bottomInset` 边距，彻底避免底栏遮挡 `¥76.50 / ¥6.00`。
   - 去掉汇总面板内重复的「记一笔」按钮，在非今日日期时改为「回到今天」快捷按钮；点击 `当日饮食支出` 大卡可弹出**当日饮食明细玻璃抽屉**直接查看或点击编辑每一笔餐饮记录。
   - 实现 **概览 ↔ 日历双向日期同步**；刻度尺改为 **截止今天为止的 365 天回溯**（去除未来空白日期），放大加粗当前选中日期号并弱化「周一」辅助标签。
3. **「通透琉璃 · 随页同色」美术重塑与顶栏统一**：
   - 底部玻璃胶囊选中态改为随页面主题联动（概览暖陶红 / 日历雾蓝灰 / 钱包青灰）；饮食进度条改为暖蜜桃渐变（替换原淡紫色）；去掉 `🍜` emoji 与机器人图标，统一为线性餐饮图标与星芒 AI 图标（`Icons.auto_awesome_rounded`）。
   - 钱包演示账户替换为低饱和莫兰迪玻璃色（雾松青 `0xFF5D8F7B`、雾海蓝 `0xFF587FA3`、暮光靛 `0xFF53637F`、暖砂金 `0xFFA88962`），去除容易误解为透支的招行大红。
   - 在 `buildLumiThemeData()` 中统一定制了圆角玻璃风格的输入框、Chip、分段按钮、弹窗与底部抽屉主题。
   - **三页最右上角统一固定为「✨ AI 记账」**，精简钱包页重复入口；设置页顶部标题改高对比度白字并修复路由过渡透底。
4. **超通透玻璃 AI 对话浮层**：
   - 将 AI 浮层的高斯模糊从 `22` 下调至 `7.5`、背景渐变遮罩调轻为高透明层次（`0x18~0x32`），使底层主界面卡片与金额变化清晰可见；在 AI 浮层顶栏增加直达 `⚙ 设置` 图标按钮。

---

## 4. 代码架构与完整文件清单

### 4.1 架构分层图
```text
UI 层 (Overview / Calendar / Wallet / Search / Editor / AiChatOverlay / Settings)
   │  ▲  watch / read
   ▼  │  notifyListeners()
状态层 (LedgerProvider, AiChatProvider)
   │                        │
   ▼                        ▼
业务/AI层 (LedgerRepository, LedgerSnapshot, DemoSeeder, LedgerToolExecutor, OpenAiAiService)
   │
   ▼
存储抽象层 (LedgerStorage)
   ├── SqliteLedgerStorage (Android 真机 sqflite: lumi_ledger.db)
   ├── WebLedgerStorage    (Web 浏览器 SharedPreferences JSON)
   └── MemoryLedgerStorage (单元与组件测试专用)
```

### 4.2 源码与测试清单（共 36 个 `lib/` 文件 + 2 个 `test/` 文件）

| 模块 | 文件路径 | 行数 | 职责说明 |
| :--- | :--- | ---: | :--- |
| **入口与壳** | `lib/main.dart` | 42 | 初始化存储/仓库/`LedgerProvider`/`AiChatProvider`、`zh_CN` 本地化与 `buildLumiThemeData()` |
| | `lib/app/main_shell.dart` | 60 | 全局 `BackdropGroup`、3 Tab `IndexedStack`、自适应配色 `LumiGlassBottomNav`、全局 AI 浮层入口 |
| **主题与卡面** | `lib/theme/lumi_theme.dart` | 141 | 全局颜色常量、`buildLumiThemeData()`、等宽数字货币组件 `LumiMoney`、全量 `lumiIconForKey()` |
| | `lib/theme/card_theme_registry.dart` | 69 | `TicketCardTheme` 注册表（支持按 `themeKey` 切换卡面渐变、环境背景色、底纹绘制与 `customAssetPath` 预留位） |
| **玻璃控件** | `lib/widgets/glass/lumi_glass.dart` | 93 | `LumiGlassSurface`（Android 走 `LiquidGlassLayer` 真折射，Web/Test 降级为 `FakeGlass`）、胶囊按钮与 3 Tab 底栏 |
| | `lib/widgets/glass/ambient_backdrop.dart` | 23 | 平滑插值动态环境渐变背景（概览随卡变色 + 日历/钱包预设背景） |
| | `lib/widgets/glass/notched_ticket.dart` | 89 | `NotchedTicketClipper`（左右半圆撕口）、`DashedDivider`、`DiagonalStripePainter`、`NotchedTicketCard` |
| **概览页** | `lib/features/overview/overview_page.dart` | 142 | 概览首页编排、顶栏（检索 / `+` / `✨ AI`）、汇总收起/展开动画与主色回调 |
| | `lib/features/overview/fan_ticket_deck.dart` | 294 | 有边界扇形票据堆、双尺寸放大模式、切卡震动反馈、`1/N` 指示器、收支蓝绿符号 |
| | `lib/features/overview/week_marked_date_ruler.dart` | 220 | 365 天截止今日刻度尺、每周一加长刻线与弱标签、单日/跨周震动、点击即吸合 |
| | `lib/features/overview/daily_summary_glass_sheet.dart` | 389 | 可下拉/点击收起的「小黑条」玻璃抽屉、Row 1「当日饮食支出」+ 餐饮明细弹窗、Row 2「当日总/其他支出」 |
| **日历与钱包** | `lib/features/calendar/calendar_page.dart` | 535 | 冷却雾灰渐变、月/年视图切换、热力每日消费网格、全月票据滚动明细 |
| | `lib/features/wallet/wallet_page.dart` | 698 | 总余额卡（账户互转）、莫兰迪资金账户卡、三模式目标存款、余额校准、删前二次确认 |
| **检索/编辑/设置** | `lib/features/search/search_overlay.dart` | 97 | 顶部检索弹出层（关键词、收支类型、分类、账户组合筛选） |
| | `lib/features/transaction/transaction_editor_sheet.dart` | 193 | 记一笔/编辑/删除底部表单（支出/收入/转账、快捷金额、固定底部保存栏） |
| | `lib/features/settings/settings_page.dart` | 434 | AI 接口配置（含 DeepSeek/OpenAI/Gemini/硅基流动预设与连通测试）、饮食分类开关、清空演示二次确认、JSON 导出、二期 MCP 说明 |
| **AI 浮层与引擎** | `lib/features/ai_chat/ai_chat_overlay.dart` | 521 | 全屏超通透透明玻璃 AI 对话框（支持相册选图、示例提示词、可确认执行票据卡、顶栏直达设置） |
| | `lib/ai/ledger_tool_executor.dart` | 163 | 8 个 AI 工具定义与执行器（4 个只读自动查账 + 4 个写操作先生成 `PendingToolAction` 确认卡） |
| | `lib/ai/openai_ai_service.dart` | 51 | OpenAI 兼容 `/chat/completions` 客户端（支持 Base64 `image_url` 识图及连调测试） |
| **状态层** | `lib/state/ledger_provider.dart` | 104 | 响应式账本状态、概览↔日历双向日期同步、`SharedPreferences` AI 配置读写 |
| | `lib/state/ai_chat_provider.dart` | 119 | 多轮 Tool Loop（上限 6 轮）、附件管理、空 Key 友好引导、防重复点击确认锁 |
| **数据与存储** | `lib/data/models/*.dart` | 733 | `Account`、`Category`（含 `DefaultCategories`）、`LedgerTransaction`、`SavingsGoal`、`Summaries`、`AiModels` |
| | `lib/data/repositories/ledger_repository.dart` | 160 | 原子余额对账（增/删/改/互转/校准/存钱罐划转）、`updatedAt` 乐观锁校验、演示数据管理 |
| | `lib/data/repositories/ledger_snapshot.dart` | 91 | 不可变内存快照与聚合计算（日饮食/其他分割、月热力、年 12 月、搜索过滤、3 模式目标进度） |
| | `lib/data/demo_seeder.dart` | 96 | 幂等演示数据生成（4 个莫兰迪账户、28 笔近 30 天记录、2 个目标）及安全隔离清除 |
| | `lib/data/storage/*.dart` | 286 | `LedgerStorage` 接口 + `SqliteLedgerStorage` / `WebLedgerStorage` / `MemoryLedgerStorage` / `storage_factory` |
| **测试套件** | `test/core_ledger_test.dart` & `test/cloud_sync_test.dart` | 核心单元与云同步测试（对账、并发防覆盖、Bootstrap、离线补推、AI 确认、图标覆盖、日期同步） |
| | `test/widget_smoke_test.dart` | 双分辨率（`390×844` & `360×800`）零溢出冒烟测试（三页、收起抽屉、饮食弹窗、检索、AI 浮层、设置页云同步卡片） |
| **云端与远程 MCP** | `server/`（Cloudflare Workers + D1） | TypeScript 后端：`0001_init.sql`（含 18 分类）、`/api/sync` 增量防覆盖同步、`/mcp` 与 `/mcp/<token>` Streamable HTTP（13 个工具） |
| | `lib/data/sync/cloud_sync_service.dart` & `sync_models.dart` | 本地 `sync_ops` 队列（SQLite v2）、离线暂存补推、生命周期/防抖自动同步、演示数据隔离与 MCP 配置一键复制 |

---

## 5. 关键技术约定与开发避坑指南

1. **Flutter 3.50.2 引入规范**：
   - 工程依赖了 `material_ui: ^1.1.0`，**禁止**导入 `package:flutter/material.dart` 或 `package:flutter/cupertino.dart`（在本机 Flutter 3.50.2 下会被 `flutter analyze` 报弃用警告），请统一使用 `package:material_ui/material_ui.dart`。
   - 若同一文件同时引入 `package:flutter/foundation.dart` 和 `models.dart`，必须在 `foundation.dart` 后加上 `hide Category`（避免与 Flutter 的 `@Category` 注解冲突）。
2. **Liquid Glass 渲染兼容**：
   - `LumiGlassSurface` 在 Android 真机上自动启用 `LiquidGlassLayer(fake: false, useBackdropGroup: true)` 获取真实 GPU 折射，而在 `kIsWeb`、非 Android 平台及 `WidgetTester` 测试环境下自动切为 `fake: true`（`FakeGlass` 着色器近似）。
   - 测试日志中可见 `liquid_glass_renderer` 提示当前帧有约 5 个独立 backdrop capture；目前已在 `MainShell` 顶层套了 `BackdropGroup`，如果真机低端设备觉得耗电，可将同层多个 `LumiGlassSurface` 进一步合并至同一父级 `LiquidGlassLayer` 内。
3. **扩展卡片美术样式（对接 Notion 参考图）**：
   - 只需编辑 `lib/theme/card_theme_registry.dart` 中的 `ticketCardThemes` 映射表及 `TicketPatternPainter`，或开启 `pubspec.yaml` 的 `assets:` 后配合 `TicketCardTheme.customAssetPath` 绘制自定义票据插画/纹理。
4. **AI 工具安全边界**：
   - `LedgerToolExecutor.isMutating()` 严格将 `add_transaction`、`update_transaction`、`delete_transaction`、`update_savings_goal` 拦截为 `PendingToolAction` 预览卡，只有用户点击 UI 上的 `[确认执行]` 才调用 `executeConfirmedAction()`；未来二期对接远程 MCP 时可直接复用 `LedgerToolExecutor` 中的参数 schema 与校验逻辑。

---

## 6. 常用命令与当前验证基线

在 PowerShell 中运行以下命令（本机已持久化镜像与工具链环境变量；新开终端可直接使用）：

```powershell
# 1. 静态分析（当前基线：No issues found!）
flutter analyze

# 2. 运行全部单元与组件测试（当前基线：16/16 All tests passed!）
flutter test

# 3. 编译 Web 版做桌面快速预览
flutter build web --release

# 4. 编译 Android 正式安装包（输出至 build\app\outputs\flutter-apk\app-release.apk）
flutter build apk --release
```

### 最近一次全量验证记录（v1.2.0）
- 后端 `server/`：`pnpm run typecheck` 退出码 `0`；`pnpm test` `7/7` 全部通过（含并发叠加余额、修改失败整批回滚、单批快照读、503 临时重试与业务冲突分级、东八区晚间/月末时间戳、Bootstrap 演示过滤及 13 个 MCP 工具）。
- 客户端 `flutter analyze --no-pub`：退出码 `0`，`No issues found!`
- 客户端 `flutter test --no-pub`：退出码 `0`，`23/23` 测试全部通过（`cloud_sync_test.dart` 7 项 + `core_ledger_test.dart` 14 项 + `widget_smoke_test.dart` 2 项）。
- `flutter build apk --release --no-pub`：生成并更新 `release/LumiLedger-v1.2.0.apk`。

### Git 提交历史摘要
- `1c5c62e` `feat(v1.1.0): polish Liquid Glass harmony, collapsible drawer, big cards, haptics, and safety fixes`
- `41af2be` `chore: merge initial remote main branch`
- `df6e4f7` `docs: add README, build config for release APK, and ignore local apk binaries`
- `aa40add` `style: polish glass contrast, ruler tap snap, chip icons, and bottom sheet fit`
- `95af56d` `feat: Calendar, Wallet, transparent glass AI overlay, Settings, and widget tests`
- `5f08d21` `feat: Liquid Glass design system, Overview page, Search, and Editor`
- `b157b06` `Initial commit` (原远程仓库自带 `LICENSE`)
- `f36502a` `feat: core data layer, SQLite storage, demo seeder, and AI tool engine`
- `518eff8` `chore: scaffold Flutter project with China mirrors and dependencies`

---

## 7. 二期已交付能力与三期演进建议

1. **已交付（v1.2.0）云端同步 & 远程 MCP Server**：
   - 基于 Cloudflare Workers + D1 (SQLite) 0 成本托管，使用 `sync_ops` 操作日志 + `serverSeq` 增量防覆盖同步，并同时兼容 `Authorization: Bearer <MCP_TOKEN>` 与 `/mcp/<MCP_TOKEN>` 免 Header 连接（支持 **DSH Go**、**Dot**、**Muse**，暴露 13 个读写与分析工具）。详情见 [`server/DEPLOY.md`](server/DEPLOY.md)。
2. **自定义 Notion 卡面主题**：
   - 将用户提供的 Notion 图片/纹理注册进 `TicketCardTheme`（`card_theme_registry.dart`）。
3. **小细节继续演进方向**：
   - 开启多币种外币记账与实时汇率换算 UI（`LedgerTransaction` 模型中 `originalAmount` / `originalCurrency` 字段已预留）。
   - 为 Android 正式签名配置独立的 `.jks` keystore（避免后续覆盖安装签名变更问题）。
   - 若用户需要深色模式，可在 `lumi_theme.dart` 与 `LumiGlassSurface` 中补一套 `ios27RegularDark` 玻璃参数。
