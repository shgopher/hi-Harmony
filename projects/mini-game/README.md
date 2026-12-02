# 方块守卫 Mini Game：渲染性能 + 输入复刻工程

对应《鸿蒙应用开发实战：从入门到精通》**5.6 复刻 D：小游戏（渲染性能 + 输入）**。

这是一个独立、可单独打开的 HarmonyOS 工程，不依赖 Project L，也不包含任何业务数据。它把 3D.6 的 60fps 骨架扩成一台**能玩、能暂停、能通关、能存档、能用手柄**的小游戏，重点验证四件事：

1. 高速球不会穿过砖块或挡板；
2. 触屏、键盘、手柄三路输入归一到同一套逻辑；
3. 每帧不分配，帧率可测、可降级；
4. 退出、切后台、暂停都不会丢分或让球瞬移。

---

## 1. 一条链：一帧里发生什么

```text
DisplaySync on('frame') → 累积 dt
  └─ while (accumulator >= 1/60)
      └─ GameWorld.step(1/60)          纯逻辑：输入 → 挡板 → 扫掠 → 砖块 → 事件位
          ├─ Paddle.update()           只认 axis / targetX
          ├─ moveBall()                取最早命中，反弹，剩余时间继续
          ├─ ParticlePool.update()     纯表现，池满即丢
          └─ SfxFlag  |= 命中/失命/清关
  └─ GameRenderer.draw(ctx, world)     静态层贴图 + 实体 + HUD
  └─ 页面读 SfxFlag → SoundPool.play() 逻辑不认识音频
  └─ 值变了才同步 @Local → 覆盖层（不参与每帧）
```

反方向（切后台）：

```text
onPageHide
  └─ stopLoop()            停 DisplaySync，lastNs 清零
  └─ world.pause()         状态置 Paused，回来由玩家点“继续”
      └─ 覆盖层 onClick → primaryAction()
          └─ world.togglePause() → startLoop()
```

**真源只有一个**：`GameWorld.state`。覆盖层、Canvas、音频都只是它的投影。

---

## 2. 工程结构

```text
projects/mini-game/
├── AppScope/                              应用级配置与图标
├── build-profile.json5                    compatibleSdkVersion 26.0.0
├── entry/src/
│   ├── main/
│   │   ├── module.json5                   无任何权限申请
│   │   ├── ets/
│   │   │   ├── entryability/EntryAbility.ets   全屏窗口 + 加载页面
│   │   │   ├── pages/Index.ets                 循环、输入、覆盖层、存档触发
│   │   │   └── game/
│   │   │       ├── GameConfig.ets               常量、状态机、事件位
│   │   │       ├── GameTypes.ets                实体、池、视口、扫掠函数
│   │   │       ├── Levels.ets                   3 关纯数据
│   │   │       ├── GameWorld.ets                纯逻辑（可单测）
│   │   │       ├── GameRenderer.ets             精灵 + Canvas 绘制
│   │   │       ├── Sfx.ets                      SoundPool 短音
│   │   │       └── BestScore.ets                Preferences 最佳分
│   │   └── resources/rawfile/sfx/              5 个 wav（脚本生成的提示音）
│   └── test/                                   8 条逻辑单测（不依赖设备）
└── README.md
```

分层规则：视图只调 `GameWorld` 的公开方法；逻辑不 import 任何 `@kit.*`；渲染只读世界；音频与存档由页面驱动。

---

## 3. 复刻路线与对应文件

| 阶段 | 你要做的事 | 主要文件 | 验收 |
| --- | --- | --- | --- |
| 1. 骨架 | 固定步长 + DisplaySync + 设计分辨率 | 3D.6、`Index.ets`、`GameConfig.ets` | 60fps，切页不瞬移 |
| 2. 实体与关卡 | 砖块池、关卡数据、命数、分数 | `GameTypes.ets`、`Levels.ets`、`GameWorld.ets` | 3 关可通，分数正确 |
| 3. 碰撞 | 扫掠 + 法线反弹 + 多次命中 | `GameTypes.sweepPointToRect`、`GameWorld.moveBall` | 900vp/s 不穿砖 |
| 4. 输入 | 触屏 / 键盘 / 手柄归一 | `Index.onTouchEvent/onKey/onAxis` | 三路都能玩，焦点不跳 |
| 5. 表现 | 精灵、粒子、音效 | `GameRenderer.ets`、`Sfx.ets` | 无声也可玩，有音不卡 |
| 6. 流程 | 暂停、清关、结束、最佳分 | `Index.syncHud`、`BestScore.ets` | 杀进程后最佳分还在 |
| 7. 验收 | Profiler + 10 分钟 | 真机 | 第 7 节清单 |

---

## 4. 运行

### 4.1 环境

- DevEco Studio 6.1+，HarmonyOS SDK 26.0.0
- 真机优先：手柄、触屏、后台行为在模拟器上不完整

### 4.2 已验证

- 2026-12-02：DevEco 自带 hvigor 6.26.22 + HarmonyOS SDK 26.0.0 执行 `assembleHap`，**编译通过**（无签名 HAP，产物未入库）。
- 2026-12-02：`hvigorw test`，`GameWorld.test.ets` **8/8 通过**（仅纯逻辑，不依赖设备）。
- **未做**：真机安装与手感验收、Profiler 帧率实测、手柄实机联调。这三项按第 7 节清单在真机上完成。

### 4.3 打开与签名

1. DevEco Studio → `File > Open`，选择本目录 `projects/mini-game`；
2. 等待 Sync（只有 `@ohos/hypium` 一个测试依赖）；
3. `File > Project Structure > Signing Configs` 勾选自动签名；
4. 选 `entry` 模块 Run。

