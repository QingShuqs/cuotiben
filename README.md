# AI错题本

一款以本地数据为主的 Flutter 错题管理应用：拍下不会的题，交给任意 OpenAI 兼容的多模态模型识别题干、答案、步骤和知识点，自动整理进分科目、分文件夹的错题本；再配合每日复习、间隔复习、随机自测、举一反三和 PDF 导出，把「整理错题 → 弄懂错题 → 反复巩固」串成完整流程。错题图片、复习记录和设置默认只保存在本机，手机和平板（宽屏双栏）都可以使用。

> 当前版本：v3.0.1

<p align="center">
  <a href="https://github.com/QingShuqs/cuotiben/actions/workflows/ci.yml">
    <img src="https://github.com/QingShuqs/cuotiben/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status" />
  </a>
  <a href="https://github.com/QingShuqs/cuotiben/actions/workflows/release.yml">
    <img src="https://github.com/QingShuqs/cuotiben/actions/workflows/release.yml/badge.svg" alt="Release status" />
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

## 功能特色

### 录题与图片处理
- 相机拍照或从相册选图，支持一次拍摄多道题
- 内置裁剪、图像增强、去手写、手动擦除等工具，拍歪、有笔迹的题目也能处理干净
- 自动检测并拆分同一张图片里的多道题目，保存前可逐题确认、修改题面文字
- 支持为错题补拍答案图，题面与答案均可缩放查看

### AI 解析与学习辅助
- 适配任意 OpenAI 兼容的多模态接口：内置常见服务商预设，支持拉取模型列表与连接测试
- 一次解析给出科目、题干、最终答案、解题步骤、错因、知识点和标签
- 连续扫题时按严格队列在后台逐题解析，失败题可单独重试，解析结果可保存或放弃
- 错题详情里可以继续向 AI 追问，对话记录随题目保存
- 「举一反三」：根据当前错题生成同类练习，可连续出题练习
- 支持自定义系统提示词，也可在设置中一键关闭全部 AI 功能

### 错题本整理
- 平板 / 宽屏采用左侧目录树 + 右侧列表双栏布局，手机端为单栏列表
- 按科目、文件夹 / 子文件夹分类，支持自定义科目与文件夹的增删改
- 收藏、标签、掌握度（待复习 / 复习中 / 已掌握）、搜索与多种排序
- 数学公式使用 KaTeX / flutter_math_fork 渲染

### 复习、自测与统计
- 每日复习队列 + 间隔复习，按「模糊 / 不会 / 会」记录每次复习
- 支持手动记录复习结果，复习历史按时间保留
- 随机自测：随机抽题作答并查看答案
- 学习统计：掌握进度、复习记录等图表与统计卡片
- 复习提醒：通过系统通知提醒有待复习的错题

### 导出与数据管理
- 导出 PDF：支持卡片 / 试卷模板，可选「题目 + 答案」或仅题目，并可留出手写作答区
- 题库备份：将题目、题面图、答案图、文件夹和复习记录打包为 zip 导出，支持从备份恢复
- 导出脱敏的 AI 失败日志、清理旧的导出文件、清空全部本地数据

### 界面与体验
- 支持浅色 / 深色 / 跟随系统主题，Cupertino 风格界面与自适应布局
- 引导页、空状态与加载状态完整，适配 Android 手机与平板宽屏

## 技术栈

| 分类 | 技术 |
|------|------|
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

## 项目结构

