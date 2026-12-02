# A. 速查表

> 一句话：**手边只留三张表——装饰器（数据怎么动）、组件与属性（界面怎么搭）、API 场景索引（能力怎么接）。表回答「用哪个」，章回答「为什么」。**

## 你会得到什么

- 一张 V2 状态装饰器表：12 个装饰器的作用位置、起始版本、常见误用；
- 一张 V1 → V2 对照表：读存量代码时能逐行翻译；
- 一张「场景 → 组件」选型表，加一张通用属性分组表；
- 一张常用 API 场景索引：存储、网络、媒体、通知、权限、并发、导航；
- 一张工程命令表，一张高频坑位表（现象 → 原因 → 解）；
- 前置：1.4–1.6 能读能写页面，3.4 知道 V2 的「异步标脏」。

## 怎么用

1. 先按场景查表定位「用哪个组件 / 哪个 API」；
2. 再看表里的「坑」列，确认不是已知问题；
3. 最后按「章」列回原章读原理与完整代码——**速查表不替代章节，只替代翻目录**；
4. 版本列按本书基线 HarmonyOS 7 / API 26 标注，`12` 表示 API 12 起可用；表里没标版本的，是长期稳定的基础能力。

---

## 1. 装饰器速查（V2 为主）

### 1.1 状态管理 V2：12 个装饰器

| 装饰器 | 用在哪 | 一句话 | 起始 | 章 |
| --- | --- | --- | --- | --- |
| `@ComponentV2` | struct | 声明 V2 组件；V2 状态装饰器只能写在它里面 | 12 | 3.4 |
| `@Local` | 组件成员 | 组件内部状态，最小刷新单元 | 12 | 3.4 |
| `@Param` | 组件成员 | 外部输入，**只读**；父变则子更 | 12 | 3.4 |
| `@Once` | 配 `@Param` | 只接收初值，之后不再同步 | 12 | 3.4 |
| `@Event` | 组件成员（函数） | 把子组件的事件回传给父 | 12 | 3.4 |
| `@Provider` / `@Consumer` | 组件成员 | 跨层级双向同步，按别名匹配 | 12 | 3.4 |
| `@ObservedV2` + `@Trace` | class / 属性 | 深度观测；**两者必须配套** | 12 | 3.4 |
| `@Computed` | getter | 派生值缓存，依赖变才重算 | 12 | 3.4 |
| `@Monitor` | 方法 | 异步、合并监听，按「初值 vs 终值」判一次 | 12 | 3.4 |
| `@SyncMonitor` | 方法 | 同步、逐次监听，适合拦截与立即记录 | 23 | 3.4 |
| `@Type` | 类属性 | 给 `PersistenceV2` 标反序列化类型 | 12 | 3.4 |
| `@Require` | 配 `@Param` | 强制父组件必须传参 | 11 | 3.6 |

四条铁律：

1. V2 装饰器只认 `@ComponentV2`；`@ObservedV2` 类本身不依赖组件类型。
2. `@ObservedV2` 只表示「这个类可被观察」，真正观察属性的是 `@Trace`；单独用任一个都没有效果。
3. `@Param` 不能改；要改就 `@Event` 回传，让持有者改。
4. `@Computed` 里不改状态；`@Monitor` 里不做重活——它是异步回调，不是事务钩子。

### 1.2 结构与复用

| 装饰器 | 用在哪 | 一句话 |
| --- | --- | --- |
| `@Entry` | struct | 页面入口，与 `@ComponentV2` 一起用 |
| `@Builder` | 函数 | 轻量 UI 片段复用，适合「一段布局多处用」 |
| `@BuilderParam` | 组件成员 | 插槽：父组件把一段 UI 传进子组件 |
| `@ReusableV2` | struct | 组件复用，长列表回收场景收益最大（API 18 起） |
| `@Env` | 组件成员 | 只读环境变量：断点、窗口、字体缩放、布局方向（API 22 起） |
| `WithEnv` | 容器 | 给子树设置局部环境作用域（API 26 起） |
| `@CustomEnv` | 组件成员 | 自定义环境变量，配 `.customEnv()` 使用（API 26 起） |

