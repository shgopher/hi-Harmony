# Camera Editor Demo：图形与 Native 复刻工程

对应《鸿蒙应用开发实战：从入门到精通》**5.4 复刻 B：相机与修图工具（图形 + Native）**。

这是一个独立、可单独打开的 HarmonyOS 工程，不依赖 Project L。目标不是做一个修图产品，而是把两条链固定下来：

- **预览/拍照链**：`XComponent` → Surface → CameraKit 会话 → 拍照 → 沙箱 JPEG；
- **编辑/导出链**：代理图 + 操作清单 → 预览 → 导出时解原图重放 → JPEG → 保存图库。

同时验证一条 **C++ 辅线**：ArkTS 只传 `PixelMap` 句柄，灰度滤镜由 `OH_Filter` 在 Native 侧完成。

---

## 1. 先看链路

```text
链 1：预览与拍照
CameraPage XComponent.onLoad
  └─ getXComponentSurfaceId()
      └─ CameraSession.open(surfaceId)
          ├─ getCameraManager → getSupportedCameras
          ├─ createCameraInput → open
          ├─ createPreviewOutput(profile, surfaceId)
          ├─ createPhotoOutput
          └─ createSession → beginConfig → addInput/addOutput → commitConfig → start
               └─ 'frameStart' → 第一帧
拍照
  └─ PhotoOutput.capture({ quality, rotation })
      └─ 'photoAvailable' → getComponent(JPEG) → 写 filesDir/shot_*.jpg
          └─ router.pushUrl('pages/EditorPage', { uri })

链 2：编辑与导出
EditorPage
  └─ EditSession.load(path)
      ├─ 解码 1600px 代理图（editable）
      ├─ 读 EXIF ORIENTATION → 归一化
      └─ proxy = baseline.cloneSync()
  ├─ commit(op)  → applyOp 就地改 / 滤镜返回新图 → 刷新预览
  ├─ undo()      → 从 baseline 重放 ops
  └─ export()    → 解原图 → 按 ops 重放（crop 存比例，按当前尺寸换算）→ JPEG
      └─ SaveButton → createImageAssetRequest → 图库
```

**关键点**：预览与导出走同一个 `applyOp`，所以不会出现"预览对、导出错"。预览只处理 1600px 代理图，导出才碰 4000×3000 原图。

---

## 2. 工程结构

```text
camera-editor/
├── AppScope/                         应用配置与图标
├── build-profile.json5               compatibleSdkVersion 26.0.0
├── hvigor/hvigor-config.json5
├── entry/
│   ├── build-profile.json5           externalNativeOptions（arm64-v8a）
│   └── src/
│       ├── main/
│       │   ├── module.json5          ohos.permission.CAMERA
│       │   ├── cpp/
│       │   │   ├── CMakeLists.txt    libimagefilter.so
│       │   │   ├── napi_init.cpp     OH_Filter 灰度/提亮/反色
│       │   │   └── types/libimagefilter/
│       │   ├── ets/
│       │   │   ├── entryability/     注入 context
│       │   │   ├── pages/            Index / CameraPage / EditorPage
│       │   │   ├── camera/           CameraSession、PhotoTaker、FocusPoint、权限
│       │   │   ├── edit/             EditSession、EditOps、Crop、Orientation、Watermark、Encoder、Adjust
│       │   │   ├── native/           ImageFilter（ArkTS 封装）
│       │   │   ├── workers/          AdjustWorker（亮度/饱和度）
│       │   │   └── common/           AppRuntime、DemoAsset、Logger
│       │   └── resources/rawfile/    demo.jpg（4000×3000）
│       └── test/                     Crop 纯函数单测
└── oh-package.json5                  @ohos/hypium 1.0.25（仅单测）
```

---

## 3. 怎么跑

### 3.1 环境

- DevEco Studio 6.1+，HarmonyOS SDK 26.0.0；
- 相机功能需要真机（模拟器没有完整相机流）；
- 无需三方运行时依赖。

### 3.2 打开与运行

1. DevEco Studio → `File > Open`，选择本目录 `projects/camera-editor`；
2. 等待 Sync 完成（首次会 `ohpm install` 拉取 `@ohos/hypium`）；
3. `File > Project Structure > Signing Configs` 勾选自动签名；
4. 选择 `entry` 模块，Run 到真机。

首页两条入口：

- **打开相机**：申请 `CAMERA` → 预览 → 拍照 → 自动进入编辑页；
- **编辑演示大图**：把 rawfile 里的 `demo.jpg` 复制到沙箱，解码 1600px 代理图。

