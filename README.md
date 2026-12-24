<table>
  <tr>
    <td width="132" valign="middle">
      <img src="docs/assets/logo-rounded.png" width="112" alt="错题本应用图标" />
    </td>
    <td valign="middle">
      <h1>错题本</h1>
      <p><b>拍照录题 · 整理分类 · 复习自测 · 导出 PDF 重刷</b></p>
      <p><sub>本地优先的 Flutter 错题管理应用 · Android 手机 / 平板</sub></p>
    </td>
  </tr>
</table>

<p align="center">
  <a href="https://github.com/QingShuqs/cuotiben/releases/latest">
    <img src="https://img.shields.io/badge/APK-Download-6148E2?logo=android&logoColor=white" alt="下载 APK" />
  </a>
  <a href="https://github.com/QingShuqs/cuotiben/releases/latest">
    <img src="https://img.shields.io/github/v/release/QingShuqs/cuotiben?display_name=tag&sort=semver" alt="Latest release" />
  </a>
  <img src="https://img.shields.io/badge/platform-Android-3ddc84?logo=android&logoColor=white" alt="Android" />
  <img src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white" alt="Dart" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/license-MIT-3da639" alt="MIT License" />
  </a>
</p>

<p align="center">
  <a href="https://github.com/QingShuqs/cuotiben/actions/workflows/ci.yml">
    <img src="https://github.com/QingShuqs/cuotiben/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status" />
  </a>
  <a href="https://github.com/QingShuqs/cuotiben/actions/workflows/release.yml">
    <img src="https://github.com/QingShuqs/cuotiben/actions/workflows/release.yml/badge.svg" alt="Release status" />
  </a>
</p>

一款本地优先的 Flutter 错题管理应用，专注把日常错题真正用起来：**拍照录入 → 整理分类 → 复习自测 → 导出 PDF 重刷**。错题图片、复习记录与配置均保存在本机，适配 Android 手机与平板（宽屏双栏）。

| 核心功能 | 能做什么 |
|:--|:--|
| 📸 **拍照录题** | 拍下错题，自动裁剪、增强清晰度、去除手写笔迹；支持一张图拆成多道题、保存前逐题确认 |
| 🗂️ **整理分类** | 按科目 / 文件夹 / 子文件夹归档；支持收藏、标签、掌握状态、搜索与多种排序，宽屏双栏管理 |
| 🔁 **复习与随机自测** | 每日复习按遗忘程度排出优先队列；随机抽题自测，先做题再点开答案对照，复习结果自动记录 |
| 🖨️ **导出 PDF 重刷** | 按筛选、多选或单题导出 A4 PDF，提供简约 / 卡片 / 练习卷模板，可只导题目并留作答区，打印后直接手写重做 |

> 💡 AI 解析、追问和举一反三是**可选增强功能**，可在设置中一键关闭；不配置 AI 也能完整使用拍照录题、整理分类、复习自测和 PDF 导出重刷等核心功能。

## 📱 应用截图

<table>
  <tr>
    <td width="50%" align="center">
      <img width="100%" alt="首页截图" src="docs/screenshots/home.png" />
      <br/>
      <b>首页</b><br/><sub>今日复习进度与最近新增</sub>
    </td>
    <td width="50%" align="center">
      <img width="100%" alt="拍照录题截图" src="docs/screenshots/capture.png" />
      <br/>
      <b>拍照录题</b><br/><sub>拍照 / 相册两种录入方式</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img width="100%" alt="错题本截图" src="docs/screenshots/notebook.png" />
      <br/>
      <b>错题本</b><br/><sub>宽屏双栏目录树与题目列表</sub>
    </td>
    <td width="50%" align="center">
      <img width="100%" alt="错题详情截图" src="docs/screenshots/question-detail.png" />
      <br/>
      <b>错题详情</b><br/><sub>科目、标签、题面与标准答案</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img width="100%" alt="每日复习截图" src="docs/screenshots/review.png" />
      <br/>
      <b>每日复习</b><br/><sub>逐题过题，先看题再对照答案</sub>
    </td>
    <td width="50%" align="center">
      <img width="100%" alt="随机自测截图" src="docs/screenshots/quiz.png" />
      <br/>
      <b>随机自测</b><br/><sub>随机抽题，答案默认模糊可点开</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img width="100%" alt="分类管理截图" src="docs/screenshots/category-management.png" />
      <br/>
      <b>分类管理</b><br/><sub>科目 → 文件夹 → 子文件夹</sub>
    </td>
    <td width="50%" align="center">
      <img width="100%" alt="数据管理截图" src="docs/screenshots/data-management.png" />
      <br/>
      <b>数据管理</b><br/><sub>自动备份、导入导出与存储占用</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img width="100%" alt="设置截图" src="docs/screenshots/settings.png" />
      <br/>
      <b>设置</b><br/><sub>外观主题、复习提醒、内容管理与可选 AI 服务</sub>
    </td>
    <td width="50%" align="center">
      <img width="100%" alt="导出 PDF 选项截图" src="docs/screenshots/pdf-export.png" />
      <br/>
      <b>导出 PDF</b><br/><sub>模板、内容与答案位置可按需选择</sub>
    </td>
  </tr>
