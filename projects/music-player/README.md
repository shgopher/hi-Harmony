# Music Player Demo：媒体深水区复刻工程

对应《鸿蒙应用开发实战：从入门到精通》**5.3 复刻 A：音乐播放器（媒体深水区）**。

这是一个独立、可单独打开的 HarmonyOS 工程，不依赖 Project L，也不包含任何业务数据。目标不是做一个音乐产品，而是把一条**从按钮到系统播控**的完整链路固定下来：AVPlayer 状态机、播放队列与模式、音频焦点、后台长时任务、AVSession 播控、歌词同步、音质切换。

---

## 1. 先看链路：一次「点播放」到底经过谁

```text
Index.queueItem.onClick
  └─ PlayerService.playAt(index)              业务入口：只认 index
      └─ open(index, autoPlay)                资源加载
          ├─ ensureIdlePlayer()               stop → reset，失败则重建
          ├─ resourceManager.getRawFd()        rawfile → fd
          ├─ player.fdSrc = { fd, offset, length }
          ├─ parseLrc(rawfile)                歌词只解析一次
          └─ AvSessionAdapter.syncMetadata()  标题/歌手/封面/歌词/时长
               └─ AVPlayer stateChange
                    ├─ initialized → prepare()
                    └─ prepared
                        ├─ pendingSeek? seek()
                        └─ pendingPlay? play()
                             ├─ BackgroundTask.start(AUDIO_PLAYBACK)
                             └─ AvSessionAdapter.syncState()
                                  └─ 通知栏 / 锁屏 / 播控中心
```

反方向（锁屏点暂停）走的是同一条主干：

```text
播控中心 / 耳机线控
  └─ AVSession on('pause')
      └─ AvSessionAdapter
          └─ PlayerService.pause()
              └─ AVPlayer.pause()
                  └─ stateChange('paused')
                      ├─ BackgroundTask.stop()
                      └─ AVSessionAdapter.syncState()  →  播控中心刷新
```

**关键点：卡片、通知、锁屏都不是第二套播放器。** 它们只发命令 / 读状态，真正的状态只在 `PlayerService` 与 `AVPlayer` 这一份。

---

## 2. 工程结构

```text
projects/music-player/
├── AppScope/                         应用级配置与图标
├── build-profile.json5               compatibleSdkVersion 26.0.0
├── hvigor/hvigor-config.json5
├── entry/
│   ├── build-profile.json5
│   └── src/
│       ├── main/
│       │   ├── module.json5          后台模式 audioPlayback + KEEP_BACKGROUND_RUNNING
│       │   ├── ets/
│       │   │   ├── entryability/EntryAbility.ets   注入 context，退出时 release
│       │   │   ├── pages/Index.ets                 队列页 + 迷你播放条
│       │   │   ├── pages/PlayerPage.ets            播放页：封面、歌词、进度、模式、音质
│       │   │   ├── view/MiniPlayerBar.ets          只读状态 + 发命令
│       │   │   ├── view/LyricView.ets              当前行高亮 + 自动滚动
│       │   │   ├── player/
│       │   │   │   ├── PlayerService.ets           唯一编排层（状态机/队列/焦点/音质）
│       │   │   │   ├── PlayerStore.ets             @ObservedV2 + @Trace 的 UI 数据源
│       │   │   │   ├── AvSessionAdapter.ets        元数据 / 控制命令 / 播放状态
│       │   │   │   ├── BackgroundTask.ets          长时任务，幂等 start/stop
│       │   │   │   ├── LyricParser.ets             纯函数 LRC 解析 + 二分定位
│       │   │   │   └── PlaybackHost.ets            播放器 ↔ 播控的解耦接口
│       │   │   ├── model/                          Song / PlayMode / 演示队列
│       │   │   └── common/                         上下文、日志、资源读取、格式化
│       │   └── resources/rawfile/                   3 首演示音频（64k / 128k）+ 3 份 LRC
│       └── test/                                    LyricParser 本地单测
└── README.md
```

分层只有四层，**不要跨层调用**：

| 层 | 文件 | 允许做什么 | 不允许做什么 |
| --- | --- | --- | --- |
| 视图 | `pages/`、`view/` | 读 `PlayerStore`，调 `PlayerService` 的公开方法 | 直接碰 `AVPlayer` / `AVSession` |
| 编排 | `PlayerService` | 状态机、队列、切歌、seek、音质 | 写 UI 布局 |
| 适配 | `AvSessionAdapter`、`BackgroundTask` | 与系统能力对接 | 决定下一首是谁 |
| 模型 | `Song`、`PlayMode`、`PlayerStore` | 数据形状与可观测状态 | 发系统调用 |

---

## 3. 七条链，分别看哪个文件

| # | 链路 | 入口 | 核心文件 | 验收现象 |
| --- | --- | --- | --- | --- |
| 1 | 播放/暂停/seek | 播放键、进度条 | `PlayerService.play/pause/seek` | 状态机不越级；`Operation not allowed` 不出现 |
| 2 | 队列与模式 | 上一首/下一首/模式键 | `PlayerService.moveNext/handleCompleted` | 顺序、列表循环、单曲、随机四种行为正确 |
| 3 | 音频焦点 | 来电/其他应用起播 | `PlayerService.onAudioInterrupt` | 来电暂停，挂断恢复；手动暂停不被误恢复 |
| 4 | 后台任务 | 播放/暂停 | `BackgroundTask` + `module.json5` | 退后台、锁屏继续播；暂停后任务取消 |
| 5 | 系统播控 | 锁屏/通知/耳机线控 | `AvSessionAdapter` | 元数据正确、进度一致、按键可控 |
| 6 | 歌词同步 | `timeUpdate` | `LyricParser` + `LyricView` | 当前行高亮，滚动跟手，seek 后立即对齐 |
| 7 | 音质切换 | 右上角音质胶囊 | `PlayerService.setQuality` | 换源后回到原位置，播放状态不丢 |