### 1.3 V1 → V2 一行对照

| V1 | V2 | 读存量代码时记住 |
| --- | --- | --- |
| `@Component` | `@ComponentV2` | V2 组件里不能混写 V1 装饰器 |
| `@State` | `@Local` / `@Param @Once` | 内部状态用 `@Local`；只要初值用 `@Param @Once` |
| `@Prop` | `@Param` | V1 深拷贝，V2 传引用 |
| `@Link` | `@Param` + `@Event` | V2 没有双向绑定语法糖，自己拼 |
| `@ObjectLink` | `@Param` | V2 不再要求 `@Observed` |
| `@Observed` | `@ObservedV2` | V1 只看第一层，V2 配 `@Trace` 看深层 |
| `@Track` | `@Trace` | 属性级精确观察 |
| `@Provide` / `@Consume` | `@Provider` / `@Consumer` | 都按别名匹配 |
| `@Watch` | `@Monitor` / `@SyncMonitor` | 默认异步合并；要同步才用后者 |
| `AppStorage` | `AppStorageV2` | 应用级内存状态 |
| `PersistentStorage` | `PersistenceV2` | 落盘 UI 状态，配 `@Type` |
| `@Reusable` | `@ReusableV2` | 复用池语义不同，别照搬 |

### 1.4 最小可用：一个 V2 行组件 + 一个页面

```ts
// entry/src/main/ets/view/RecordRow.ets
@ObservedV2
export class RecordVM {
  id: number = 0;
  @Trace title: string = '';
  @Trace done: boolean = false;
}

@ComponentV2
export struct RecordRow {
  @Param @Require vm: RecordVM;
  @Event onToggle: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Text(this.vm.title)
        .fontSize(16)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)          // 只在 Row/Column/Flex 中生效
      Toggle({ type: ToggleType.Checkbox, isOn: this.vm.done })
        .onChange(() => this.onToggle())
    }
    .width('100%')
    .padding(12)
  }
}
```

```ts
// entry/src/main/ets/pages/RecordListPage.ets
@Entry
@ComponentV2
struct RecordListPage {
  @Local rows: RecordVM[] = [new RecordVM()];

  build() {
    List({ space: 8 }) {
      ForEach(this.rows, (row: RecordVM) => {
        ListItem() {
          RecordRow({
            vm: row,
            onToggle: () => { row.done = !row.done; }
          })
        }
      }, (row: RecordVM) => row.id.toString())   // key 用稳定 id，别用可变的 title
    }
    .width('100%')
    .height('100%')
    .padding(12)
  }
}
```

> 参考：官方文档《[状态管理V2装饰器](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/v2-state-management-decorator)》｜本地缓存：`cache/official-docs/doccenter-references/api_v2-state-management-decorator.md`；写法对照：`samples/HarmonyOS_Codelabs/status-management-v2/entry/src/main/ets/pages/Status.ets`。

---

## 2. 组件与属性速查

### 2.1 场景 → 组件