</table>

## ✨ 功能特色

### 📸 拍照录入错题
- 首页一键「拍照录题」或从相册选图，内置裁剪、图像增强、去手写与手动擦除工具，倾斜或带笔迹的题目也能处理干净
- 不开启 AI 时可选择「仅保存」直接归档图片，之后随时可以再发起 AI 解析
- 开启 AI 时可自动检测并拆分同一张图片中的多道题目，保存前进入逐题确认，可修改题面文字后统一保存
- 支持为错题补拍作答 / 答案图，题面与答案均可缩放查看

### 🗂️ 错题整理与分类
- 平板 / 宽屏为左侧目录树 + 右侧列表的双栏布局，手机端为单栏列表
- 支持按科目、文件夹 / 子文件夹多级分类，可新增、重命名、隐藏或删除科目与文件夹
- 支持收藏、标签、掌握状态（待复习 / 复习中 / 已掌握）、搜索与多种排序（最近新增、最近复习、复习次数最多、待复习优先）
- 支持多选题目移动文件夹或批量导出
- 数学公式基于 KaTeX / flutter_math_fork 渲染

### 🔁 每日复习与随机自测
- 每日复习队列按遗忘程度优先排序（忘记 > 模糊 > 新题），并结合间隔复习安排到期题目
- 每次复习可记录为「熟悉 / 模糊 / 忘记」，错题详情中支持手动记录、更正或删除复习记录
- 随机自测：可按范围与题量随机抽题，先看题再点开答案对照，答案默认模糊显示
- 学习统计：以柱状图与统计卡片展示掌握进度与复习情况
- 复习提醒：通过系统通知发送待复习错题提醒

### 🖨️ 导出 PDF，方便打印重刷
- 入口灵活：在错题本右上角菜单可按当前筛选导出；进入多选模式可勾选任意题目导出；错题详情菜单也可单独导出当前题目
- 三种模板：**简约**（无边框紧凑排版）、**卡片**（每题独立卡片，附「第 1 / 3 / 7 天」复习打卡）、**练习卷**（固定为「仅题目 + 作答区」，A4 打印后直接重做）
- 三种内容：**仅题目**（可开启「留作答区」）、**仅答案**、**题目 + 答案**（答案可跟随题目，或统一放到文末生成参考答案页；卡片模板的答案跟随题目）
- 导出为 A4 PDF，自动带标题、导出日期、题数与页码；题面图与答案图会自动校正方向并等比缩放，答案区可包含补拍的作答/答案图和手动填写的题目出处
- 导出只保留题面图、题目出处和答案相关内容，不把 AI 推断的知识点、易错点与学习建议印到卷子上
- 仅导出已完成解析的题目，未完成的会自动跳过并提示；生成后唤起系统分享，可直接打印、发送或保存到其他设备；旧导出文件可在「设置 → 数据管理」中清理
- 重刷建议：用「练习卷」或「简约 + 仅题目 + 留作答区」打印一份空白卷手写作答，再配一份「仅答案」或「题目 + 答案（统一放最后）」核对

### 🤖 可选：AI 解析与学习辅助
- 兼容任意 OpenAI 接口格式的多模态服务：内置常见服务商预设，可获取可用模型并测试连接
- 开启后，单题解析覆盖科目、题干、最终答案、解题步骤、错因、知识点与标签
- 连续扫题时按队列在后台逐题解析；失败题可单独重试，结果可保存或放弃
- 在错题详情中继续向 AI 追问，对话记录随题目保存
- 「举一反三」：根据当前错题生成同类练习，支持连续出题练习
- 可自定义系统提示词，也可在设置中一键关闭全部 AI 功能（关闭后隐藏 AI 解析、AI 标签、举一反三与服务商入口）
- 多题自动拆分同样依赖 AI 服务；未开启 AI 时按单张图片保存，不影响手动分类、复习和导出

