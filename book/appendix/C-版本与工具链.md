# C. 版本与工具链

> 一句话：版本问题只有三个——**用哪套 SDK**（版本对照）、**这个包能装到哪台设备**（三个字段）、**手里的工具是不是同一代**（配套表）。三张表查完，"编不过 / 装不上 / 升级后行为变了"大多能直接定位。

## 你会得到什么

- 一张 API 版本 ↔ DevEco Studio ↔ 发布时间的对照表，并说清 26.0.1 能不能上生产；
- 一条版本号读取规则：26 起是 SemVer，之前是 `X.Y.Z(N)`；
- 一张 `compileSdkVersion` / `compatibleSdkVersion` / `targetSdkVersion` 分工表，和"先升谁、后升谁"的顺序；
- 26.0.0 配套工具链表：每个工具的精确版本、用途、查版本命令；
- 前置：1.2 能装能跑、3.26 跑过一次命令行构建。

## 1. 版本对照：先确定"这一代"

| API 版本 | DevEco Studio | 发布 | 官方建议 | 本书用法 |
| --- | --- | --- | --- | --- |
| 26.0.1 | 26.0.1（缓存快照为 Beta1，26.0.1.290） | 2026/11 | 按需使用；Beta 不可上架 | 只在尝鲜分支验证 |
| 26.0.0 | 26.0.0 Release（补丁 26.0.0.865，2026/10/31） | 2026/08 | 推荐使用 | **本书基线** |
| 6.1.1(24) | 6.1.1 Release | 2026/05 | 按需使用 | 存量项目维护 |
| 6.1.0(23) | 6.1.0 Release | 2026/04 | 按需使用 | 存量项目维护 |
| 6.0.2(22) | 6.0.2 Release | 2026/01 | 按需使用 | 存量项目维护 |
| 6.0.0(20) | 6.0.0 Release | 2025/09 | 推荐使用 | 旧基线，对照用 |
| 5.0.0(12) | 5.0.0 Release | 2024/10 | 新开发 NA，建议升到 6.0.0(20) | `compatibleSdkVersion` 的常见下限 |
| 3.1 / 4.0（API 9） | 3.1 Release | 2023/05 | NA | 本书不覆盖 |

两个容易踩的事实：

1. **HarmonyOS 7.0 的配套 API 版本是 26.0.0**，不是"API 7"；书里写"API 26"只是口语，配置字段必须写 `"26.0.0"`。
2. **26.0.1 的口径在缓存里不一致**：官方版本清单标它为 Release、DevEco Studio 26.0.1、2026/11/30，但配套说明文档仍是 26.0.1 Beta1（26.0.1.290）。按 Beta 的规则，它不能上架；要交付就留在 26.0.0。

选型只有三条：

- 新项目、要上架：`26.0.0`；
- 要用 26.0.1 的新特性：开独立分支，验证完再等 Release；
- 维护存量项目：不追新，先保 `compatibleSdkVersion` 不动。

> 参考：官方文档《[所有HarmonyOS版本](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion)》《[应用升级适配指导——向26.0.0升级](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/upgrade-adaptation)》｜本地缓存：`cache/official-docs/doccenter-atomic-service/atomic-releasenotes.md`、`cache/official-docs/doccenter-release-notes/upgrade-adaptation.md`、`cache/official-docs/doccenter-release-notes/overview-2601.md`

## 2. 版本号怎么读

| 时代 | 格式 | 例子 | 怎么读 |
| --- | --- | --- | --- |
| 26.0.0 起 | `X.Y.Z`（SemVer） | `26.0.0`、`26.0.1`、`26.1.0` | X 主版本：可能不兼容；Y 次版本：新功能、原则上兼容；Z 修订：修复与小改进 |
| 26.0.0 之前 | `X.Y.Z(N)` | `6.1.1(24)` | `6.1.1` 是 HarmonyOS 版本，`24` 是 OpenHarmony 底座 API level |

三条使用规则：