---

## 4. 运行

### 4.1 环境

- DevEco Studio 6.1+，HarmonyOS SDK 26.0.0
- 真机优先（后台、锁屏、播控、音频焦点在模拟器上不完整）

### 4.2 已做的验证

- 2026-12-02：用 DevEco Studio 自带 hvigor 6.26.22 + HarmonyOS SDK 26.0.0 执行 `assembleHap`，**编译通过**；`test` 任务本地单测 **4/4 通过**（unsigned HAP 约 2.1 MB，产物未入库，`.gitignore` 已排除构建目录）。
- 未做：真机安装、锁屏/来电/耳机线控实测。这几项需要在真机上按第 6 节清单逐条走。

### 4.3 打开与签名

1. DevEco Studio → `File > Open`，选择本目录 `projects/music-player`；
2. 等待 Sync 完成（`oh-package.json5` 只有测试依赖，无需三方库）；
3. `File > Project Structure > Signing Configs` 勾选自动签名（需登录华为账号）；
4. 选择 `entry` 模块，Run 到真机。

### 4.4 本地单测

工程只保留源码，未带 `hvigorw` 包装脚本。用 DevEco Studio 打开后：

1. `entry/src/test/List.test.ets` 右键 → `Run 'List.test'`；
2. 或在 `Build > Run Tests` 中选择本地单测。

单测只覆盖纯函数（LRC 解析、二分定位），不依赖设备。

---

## 5. 演示素材说明

`entry/src/main/resources/rawfile/audio` 下的 6 个 mp3 是用 ffmpeg 生成的双音正弦波，仅用于验证播放链路，**不是音乐作品**；封面是渐变图。替换成真实音频时：

1. 把文件放进 `rawfile/audio/`；
2. 改 `model/MockSongs.ets` 里的 `sources` 与 `lyricFile`；
3. 保持 `sources` 至少两个档位，才能验证音质切换。

---

## 6. 验收清单

- [ ] 冷启动后点任意一首，2 秒内出声；
- [ ] 播放中按 Home 退后台，声音不断；锁屏后播控卡片显示标题/歌手/进度；
- [ ] 锁屏按暂停，应用内按钮同步变为「播放」；再按播放能恢复；
- [ ] 拔掉耳机/切换输出设备，按 `REASON_OLD_DEVICE_UNAVAILABLE` 暂停，不继续外放；
- [ ] 播放中打进电话，音乐暂停；挂断后恢复；手动暂停后挂断**不**自动恢复；
- [ ] 进度条拖拽结束才 seek，拖动过程不跳回；
- [ ] 单曲循环在 `completed` 后从头播；列表循环最后一首接第一首；顺序播放最后一首停住；
- [ ] 连续切歌 100 次不崩、不出现两个声音、内存曲线不持续上涨；
- [ ] 切音质后位置误差 < 500 ms，播放/暂停状态保持；
- [ ] 强杀应用后重新打开，播放器能重新初始化（当前未做断点续播，见第 7 节）。

---

## 7. 已知边界（刻意没做）

| 能力 | 状态 | 原因 / 下一步 |
| --- | --- | --- |
| 服务卡片 | 未包含 | 卡片是独立 FormExtension 模块，需单独建 module；链路见 5.3 正文「卡片」一节与 `samples/harmonyos_samples/MusicCard` |
| 断点续播 | 未包含 | 需要 Preferences/RDB 持久化 `songId + position`，在第 3.13 节数据层上补 |
| 在线音频与缓存 | 未包含 | 需要 `ohos.permission.INTERNET`、`player.url` 与缓冲策略；本工程只用 rawfile，保证离线可复现 |
| 播放速度 | 未包含 | `player.setSpeed()` 一行可加，但会牵动播控 `speed` 上报，留作练习 |
| 通知自定义布局 | 未包含 | 接入 AVSession 后通知由系统播控接管，不需要自己发媒体通知 |
| 后台播放开关 | 未包含 | API 24+ 可用 `setBackgroundPlayMode`，需与设置项联动 |

---

## 8. 参考

- 官方文档《使用AVPlayer播放音频(ArkTS)》：`cache/official-docs/doccenter-capabilities/using-avplayer-for-playback.md`
- 官方文档《后台播放》：`cache/official-docs/doccenter-capabilities/avsession-background-scene.md`
- 官方文档《应用接入AVSession场景介绍》：`cache/official-docs/doccenter-capabilities/avsession-access-scene.md`
- 官方文档《长时任务(ArkTS)》：`cache/official-docs/doccenter-capabilities/continuous-task.md`
- 官方文档《音频焦点介绍》：`cache/official-docs/doccenter-capabilities/audio-playback-concurrency.md`
- 官方案例 `samples/harmonyos_samples/avplayer-play-formatted-audio-arkts`
- 官方案例 `samples/harmonyos_samples/MusicHome`
- 官方案例 `samples/harmonyos_samples/audio-format-switch`

> 书本章节里有逐段代码解释与排错表，本 README 只做工程导航。