### 💾 备份与数据管理
- 题库备份：支持自动备份（每 7 天保留最近 1 份）与手动导出 zip（题目、题面图、答案图、文件夹与复习记录），并可从备份恢复
- 支持导出脱敏的 AI 失败日志、清理旧导出文件以及清空全部本地数据

### 🎨 界面与体验
- 支持浅色 / 深色 / 跟随系统主题，Cupertino 风格界面与自适应布局
- 配备引导页、空状态与加载状态，适配 Android 手机与平板宽屏

## 🧱 技术栈

| 模块 | 技术 |
|:--|:--|
| 框架 | Flutter 3.4+ |
| 状态管理 | Riverpod (flutter_riverpod) |
| 路由 | GoRouter |
| 本地数据库 | Drift (SQLite) |
| 键值存储 | SharedPreferences |
| 网络请求 | Dio |
| 主题 | flex_color_scheme + 自定义设计令牌 |
| 图表 | fl_chart |
| 图片处理 | image + image_picker + image_cropper |
| 公式渲染 | flutter_math_fork + KaTeX (WebView) |
| PDF 导出 | pdf |
| 备份与文件 | archive + file_picker + share_plus + path_provider |
| 本地通知 | flutter_local_notifications + timezone |
| 序列化 | json_annotation + json_serializable |
| 其他 | markdown、webview_flutter、uuid、intl、url_launcher |

## 📂 项目结构

```text
lib/src/
├── app/                  # 应用入口、路由、主题与样式
├── common/               # 通用组件（状态视图、统计图表）
├── core/                 # 常量与全局文案
├── data/                 # 数据层
│   ├── files/            # 图片与备份文件存储
│   ├── local/            # Drift 表结构与数据库
│   ├── remote/ai/        # AI 分析服务与提示词构建
│   ├── repositories/     # 数据仓库
│   └── services/         # 裁剪、增强、OCR、PDF、通知、解析队列等
├── domain/models/        # 领域模型
├── features/             # 功能模块
│   ├── analysis/         # AI 解析结果、追问与举一反三
│   ├── capture/          # 拍照录题、裁剪、图像增强 / 去手写 / 擦除
│   ├── home/             # 首页
│   ├── notebook/         # 错题本与详情
│   ├── ocr/              # 多题拆分与保存确认
│   ├── onboarding/       # 引导页
│   ├── review/           # 每日复习与随机自测
│   └── settings/         # 设置、AI 服务商、提示词、分类与数据管理
└── shared/               # 通用组件、导航与工具
```

## 🛠 开发

**环境要求**：Flutter SDK >= 3.4.0、Android SDK

```bash
flutter pub get               # 安装依赖
flutter run                   # 运行
flutter test                  # 运行测试
flutter build apk --release   # 构建 APK
```

发布构建需要在本地创建并妥善保管 `android/key.properties` 和签名 keystore；两者均已被 Git 忽略，不应提交到仓库。

## ⚙️ 可选：AI 服务配置

AI 解析、追问与举一反三属于可选增强，不配置也能正常使用拍照录题、整理分类、复习自测和 PDF 导出。如需启用，可配置任意 OpenAI 兼容格式的多模态服务，用于识题的模型必须支持图片输入（Vision）：

1. 进入「设置」→「AI 服务商配置」，选择服务商预设或「自定义」。
2. 预设会自动填写 Base URL；填写 API Key 后点击「获取可用模型」并选择模型，自定义服务可手动填写 Base URL 和模型 ID。
3. 点击「保存并测试」，测试会发送一张测试图片确认模型支持图片识题，通过后即可使用。
4. 返回设置页，打开「AI 辅助解析与练习」即可启用 AI 相关功能。

不同服务商的模型能力与稳定性有所差异，请以实际识题效果为准。应用不内置 API Key，也不绑定特定服务商，所有 AI 请求仅发往你在应用内配置的服务地址。

## 📌 参考

本项目在早期参考了 [tjunsh/ai-wrong-notebook](https://github.com/tjunsh/ai-wrong-notebook)（MIT License），感谢原作者的开源分享。当前版本已在此基础上做了大量修改、重构与功能扩展，与参考项目已有较大差异。

## 📄 License

MIT