1. **大小顺序**：`26.0.0 > 6.1.1(24) > 6.1.0(23) > 6.0.2(22) > 6.0.1(21) > 6.0.0(20) > 5.1.1(19) > 5.1.0(18) > 5.0.5(17)`。跨格式比较时按这条官方顺序，不要按字符串排。
2. **配置写全**：`"26.0.0"` 合法，`"26"`、`26`（数值）在 26 起的工程里都不合法；26 之前 HarmonyOS 环境也是字符串，OpenHarmony 环境才是数值。
3. **设备上怎么查**：设置 → 点击设备名称 → 关于本机 → 看 API 版本；DevEco 里看 Help → About HarmonyOS SDK。

> 说明：文档里的"起始版本：24"是旧写法，"起始版本：26.0.0"是新写法，两者是同一套 API 的不同代际标注；读旧文档时按上表换算，但不要把一个旧格式值直接抄进 26 的工程配置。

> 参考：官方文档《[版本号格式调整说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/version-number-26)》｜本地缓存：`cache/official-docs/doccenter-release-notes/version-number-26.md`

## 3. 三个 SDK 字段：分工与写法

| 字段 | 回答什么问题 | 必选 | 默认值 | 写错的后果 |
| --- | --- | --- | --- | --- |
| `compatibleSdkVersion` | 这个包最低能装到哪个版本的设备 | 是 | 无 | 写高：老设备直接装不上；写低：要自己兜住新 API |
| `targetSdkVersion` | 以哪个版本的行为运行 | 否（建议配） | 等于 `compileSdkVersion` | 不配会跟着 IDE 一起漂移，行为变更失控 |
| `compileSdkVersion` | 用哪套 SDK 编译 | 否（HarmonyOS） | DevEco 内置 SDK | 手写成非内置版本，构建直接报错 |
| `compatibleSdkVersionStage` | API 12 的 beta 细分 | 否 | `beta1` | 只在 `compatibleSdkVersion` 为 API 12 时有效，高版本配了也没用 |
| `runtimeOS` | HarmonyOS 还是 OpenHarmony | 否 | — | 影响字段类型与 SDK 来源，混用会报类型错 |
| `arkTSVersion` | ArkTS 语法检查工具版本 | 否 | 最新 | 只影响检查规则，不影响运行时 |

四条判定规则：

1. **三个值必须满足 `compatible ≤ target ≤ compile`**，越界时构建报错；打 APP 包时，打包工具还会额外校验 HSP / HAP 的 `compatibleSdkVersion`。
2. **`compatibleSdkVersion` 是安装门槛，也是 API 兼容性检查的基线**：`apiCompatibilityCheck` 配 `warn`（默认）时，调用了高于 `compatible` 的 API 只告警；配 `error` 时直接构建失败（26.0.0 起支持）。
3. **`targetSdkVersion` 是行为开关**：行为变更只对 `target ≥ 变更版本` 的应用生效，不影响安装门槛。想临时恢复旧行为，调它，不要动 `compatible`。
4. **HarmonyOS 上 `compileSdkVersion` 不用手写**：写了只能等于当前 DevEco 配套的 SDK 版本；OpenHarmony 环境才必须显式配。

工程级 `build-profile.json5` 里，一段完整的 product 配置长这样：

```json5
// build-profile.json5（工程级）
{
  "app": {
    "products": [
      {
        "name": "default",
        "runtimeOS": "HarmonyOS",
        // 最低兼容到 HarmonyOS 5.0；这是安装门槛，不是"推荐版本"
        "compatibleSdkVersion": "5.0.0(12)",
        // 行为按 26 走；不写会默认等于 compileSdkVersion
        "targetSdkVersion": "26.0.0"
      }
    ]
  }
}
```

官方演示工程通常把两个字段都写成 `26.0.0`，因为它不承诺兼容老设备：

```json5
// samples/harmonyos_samples/guide-snippets/bmsSample/HapBin/build-profile.json5（节选）
"targetSdkVersion": "26.0.0",
"compatibleSdkVersion": "26.0.0",
"runtimeOS": "HarmonyOS",
```

抄配置时先问一句：**这个工程要不要装到老设备上？** 要，就把 `compatibleSdkVersion` 单独定；不要，就跟样例保持一致。

