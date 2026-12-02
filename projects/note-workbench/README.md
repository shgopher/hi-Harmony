# Note Workbench：多端笔记 / 办公复刻工程

对应《鸿蒙应用开发实战：从入门到精通》**5.5 复刻 C：多端笔记 / 办公（多设备 + 生产力）**。

这不是一个笔记产品，而是一份**多端生产力的技术骨架**：断点分栏、PC 独立编辑子窗、全键盘操作、富文本序列化、自动保存与版本、应用接续、跨设备协同。工程不依赖 Project L，也不包含任何业务数据。

---

## 1. 先看链路：一条输入穿过五层

```text
RichEditor 输入
  └─ onDidChange
      └─ EditorPane.scheduleSave()                 防抖 800ms
          └─ EditorPane.snapshot()                  RichEditor Span → DocRun[]
              ├─ store.persistRuns()                内存状态 + 保存状态
              │   └─ NoteRepository.save()          RDB UPDATE + 版本快照
              └─ CollaborationBridge.publish()      协同开启时同步到对端

窗口尺寸变化
  └─ window.on('windowSizeChange')
      └─ store.updateWindowSize(px, density)       px → vp，按 600/840 分档
          └─ Index 单栏 / 双栏重排
```

反方向（接续到另一台设备）：

```text
onContinue
  └─ store.prepareContinuation()                   先 flush 编辑器
      └─ wantParam.noteId / noteTitle / noteContent / noteCaret
          └─ 对端 onWindowStageRestore
              └─ store.applyContinuation()         写成一条本地笔记
                  └─ EditorPane 恢复内容与光标
```

---

## 2. 怎么跑

1. DevEco Studio 打开 `projects/note-workbench`（不要打开仓库根目录）；
2. 等待 Sync 完成，选择 `entry` 模块，自动签名；
3. 真机或模拟器 Run。

构建（命令行，需本机 DevEco Studio 26）：

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw --no-daemon assembleHap
```

当前状态：**SDK 26.0.0 编译通过**（`BUILD SUCCESSFUL`，2026-12-02）。锁屏接续、跨设备协同、独立子窗依赖真机与双设备，未在模拟器验证。

---

## 3. 目录：五层，只允许向下调用

```text
entry/src/main/ets/
├── pages/
│   ├── Index.ets                断点分栏 + 单栏/双栏切换
│   └── EditorWindow.ets         独立编辑子窗页面
├── view/
│   ├── NoteListPane.ets         搜索、方向键选择、拖拽置顶
│   └── EditorPane.ets           富文本、工具栏、自动保存、版本、导出、协同
├── store/
│   └── WorkspaceStore.ets       @ObservedV2 单例：列表、当前笔记、保存状态、断点
├── data/
│   └── NoteRepository.ets       RDB：notes / note_versions，LIKE 搜索、快照裁剪
├── editor/
│   ├── DocCodec.ets             DocRun[] ⇄ JSON，长度上限、脏数据丢弃、相邻合并
│   └── EditorBridge.ets         当前编辑器快照注册表（供接续/flush 使用）
├── sync/
│   └── CollaborationBridge.ets  跨设备 Call + 分布式数据对象 + LWW
├── window/
│   └── WindowBridge.ets         独立子窗创建、复用、关闭
├── export/
│   └── MarkdownExporter.ets     DocRun[] → Markdown，DocumentViewPicker 落盘
├── model/                       Breakpoint / Note / DocRun
└── common/                      Logger / Time
```

| 层 | 文件 | 职责 | 红线 |
| --- | --- | --- | --- |
| 页面层 | `pages/` | 决定单栏还是双栏、挂载视图 | 不直接写 SQL |
| 视图层 | `view/` | 编辑器、列表、快捷键、拖拽 | 不直接操作 DataObject / 子窗 |
| 状态层 | `WorkspaceStore` | 状态、保存编排、断点口径 | 不做 UI 布局 |
| 数据层 | `NoteRepository` | RDB、FTS 备选、版本裁剪 | 不感知窗口与设备 |
| 适配层 | `EditorBridge` / `WindowBridge` / `CollaborationBridge` | 编辑器内容、窗口、跨设备 | 不写业务规则 |

---

## 4. 功能与验收点

| 能力 | 实现位置 | 验收动作 |
| --- | --- | --- |
| 断点分栏 | `EntryAbility.setupMainWindow` + `Index` | 拉伸窗口跨过 600/840vp，单栏 ↔ 双栏即时切换 |
| PC 独立子窗 | `WindowBridge` + `EditorWindow` | 840vp 以上出现「子窗」，打开后主窗列表仍可用 |
| 键盘全操作 | `keyboardShortcut` + `onKeyEvent` | Ctrl+N / Ctrl+F / Ctrl+S；列表 ↑↓ 选项、Enter 进入、Esc 返回 |
| 富文本 | `EditorPane` + `DocCodec` | B / I / U / H1 对选区生效；重开应用样式不丢 |
| 自动保存 | `EditorPane.scheduleSave` | 停止输入约 0.8s 后状态变为「已保存」 |
| 版本历史 | `NoteRepository` + 版本面板 | 保存满 60s 产生一条快照，可恢复 |
| 本地搜索 | `NoteRepository.list` | 输标题或正文片段，列表 200ms 内收敛 |
| 拖拽置顶 | `NoteListPane` | 把列表项拖到虚线框，笔记置顶并刷新时间序 |
| 应用接续 | `EntryAbility.onContinue` / `onWindowStageRestore` | 手机写到一半，平板打开接着写（同账号、双端安装） |
| 跨设备协同 | `CollaborationBridge` | 双端可信组网下，一处输入，另一处 1s 内出现 |
| 导出 | `MarkdownExporter` | 选保存位置后得到 `.md`，样式以 Markdown 标记保留 |

---

## 5. 已知边界

- **协同只同步当前打开的文档**，字段为 title/content/caret；不做段落级 CRDT，冲突策略是最后写入者胜（LWW），本地未保存内容会先写入版本历史。
- **接续走 wantParam 传文本**，适合纯文本笔记；含图片/附件的文档应改用分布式数据对象的资产（Asset）字段。
- **富文本只覆盖文本样式**（粗体、斜体、下划线、标题），不包含图片 Span；图片落盘与 URI 生命周期是另一个专题。
- **搜索用 LIKE**。数据量到万级、或需要中文分词时，改用 RDB 的 FTS4 + ICU 分词器（见章节第 6 节）。
- **独立子窗**依赖 2in1/平板自由窗口能力；手机上不展示入口。
- **打印未接入**：当前只实现导出 Markdown；要打印需接系统打印能力，本章以导出作为离线替代路径。
- 单元测试在 `entry/src/test`（`DocCodec.test.ets`，5 条用例），通过 DevEco 的 Local Test 运行；本仓库未接 CI 设备。

---

## 6. 与章节的对应

| 章节 | 内容 |
| --- | --- |
| 5.5 第 2 节 | 断点口径与分栏 |
| 5.5 第 3 节 | 子窗与 PC 多窗 |
| 5.5 第 4 节 | 快捷键与焦点 |
| 5.5 第 5 节 | 富文本序列化 |
| 5.5 第 6 节 | 自动保存、版本、搜索 |
| 5.5 第 7 节 | 拖拽置顶 |
| 5.5 第 8 节 | 应用接续 |
| 5.5 第 9 节 | 跨设备协同 |
| 5.5 第 10 节 | 长文性能与稳定性 |