### 3.3 命令行构建（可选）

工程不带 `hvigorw` 包装脚本，用 DevEco 自带的 hvigor：

```bash
export NODE_HOME=/Applications/DevEco-Studio.app/Contents/tools/node
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw \
  --mode module -p product=default -p module=entry@default assembleHap --no-daemon
```

### 3.4 本地单测

DevEco 里右键 `entry/src/test/List.test.ets` → `Run`，或：

```bash
hvigorw --mode module -p product=default -p module=entry@default test --no-daemon
```

测试只覆盖纯函数（`centerCrop`、`toCropRatio`），不依赖设备。

---

## 4. 已做的验证

- 2026-12-02：DevEco Studio 自带 hvigor **6.26.22** + HarmonyOS SDK **26.0.0**，先 `clean` 再 `assembleHap`，**编译通过**；unsigned HAP 约 **1.8 MB**，Native 产物 `libimagefilter.so` 已打进包；
- 同环境执行 `test`：**4/4 通过**（`entry/.test/default/intermediates/test/coverage_data/test_result.txt`）；
- 构建无 error；剩余 ArkTS 告警以 "Function may throw exceptions" 为主，不影响产物；另有 1 条 `SaveButton` 相关提示要求 `WRITE_IMAGEVIDEO`，属安全控件的预期提示（走 `SaveButton` 不需要该权限）；
- **未做**：真机安装、相机预览/拍照实测、图库保存实测、4000×3000 导出耗时实测。这些需要在真机上按 5.4 第 12 节清单逐条走。

---

## 5. 能力与验收对照

| 5.4 阶段 | 工程落点 | 验收 |
| --- | --- | --- |
| 1 预览 | `CameraPage` + `CameraSession.open` | 冷启动出画面；切前后置可恢复 |
| 2 拍照落盘 | `PhotoTaker` | 连拍方向正确、无泄漏 |
| 3 裁剪/滤镜 | `EditSession.commit` / `setFilter` | 撤销 20 步内存回落 |
| 4 涂鸦/贴纸/水印 | `Watermark.drawWatermark`（PX 单位） | 导出分辨率与原图一致 |
| 5 导出/分享 | `EditSession.export` + `SaveButton` | 4000×3000 导出 ≤ 3s（待真机实测） |
| 6 性能优化 | 代理图 + Native 滤镜 + `packToFile` | 1080P 30fps、内存峰值（待实测） |

编辑页按钮与代码的对应关系：

| 按钮 | 调用 | 说明 |
| --- | --- | --- |
| 裁剪 1:1 | `centerCrop` + `toCropRatio` → `commit({kind:'crop'})` | 存比例，导出按当前尺寸换算 |
| 旋转 90° / 水平镜像 | `commit({kind:'rotate'/'flip'})` | 基于上一次结果累加 |
| 滤镜 | `setFilter` | 替换而非叠加 |
| 提亮 ×1.1 | `addBrightness` | 走 Worker 像素循环 |
| 加文字水印 | `addWatermark` | 比例坐标，导出自动放大 |
| C++ 灰度 | `commit({kind:'nativeFilter'})` | `OH_Filter_GrayScale` |
| 撤销 / 回到原图 | `undo` / `resetAll` | 从 baseline 重放 |
| 导出 JPEG | `export` | 解原图 → 重放 → `packToFile` |
| 保存（安全控件） | `SaveButton` | 免 `WRITE_IMAGEVIDEO` |

---

## 6. 演示素材说明

`entry/src/main/resources/rawfile/demo.jpg` 是用 Pillow 生成的 **4000×3000** 合成图（渐变 + 网格 + 圆/方块 + 四角标记），仅用于验证旋转、裁剪、镜像、滤镜与导出链路，**不是摄影作品**。替换时保持长宽比即可，文件名不变。

---

## 7. 已知边界

- 只做了拍照，**录像**留在 5.4 第 3.4 节（`camera-kit-avrecorder` 样例），本工程未接 `AVRecorder`；
- 没有做贴纸资源与自由涂鸦 UI，只实现文字水印；矢量路径方案见 5.3 / 5.4 第 7.2 节；
- `SaveButton` 保存图库未在真机验证；
- 相机退后台恢复只接了页面 `onPageShow/onPageHide`，没有接 `applicationStateChange`（章节 2.6 有完整写法）；
- 代理图尺寸固定 1600px，未按屏幕宽度自适应；
- 预览 profile 目前按 9:16 近似挑选，未按实际 Surface 比例自适应（章节 2.2 给了按比例挑选的写法）。