| 场景 | 首选 | 关键点 | 章 |
| --- | --- | --- | --- |
| 横竖排列 | `Column` / `Row` | `space` 管间距；`justifyContent` 主轴、`alignItems` 交叉轴 | 1.5 |
| 层叠 | `Stack` | `alignContent` 定九宫位置 | 1.5 |
| 复杂相对定位 | `RelativeContainer` | 子组件用 `alignRules` 互相锚定，避免嵌套地狱 | 2.3 |
| 弹性换行 | `Flex` | 必须给 `wrap`，否则只排一行 | 1.5 |
| 栅格 | `GridRow` / `GridCol` | 断点用 `breakpoints`，别手写 if | 2.3 |
| 单页滚动 | `Scroll` | **只能有一个子组件**，多个要包 `Column` | 1.5 |
| 长列表 | `List` + `ListItem` | 分组用 `ListItemGroup`；数据多必须 `LazyForEach` / `Repeat` | 3.5 |
| 二维网格 | `Grid` + `GridItem` | `columnsTemplate` 定列，`rowsTemplate` 留空可纵向滚 | 3.5 |
| 瀑布流 | `WaterFlow` + `FlowItem` | 不设 `columnsTemplate` 默认 1 列，多列必须写 | 3.5 |
| 轮播 | `Swiper` | 每个子组件是一页；`indicator` 控制指示点 | 1.5 |
| 页签 | `Tabs` + `TabContent` | `tabBar` 定标题；`barPosition` 切换上下 | 3.7 |
| 导航 | `Navigation` + `NavPathStack` | 二级页用 `NavDestination`；一个栈只绑一个 `Navigation` | 3.7 |
| 文本 | `Text` | `maxLines` + `textOverflow` 必须成对 | 1.5 |
| 输入 | `TextInput` / `TextArea` / `Search` | 富文本用 `RichEditor` | 2.6 |
| 选择 | `Checkbox` / `Radio` / `Toggle` / `Slider` | 单选成组要包 `RadioGroup` | 2.4 |
| 图片 | `Image` | `objectFit` 定裁剪；网络图配 `alt` 兜底 | 3.15 |
| 图标 | `SymbolGlyph` | 系统符号资源，随主题换色 | 2.2 |
| 进度 | `Progress` / `LoadingProgress` | 不确定时长用后者 | 2.4 |
| 浮层 | `bindSheet` / `bindMenu` / `bindContentCover` | 半模态用 `bindSheet`，别自己画蒙层 | 3.9 |
| 弹窗 | `CustomDialogController` / `promptAction` | 轻提示用 `promptAction.showToast` | 3.9 |
| 自绘 | `Canvas`；原生渲染用 `XComponent` | 高频刷新走 `XComponent` + Native | 3.10 |
| 视频 / 网页 | `Video` / `Web` | Web 要声明 `ohos.permission.INTERNET`；控制器在 `onControllerAttached` 之后才可用 | 3.21 |

### 2.2 通用属性五组

| 组 | 高频属性 | 说明与坑 |
| --- | --- | --- |
| 尺寸 | `width` `height` `size` `constraintSize` `aspectRatio` | 百分比相对父容器；`constraintSize` 是上下限，不是绝对值 |
| 布局 | `layoutWeight` `alignSelf` `flexGrow` `flexShrink` | `layoutWeight` 只在 Row/Column/Flex 生效；生效时忽略自身宽高 |
| 间距 | `padding` `margin` | `padding` 撑大自身，`margin` 推开邻居；两者都可传对象分边设置 |
| 位置与层级 | `position` `offset` `zIndex` | `position` 相对父容器左上角，不占布局空间 |
| 边框与背景 | `border` `borderRadius` `backgroundColor` `linearGradient` | 圆角裁剪图片要加 `clip(true)` |
| 视效 | `opacity` `blur` `backdropBlur` `shadow` | 大面积 `blur` 掉帧，优先用系统材质（2.11） |
| 交互 | `enabled` `focusable` `hitTestBehavior` `stateStyles` | 不可点用 `enabled(false)`，别用透明遮罩 |
| 文本 | `fontSize` `fontWeight` `fontColor` `textAlign` `lineHeight` | 最大字号随系统字体缩放变化，布局留余量 |
| 动画 | `animation` `transition` + `animateTo` | 属性动画改属性即可；转场用 `transition` |

### 2.3 列表与滚动选型

| 组件 | 适合 | 关键配置 | 典型坑 |
| --- | --- | --- | --- |
| `Scroll` | 内容不固定、整页滚动 | 单个子组件 | 里面套 `List` 时，`List` 不给宽高会退化成全量加载 |
| `List` | 单列、数量大、要分组 | `LazyForEach` / `Repeat`、`cachedCount`、`ListItemGroup` | 用 `ForEach` 全量建节点，千条必卡 |
| `Grid` | 等宽二维、可拖动排序 | `columnsTemplate`、`layoutOptions` | 高度交给 `GridItem`，别写死容器 |
| `WaterFlow` | 不等高、双列瀑布 | `columnsTemplate`、`FlowItem` | 不设 `columnsTemplate` 默认 1 列，多列必须写 |
| `Swiper` | 少量整页切换 | `loop`、`indicator`、`duration` | 子页超多时别用 `Swiper` |
| `Repeat` | 需要虚拟滚动 + 复用 | `.virtualScroll()`（API 18 起） | 数据源必须可观察（`@Local` / `@Trace` 数组），否则改了不刷新 |