> 参考：官方文档《[工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hvigor-build-profile-app.md`｜样例：`samples/harmonyos_samples/guide-snippets/bmsSample/HapBin/build-profile.json5`

## 4. 升级顺序：先升工具，再升行为，最后才动门槛

| 步骤 | 动作 | 为什么在这个位置 |
| --- | --- | --- |
| 1 | DevEco Studio、SDK、Command Line Tools 升到同一版本 | 三者不同代，本地能编、CI 编不过 |
| 2 | 跑 API 变更助手（Tools → API Change Assistant） | 先拿到"哪些 API 有行为变更"的清单 |
| 3 | 升 `targetSdkVersion` 到新版本 | 行为变更在 target 隔离下生效，影响面可控 |
| 4 | 给新 API 加 `sdkApiVersion` 闸门 | 让同一份包在旧设备上走降级路径 |
| 5 | 新老设备真机回归 + 灰度 | 行为变更的坑只在真实设备上暴露 |
| 6 | 确认放弃老设备后，才升 `compatibleSdkVersion` | 门槛只能升不能降，升完就丢老用户 |

按"现象"反查该动哪个字段：

| 现象 | 先查 | 该动 |
| --- | --- | --- |
| 新 API 在旧设备上崩溃 | `sdkApiVersion` 闸门有没有 | 不改 `compatible`，加运行时判断 |
| 升级 IDE 后行为变了 | 该版本行为变更说明 | `targetSdkVersion`，必要时临时回退 |
| 老设备装不上 | 安装包的 `compatibleSdkVersion` | 调低门槛，重新验证 |
| 构建报"API 不存在" | `compileSdkVersion` / 内置 SDK | 升 SDK，不要硬写高版本号 |
| 本地能编、CI 失败 | 两边工具链版本 | 同步 Command Line Tools |
| 三方 HAR 打包校验失败 | HAR 的 `compatibleSdkVersion` | 让 HAR 的门槛 ≤ 主工程 |

> 参考：官方文档《[应用兼容性说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/app-compatibility)》《[应用升级targetSDKVersion兼容低版本指导](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/app-compatibility-upgrade)》｜本地缓存：`cache/official-docs/doccenter-release-notes/app-compatibility-upgrade.md`

## 5. 运行时判断：一份包兼容多代设备

```ts
// entry/src/main/ets/pages/Index.ets
import { deviceInfo } from '@kit.BasicServicesKit';

// 同一份 HAP 要跑在 5.0 和 26 上：新 API 必须带版本闸门
if (deviceInfo.sdkApiVersion >= 26) {
  // 只有 26 及以上才有的能力
} else {
  // 老设备走降级路径，功能可以少，但不能崩
}
```

两个版本号别混：

| 接口 | 含义 | 用在哪 |
| --- | --- | --- |
| `deviceInfo.sdkApiVersion` | OpenHarmony 底座 API level | 判断公共 API（文档标"起始版本：N"） |
| `deviceInfo.distributionOSApiVersion` | HarmonyOS 专有 API 版本 | 判断 HMS 侧接口（文档标"起始版本：M.F.S(N)"） |

`distributionOSApiVersion` 的换算是 `M*10000 + F*100 + S`：例如 `5.0.2(14)` 对应 `50002`。官方样例里两种判断都能找到：

- 底座判断：`samples/harmonyos_samples/guide-snippets/PerformanceAnalysisKit/HiAppEvent/EventSub/entry/src/main/ets/entryability/EntryAbility.ets`（`deviceInfo.sdkApiVersion >= 24`）
- 材质能力判断：`samples/harmonyos_samples/PixelMapImageEdit/entry/src/main/ets/pages/PictureEdit.ets`（`deviceInfo.sdkApiVersion > 23 && isEnableMaterial`）

> 参考：官方文档《[应用升级targetSDKVersion兼容低版本指导](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/app-compatibility-upgrade)》｜本地缓存：`cache/official-docs/doccenter-release-notes/app-compatibility-upgrade.md`

## 6. 工具链配套：一整组一起换

下表是 **DevEco Studio 26.0.0 Release（26.0.0.865）** 的配套版本：

| 工具 | 版本 | 用途 | 查版本 |
| --- | --- | --- | --- |
| DevEco Studio | 26.0.0.865 | IDE、预览器、模拟器、签名 | Help → About DevEco Studio |
| HarmonyOS SDK | 26.0.0 Release（OpenHarmony SDK 26.0.0.105） | 编译与 API | Help → About HarmonyOS SDK |
| Hvigor / hvigorw | 6.26.9 | 构建 | `hvigorw --version` |
| ohpm | 26.0.0.630 | 三方包管理 | `ohpm -v` |
| Node.js | 24.14.1 | Hvigor / ohpm 运行时 | `node -v` |
| Command Line Tools | 26.0.0.865 | 无 IDE 构建 | `codelinter -v`（同目录工具同理） |
| codelinter | 6.0.240 | ArkTS 静态检查 | `codelinter -v` |
| hstack | 6.1.0 | release 崩溃堆栈还原 | `hstack -v` |
| Emulator | 26.0.0.402 | 模拟器 | DevEco Device Manager |
| hdc | 3.2.0e（API 26.0.0 起） | 设备调试 | `hdc version` |
| modelVersion | 26.0.0 | 开发态版本号（`hvigor-config.json5` / `oh-package.json5`） | 看配置文件 |

六条命令自查整组：

```bash
# 在工程根目录执行；版本应与上表一致
hvigorw --version    # 6.26.9
ohpm -v              # 26.0.0.630
codelinter -v        # 6.0.240
hstack -v            # 6.1.0
hdc version          # 3.2.0e
node -v              # v24.14.1
```

两个补充：

- **换版本要整组换**。26.0.1 Beta1 的配套是 Hvigor 6.26.20、ohpm 26.0.1.220、Command Line 26.0.1.290、modelVersion 26.0.1；只升 IDE 不升 CLI，CI 产物和本地就不是同一套。
- **`modelVersion` 两处必须一致**：`hvigor-config.json5` 与工程级 `oh-package.json5` 不一致会报 `00303027`。

另有一个 **DevEco CLI**：把 HarmonyOS 工具集、知识库和 Skills 封成命令行，给 AI Agent（Cursor、OpenCode 等）调用。日常构建仍以 `hvigorw` / `ohpm` / `hdc` 为准，DevEco CLI 是上层封装，不是替代品。

> 参考：官方文档《[DevEco Studio 26.0.0 新增和增强特性](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/deveco-studio-new-features-2600)》《[命令行构建工具（hvigorw）](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-hvigor-commandline)》《[hdc](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hdc)》｜本地缓存：`cache/official-docs/doccenter-release-notes/deveco-studio-new-features-2600.md`、`cache/official-docs/doccenter-deveco-studio/ide-hmos-hvigor-commandline.md`、`cache/official-docs/doccenter-capabilities/hdc.md`、`cache/official-docs/doccenter-deveco-studio/ide-deveco-cli-overview.md`

## 7. 常见坑

| 现象 | 原因 | 解 |
| --- | --- | --- |
| `"26"` 配置报类型错 | 26 起字段是字符串且要写全 SemVer | 改成 `"26.0.0"` |
| 升级 IDE 后老代码行为变了 | `targetSdkVersion` 跟着默认值漂移 | 显式钉住 target，逐条核对行为变更 |
| 老设备提示"不兼容" | `compatibleSdkVersion` 被抬高 | 调回原值；门槛只能升不能降 |
| 本地构建通过，流水线失败 | CLI 与 IDE 不同版本 | 两边都升到配套表同一行 |
| 三方 HAR 打包失败 | HAR 的 `compatibleSdkVersion` 高于主工程 | 让 HAR 门槛 ≤ 主工程 |
| 新 API 在旧设备崩溃 | 只写了 `targetSdkVersion`，没写运行时闸门 | 用 `sdkApiVersion` 判断后再调用 |

## 验收清单

- [ ] 能说出 26.0.0 与 26.0.1 的差别，以及为什么交付留在 26.0.0
- [ ] 拿到 `6.1.1(24)`，能读出 HarmonyOS 版本与 OpenHarmony 底座 API level
- [ ] 能解释 `compatible` / `target` / `compile` 各自影响什么，并写出 `compatible ≤ target ≤ compile`
- [ ] 面对"升级后行为变了"，能判断该动 `target` 还是 `compatible`
- [ ] 能背出 26.0.0 配套的 Hvigor、ohpm、Command Line Tools 版本，并知道怎么查
- [ ] 能用 `sdkApiVersion` 给一段新 API 加降级路径

## 练习

1. **改造**：把 1.8 的工程 `targetSdkVersion` 从 `26.0.0` 临时改为 `5.0.0(12)`，记录哪些行为发生变化，再改回来。
2. **排错**：把 `compatibleSdkVersion` 改成 `6.0.0(20)` 后装到 5.0 设备，记录安装报错；再改回 `5.0.0(12)` 验证。
3. **扩展**：写一个 `scripts/check-toolchain.sh`，用 `hvigorw --version`、`ohpm -v`、`node -v` 与配套表比对，不一致就退出非零。

## 自检

1. `26.0.0` 与 `6.1.1(24)` 谁更新？依据是什么？
2. `compatibleSdkVersion` 和 `targetSdkVersion` 各自影响"能不能装"还是"怎么运行"？
3. 为什么 HarmonyOS 环境下不建议手写 `compileSdkVersion`？
4. `deviceInfo.sdkApiVersion` 与 `distributionOSApiVersion` 分别判断哪类 API？
5. 只升 IDE、不升 Command Line Tools，会出什么问题？

## 参考资料

| # | 主题 | 级别 | 来源 | 本地缓存 |
| --- | --- | --- | --- | --- |
| 1 | 所有 HarmonyOS 版本 | 官方 | [所有HarmonyOS版本](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion) | `doccenter-atomic-service/atomic-releasenotes.md` |
| 2 | 版本号格式调整 | 官方 | [版本号格式调整说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/version-number-26) | `doccenter-release-notes/version-number-26.md` |
| 3 | 工程级构建配置 | 官方 | [工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app) | `doccenter-deveco-studio/ide-hvigor-build-profile-app.md` |
| 4 | 兼容性与 target 升级 | 官方 | [应用升级targetSDKVersion兼容低版本指导](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/app-compatibility-upgrade) | `doccenter-release-notes/app-compatibility-upgrade.md` |
| 5 | 向 26.0.0 升级 | 官方 | [应用升级适配指导](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/upgrade-adaptation) | `doccenter-release-notes/upgrade-adaptation.md` |
| 6 | DevEco 26.0.0 配套工具 | 官方 | [DevEco Studio 新增和增强特性](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/deveco-studio-new-features-2600) | `doccenter-release-notes/deveco-studio-new-features-2600.md` |
| 7 | 26.0.0 版本概览 | 官方 | [版本概览](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-2600) | `doccenter-release-notes/overview-2600.md` |
| 8 | hvigorw 命令 | 官方 | [命令行构建工具（hvigorw）](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-hvigor-commandline) | `doccenter-deveco-studio/ide-hmos-hvigor-commandline.md` |
| 9 | hdc 与版本配套表 | 官方 | [hdc](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hdc) | `doccenter-capabilities/hdc.md` |
| 10 | codelinter | 官方 | [ArkTS/TS代码检查工具](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-codelinter) | `doccenter-deveco-studio/ide-command-line-codelinter.md` |
| 11 | hstack | 官方 | [堆栈解析工具](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-hstack) | `doccenter-deveco-studio/ide-command-line-hstack.md` |
| 12 | DevEco CLI | 官方 | [工具概述](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-deveco-cli-overview) | `doccenter-deveco-studio/ide-deveco-cli-overview.md` |

## 延伸阅读

- 装环境与第一个工程：1.2；工程结构与运行原理：1.3
- 命令行构建、签名与 CI：3.26；内测与灰度：3.27
- 版本升级后的行为变更怎么排：4.14 质量与发布、附录 B 错误码与排错手册
- 资源从哪查：附录 D 资源索引
