# Kazumi Custom UI Project Guide (`agent.md`)

本项目基于开源项目 **[Predidit/Kazumi](https://github.com/Predidit/Kazumi)**（当前基线版本：`2.5.0`，commit `ac7ccfc`）。

## 1. 项目核心目标

- **100% 保留 Kazumi 全部原有内核能力**（规则解析引擎、WebView 视频嗅探、media_kit 播放内核、弹幕引擎、Anime4K 着色器、下载管理、WebDAV/Bangumi 同步、代理与 ECH 网络层、跨平台原生集成）。
- **定制前端 UI 与部分增强功能**，打造更符合个人审美的界面与交互体验。
- **长期可跟随上游（`Predidit/Kazumi`）平滑更新**，最大限度减少合并冲突，保持自定义 UI 不被覆盖或破坏。

---

## 2. Git 工作流规范

### 远程与分支约定

- `upstream`：指向 `https://github.com/Predidit/Kazumi.git`（已禁用 push，防止误推送）。
- `origin`：预留给你自己的私有/公开 Fork 仓库（后续可通过 `git remote add origin <你的仓库URL>` 绑定）。
- `main` 分支：**严格保持纯净**，始终与 `upstream/main` 逐字节一致，**严禁在 `main` 上直接提交任何自定义修改**。
- `custom` 分支：**主开发分支**，存放 `agent.md` 以及所有自定义 UI、主题与功能改动。

### 同步上游更新的标准流程

```powershell
# 1. 拉取上游最新代码（若需走本地代理，可临时加 -c http.proxy=http://127.0.0.1:7890）
git fetch upstream

# 2. 快进更新纯净的 main 分支
git checkout main
git merge --ff-only upstream/main

# 3. 切回自定义分支并合并上游更新
git checkout custom
git merge main

# 4. 验证依赖与静态分析（快速发现上游接口签名变更）
flutter pub get
flutter analyze
```

> 本地已开启 `rerere.enabled = true`，Git 会自动记忆已解决过的合并冲突模式。

---

## 3. 架构隔离规范（低冲突跟随上游的核心）

为了在上游重构 UI 或更新内核时避免大面积冲突，所有 AI Agent 和开发者必须严格遵守以下分层边界：

### A. 内核层（只读区 — 尽量零修改）

以下目录属于 Kazumi 核心能力与平台基础设施，**除非修复紧急 Bug 或接入上游不提供的底层能力，否则不要直接修改**：

- `lib/core_module.dart` — 根级依赖注入（Repositories、Services、跨模块 Controllers）
- `lib/services/` — 播放、下载、网络/代理/ECH、规则解析引擎、视频源解析池、存储、WebDAV/Bangumi 同步、平台能力
- `lib/repositories/` — 收藏、历史、下载、搜索历史、弹幕屏蔽数据仓库
- `lib/request/` — Bangumi / 弹幕 / 规则源 / 以图搜番 API 与网络客户端
- `lib/plugins/` — 番剧规则插件与 `PluginsController`
- `lib/modules/` — 核心数据模型与 Hive 实体
- `lib/webview/` — 跨平台 WebView 视频嗅探与验证码模块
- `lib/utils/` — 工具函数、M3U8 解析与广告过滤等
- `android/`、`ios/`、`windows/`、`macos/`、`linux/` — 原生平台层代码（除非明确需要改图标/包名/原生特性）

### B. 原版 UI 层（冻结参考区 — 避免直接大改）

- `lib/pages/` — 原版页面与 `*_controller.dart`（MobX 状态层）
- `lib/bean/` — 原版公共组件、弹窗、卡片、默认主题配置

> **重要原则**：自定义 UI 时**优先复用原版 `*_controller.dart` 的业务状态与方法**，而不是在原版 `*_page.dart` / `*_view.dart` 中大段改写布局代码。

### C. 自定义扩展层（主工作区 — 推荐新建）

后续开始修改 UI 与功能时，统一放在独立命名空间下：

- `lib/custom/`
  - `lib/custom/custom_index_module.dart` — 自定义路由装配（替换需要定制的页面，未定制页面直接透传原版模块）
  - `lib/custom/theme/` — 自定义主题、配色、字体、动效与设计 Token
  - `lib/custom/widgets/` — 自定义通用组件（导航壳、卡片、弹窗、骨架屏等）
  - `lib/custom/pages/` — 自定义页面视图（直接注入并复用原版 Controller 与 Service）
  - `lib/custom/features/` — 自定义新增功能及其独立控制器/状态（避免污染原版 `.g.dart` 生成文件）

### D. 最小侵入接入点（Hook Points）

对原版文件的改动应严格控制在极少数入口接线点，每次改动都用明确注释标记（如 `// [CUSTOM-UI]`）：

1. `lib/app_module.dart` — 将 `indexModule` 切换为 `customIndexModule`（或按配置切换）。
2. `lib/app_widget.dart` — 注入自定义主题构建器（如需要全局主题覆盖）。
3. `pubspec.yaml` — 若新增自定义字体、图标或 UI 依赖，集中放在依赖区块末尾并加注释隔离。

### E. 存储与同步兼容原则

- 自定义配置项若写入 Hive，使用独立前缀（如 `custom_*`）或独立 Box，**不要修改或覆盖上游 `SettingsKeys` 的已有键名与值结构**，确保与原版数据及 WebDAV 同步完全兼容。

---

## 4. 技术栈与常用命令

- **框架**：Flutter (`>=3.50.3`) / Dart (`>=3.10.0 <4.0.0`)
- **路由与 DI**：`flutter_modular`（`inject<T>()` 获取单例）
- **状态管理**：`mobx` + `flutter_mobx`（代码生成：`mobx_codegen`）
- **本地存储**：`hive_ce` + `hive_ce_flutter`
- **播放器**：`media_kit` + `media_kit_video` + `canvas_danmaku`

常用验证命令：

```powershell
# 安装依赖
flutter pub get

# 静态代码检查
flutter analyze

# 运行单元测试
flutter test

# 若自定义代码使用了 MobX/Hive 代码生成（尽量避免触发原版 .g.dart 变更）
dart run build_runner build --delete-conflicting-outputs
```

---

## 5. AI Agent 协作约定

1. **先设计再动原版文件**：准备修改任何 Kazumi 原有文件前，先评估是否可以通过 `lib/custom/` 新增/组合实现；确需修改原文件时，尽量将变更控制在数行接入点内并标明 `// [CUSTOM-UI]`。
2. **保护上游可合并性**：不要格式化或重排未修改的原版文件（避免无意义的整文件 diff）。
3. **小步原子提交**：将“UI 外壳改造”、“主题定制”、“新增功能”、“上游同步适配”拆分为清晰的提交，方便排查与回溯。
4. **保持内核完整**：不得私自删减或弱化原版规则引擎、同步、下载、弹幕、WebView 嗅探或平台适配能力。
