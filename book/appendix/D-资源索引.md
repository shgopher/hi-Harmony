# D. 资源索引

> 一句话：**要事实去官方文档，要写法去官方案例，要能跑的看 `projects/`，要"这本书讲到哪"看 `book/INDEX.md`**。这一节只给入口和判断标准，不重复内容。

## 你会得到什么

- 一张官方入口表：文档、版本说明、API 参考、Codelab、Samples、工具下载、设计、上架；
- 一张本地缓存地图：`cache/official-docs/` 下每个目录装什么、先查哪个；
- 一张本书配套资源表：目录、正文、样例、工程、脚本各自在哪；
- 一套"按问题选入口"的决策表，避免在 500 MB 缓存里瞎搜；
- 前置：会用命令行；读过 5.1《怎么读一个 Sample》。

## 1. 官方入口（第一优先级）

| 要什么 | 官方入口 | 本地对应 |
| --- | --- | --- |
| 文档总入口 | [developer.huawei.com/consumer/cn/doc/](https://developer.huawei.com/consumer/cn/doc/) | `cache/official-docs/` |
| 版本与发布时间 | [所有HarmonyOS版本](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion) | `cache/official-docs/doccenter-release-notes/` |
| 行为变更汇总 | [HarmonyOS行为变更汇总](https://developer.huawei.com/consumer/cn/doc/harmonyos-roadmap/changelogs-overview-pre) | `cache/official-docs/doccenter-release-notes/` |
| API 参考 | [API参考说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/development-intro-api) | `cache/official-docs/doccenter-references/`、`cache/official-docs/_ssr/` |
| 官方 Codelab | [Codelabs 门户](https://developer.huawei.com/consumer/cn/codelabsPortal/) | `cache/official-docs/_codelabs/`（185 篇） |
| 官方 Samples | [HarmonyOS_Samples](https://gitcode.com/HarmonyOS_Samples)、[HarmonyOS_Codelabs](https://gitcode.com/HarmonyOS_Codelabs)（华为官方组织，托管在 gitcode） | `samples/`（567 个仓库） |
| IDE 与工具 | [DevEco Studio](https://developer.huawei.com/consumer/cn/deveco-studio/) | `cache/official-docs/doccenter-deveco-studio/` |
| 下载中心 | [下载中心](https://developer.huawei.com/consumer/cn/download/) | — |
| 设计规范 | [HarmonyOS Design](https://developer.huawei.com/consumer/cn/design/) | `cache/official-docs/doccenter-ux-design/` |
| 上架与审核 | [AppGallery Connect](https://developer.huawei.com/consumer/cn/service/josp/agc/index.html) | `cache/official-docs/doccenter-submission/` |

用法只有一句：**能指到具体页面，就不要只说"官网有"**。写进正文的 API、字段、版本、错误码，都要能落到一个标题或一个本地文件。

> 参考：官方文档《[所有HarmonyOS版本](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion)》｜本地缓存：`cache/official-docs/doccenter-atomic-service/atomic-releasenotes.md`、`cache/official-docs/_index/manifest.jsonl`

## 2. 本地缓存地图：先查哪个目录

`cache/official-docs/` 是 2026-11-28 的官方文档快照，约 2.9 万篇、500 MB。按问题选目录，比全量 grep 快两个数量级：

| 目录 | 装什么 | 什么时候查 |
| --- | --- | --- |
| `doccenter-capabilities/` | 指南主体：ArkTS、ArkUI、Ability、媒体、网络、安全 | "怎么做 X" |
| `doccenter-references/` | C API 与部分 JS API 参考 | 查签名、参数、返回值 |
| `_ssr/` | 无 `.md` 端点的指南与 ArkTS API 页面 | 指南目录里找不到的 API |
| `doccenter-getting-started/` | 入门、包结构、`module.json5` / `app.json5` | 工程配置字段 |
| `doccenter-deveco-studio/` | IDE、Hvigor、签名、命令行、构建配置 | 构建与工具链 |
| `doccenter-release-notes/` | 版本说明、行为变更、API diff | 升级适配、版本对照 |
| `doccenter-ux-design/` | 设计规范、组件样式、动效 | 设计还原 |
| `doccenter-multi-device/` | 一次开发多端部署 | 断点、栅格、多设备 |
| `doccenter-architecture/` | 架构与最佳实践 | 分层、性能、质量 |
| `doccenter-app-quality/` | 质量、性能、稳定性实践 | 上线前体检 |
| `doccenter-submission/` | 上架审核、隐私合规 | 提审被拒 |
| `doccenter-atomic-service/` | 元服务 | 元服务专题 |
| `doccenter-dev-faq/` | 开发 FAQ | 报错先搜这里 |
| `doccenter-games/` / `doccenter-celia/` | 游戏、Celia 语音与意图能力 | 3D 专题与 AI 章 |
| `_mirror/` | OpenHarmony 文档镜像 | 官方没讲实现细节时补充 |
| `_codelabs/` | 185 篇 Codelab 正文（步骤 + 代码） | 找官方写法 |

两条纪律：

1. **`_mirror/` 是 OpenHarmony 镜像**，引用时必须写明"OpenHarmony"，不能冒充 HarmonyOS 官方。
2. **缓存是快照**，晚于 2026-11-28 的新能力要回官网；写"缓存未覆盖"比编一个字段诚实。

> 参考：官方文档《[工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hvigor-build-profile-app.md`、`cache/official-docs/_index/TITLES.md`

## 3. 官方案例：Codelab 与 Samples

| 资源 | 规模 | 索引文件 | 用途 |
| --- | --- | --- | --- |
| Codelab 正文 | 185 篇 | `cache/official-docs/_index/CODELABS_INDEX.md`、`CODELABS_BY_CHAPTER.md` | 看官方怎么组织步骤、怎么讲 |
| Samples 代码 | 567 个仓库 / 约 190 MB | `samples/SAMPLES_INDEX.md`（权威）、`samples/INDEX.md`（102 个章节子集） | 看真实工程怎么引资源、拆文件、命名 |
| 组织清单 | 467 个仓库 | `samples/ORG_INDEX.md` | 按组织找仓库、看体积与类目 |
| 版本审计 | 467 个仓库 | `samples/VERSION_AUDIT.md` | 确认样例不低于 HarmonyOS 5（API 12） |

567 个仓库 = Codelabs 组织 99 个 + Samples 组织 467 个 + `openharmony-sig` 1 个。`--tag` 先缩范围，`--cases` 再进仓库定位文件，最后只读 1–3 个文件：

```bash
# 1) 某能力域下有哪些仓库（29 个类目）
python3 tools/find_docs.py --tag 媒体

# 2) 具体 API 在官方样例里怎么写
python3 tools/find_docs.py "createBarcode" --cases

# 3) 不限定 Codelab，只要样例
python3 tools/find_docs.py "borderRadius" --kind sample --limit 20

# 4) 索引是否与磁盘同步
python3 tools/find_docs.py --status
```

三个使用边界：

- `samples/` 是**代码层镜像**，只有 `.ets/.ts/.json5/.json/.cpp/.h/.md`，没有图片、rawfile、so，**不能直接编译**；要跑按仓库 README 拉整包。
- 只收 **HarmonyOS 5+**；审计结论见 `samples/VERSION_AUDIT.md`：没有仓库整体低于 API 12，OpenHarmony（Compile SDK 9）与 Android SDK 的应用案例已剔除。
- 抄结构不抄业务：把样例的页面与字段换成 Project L 的组件名和泛化字段。

具体到文件，举两个能直接打开的例子：一张 RDB 列表页在 `samples/HarmonyOS_Codelabs/Rdb/entry/src/main/ets/pages/BillHomePage.ets`；一份 26.0.0 的构建配置在 `samples/harmonyos_samples/guide-snippets/bmsSample/HapBin/build-profile.json5`。

> 参考：官方文档《[搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-building-app)》｜本地缓存：`cache/official-docs/_codelabs/tutorials_NEXT-Rdb.md`、`cache/official-docs/_index/CODELABS_BY_CHAPTER.md`

## 4. 本书配套资源地图

| 路径 | 是什么 | 什么时候用 |
| --- | --- | --- |
| [`目录.md`](../../目录.md) | 全书合同：章号、目标、产出、分册 | 写/改章节前先读 |
| [`book/INDEX.md`](../INDEX.md) | 章号 → 文件 → 已写/未写（脚本生成） | 查进度、找相邻章 |
| [`book/appendix/A-速查表.md`](A-速查表.md) | 装饰器、组件、API、命令速查 | 手边常翻 |
| `samples/` | 567 个官方仓库代码层镜像 | 找真实写法 |
| `cache/official-docs/` | 官方文档 + Codelab + 索引 | 核对事实 |
| `cache/official-docs/_index/search.db` | 9.7 万文件的 FTS5 索引 | 毫秒级检索 |
| `projects/` | 第 5 部分独立工程（如 `music-player`） | 要能跑的完整工程 |
| `tools/` | 抓取、索引、审计、同步脚本 | 维护缓存与目录 |
| [`能力对照.md`](../../能力对照.md) | 本书 / luban 的能力边界 | 判断某主题该不该写 |
| [`索引与检索.md`](../../索引与检索.md) | 缓存结构与检索原理 | 检索变慢、索引过期 |

最常用的四个脚本：

| 脚本 | 作用 |
| --- | --- |
| `tools/find_docs.py` | 查文档 / Codelab / samples（`--cases`、`--tag`、`--status`） |
| `tools/sync_outline.py` | 按 `目录.md` 刷新 `book/INDEX.md` |
| `tools/build_search_index.py` | 缓存更新后重建 `search.db` |
| `tools/audit_cache.py` | 对比官方 sitemap，输出覆盖率审计 |

> 参考：官方文档《[工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app)》｜本地缓存：`cache/official-docs/_index/CODELABS_INDEX.md`、`cache/official-docs/_index/COVERAGE_AUDIT.md`

## 5. 按问题选入口

| 我现在要… | 第一站 | 第二站 | 别做 |
| --- | --- | --- | --- |
| 确认 API 是否存在、参数对不对 | 官方 API 参考 | `--cases` 看样例调用 | 凭记忆写签名 |
| 找一段能跑的写法 | Codelab 正文 | `samples/` 具体文件 | 抄博客、抄旧版教程 |
| 解释"升级后行为为什么变了" | 版本说明的行为变更 | 附录 C 的 `targetSdkVersion` | 直接改 `compatibleSdkVersion` |
| 查某个配置字段 | `doccenter-getting-started/` | `doccenter-deveco-studio/` | 在项目代码里猜默认值 |
| 找现成工程 | `projects/` | 第 5 部分复刻章 | 从零搭 |
| 找本书讲到哪 | `book/INDEX.md` | `目录.md` | 全书 grep |
| 确认样例版本 | `samples/VERSION_AUDIT.md` | 仓库里的 `build-profile.json5` | 信 README 的版本声明 |

判断标准一句话：**文档给事实，案例给写法，工程给可运行性**。三者冲突时，事实以文档为准，写法以最新样例为准，能不能跑以 `projects/` 为准。

> 参考：官方文档《[版本号格式调整说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/version-number-26)》｜本地缓存：`cache/official-docs/doccenter-release-notes/version-number-26.md`

## 6. 学习路线（资源维度）

| 阶段 | 书内 | 官方资源 | 产出 |
| --- | --- | --- | --- |
| 入门 | 1.1–1.8 | 入门 Codelab、`doccenter-getting-started/` | 能跑起第一个工程 |
| 设计 | 2.1–2.11 | `doccenter-ux-design/`、HarmonyOS Design | 设计稿 1:1 还原 |
| 开发 | 3A–3E | `doccenter-capabilities/`、`doccenter-references/` | Project L 的组件与能力 |
| 进阶 | 4.1–4.14 | `doccenter-architecture/`、`doccenter-app-quality/` | 性能与稳定性报告 |
| 复刻 | 5.0–5.8 | `samples/`、`projects/` | 可运行的独立工程 |
| 读源码 | 3.10、3.22 | `_mirror/`（OpenHarmony 镜像） | 阅读笔记与最小复现 |

## 7. 常见坑

| 现象 | 原因 | 解 |
| --- | --- | --- |
| 搜半天搜不到 | 直接全量 grep 500 MB | 用 `tools/find_docs.py`，先 `--tag` 再 `--cases` |
| 索引结果和磁盘不一致 | 缓存更新后没重建 | `build_search_index.py`，用 `--status --check` 确认 |
| 样例打不开、编不过 | `samples/` 是代码层镜像，缺图片与 rawfile | 按仓库 README 从 gitcode 拉整包 |
| 拿 OpenHarmony 文档当 HarmonyOS 官方 | 引用的是 `_mirror/` | 正文标注"OpenHarmony 镜像" |
| 统计数字和实际不符 | `samples/INDEX.md` 头部统计已过期 | 仓库维度看 `SAMPLES_INDEX.md` |
| 路径在别的机器打不开 | `HarmonyOS_Samples` 大小写与实际目录不一致 | 统一用小写目录名 `harmonyos_samples` |
| 引用了博客结论 | 博客只该当线索 | 回到官方文档或标准验证后再写 |

## 验收清单

- [ ] 能在 30 秒内说出"某个 API 怎么用"该查文档、Codelab 还是 samples
- [ ] 能独立跑通 `--tag` → `--cases` → 读文件这条链路
- [ ] 知道 `cache/official-docs/` 下至少 6 个目录各自装什么
- [ ] 能分清 `SAMPLES_INDEX.md`、`INDEX.md`、`ORG_INDEX.md`、`VERSION_AUDIT.md` 的用途
- [ ] 引用任何结论时，能给出官方链接 + 本地缓存路径
- [ ] 知道 `projects/` 与 `samples/` 的区别：一个能跑，一个只能读

## 练习

1. **检索**：用 `--tag` 找一个媒体类仓库，再用 `--cases` 在仓库内定位播放器相关文件，记录命令与耗时。
2. **核对**：挑一个你常用的 API，分别从 API 参考、Codelab、`samples/` 找依据，写一段 100 字结论并附三条路径。
3. **核对**：把 `samples/` 里某个仓库的 `build-profile.json5` 版本抄进一张表，对照 `VERSION_AUDIT.md` 检查是否一致。

## 自检

1. `samples/` 为什么不能直接编译？缺了什么？
2. `_mirror/` 与 `doccenter-*` 的区别是什么？引用时怎么标注？
3. `SAMPLES_INDEX.md` 和 `samples/INDEX.md` 哪个是权威清单？为什么？
4. 缓存更新后，索引不同步会出现什么现象？怎么修？
5. "官方文档没有、样例也没有"时，正文应该怎么写？

## 参考资料

| # | 主题 | 级别 | 来源 | 本地缓存 |
| --- | --- | --- | --- | --- |
| 1 | 所有 HarmonyOS 版本 | 官方 | [所有HarmonyOS版本](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion) | `doccenter-atomic-service/atomic-releasenotes.md` |
| 2 | 版本号格式 | 官方 | [版本号格式调整说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/version-number-26) | `doccenter-release-notes/version-number-26.md` |
| 3 | 构建配置 | 官方 | [工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app) | `doccenter-deveco-studio/ide-hvigor-build-profile-app.md` |
| 4 | 命令行构建 | 官方 | [搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-building-app) | `doccenter-deveco-studio/ide-command-line-building-app.md` |
| 5 | hdc | 官方 | [hdc](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hdc) | `doccenter-capabilities/hdc.md` |
| 6 | 官方 Codelab 清单 | 官方 | [Codelabs 门户](https://developer.huawei.com/consumer/cn/codelabsPortal/) | `_index/CODELABS_INDEX.md` |
| 7 | Codelab → 章节覆盖 | 本书 | — | `_index/CODELABS_BY_CHAPTER.md` |
| 8 | 样例能力标签 | 本书 | — | `samples/SAMPLES_INDEX.md` |
| 9 | 样例版本审计 | 本书 | — | `samples/VERSION_AUDIT.md` |
| 10 | 检索原理 | 本书 | — | `索引与检索.md` |

## 延伸阅读

- 版本与工具链怎么选：附录 C
- 怎么读一个 Sample：5.1；按能力域横向查样例：5.7
- 上架材料与合规：3.25、4.14
- 服务端与架构：配套教程《鲁班讲系统设计》`github.com/shgopher/luban`（分工见 0.7）