```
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

## 开发

### 环境要求
- Flutter SDK >= 3.4.0
- Android SDK

### 安装依赖
```bash
flutter pub get
```

### 运行
```bash
flutter run
```

### 构建 APK
```bash
flutter build apk --release
```

发布构建需要在本地创建并妥善保管 `android/key.properties` 和签名 keystore；两者均已被 Git 忽略，不应提交到仓库。

### 测试
```bash
flutter test
```

## AI 服务配置

应用支持配置任意 OpenAI 兼容格式的 AI 服务。用于拍照识题的模型必须支持 Vision/图片输入：

1. 进入「设置」→「AI 服务商配置」，选择服务商预设或「自定义」。
2. 预设会自动填写 Base URL；填写 API Key 后可获取模型列表并选择模型。自定义服务可手动填写 Base URL 和模型名称。
3. 点击「保存并测试」，连接通过后即可使用。

不同服务商的模型能力和稳定性不同，请以实际的图片识题测试结果为准。

## 鸣谢

感谢 [Dohoya.com](https://www.dohoya.com/)  
感谢 [Vbcode.io](https://vbcode.io/)

对 AI错题本项目的大模型 API 支持。 
本项目的 AI 视觉分析能力基于兼容 OpenAI API 格式的多模态模型，用户可在应用内自行配置 API 地址、API Key 和模型名称。

> 本项目不内置 API Key，也不绑定特定服务商；<br>
> [dohoya.com]和[vbcode.io] 为推荐的大模型 API 服务提供方之一。


## APP 截图

<table>
  <tr>
    <td width="50%" align="center"><img width="100%" alt="首页截图" src="docs/screenshots/home.png" /><br/><sub>首页：今日复习进度与最近新增</sub></td>
    <td width="50%" align="center"><img width="100%" alt="拍照录题截图" src="docs/screenshots/capture.png" /><br/><sub>拍照录题：拍照 / 相册两种录入方式</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img width="100%" alt="错题本截图" src="docs/screenshots/notebook.png" /><br/><sub>错题本：宽屏双栏目录树与题目列表</sub></td>
    <td width="50%" align="center"><img width="100%" alt="错题详情截图" src="docs/screenshots/question-detail.png" /><br/><sub>错题详情：科目、标签、题面与标准答案</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img width="100%" alt="每日复习截图" src="docs/screenshots/review.png" /><br/><sub>每日复习：题面 + 模糊答案 + 三档掌握度</sub></td>
    <td width="50%" align="center"><img width="100%" alt="随机自测截图" src="docs/screenshots/quiz.png" /><br/><sub>随机自测：随机抽题，点击查看答案</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img width="100%" alt="分类管理截图" src="docs/screenshots/category-management.png" /><br/><sub>分类管理：科目 → 文件夹 → 子文件夹</sub></td>
    <td width="50%" align="center"><img width="100%" alt="数据管理截图" src="docs/screenshots/data-management.png" /><br/><sub>数据管理：自动备份、导入导出与存储占用</sub></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img width="100%" alt="设置截图" src="docs/screenshots/settings.png" /><br/><sub>设置：外观主题、复习提醒、AI 服务与内容管理</sub></td>
    <td width="50%"></td>
  </tr>
</table>

## Star History

<a href="https://www.star-history.com/?repos=QingShuqs%2Fcuotiben&type=date&legend=bottom-right">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=QingShuqs/cuotiben&type=date&theme=dark&legend=bottom-right&sealed_token=2lVYUUSKE8Xg32kBXKLor7LPPEricQqczyw-61c4TjLwI8lSK_eOk3jD3MovEhuEyaOv9ZBIaBDZ4X0hXwNB2UXtGtPHBEm8mYBD6xHGCIS7kpQPTB8IP0WvStcKiTnEEVL1PdpOZruKI84VrOxGmXsb8LVwYgmLeP9E6x6kqj8WD6AI7fd2OBc2BAjW" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=QingShuqs/cuotiben&type=date&legend=bottom-right&sealed_token=2lVYUUSKE8Xg32kBXKLor7LPPEricQqczyw-61c4TjLwI8lSK_eOk3jD3MovEhuEyaOv9ZBIaBDZ4X0hXwNB2UXtGtPHBEm8mYBD6xHGCIS7kpQPTB8IP0WvStcKiTnEEVL1PdpOZruKI84VrOxGmXsb8LVwYgmLeP9E6x6kqj8WD6AI7fd2OBc2BAjW" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=QingShuqs/cuotiben&type=date&legend=bottom-right&sealed_token=2lVYUUSKE8Xg32kBXKLor7LPPEricQqczyw-61c4TjLwI8lSK_eOk3jD3MovEhuEyaOv9ZBIaBDZ4X0hXwNB2UXtGtPHBEm8mYBD6xHGCIS7kpQPTB8IP0WvStcKiTnEEVL1PdpOZruKI84VrOxGmXsb8LVwYgmLeP9E6x6kqj8WD6AI7fd2OBc2BAjW" />
 </picture>
</a>

## 参考

本项目在早期参考了 [tjunsh/ai-wrong-notebook](https://github.com/tjunsh/ai-wrong-notebook)（MIT License），感谢原作者的开源分享。当前版本已在此基础上做了大量修改、重构与功能扩展，与参考项目已有较大差异。

## License

MIT