### 4.4 本地单测

`entry/src/test/List.test.ets` 右键 → `Run 'List.test'`，或命令行（首次先装测试依赖）：

```bash
ohpm install
hvigorw --mode module -p module=entry@default -p product=default test --no-daemon
```

---

## 5. 操作方式

| 输入 | 操作 | 实现位置 |
| --- | --- | --- |
| 触屏 | 左右拖动挡板；点一下发球 | `onTouchEvent` |
| 键盘 | `←/→` 或 `A/D` 移动，`空格/回车` 发球，`Esc` 暂停 | `onKey` |
| 手柄 | 左摇杆 / 十字键移动，`A` 发球，`START` 暂停 | `onAxis` / `onKey` + `focusScopeId` |
| 鼠标（PC） | 拖动等同触屏 | 触屏事件同一入口 |

覆盖层（开始、暂停、清关、结束）统一由根节点 `onClick` 处理；Canvas 只在 `Playing` 时接管触摸，避免一次点击触发两次动作。

---

## 6. 设计取舍（刻意这么写）

| 取舍 | 原因 |
| --- | --- |
| 逻辑固定 1/60，不跟随真实帧率 | 手感与机型无关，慢机变慢而不瞬移 |
| 碰撞用扫掠，不用“每帧判重叠” | 高速下不漏检，且同一帧多次命中顺序确定 |
| 实体全部池化，`step()` 零 `new` | 避免 Young GC 把 16.7ms 预算吃掉 |
| 音效走 SoundPool，不走 AVPlayer | 短音要低延迟、可混音；AVPlayer 是长音频 |
| 逻辑只写 `SfxFlag` 事件位 | 音频失败不影响玩法，逻辑可单测 |
| 最佳分用 Preferences | 一个整数不值得上 RDB |
| HUD 画在 Canvas，不绑 `@Local` | 每帧改 UI 状态 = 每帧重渲染 |
| 精灵尺寸 = 碰撞尺寸 | 视觉与判定不一致是最难查的手感 bug |

---

## 7. 验收清单（真机）

- [ ] 开始 → 游玩 → 暂停 → 继续 → 清关 → 结束 → 重开，全流程无卡死；
- [ ] 触屏抬手后挡板停止，不会持续滑向最后触点；
- [ ] 键盘 `←/→` 按下移动、松开停止；
- [ ] 手柄摇杆与十字键都能移动，方向键不会把焦点移出游戏；
- [ ] 手柄 `A` 发球，`START` 暂停/继续；
- [ ] 切到其他页面再回来，球与挡板位置连续；
- [ ] 切后台 5 秒再回来，暂停覆盖层出现，分数不丢；
- [ ] 清关后进入下一关，第 3 关结束显示通关；
- [ ] 强杀应用后重开，最佳分仍在；
- [ ] Frame 模板 `AppDeadlineMissed` 为 0，平均帧率 ≥ 55fps；
- [ ] 连续玩 10 分钟，无周期性卡顿、无明显发热降频；
- [ ] `GameWorld.step()` 内无 `new`、无 `push`、无字符串拼接。

```text
机型：__________        系统版本：__________        测试时长：______ 分钟
期望帧率：60fps        平均帧率：______ fps      达标线（91.7%）：55fps
AppDeadlineMissed：______ 次    RenderDeadlineMissed：______ 次
最差一次卡顿：______ ms，当时在做什么：__________
手柄型号：__________    轴值原始范围：__________
```

---

## 8. 已知边界（刻意没做）

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| 震动反馈 | 未做 | 需 `@kit.SensorServiceKit` 的 vibrator + 权限，属于可选表现层 |
| 背景音乐 | 未做 | 短音用 SoundPool，长音频应走 AVPlayer + 音频焦点（见 5.3） |
| 关卡编辑器 | 未做 | `Levels.ets` 已是纯数据，可扩成 JSON + 资源加载 |
| 云存档 / 排行榜 | 未做 | 需服务端与账号，属于 3E 的能力域 |
| 超帧 / 超分 | 未做 | 2D Canvas 用不上，见 3D.6 第 8.4 节 |
| 快游戏分发 | 未做 | 快游戏是 JS + `.rpk` 的另一条线，不是 ArkTS HAP |
| 商业引擎路线 | 不涉及 | 3D/中重度按官方适配走团结引擎、Cocos Creator 等；选型见 5.6 第 9.4 节 |

---

## 9. 参考

- 官方文档《[@ohos.graphics.displaySync (可变帧率)](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-graphics-displaysync)》：`cache/official-docs/doccenter-references/api_js-apis-graphics-displaysync.md`
- 官方文档《使用画布绘制自定义图形 (Canvas)》：`cache/official-docs/doccenter-capabilities/arkts-drawing-customization-on-canvas.md`
- 官方文档《支持游戏手柄输入事件》：`cache/official-docs/doccenter-capabilities/arkts-interaction-development-guide-gamepad.md`
- 官方文档《使用SoundPool播放短音频(ArkTS)》：`cache/official-docs/doccenter-capabilities/using-soundpool-for-playback.md`
- 官方文档《通过用户首选项实现数据持久化 (ArkTS)》：`cache/official-docs/doccenter-capabilities/data-persistence-by-preferences.md`
- 官方案例 `samples/harmonyos_samples/guide-snippets/ArkUISample/InterAction/entry/src/main/ets/pages/gamepad/GamepadSample.ets`
- 官方案例 `samples/harmonyos_samples/guide-snippets/ArkGraphics2D/DisplaySync/entry/src/main/ets/DisplaySync/CustomDrawDisplaySync.ets`

> 书本章节里有逐段代码解释、踩坑表与验收方法，本 README 只做工程导航。