> 参考：官方文档《[ArkTS组件](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkui-declarative-comp)》《[布局与边框](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/layout-property)》｜本地缓存：`cache/official-docs/doccenter-references/api_arkui-declarative-comp.md`、`cache/official-docs/_ssr/harmonyos-references/layout-property.md`。

---

## 3. 常用 API 按场景索引

| 场景 | 入口（import） | 关键调用 | 前置 / 权限 | 章 |
| --- | --- | --- | --- | --- |
| 本地键值 | `preferences`（`@kit.ArkData`） | `getPreferencesSync` → `putSync` → `flush` | `putSync` 只进内存，必须 `flush` | 3.13 |
| 关系库 | `relationalStore`（`@kit.ArkData`） | `getRdbStore` → `executeSql` → `query` | 升表版本走 `version`，别删库 | 3.13 |
| 文件 | `fileIo`（`@kit.CoreFileKit`） | `openSync` / `writeSync` / `readTextSync` | 目录用 `context.filesDir` | 3.13 |
| HTTP | `rcp`（`@kit.RemoteCommunicationKit`） | `rcp.createSession().get/post` | `ohos.permission.INTERNET`；session 要关 | 3.14 |
| HTTP（旧） | `http`（`@kit.NetworkKit`） | `createHttp` → `request` | 新项目优先 RCP | 3.14 |
| 图片解码 | `image`（`@kit.ImageKit`） | `createImageSource` → `createPixelMap` | 大图先按目标尺寸采样 | 3.15 |
| 相册 | `photoAccessHelper`（`@kit.MediaLibraryKit`） | `PhotoViewPicker` / `getAssets` | `PhotoViewPicker` 免权限；直接读资产才要 `READ_IMAGEVIDEO` | 3.15 |
| 相机 | `camera`（`@kit.CameraKit`） | `getCameraManager` → `createCameraInput` | `ohos.permission.CAMERA` | 3.15 |
| 音视频 | `media`（`@kit.MediaKit`） | `createAVPlayer` → `prepare` → `play` | 状态机驱动，别跳步 | 3.15 |
| 通知 | `notificationManager`（`@kit.NotificationKit`） | `requestEnableNotification` → `publish` | 开关默认关，只弹一次 | 3.16 |
| 卡片 | `formProvider`（`@kit.FormKit`） | `updateForm` | 卡片进程与主进程分离 | 3.16 |
| 权限 | `abilityAccessCtrl`（`@kit.AbilityKit`） | `createAtManager` → `requestPermissionsFromUser` | 拒绝后不得退出应用 | 3.17 |
| 并发 | `taskpool`（`@kit.ArkTS`） | `taskpool.execute(@Concurrent fn)` | 不碰 UI、不用 AppStorage | 3.2 |
| 日志 | `hilog`（`@kit.PerformanceAnalysisKit`） | `hilog.info(domain, tag, fmt)` | 域名与 tag 团队统一 | 1.7 |
| 页面路由 | `NavPathStack`（`@kit.ArkUI`） | `pushPathByName` / `pop` | 一个 `Navigation` 绑一个栈 | 3.7 |
| 拉起他应用 | `common.UIAbilityContext` | `startAbility(want)` | 目标 ability 必须可导出 | 3.12 |
| 后台长时任务 | `backgroundTaskManager`（`@kit.BackgroundTasksKit`） | `startBackgroundRunning` | `ohos.permission.KEEP_BACKGROUND_RUNNING` | 3.18 |
| 剪贴板 | `pasteboard`（`@kit.BasicServicesKit`） | `getSystemPasteboard().setData` | 用 `shareOption` 限制范围，`localOnly` 会被它覆盖 | 3.9 |
| 加密 | `cryptoFramework`（`@kit.CryptoArchitectureKit`） | `createSymKeyGenerator` | 密钥别硬编码 | 3.17 |
| 分布式 KV | `distributedKVStore`（`@kit.ArkData`） | `createKVManager` | 同账号 + 组网 | 3.19 |

