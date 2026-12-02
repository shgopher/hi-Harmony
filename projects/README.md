# 第 5 部分：复刻工程

这里放《鸿蒙应用开发实战》第 5 部分的独立实战工程。每个目录都能用 DevEco Studio 单独打开，不依赖 `book/`，也不包含 Project L 的业务数据。

| 章节 | 工程 | 能力域 | 编译状态 |
| --- | --- | --- | --- |
| 5.3 | [`music-player`](music-player/README.md) | AVPlayer / AVSession / 长时任务 / 歌词 / 音质 | 已编译通过（SDK 26.0.0，2026-12-02） |
| 5.4 | [`camera-editor`](camera-editor/README.md) | CameraKit / PixelMap 编辑 / Canvas 水印 / C++ 滤镜 | 已编译通过 + 单测 4/4（SDK 26.0.0，2026-12-02） |
| 5.5 | [`note-workbench`](note-workbench/README.md) | 断点分栏 / PC 子窗 / 快捷键 / 富文本 / 自动保存 / 接续 / 协同 | 已编译通过（SDK 26.0.0，2026-12-02） |

约定：

- 每个工程只讲「组件构成 + 状态流 + 系统能力」，不讲业务规则；
- 演示素材（音频、封面）随工程提供，保证离线可复现；
- 工程 README 写「怎么跑、链路怎么走、验收什么」，章节正文写「为什么这么设计」。
