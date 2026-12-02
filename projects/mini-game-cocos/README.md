# 方块守卫（Cocos Creator 版）：同一款游戏的引擎实现

对应《鸿蒙应用开发实战：从入门到精通》**5.6 复刻 D** 的配套方案：同一款「方块守卫」，用 Cocos Creator 3.8.8 实现，再构建到 HarmonyOS。

对照工程：ArkTS 原生版在 [`../mini-game`](../mini-game/README.md)。

> **定位**：这是**代码层参考 + 接入方案**，不是开箱即用的 Cocos 工程。Cocos 的场景、`.meta`、图集、音频 Clip 由编辑器生成，无法用纯文本可靠地伪造；本目录提供的是可直接拷进工程的脚本、单测和构建说明。

---

## 1. 目录

```text
projects/mini-game-cocos/
├── assets/scripts/
│   ├── core/                    纯 TypeScript，不 import 'cc'，可 Node 直跑
│   │   ├── GameConfig.ts        常量、状态机、事件位（与 ArkTS 版一一对应）
│   │   ├── GameTypes.ts         实体、两个池、扫掠函数
│   │   ├── Levels.ts            3 关纯数据
│   │   └── GameWorld.ts         纯逻辑：step(dt)
│   ├── GameRoot.ts              Cocos Component：固定步长、节点池、输入、HUD、暂停
│   ├── SfxPlayer.ts             AudioSource 短音
│   └── BestScore.ts             sys.localStorage
├── tests/gameworld.test.ts      8 组 / 18 个断言（与 ArkTS 版同用例）
├── tools/tsconfig.selftest.json Node 侧编译配置
└── README.md
```

**关键分工**：`core/` 不认识 Cocos，`GameRoot` 不认识碰撞细节。这样逻辑可以在 Node 里一秒跑完，引擎只负责「把世界画出来、把输入喂进去」。

---

## 2. 已验证

- 2026-12-02：`tsc -p tools/tsconfig.selftest.json && node .selftest-out/tests/gameworld.test.js` → **18 个断言全过**（与 ArkTS 版同一组用例：发球、墙反弹、砖块命中、900vp/s 扫掠、挡板反弹、掉命、清关）。
- **未验证**：Cocos Creator 编辑器打开、预览、构建 HarmonyOS 包、真机帧率。本机没有 Cocos Creator，`GameRoot.ts` 需要在编辑器里通过 `cc` 类型检查后运行。

---

## 3. 接入步骤（Cocos Creator 3.8.8）

1. 新建 **Empty（3D）** 或 **2D** 项目，Cocos Creator **3.8.8**（3.8.7 也能用，但 WebAssembly 需打补丁，见官方《游戏代码适配》）；
2. 把 `assets/scripts/` 整个目录拷进项目 `assets/` 下，等待编辑器生成 `.meta`；
3. 场景里新建 `Canvas`，在 Canvas 下新建空节点，挂 `GameRoot`；
4. 再建一个空节点挂 `SfxPlayer`（会自动加 `AudioSource`），把 5 个短音拖进 `clips` 数组（顺序：paddle / brick / lose / level / win）；
5. 把 `SfxPlayer` 节点拖到 `GameRoot.sfx` 属性；
6. 运行预览：触屏/鼠标拖动挡板，`A/D` 或方向键移动，`空格` 发球，`ESC` 暂停。

> 没有音频资源也能跑：`SfxPlayer.play()` 遇到空 Clip 直接返回。

---

## 4. 构建到 HarmonyOS

1. 顶部菜单 **项目 > 构建发布**；
2. 发布平台选 **HarmonyOS Next**，应用名称 ID 填游戏包名，**JS 引擎选 JSVM**；
3. 构建后，Cocos Creator 3.X 的工程在 `native/engine/harmonyos-next`；
4. 用 DevEco Studio 打开该目录，配置签名，真机运行；
5. 游戏内平台判断要加 `sys.OS_OPENHARMONY`（Cocos 3.8.7+ 已内置该枚举）。

详细步骤见官方《构建发布工程》《运行调试》，链接在 README 末尾。

---

## 5. 与 ArkTS 原版本的逐项对照

| 能力 | ArkTS 原生版 | Cocos 版 | 差异要点 |
| --- | --- | --- | --- |
| 帧驱动 | `displaySync` 帧回调 | `Component.update(dt)` | 都做固定步长 + 累加器 |
| 渲染 | Canvas 2D + `ImageBitmap` | `Node` + `Graphics`，每帧只改 `position` | 引擎管合批，不能直接套用「指令数」口径 |
| 精灵预渲染 | 离屏 Canvas 烘焙 | 节点创建时画一次，之后只移动 | 思路一致，API 不同 |
| 对象池 | 手写 `BrickPool`/`ParticlePool` | 同一份 `core` + 节点池 | 逻辑复用，节点由引擎管理 |
| 输入 | `onTouch`/`onKeyEvent`/`onFocusAxisEvent` | `input.on` + `EventKeyboard` | 手柄需桥接，见方案文档 |
| 音效 | `SoundPool` | `AudioSource.playOneShot` | 都是短音低延迟 |
| 存档 | `Preferences` | `sys.localStorage` | 都是单键值 |
| 暂停 | `onPageHide` + `displaySync.stop` | `Game.EVENT_HIDE` + 逻辑暂停 | 都不在后台继续跑 |
| 单测 | hypium（设备/本地） | Node + tsc | Cocos 版单测更轻 |

---

## 6. 已知边界

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| 手柄 | 未实现 | 官方适配文档未给出 Cocos 手柄输入保证；需 ArkTS 侧监听后经 `jsb.reflection` / `evalString` 桥回引擎，或实测引擎版本是否已支持 |
| 图集与合批 | 未做 | 当前用 `Graphics` 画形状，量产应换 Sprite 图集 + 自动合批 |
| 场景与资源 | 未提供 | 需在编辑器里创建 Canvas、挂组件、拖 AudioClip |
| 真机验证 | 未做 | 需 Cocos Creator + DevEco + 真机 |

---

## 7. 参考

- 官方文档《使用Cocos Creator概述》：`cache/official-docs/doccenter-games/games-creator-introduction-0000002290792033.md`
- 官方文档《适配准备》：`cache/official-docs/doccenter-games/games-creator-preparation-0000002290527373.md`
- 官方文档《构建发布工程》：`cache/official-docs/doccenter-games/games-creator-release-0000002290527377.md`
- 官方文档《运行调试》：`cache/official-docs/doccenter-games/games-creator-run-0000002290574293.md`
- 官方文档《游戏代码适配》：`cache/official-docs/doccenter-games/games-creator-code-0000002349749837.md`
- 官方 Codelab《联机对战服务（帧同步）》：`cache/official-docs/_codelabs/tutorials_Gameobe-Framesync-HarmonyOSNEXT.md`（基于 Cocos Creator 2.4.14 的贪吃蛇 Demo，可对照 2.X 的接入方式）