### 3.1 存储选型：先问「多大、要不要查」

| 方案 | 数据量 | 能力 | 不合适 |
| --- | --- | --- | --- |
| `Preferences` | 几十条以内 | 键值、同步读 | 存列表、频繁写（每次 `flush` 全量落盘） |
| `relationalStore` | 万级以上 | SQL、事务、索引 | 只存一两个开关 |
| `distributedKVStore` | 中等 | 跨设备同步 | 单机应用，白付同步成本 |
| `fileIo` | 任意 | 大文件、导出 | 需要按条件查询的结构化数据 |

> 参考：官方文档《[应用数据持久化概述](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/app-data-persistence-overview)》《[通过用户首选项实现数据持久化](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/data-persistence-by-preferences)》｜本地缓存：`cache/official-docs/doccenter-capabilities/app-data-persistence-overview.md`、`cache/official-docs/doccenter-capabilities/data-persistence-by-preferences.md`。

---

## 4. 工程命令速查

| 命令 | 用途 | 备注 |
| --- | --- | --- |
| `ohpm install --all` | 装工程与所有模块依赖 | 比逐模块 `install` 稳 |
| `hvigorw clean --no-daemon` | 清理构建产物 | CI 必加 `--no-daemon` |
| `hvigorw assembleHap --mode module -p product=default -p buildMode=release` | 出 HAP | 产物在 `entry/build/default/outputs/` |
| `hvigorw assembleApp --mode project -p product=default -p buildMode=release` | 出可上架 APP | 需要签名配置 |
| `hvigorw onDeviceTest -p module=entry -p coverage=true -p device=<SN>` | 真机仪器测试 | 机器必须能 `hdc` 看到设备 |
| `hdc list targets` | 列设备 | 多设备时先取 SN |
| `hdc -t <SN> file send <hap> data/local/tmp/app.hap` | 推包 | 目标目录必须可写 |
| `hdc -t <SN> shell bm install -p data/local/tmp/app.hap` | 安装 | 未签名包会失败 |
| `hdc shell aa start -a EntryAbility -b <bundle> -m entry` | 启动 | 参数与 `module.json5` 对齐 |
| `hdc hilog \| grep <tag>` | 抓日志 | 先 `hdc shell hilog -r` 清缓冲 |
| `codelinter` | 静态检查 | 规则在 `code-linter.json5` |
| `hap-sign-tool sign-app` | 命令行签名 | 需要 `.p12`、`.cer`、`.p7b` |

> 参考：官方文档《[搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-command-line-building-app)》《[Hvigor 常用命令](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-hvigor-commandline)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hmos-command-line-building-app.md`、`cache/official-docs/doccenter-deveco-studio/ide-hmos-hvigor-commandline.md`；完整脚本见 3.26。

---

## 5. 高频坑位

| 现象 | 原因 | 解 |
| --- | --- | --- |
| 同一事件里改完 `@Local`，紧接着读 `@Computed`、等 `@Monitor`，还是旧值 | V2 异步标脏：`@Computed` 与 `@Monitor` 在本轮事件结束后才跑 | 同一段逻辑内直接算，别依赖回调时序；确需同步拦截才用 `@SyncMonitor` |
| `@ObservedV2` 类属性变了，UI 不动 | 属性漏了 `@Trace` | 类与属性必须配对 |
| 列表滑到几百条就掉帧 | `ForEach` 全量建节点 | 换 `LazyForEach` / `Repeat`，key 用稳定 id |
| 设置项重启后丢失 | `putSync` 后没 `flush` | 写完必须 `await flush()` |
| 通知一条都收不到 | 应用通知开关默认关闭 | 首次调用 `requestEnableNotification`，并判断返回值 |
| 拒绝权限后应用直接退出 | 权限结果没判断就调能力 | 拒绝走降级路径，不得 `terminateSelf()` |
| 网络请求越跑越慢，最后抛 `1007900994` | `rcp` session 没关，上限 1024 | 用完 `session.close()` |
| 圆角容器里的图片直角露在圆角外 | 只设了 `borderRadius`，子组件没被裁剪 | 加 `.clip(true)`，图片本身用 `objectFit` 控制填充 |

> 参考：官方文档《[通过用户首选项实现数据持久化](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/data-persistence-by-preferences)》《[状态管理V1和V2更新机制差异](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-update-difference)》｜本地缓存：`cache/official-docs/doccenter-capabilities/data-persistence-by-preferences.md`、`cache/official-docs/doccenter-capabilities/arkts-v1-v2-update-difference.md`。

---

## 验收清单

- [ ] 能说出 12 个 V2 状态装饰器各自解决什么问题，并指出至少 3 组「配错就失效」的组合
- [ ] 拿到一段 V1 代码，能逐行翻成 V2 且不改变行为
- [ ] 给定一个界面需求，能在 30 秒内选出容器组件并说出关键属性
- [ ] 能解释 `List` 为什么必须配 `LazyForEach` / `Repeat`，以及 key 为什么不能用可变字段
- [ ] 从「要存设置项」到「要存一万条记录」，能选出 `Preferences` / `RDB` / 文件
- [ ] 能在无 IDE 的机器上跑通「装依赖 → 构建 → 安装 → 抓日志」四条命令
- [ ] 表里任意一条坑，能说出触发条件与修复方式

## 练习

1. **改造**：把 1.8 的 `ForEach` 列表换成 `Repeat` + `.virtualScroll()`，用 5000 条 Mock 数据对比首帧耗时。
2. **排错**：故意去掉 `@Trace`、去掉 `flush`、把 `List` 换成 `Scroll` 套 `ForEach`，分别记录现象与日志。
3. **扩展**：给这张表补一列「我的项目里在哪用」，把 20 行 API 索引缩到真正用到的 8 行。

## 自检

1. `@Param` 为什么不能直接赋值？正确的改法是什么？
2. `@Computed` 和 `@Monitor` 谁先执行？各自能不能改状态？
3. `layoutWeight` 在 `Stack` 里为什么不生效？
4. `Preferences` 的 `putSync` 与 `flush` 各自做了什么？
5. `requestEnableNotification` 第二次调用为什么不再弹窗？
6. `rcp` session 不关会怎样？上限是多少？

## 参考资料

| # | 主题 | 级别 | 来源 | 本地缓存 |
| --- | --- | --- | --- | --- |
| 1 | 状态管理 V2 装饰器 | 官方 | [状态管理V2装饰器](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/v2-state-management-decorator) | `doccenter-references/api_v2-state-management-decorator.md` |
| 2 | 状态管理概述 | 官方 | [状态管理概述](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-state-management-overview) | `doccenter-capabilities/arkts-state-management-overview.md` |
| 3 | V1/V2 更新机制差异 | 官方 | [状态管理V1和V2更新机制差异](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-update-difference) | `doccenter-capabilities/arkts-v1-v2-update-difference.md` |
| 4 | ArkTS 组件总览 | 官方 | [ArkTS组件](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkui-declarative-comp) | `doccenter-references/api_arkui-declarative-comp.md` |
| 5 | 布局与边框属性 | 官方 | [布局与边框](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/layout-property) | `_ssr/harmonyos-references/layout-property.md` |
| 6 | 数据持久化 | 官方 | [应用数据持久化概述](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/app-data-persistence-overview) | `doccenter-capabilities/app-data-persistence-overview.md` |
| 7 | 命令行构建 | 官方 | [搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-command-line-building-app) | `doccenter-deveco-studio/ide-hmos-command-line-building-app.md` |

## 延伸阅读

- 数据怎么动：3.4 状态管理 V2、3.5 渲染控制与列表性能
- 界面怎么搭：1.5 ArkUI 速成、2.3 布局与栅格、3.7 导航与路由
- 能力怎么接：3.13 数据管理、3.14 网络、3.16 通知与卡片
- 下一节：附录 B 错误码与排错手册
