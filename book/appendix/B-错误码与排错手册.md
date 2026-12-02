# 附录 B 错误码与排错手册

> 一句话：**错误码是官方替你写好的「原因编号」——先认出它是谁抛的，再照原文的四段处理，最后补一条预防，才算查完。**

## 你会得到什么

- 一张「按出码方」划分的错误码地图：hvigor `0030x`、签名工具 `1101/1111`、安装器 `95xxxxx`、DevEco 运行 `0040x`、ohpm `0060x`、系统服务 `1xxxxxx`、网络 `2300xxx` / `1007900xxx`
- 五张高频错误码表：构建、签名与安装、运行时、权限、网络，每条都能指到官方原文
- 一段可直接复用的错误分类代码：把任意 `BusinessError` 归到「可重试 / 需授权 / 需改配置 / 只能上报」
- 一套定位命令：`hvigorw`、`ohpm`、`hdc`、`hilog`、`bm`、`hap-sign-tool`
- 一次完整实录：`9568332 签名不一致`从现象到修复
- 一份提问模板与验收清单

## 前置

- 1.7 的五步排错法（复现 → 分层 → 观测 → 归类 → 验证）
- 1.7 的日志与崩溃现场工具（`hilog`、FaultLog）
- 至少一个在真机上跑通过的工程（1.2、1.8 的产物即可）

## 怎么用：三种入口

| 你手上有什么 | 从哪进 | 目标 |
| --- | --- | --- |
| 一个错误码（如 `9568332`） | 第 3–7 章对应表 → 官方错误码页原文 | 拿到「可能原因 + 处理步骤」 |
| 一句报错（如 `Duplicated files found`） | 第 8 章现象总表 → 第 3 章构建 | 先判断落在构建 / 安装 / 运行哪一期 |
| 只有崩溃日志 | 1.7 第 5、6 节 → 本附录第 5 章 | 先分层，再认码 |
| 想在代码里统一处理 | 第 2 章 `toAppError` | 一次映射，全项目复用 |

一条硬规矩：**先分类，再查码**。拿构建期错误去查运行时错误码表，永远查不到。

## 1. 读一条错误码：官方固定四段

### 1.1 四段式

每个官方错误码页都由四段组成，顺序固定：

| 字段 | 作用 | 怎么用 |
| --- | --- | --- |
| 错误信息 | 英文原文 | 原样复制去搜，中英文都搜一次 |
| 错误描述 | 一句话定义 | 确认「这是不是我以为的那个错」 |
| 可能原因 | 官方列的原因清单 | 逐条排除，不要跳读 |
| 处理步骤 | 官方给的改法 | 照做，再回日志验证一遍 |

以 `100002` 为例，原文照录：

| 字段 | 100002 的原文 |
| --- | --- |
| 错误信息 | `Uri error. The URI of the page to redirect is incorrect or does not exist.` |
| 错误描述 | 当跳转页面输入的uri错误或者不存在，系统会产生此错误码。该错误码为string类型。 |
| 可能原因 | 输入的路由uri错误或者不存在。 |
| 处理步骤 | 请检查输入的路由uri是否正确。 |

「该错误码为string类型」这半句是个伏笔，1.4 会讲它怎么坑人。

### 1.2 码段地图：先认前缀，判断谁抛的

| 码段 | 出码方 | 典型码 | 出现时机 | 查哪里 |
| --- | --- | --- | --- | --- |
| `201/202/203/401/801/804` | 通用错误码，所有 Kit 共用 | `201` 权限、`401` 参数 | 运行时调 API | [通用错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-universal) |
| `100002`–`100006`、`1062xx` | ArkUI 路由 / Navigation | `100002`、`100005` | 运行时跳转 | [页面路由错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-router) |
| `1xxxxxx`（7–8 位） | 具体 Kit 或系统服务 | `16000001` Ability、`14800011` RDB、`9001001` 资源 | 运行时 | 对应 Kit 的 `errorcode-*` 页 |
| `2300xxx` | `@kit.NetworkKit` 的 http | `2300007`、`2300028` | 运行时 | [HTTP 错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-net-http) |
| `1007900xxx` | `@kit.RemoteCommunicationKit`（RCP） | `1007900028` | 运行时 | [RCP 错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-remote-communication) |
| `00301`–`00309`（含 8 位细分码） | hvigor 构建 | `00303033`、`00304033` | 构建 / 同步 | 编译构建错误码 |
| `0040xxxx` | DevEco 运行与调试 | `00401019`、`00404055` | 点「运行」时 | 运行配置 / hdc 命令错误码 |
| `0060xxxx` | ohpm | `00604001`、`00631002` | 装依赖 | ohpm 错误码 |
| `1101xxxx`、`1111xxxx` | hap-sign-tool | `11015002`、`11112001` | 签名 | 签名工具错误码 |
| `95xxxxx` | 安装器（`bm` / `hdc install`） | `9568332`、`9568297` | 安装 HAP | bm 工具 |

两个「长得像」的坑，先记住：

| 容易混 | 区别 |
| --- | --- |
| `1600001` vs `16000001` | 前者 7 位，通知服务；后者 8 位，Ability 框架 |
| `2300028` vs `1007900028` | 同一个「超时」，http 与 RCP 各一套码；RCP 的规则是 `1007900000 + curl 错误码` |

> 参考：官方文档《[通用错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-universal)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-universal.md`
>
> 参考：官方文档《[API错误码（RCP）](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-remote-communication)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-remote-communication.md`（原文写明 `1007900000 ~ 1007900200` 为 curl 错误码偏移段）

### 1.3 通用错误码：六个跨模块的码

这六个码不看 Kit，先背下来：

| 码 | 错误信息 | 真实含义 | 处理 | 预防 |
| --- | --- | --- | --- | --- |
| `201` | Permission verification failed. The application does not have the permission required to call the API. | 没声明权限，或声明了没申请 / 被拒绝 | 补 `requestPermissions` 声明 + 运行时申请（第 6 章） | 权限在「功能入口」处申请，不在启动时一把梭 |
| `202` | Permission verification failed. A non-system application calls a system API. | 非系统应用调了系统 API | **换 API**，不是加权限 | 查文档确认「仅系统应用可用」标记 |
| `203` | This function is prohibited by enterprise management policies. | 企业管控策略禁用 | 用 `getDisallowedPolicy` 查，再决定降级 | 面向企业分发时先读管控策略 |
| `401` | Parameter error. Possible causes: 1. Mandatory parameters are left unspecified; 2. Incorrect parameter types; 3. Parameter verification failed. | 参数缺失 / 类型错 / 越界 | 按文档参数表逐项对 | 给可选参数写默认值，类型不用 `any` |
| `801` | Capability not supported. Failed to call the API due to limited device capabilities. | 设备不支持此 API（SysCap 支持但 API 不支持） | 能力判断 + 降级 | 用 `canIUse` 做分支，不硬调 |
| `804` | The capability is not supported on the emulator at this time. | 模拟器不支持 | 换真机 | 模拟器只验交互，硬件能力上真机 |

`201` 与 `202` 是最常被混为一谈的一对：**201 是「你没要到权限」，202 是「你不配要这个权限」**。后者改代码，前者改流程。

### 1.4 两个类型陷阱

**陷阱一：码不一定是 number。** 路由文档明确写「该错误码为string类型」，于是 `e.code === 100002` 可能永远为 `false`。统一用 `Number(e.code)` 归一后再比较：

```ts
// entry/src/main/ets/common/CodeUtil.ets
import { BusinessError } from '@kit.BasicServicesKit';

// 路由等模块的 code 是 string，其余多为 number：先归一，再判断
export function codeOf(err: Object): number {
  const e = err as BusinessError;
  return Number(e.code ?? -1);
}
```

```ts
// ❌ 直接全等：string 的 '100002' 与 number 的 100002 不相等
if ((err as BusinessError).code === 100002) { /* 走不到 */ }

// ✅ 归一后比较
if (codeOf(err) === 100002) { /* 命中 */ }
```

**陷阱二：位数不同就是不同的码。** 搜 `1600001` 时会搜出通知服务，搜 `16000001` 才是 Ability。复制错误码时**连位数一起复制**，别手打。

> 参考：官方文档《[页面路由错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-router)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-router.md`（100002 条目原文标注 string 类型）

## 2. 代码层：一次映射，全项目复用

`catch` 里打印 `err.code` 只是「记录」，不是「处理」。同一条错误码要回答四个问题：

| 问题 | 决定什么 |
| --- | --- |
| 能不能重试？ | 自动重试 / 提示用户重试 / 直接失败 |
| 用户能做什么？ | 去设置开权限 / 换网络 / 等一会 / 联系客服 |
| 要不要上报？ | 预期内（弱网、拒绝授权）不上报；预期外（内部错误）必须上报 |
| 要不要降级？ | 缓存兜底 / 只读模式 / 隐藏入口 |

把这张表固化成代码，后面所有业务只调一个函数：

```ts
// entry/src/main/ets/common/AppError.ets
import { BusinessError } from '@kit.BasicServicesKit';

export enum ErrorKind {
  AUTH = 'auth',           // 权限 / 授权
  NETWORK = 'network',     // 网络
  NOT_FOUND = 'notFound',  // 目标不存在
  CONFLICT = 'conflict',   // 状态冲突（重复、被占用）
  INTERNAL = 'internal',   // 服务内部错误
  UNKNOWN = 'unknown'
}

export interface AppError {
  code: number;
  kind: ErrorKind;
  message: string;
  retryable: boolean;
}

// 只做「分类」，不在这里弹 toast：展示层决定文案与交互
export function toAppError(err: Object): AppError {
  const e = err as BusinessError;
  const code: number = Number(e.code ?? -1);
  const msg: string = e.message ?? 'unknown error';
  switch (code) {
    case 201:
    case 202:
      return { code, kind: ErrorKind.AUTH, message: msg, retryable: false };
    case 2300006: // 域名解析失败
    case 2300007: // 无法连接服务器
    case 2300028: // 操作超时
    case 2300052: // 服务器没有返回内容
      return { code, kind: ErrorKind.NETWORK, message: msg, retryable: true };
    case 100002:
    case 16000001:
      return { code, kind: ErrorKind.NOT_FOUND, message: msg, retryable: false };
    case 16000050:
      return { code, kind: ErrorKind.INTERNAL, message: msg, retryable: true };
    default:
      return { code, kind: ErrorKind.UNKNOWN, message: msg, retryable: false };
  }
}
```

调用侧保持极薄：

```ts
// 片段：省略了 UI 层，只演示错误进入分类器的位置
try {
  await this.repository.save(record);
} catch (err) {
  const appErr: AppError = toAppError(err as Object);
  // AUTH 跳设置页；NETWORK 且 retryable 时给「重试」；其余上报并提示
  this.report(appErr);
}
```

两条纪律：

1. **分类器不 import UI**。它只认码，不认页面，否则测试写不动。
2. **未知码一律 `UNKNOWN` + 上报**。不要给未知码编中文文案，那会把「查不到」伪装成「已知」。

> 参考：官方文档《[通用错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-universal)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-universal.md`（201/202/203/401/801/804 原文）
>
> 参考：官方文档《[RCP错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-remote-communication)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-remote-communication.md`（错误码分段与超时阶段，第 7 章展开）

## 3. 构建期：hvigor 0030x

### 3.1 五步定位

```text
① 只读第一段 ERROR：后面多为级联噪音
② 清缓存复跑：hvigorw clean --no-daemon
③ 要堆栈：加 -d --stacktrace
④ 看码段分类：00301 依赖 / 00302 脚本 / 00303 配置 / 00304 资源 / 00305 语法 / 00306 规格 / 00307 权限 / 00308 操作 / 00309 ArkTS
⑤ 命令行复现：排除 IDE 与缓存因素
```

```bash
# 清缓存后命令行复现，带 debug 日志与完整堆栈
hvigorw clean --no-daemon
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon -d --stacktrace
```

`-d/--debug` 把日志级别调到最细，`--stacktrace` 打开全部异常堆栈——两个参数在 hvigor 命令行文档里有明确说明，默认都关。

### 3.2 码段分类：先看属于哪一类

| 码段 | 类别 | 典型码 | 一般改哪里 |
| --- | --- | --- | --- |
| `00301` | 依赖错误码 | `00301002` SDK 版本过低 | SDK / 依赖版本 |
| `00302` | 脚本错误码 | `00302017` 未知模块名 | `hvigorfile.ts`、命令行参数 |
| `00303` | 配置错误码 | `00303033`、`00303037` | `build-profile.json5`、`oh-package.json5` |
| `00304` | 资源缺失错误码 | `00304017`、`00304033` | 页面配置、签名材料、文件路径 |
| `00305` | 语法错误码 | `00305001`、`00305004` | ArkTS / JSON5 / CMake 源码 |
| `00306` | 规格错误码 | `00306002`、`00306044` | 路径、内存、API 版本约束 |
| `00307` | 权限错误码 | `00307001`、`00307005` | 文件权限、进程占用 |
| `00308` | 操作异常错误码 | `00308024` | 网络、磁盘、npm 仓库 |
| `00309` | ArkTS 编译错误码 | `00309003` | import 路径与模块边界 |

### 3.3 高频错误码表

| 码 | 错误信息 / 现象 | 常见原因 | 处理 | 预防 |
| --- | --- | --- | --- | --- |
| `00301002` | The SDK version configured for the current project is too low. | 工程用的 SDK 低于目标 API | 换配套 SDK，或下调 `compatibleSdkVersion` | 团队统一 DevEco 与 SDK 版本 |
| `00303011` | 找不到模块 | `modules[].srcPath` 与实际目录不符 / 大小写不一致 | 对齐 `srcPath` 与真实路径 | 目录改名走 IDE 重构 |
| `00303033` | Please configure compatibleSdkVersion in the product. | `products` 里漏配 | 补 `compatibleSdkVersion` | 新工程模板自带，别手删 |
| `00303034` | Please configure compileSdkVersion in the product. | OpenHarmony 工程漏配 | 补 `compileSdkVersion` | 同上 |
| `00303037` | According to the compatibility specifications, apps of API version XXX or stage mode can only run on devices of API version XXX or later. | 设备版本低于 `compatibleSdkVersion` | 升级镜像或下调兼容版本 | 兼容版本按「最低在售机型」定 |
| `00304003` | oh-package.json5 中 main 字段对应的文件不存在 | 入口文件被删 / 改名 | 修正 `main` 或补文件 | 入口文件不参与批量改名 |
| `00304017` | Unable to find the page source file XXX in XXX routerMap configuration. | 路由表里登记了不存在的页面 | 删掉或补上页面文件 | 路由表与页面同一次提交 |
| `00304033` | Can not find signing material XXX. | 签名材料路径失效 / 未配置签名 | 重新配置签名（4.1） | 签名材料随工程走相对路径 |
| `00305001` | ArkTS语法检查报错 | 类型不严谨、用了 ArkTS 不支持的写法 | 按行号改；不要用 `any` 绕过 | 提交前跑一次 lint |
| `00306002` | 工程路径不能包含中文字符 | 工程 / Node 路径含中文 | 换纯英文路径 | 工程一律放英文目录 |
| `00306044` | Worker terminated due to reaching memory limit: JS heap out of memory. | 构建内存不足 | 提高 Node 堆上限，或拆分模块 | CI 机器内存 ≥ 官方建议 |
| `00308024` | 链接 npm 仓库超时 | 私服 / 代理不通 | 检查 registry、代理、离线模式 | 团队镜像源写进 `.npmrc`/`ohpmrc` |
| `00309003` | 无法解析 import 语句 | 相对路径越出模块 / 绝对路径 | 改成模块内相对路径或包名导入 | 跨模块只走包名 |
| `00302017` | 命令行中有未知的模块名 | `-p module=` 写错 | 核对模块名 | 脚本里的模块名来自配置读，不手写 |

### 3.4 三条「不是错误码」的高频报错

这类报错没有 `0030x` 前缀，但出现频率极高，按原文搜：

| 报错原文 | 原因 | 处理 |
| --- | --- | --- |
| `Duplicated files found in module xxx. This may cause unexpected errors at runtime` | 不同版本的同名 `.so` 同时进包（如 har 产物被拷进 entry/libs） | 用 `select` / `pickFirsts` / `pickLasts` 选定一份 |
| `Cannot find module XXX or its corresponding type declarations` | 三方包没装 / `main` 字段错 / native 缺 `.d.ts` | `ohpm install`；修 `main`；补 `types/libxxx/index.d.ts` |
| `Failed to get a resolved OhmUrl by filepath xx` | 依赖被放进 `devDependencies`；`srcPath` 大小写不符 | 运行时依赖移出 `devDependencies`；`srcPath` 对齐真实路径 |

### 3.5 版本配置片段

从 API 26.0.0 起，`compatibleSdkVersion` / `targetSdkVersion` / `compileSdkVersion` 的 HarmonyOS 与 OpenHarmony 配置统一为字符串（此前 HarmonyOS 是 `"6.1.1(24)"` 这类写法，OpenHarmony 是数值）。版本写错会触发 `00303037`（API 版本与设备不兼容）或 `00303015`（SDK 版本关系不符合规则）一类报错：

```json5
// build-profile.json5（工程级，片段：省略了 modules 与其他 buildOption）
{
  "app": {
    "signingConfigs": [],
    "products": [
      {
        "name": "default",
        "signingConfig": "default",
        "bundleName": "com.example.projectl",
        "compatibleSdkVersion": "26.0.0",
        "targetSdkVersion": "26.0.0",
        "runtimeOS": "HarmonyOS",
        "arkTSVersion": "1.1"
      }
    ]
  }
}
```

> 参考：官方文档《[工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hvigor-build-profile-app.md`（`compatibleSdkVersion` 字段说明与 products 示例）
>
> 参考：官方文档《[编译构建常见问题](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-faqs)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hvigor-faqs.md`（3.4 节三条报错原文与官方处理措施）
>
> 参考：官方文档《[hvigor命令行](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-commandline)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-hvigor-commandline.md`（`-d`、`--stacktrace`）

## 4. 签名与安装

### 4.1 三件套：先分清 `.p12` / `.cer` / `.p7b`

| 文件 | 是什么 | 配在哪 | 坏了报什么 |
| --- | --- | --- | --- |
| `.p12` | 密钥库，装着私钥 | `material.storeFile` + `storePassword` / `keyAlias` / `keyPassword` | `11014001`、`11014007` |
| `.cer` | 证书，和私钥配对 | `material.certpath` | `11015002` 证书与私钥不匹配 |
| `.p7b` | Profile，绑定包名与权限 | `material.profile` | `11112001` Profile 内容错误、`9568329` 包名不一致 |

工程级 `signingConfigs` 的字段就这些（`signAlg` 目前可配 `SHA256withECDSA`）：

```json5
// build-profile.json5（工程级，片段：省略 products）
{
  "app": {
    "signingConfigs": [
      {
        "name": "default",
        "type": "HarmonyOS",
        "material": {
          "certpath": "./SigningConfig/debug_hos.cer",
          "storePassword": "******",
          "keyAlias": "debugKey",
          "keyPassword": "******",
          "profile": "./SigningConfig/debug_hos.p7b",
          "signAlg": "SHA256withECDSA",
          "storeFile": "./SigningConfig/debug_hos.p12"
        }
      }
    ]
  }
}
```

两个版本敏感点：

1. **`.p7b` 与包名强绑定**。用 A 包的 profile 签 B 包，安装期会报 `9568329`（`error: verify signature failed`）。
2. **26.0.1 起签名信息可能不在 `build-profile.json5`**，而在 `${default}` 所在的签名文件（`build-profile.json5` 或 `sign-config.json5`）里。找不到 `signingConfigs` 时先去确认这一点，不要以为签名丢了。

### 4.2 签名工具错误码（`1101xxxx` / `1111xxxx`）

| 码 | 错误信息 | 常见原因 | 处理 |
| --- | --- | --- | --- |
| `11012002` | File not exist. | `inFile` / 证书 / profile 路径错 | 三个路径逐个确认存在 |
| `11015002` | Signature not matched. | 证书与私钥不是一对 | 重配签名，别混用两套材料 |
| `11017001` | Read zip file failed. | 输入的不是合法 HAP/APP，或包损坏 | 重新打包未签名包 |
| `11017003` | HAP包字节对齐错误 | 手工改过包内文件 | 用工具链重新产出 |
| `11112001` | Profile content error. | profile 被改过 / 版本不匹配 | 从 AGC 重新下载 |
| `11112002` | module.json内容错误 | 包内配置被手工改坏 | 回滚 `module.json5` 重打包 |

### 4.3 安装器错误码（`95xxxxx`）

这些码出现在「运行 / `hdc install` / `bm install`」阶段，和设备上已有状态强相关：

| 码 | 错误信息 | 常见原因 | 处理 | 预防 |
| --- | --- | --- | --- | --- |
| `9568332` | `error: install sign info inconsistent.` | 设备上已装应用的签名（密钥 / APP ID）与新包不同；或多个 HAP/HSP 之间签名不一致 | 卸载旧包重装；统一签名材料 | 团队共用一套签名；CI 与本地同材料 |
| `9568322` | `error: signature verification failed due to not trusted app source.` | 用了发布 profile 调调试 / 运行 | 换调试证书与调试 profile | 调试设备只装 debug 签名 |
| `9568329` | `error: verify signature failed.` | 签名包名与 `bundleName` 不一致；三方 HSP 非同包名且非集成态 | 用同包名 HSP / 换正确 p7b | HSP 只给同包名或集成态 |
| `9568297` | `error: install failed due to older sdk version in the device.` | 设备镜像 API 低于编译 SDK | 升级镜像，或降 `compatibleSdkVersion` | 构建机与测试机版本对齐 |
| `9568276` | `error: install already exist.` | `bundleName` 重复 | 换包名或先卸载 | 多环境用不同包名后缀 |
| `9568288` | `error: install failed due to insufficient disk memory.` | 设备空间不足 | 清理设备 | 自动化里先查剩余空间 |
| `9568266` | `error: install permission denied.` | `hdc install` 装 release 签名的企业应用 | 改用 debug 签名 | 企业分发单独走渠道 |
| `9568305` | `error: Failed to install the HAP or HSP because the dependent module does not exist.` | 依赖的 HSP 没装 | 先装 HSP（`hdc install -s xxx.hsp`） | 多模块工程按依赖顺序装 |

### 4.4 调试期错误码（`0040x`）

| 码 | 含义 | 常见原因 | 处理 |
| --- | --- | --- | --- |
| `00401017` | 安装 Hap 包失败 | 见 4.3，先看安装器返回的 `95xxxxx` | 按 4.3 处理 |
| `00401019` | 工程最低兼容 API 与设备 API 不匹配 | `compatibleSdkVersion` 高于设备 | 降版本或换设备 |
| `00401015` | 请先选择设备 | 没连设备 / 未授权 | `hdc list targets` 确认 |
| `00404055` | This app is not installed or not signed with a debug signature. | 包不是 debug 签名 | 换 debug 签名重装 |

### 4.5 签名与安装排查命令

```bash
# 设备与版本
hdc list targets
hdc shell param get const.ohos.apiversion

# 是否已安装、装的是不是 debug 签名
hdc shell "bm dump -a | grep com.example.projectl"
hdc shell "bm dump -n com.example.projectl | grep appProvisionType"   # 预期 "appProvisionType": "debug"

# 卸载重装（签名冲突时最有效的一步）
hdc uninstall com.example.projectl
hdc install -r ./entry-default-signed.hap
```

手工签名（命令行流水线常用，jar 在 `${COMMANDLINE_TOOL_DIR}/command-line-tools/sdk/default/openharmony/toolchains/lib` 下）：

```bash
java -jar hap-sign-tool.jar sign-app \
  -keyAlias "demo_key" -signAlg "SHA256withECDSA" -mode "localSign" \
  -appCertFile "/path/demo.cer" -profileFile "/path/demo.p7b" \
  -inFile "/path/hap-unsigned.hap" -keystoreFile "/path/demo.p12" \
  -outFile "/path/hap-signed.hap" \
  -keyPwd "******" -keystorePwd "******"
```

> 参考：官方文档《[签名工具错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hapsigntool-errorcode)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/hapsigntool-errorcode.md`
>
> 参考：官方文档《[bm工具](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/bm-tool)》｜本地缓存：`cache/official-docs/doccenter-capabilities/bm-tool.md`（9568xxx 安装错误码与处理步骤）
>
> 参考：官方文档《[搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-building-app)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-command-line-building-app.md`（hap-sign-tool 命令与 jar 路径）
>
> 参考：官方文档《[配置调试签名](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-signing)》｜本地缓存：`cache/official-docs/doccenter-deveco-studio/ide-signing-manual.md`（26.0.1 起签名文件位置变化）

## 5. 运行时：先分层，再认码

### 5.1 三种「出错」不是一回事

| 表现 | 本质 | 第一动作 |
| --- | --- | --- |
| 应用直接退出，日志有 `Reason:TypeError` | JS Crash，未捕获异常 | 看 FaultLog 栈顶（1.7 第 6 节） |
| 没退出，但功能失败、`catch` 里拿到 `code` | 业务异常，`BusinessError` | 按第 2 章分类，再查码 |
| 没退出、没异常、界面没反应 | 事件没触发 / 状态没刷新 / 渲染被遮挡 | 1.7 第 8 节的二分法 |

错误码只解决第二种。前两种去 1.7，别在这里找码。

### 5.2 高频运行时错误码表

| 码 | 错误信息 | 常见原因 | 处理 |
| --- | --- | --- | --- |
| `100002` | Uri error. The URI of the page to redirect is incorrect or does not exist. | 页面没注册进 `main_pages.json`；路径拼错 | 对齐 `main_pages.json` 的 `src` |
| `100003` | Page stack error. Too many pages are pushed. | 压栈超过 32 页 | 用 `replaceUrl` 或及时 `back` |
| `100004` | Named route error. The named route does not exist. | `pushNamedRoute` 的 name 未注册 | 核对路由表 |
| `100005` | Builder function not registered. | `navDestination` 的 builder 没注册 | 补 `@Builder` 注册 |
| `100006` | NavDestination not found. | 目标组件没包在 `NavDestination` 里 | 包一层 `NavDestination` |
| `16000001` | The specified ability does not exist. | `bundleName` / `abilityName` 错；目标未安装 | 启动前核对 bundle/ability，失败时降级 |
| `16000011` | The context does not exist. | 传了已销毁的 context | 用 `getUIContext().getHostContext()` 现取 |
| `16000050` | Internal error. | 系统服务内部异常 | 重试一次 + 上报，别吞 |
| `9001001` | Invalid resource ID. | `$r()` 名字错、跨包 `.id` 拿到 `-1` | 改用 `getStringByName` 等按名取 |
| `9001005` | Invalid relative path. | `$rawfile()` 路径错 | 核对 `resources/rawfile` 下真实路径 |
| `14800011` | The current operation failed because the database is corrupted. | 数据库文件损坏 | 备份后重建；不要手改 db 文件 |
| `14800014` | The target instance is already closed. | `RdbStore` 关闭后继续用 | 统一生命周期，关闭即置空 |
| `7400101` | Parameter missing or parameter type incorrect. | 相机入参缺失 / 类型错 | 按相机文档补齐必填项 |
| `7400107` | Can not use camera cause of conflict. | 其他应用占用相机 | 释放占用，或提示用户 |
| `1600004` | Notification disabled. | 通知总开关关闭 | 引导用户开启 |
| `1600005` | Notification slot disabled. | 渠道被关闭 | 引导用户打开对应渠道 |
| `5400102` | Operation not allowed. | 播放器状态不允许该操作 | 按状态机顺序调用 |
| `5400105` | Service died. | 播放服务异常退出 | 重建实例并恢复进度 |

### 5.3 官方样例的默认写法：只打码，不打文案

`camera-kit-avrecorder` 的相机页，每个 `catch` 都只做一件事——把 `code` 和 `message` 打进日志：

```ts
// samples/harmonyos_samples/camera-kit-avrecorder/entry/src/main/ets/pages/Record.ets
// 片段：只保留 catch 分支，省略 try 块
} catch (error) {
  let err = error as BusinessError;
  Logger.error(TAG, `createAVRecorder call failed. error code: ${err.code}`);
}
```

这不是「写得不全」，而是分层正确：**样例负责证明「哪一步会抛码」，产品负责把码翻译成用户能懂的话**。所以第 2 章的 `toAppError` 是你要补的那一层，不是样例缺的东西。

同一个工程里，相机资源释放写在 `aboutToDisappear()`——这也是 `7400107`（相机冲突）最常见的自造原因：页面退出没释放，再进就冲突。

## 6. 权限：201 只是结果，不是原因

### 6.1 三段链路

```text
① module.json5 声明（requestPermissions）
        ↓ 缺了 → 201
② 运行时申请（requestPermissionsFromUser，仅 user_grant）
        ↓ 拒绝 → authResults = -1
③ 拒绝后引导（跳系统设置 / 解释为什么需要）
```

三段任意一段缺失，用户看到的现象都是「功能不可用」，但**修的地方完全不同**。先判断断在哪一段，再动手。

| 现象 | 断在哪 | 判据 |
| --- | --- | --- |
| 一调 API 就 201，且从不弹窗 | ① 没声明 | `module.json5` 里搜不到该权限 |
| 首次弹窗，拒绝后再调报 201 | ② 用户拒绝 | `authResults[i] === -1` |
| 不弹窗直接失败 | ② 已被永久拒绝 | `dialogShownResults` 为 false |
| 换成 `202` | 不是权限问题 | 调了系统 API，换实现 |

### 6.2 声明 + 申请 + 引导

```ts
// entry/src/main/ets/common/PermissionGate.ets
import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

export enum PermissionResult {
  GRANTED,
  DENIED,
  DENIED_FOREVER   // 用户选了「不再询问」，只能引导去设置
}

export async function ensurePermission(
  context: common.UIAbilityContext,
  permission: Permissions
): Promise<PermissionResult> {
  const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
  try {
    // 1) 拿 accessTokenId：官方示例用 getBundleInfoForSelf
    const bundleInfo: bundleManager.BundleInfo =
      await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
    const tokenId: number = bundleInfo.appInfo.accessTokenId;

    // 2) 已授权就直接放行，不要每次都弹窗
    const status: abilityAccessCtrl.GrantStatus = await atManager.checkAccessToken(tokenId, permission);
    if (status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
      return PermissionResult.GRANTED;
    }

    // 3) 未授权则申请；authResults 里 0=授权，-1=拒绝
    const data = await atManager.requestPermissionsFromUser(context, [permission]);
    if (data.authResults[0] === 0) {
      return PermissionResult.GRANTED;
    }
    // dialogShownResults 为 false 说明这次没弹窗（此前已拒绝），只能去设置页
    const shown: boolean = data.dialogShownResults ? data.dialogShownResults[0] : false;
    return shown ? PermissionResult.DENIED : PermissionResult.DENIED_FOREVER;
  } catch (err) {
    const e = err as BusinessError;
    // 12100001：入参错误（权限名拼错、context 类型不对）
    console.error(`ensurePermission failed, code=${e.code}, message=${e.message}`);
    return PermissionResult.DENIED;
  }
}
```

要点：

- **先 `checkAccessToken` 再申请**。已授权还弹窗，是体验问题，不是权限问题。
- **`context` 必须是 `UIAbilityContext`**，且申请时机在 `loadContent()` 之后；否则 `requestPermissionsFromUser` 会失败。
- **`authResults` 是数组**，多权限申请时逐个判断，不要只看 `[0]`。

### 6.3 受限权限（ACL）

`user_grant` 里还有一类「受限权限」，普通声明拿不到，要在 ACL 里额外申请并说明用途，审核通过才能用。判断方法：在[应用权限列表](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/app-permissions)里看该权限的「授权方式」与「ACL 使能」列，而不是靠猜。

### 6.4 权限排错表

| 码 / 现象 | 原因 | 处理 |
| --- | --- | --- |
| `201` | 未声明 / 未申请 / 被拒绝 | 按 6.1 定位到具体一段 |
| `202` | 调用了系统 API | 换普通应用可用的 API，加权限无效 |
| `203` | 企业管控禁用 | `getDisallowedPolicy` 查询后降级 |
| `12100001` | 入参错误 | 检查权限名拼写、`context` 类型 |
| `authResults = -1` | 用户拒绝 | 解释用途；二次申请要走「再次申请」流程 |
| `dialogShownResults = false` | 永久拒绝 | 引导到设置页，不要再硬弹 |
| `801` | 设备不支持 | 能力判断 + 隐藏入口 |

> 参考：官方文档《[向用户申请授权](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/request-user-authorization)》｜本地缓存：`cache/official-docs/doccenter-capabilities/request-user-authorization.md`（`checkAccessToken` 与 `requestPermissionsFromUser` 官方写法）
>
> 参考：官方文档《[申请受限权限](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/declare-permissions-in-acl)》｜本地缓存：`cache/official-docs/doccenter-capabilities/declare-permissions-in-acl.md`
>
> 参考：官方文档《[应用权限列表](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/app-permissions)》｜本地缓存：`cache/official-docs/doccenter-capabilities/app-permissions.md`

## 7. 网络：两套码，一套语义

### 7.1 `2300xxx` 与 `1007900xxx`

| 场景 | 用的接口 | 码前缀 | 超时码 |
| --- | --- | --- | --- |
| 老 `http` 模块 | `@kit.NetworkKit` 的 `http` | `2300xxx` | `2300028` |
| RCP（新工程常用） | `@kit.RemoteCommunicationKit` | `1007900xxx` | `1007900028` |

RCP 的规则在官方文档里写得很直白：`1007900000 ~ 1007900200` 是「`1007900000` + curl 错误码」，`1007900201` 起才是 RCP 自有段。所以 `1007900006` 与 `2300006` 是同一个「域名解析失败」，只是接口不同。

**工程里只留一套。** 在 `Transport` 层把底层码翻译成六类业务错误（3.14 第 4 节给了完整映射），业务层永远看不到 `2300xxx`。

### 7.2 高频网络码

| 码（http / RCP） | 错误信息 | 常见原因 | 处理 | 预防 |
| --- | --- | --- | --- | --- |
| `2300006` / `1007900006` | Failed to resolve the host name. | DNS 失败、域名拼错、无网络 | 提示检查网络；不要无脑重试 | 域名配置化，发版前校验 |
| `2300007` / `1007900007` | Failed to connect to the server. | 服务未起、端口错、被墙 | 检查服务与端口 | 联调环境健康检查 |
| `2300028` / `1007900028` | Operation timeout. | 弱网、服务端阻塞 | 有限次退避重试；RCP 可重建 Session | 超时分级（连接/传输分开） |
| `2300052` / `1007900052` | The server returned nothing (no header or data). | 服务端 204/空响应被当成成功 | 按空响应分支处理 | 接口约定「空」的表示法 |
| `2300058` / `1007900058` | Local SSL certificate error. | 客户端证书 / 本地证书库异常 | 检查证书配置 | 证书随构建注入，别手拷 |
| `2300060` / `1007900060` | Invalid SSL peer certificate or SSH remote key. | 服务端证书过期 / 域名不匹配 / 自签 | 修服务端证书；不要关校验上线 | 证书到期监控 |

### 7.3 `2300058` 与 `2300060` 别搞反

- **`2300058` 本地 SSL 证书错误**：问题在客户端（证书文件、证书库、双向认证配置）。
- **`2300060` 服务端证书不正确**：问题在服务端（过期、域名不匹配、自签、链不全）。

一句记法：**58 查自己，60 查对方。**

### 7.4 分类代码

```ts
// entry/src/main/ets/data/net/NetworkError.ets
import { BusinessError } from '@kit.BasicServicesKit';

// 只做分类，不重试：重试策略由调用方的重试器决定
export function classifyNetworkError(err: Object): string {
  const e = err as BusinessError;
  switch (Number(e.code)) {
    case 2300006:
      return 'dns';
    case 2300007:
      return 'connect';
    case 2300028:
      return 'timeout';
    case 2300052:
      return 'emptyResponse';
    case 2300058:
      return 'tlsLocal';
    case 2300060:
      return 'tlsPeer';
    default:
      return 'other';
  }
}
```

用 RCP 时把 `case` 换成 `1007900xxx`，或在 `Transport` 里统一 `code - 1007900000` 归一——**只在一个文件里做这件事**。

> 参考：官方文档《[HTTP错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-net-http)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-net-http.md`
>
> 参考：官方文档《[RCP错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-remote-communication)》｜本地缓存：`cache/official-docs/doccenter-references/api_errorcode-remote-communication.md`（1007900000+curl 偏移规则、超时阶段划分）

## 8. 现象速查总表

按「你看到什么」排序，先定位到章节，再进表查码。

| 你看到的现象 | 最可能落在 | 先去 |
| --- | --- | --- |
| 同步工程卡住 / 依赖红色波浪线 | 依赖 | 第 3 章，`00308019` / `00308024` |
| 编译报 `Duplicated files` | 构建 | 3.4 节，`select`/`pickFirsts` |
| 编译报找不到模块 / 找不到声明 | 构建 | 3.4 节 + `00309003` |
| 报 `compatibleSdkVersion` 未配置 | 构建 | `00303033` / `00303034` |
| 报工程路径含中文 | 构建 | `00306002` |
| 编译 OOM | 构建 | `00306044` |
| 运行按钮点了，安装失败 | 安装 | 第 4 章，先看 `95xxxxx` |
| `install sign info inconsistent` | 安装 | `9568332`（第 10 章实录） |
| `not trusted app source` | 签名 | `9568322`，换 debug 证书 |
| `verify signature failed` | 签名 | `9568329`，包名与 p7b 不一致 |
| 提示不是 debug 签名 | 调试 | `00404055` |
| 设备 API 低于工程 | 调试 | `00401019` / `9568297` |
| 点跳转没反应或崩溃 | 路由 | `100002`–`100006` |
| 列表数据不显示、日志报数据库异常 | 数据 | `14800011` / `14800014` |
| 相机黑屏 / 打不开 | 媒体 | `7400107` / `7400101` |
| 通知不弹 | 通知 | `1600004` / `1600005` |
| 播放中途停住 | 媒体 | `5400105` / `5400102` |
| 接口失败，日志有 `2300xxx` | 网络 | 第 7 章 |
| 只有超时 | 网络 | `2300028`，判是否弱网 |
| HTTPS 报证书错 | 网络 | 7.3 节，58 与 60 分开查 |
| 功能不可用且报 `201` | 权限 | 第 6 章，三段定位 |
| 报 `202` | 权限（实为 API 选错） | 换 API，加权限没用 |
| 报 `801` / `804` | 能力 | 能力判断 + 降级 / 换真机 |
| 读 `rawfile` 失败 | 资源 | `9001005` |
| 图片/字符串资源拿不到 | 资源 | `9001001` |

## 9. 工具箱：一条命令解决一类问题

| 目的 | 命令 | 说明 |
| --- | --- | --- |
| 看构建版本 | `hvigorw -v`、`ohpm -v`、`hdc -v` | 先确认「工具是不是我以为的那个版本」 |
| 清缓存复跑 | `hvigorw clean --no-daemon` | 排除增量缓存 |
| 带堆栈构建 | `hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon -d --stacktrace` | 3.1 节 |
| 装依赖 | `ohpm install` | `Cannot find module` 第一步 |
| 看依赖树 | `ohpm list` | 排查多版本同名包 |
| 设备列表 | `hdc list targets` | 空列表先查线 / 授权 / 驱动 |
| 设备 API | `hdc shell param get const.ohos.apiversion` | 对齐 `compatibleSdkVersion` |
| 是否安装 | `hdc shell "bm dump -a"`，输出里查 `<bundle>` | 确认装没装 |
| 是否 debug 签名 | `hdc shell "bm dump -n <bundle>"`，看 `appProvisionType` | 预期 `"debug"` |
| 安装 / 卸载 | `hdc install -r x.hap`、`hdc uninstall <bundle>` | 签名冲突时先卸 |
| 实时日志 | `hdc shell hilog -T "Tag"`、`-L E` | 级别与过滤见 1.7 |
| 崩溃现场 | `hdc file recv /data/log/faultlog/faultlogger ./faultlog` | 1.7 第 6 节 |
| 手工签名 | `java -jar hap-sign-tool.jar sign-app`（完整参数见 4.5） | 流水线里替代 IDE 自动签名 |

## 10. 实录：`9568332` 从现象到修复

**现象**：本地一直能跑，同事拉代码后真机运行报：

```text
error: install sign info inconsistent.
code: 9568332
```

**第 1 步：归类。** 错误发生在「安装」阶段，不是运行时——所以不要去看 ArkTS 日志，也不要怀疑业务代码。

**第 2 步：确认码的原文。** 官方 9568332 的处理步骤指向两个方向：设备上已装应用的签名不一致，或多个包之间签名不一致。

**第 3 步：确认设备上现有包的签名类型。**

```bash
hdc shell "bm dump -n com.example.projectl | grep appProvisionType"
```

输出 `"appProvisionType": "release"`：设备上那份包是发布证书签的。如果这次用调试证书，密钥与 APP ID 都对不上，安装器拒绝覆盖。

**第 4 步：卸载重装。**

```bash
hdc uninstall com.example.projectl
hdc install -r ./entry-default-signed.hap
```

安装通过。到这里「问题解决了」，但排错还没结束。

**第 5 步：找根因。** 为什么设备上是 release 包？因为上一轮用发布证书手工装过。团队里「谁的机器装过什么包」不可控，所以：

- 调试设备只装 debug 签名；
- 发布包只在发布渠道与专门设备上验；
- CI 与本地用同一套签名材料（同一 `.p12` / `.cer` / `.p7b`），避免「本地能跑、CI 装不上」。

**第 6 步：预防。** 把「签名一致性」写进验收：任何一次「装不上」，先跑第 3 步那条 `bm dump`，一条命令就能排除 80% 的签名类问题。

同一现场如果报的是 `9568322`（`not trusted app source`），根因换成「用发布 profile 调试」；报 `9568329`（`verify signature failed`），根因换成「p7b 与包名不匹配」。三个码，三条完全不同的修法。

## 11. 提问模板与工单材料

贴给同事 / 提工单时，按这个格式，一次说清：

```text
【环境】DevEco x.x / hvigor x.x / 设备型号 + API（hdc shell param get const.ohos.apiversion）
【阶段】构建 / 安装 / 运行 / 特定操作
【错误码】完整码 + 完整英文错误信息（不要只写"报错了"）
【原文】官方错误码页的"可能原因"里，我排除了哪几条、依据是什么
【已做】clean 复跑 / 换设备 / 卸载重装 / 换签名（逐条打勾）
【复现】最小步骤 1-2-3；必现还是偶现
【证据】hilog 关键 20 行 / FaultLog 栈顶 / 构建第一段 ERROR
```

三类必带材料：

| 阶段 | 必带 |
| --- | --- |
| 构建 | 第一段 ERROR 原文 + `hvigorw -v` + `build-profile.json5` 的 `products` 段 |
| 安装 | `95xxxxx` 码 + `bm dump` 的 `appProvisionType` + 签名来源（debug/release） |
| 运行 | 码 + 栈顶 3 帧 + 触发路径 + 是否只在特定设备复现 |

## 12. 验收清单

- [ ] 拿到任意错误码，能说出它属于哪个码段、由谁抛出
- [ ] 能区分 `201` 与 `202`，并说出各自该改什么
- [ ] 能用 `hvigorw clean --no-daemon` + `-d --stacktrace` 复现一次构建错误
- [ ] 能背出签名三件套（`.p12`/`.cer`/`.p7b`）各自作用与典型错误码
- [ ] 遇到 `9568332`，第一反应是 `bm dump` 查设备已有签名，而不是改代码
- [ ] 能把 `2300058` 与 `2300060` 分开处理
- [ ] 项目里有一层 `toAppError`，业务层不再直接判断裸码
- [ ] 权限问题能按「声明 → 申请 → 引导」三段定位
- [ ] 提交问题时，能按第 11 章模板一次给全材料

## 13. 练习

1. **改造分类器**：给 `toAppError` 加两个码——`7400107`（相机冲突）与 `2300060`（服务端证书），分别归到 `CONFLICT` 与 `NETWORK`，并说明「可重试」该怎么取值。
2. **排错演练**：把工程的 `compatibleSdkVersion` 临时改成高于设备 API 的版本，记录构建、安装、运行三个阶段各报什么码；改回来，写出三者的区别。
3. **写一条预防规则**：针对 `9568332`，给团队写一条不超过 5 行的检查规则，要求能被执行（命令或脚本），而不是「注意签名一致」。

## 14. 自检

1. `00303033`、`9568332`、`100002` 分别由谁抛出？各在哪个阶段出现？
2. 为什么 `err.code === 201` 能写，而 `err.code === 100002` 可能是错的？
3. `2300058` 与 `2300060` 的问题分别在哪一端？各举一个真实原因。
4. 权限报 `201` 时，怎么用一条判据区分「没声明」与「被拒绝」？
5. 安装报 `9568297`，你先改 `compatibleSdkVersion` 还是先升设备镜像？依据是什么？

## 官方样例对照

| 本附录用法 | 官方样例 / Codelab | 对照点 |
| --- | --- | --- |
| 错误码分层与分派 | `samples/harmonyos_samples/RAG_QA/entry/src/main/ets/viewmodel/MyChatLlm.ets` | `catch` 里按 `2300028` / `2300007` / `9999999` 分派状态 |
| 权限三段链路 | `samples/harmonyos_samples/PermissionApplication/entry/src/main/ets/pages/Index.ets` | `getBundleInfoForSelf` 取 tokenId → `checkAccessToken` → `requestPermissionsFromUser` → 引导设置 |
| 相机错误只打码 | `samples/harmonyos_samples/camera-kit-avrecorder/entry/src/main/ets/pages/Record.ets` | 每个 `catch` 只 `Logger.error(...err.code)`；退出时释放相机 |
| 样例工程默认不签名 | `samples/harmonyos_samples/water-flow/build-profile.json5` | `"signingConfigs": []`：样例不带签名材料，运行前要先配本机签名 |

## 参考资料

| # | 主题 | 级别 | 来源 | 本地缓存 |
| --- | --- | --- | --- | --- |
| 1 | 通用错误码 201/202/203/401/801/804 | 官方 | [通用错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-universal) | `doccenter-references/api_errorcode-universal.md` |
| 2 | 路由错误码 100002–100006（string 类型） | 官方 | [页面路由错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-router) | `doccenter-references/api_errorcode-router.md` |
| 3 | Ability 错误码 16000001/16000011/16000050 | 官方 | [Ability错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-ability) | `doccenter-references/api_errorcode-ability.md` |
| 4 | 资源错误码 9001001/9001005 | 官方 | [资源管理错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-resource-manager) | `doccenter-references/api_errorcode-resource-manager.md` |
| 5 | RDB 错误码 14800011/14800014 | 官方 | [RDB错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-data-rdb) | `doccenter-references/api_errorcode-data-rdb.md` |
| 6 | 相机错误码 7400101/7400107 | 官方 | [相机错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-camera) | `doccenter-references/api_errorcode-camera.md` |
| 7 | 通知错误码 1600004/1600005 | 官方 | [通知错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-notification) | `doccenter-references/api_errorcode-notification.md` |
| 8 | 媒体错误码 5400102/5400105 | 官方 | [媒体错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-media) | `doccenter-references/api_errorcode-media.md` |
| 9 | HTTP 错误码 2300xxx | 官方 | [HTTP错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-net-http) | `doccenter-references/api_errorcode-net-http.md` |
| 10 | RCP 错误码与 curl 偏移规则 | 官方 | [RCP错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/errorcode-remote-communication) | `doccenter-references/api_errorcode-remote-communication.md` |
| 11 | hvigor 配置错误码 00303 | 官方 | [配置错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-errorcode-00303-1) | `doccenter-deveco-studio/ide-hvigor-errorcode-00303-1.md` |
| 12 | hvigor 资源缺失错误码 00304 | 官方 | [资源缺失错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-errorcode-00304) | `doccenter-deveco-studio/ide-hvigor-errorcode-00304.md` |
| 13 | hvigor 规格错误码 00306 | 官方 | [规格错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-errorcode-00306) | `doccenter-deveco-studio/ide-hvigor-errorcode-00306.md` |
| 14 | 构建常见问题（Duplicated / Cannot find module / OhmUrl） | 官方 | [编译构建常见问题](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-faqs) | `doccenter-deveco-studio/ide-hvigor-faqs.md` |
| 15 | 工程级 build-profile.json5 字段 | 官方 | [工程级build-profile.json5文件](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-build-profile-app) | `doccenter-deveco-studio/ide-hvigor-build-profile-app.md` |
| 16 | hvigor 命令行参数 `-d` / `--stacktrace` | 官方 | [hvigor命令行](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hvigor-commandline) | `doccenter-deveco-studio/ide-hvigor-commandline.md` |
| 17 | 签名工具错误码 1101/1111 | 官方 | [签名工具错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hapsigntool-errorcode) | `doccenter-deveco-studio/hapsigntool-errorcode.md` |
| 18 | 安装错误码 9568xxx | 官方 | [bm工具](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/bm-tool) | `doccenter-capabilities/bm-tool.md` |
| 19 | 命令行签名命令与 jar 路径 | 官方 | [搭建流水线](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-building-app) | `doccenter-deveco-studio/ide-command-line-building-app.md` |
| 20 | 签名配置与 26.0.1 位置变化 | 官方 | [配置调试签名](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-signing) | `doccenter-deveco-studio/ide-signing-manual.md` |
| 21 | 运行配置错误码 00401 | 官方 | [运行配置错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-debug-errorcode-00401) | `doccenter-deveco-studio/ide-debug-errorcode-00401.md` |
| 22 | hdc 命令失败错误码 00404 | 官方 | [hdc命令失败错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-debug-errorcode-00404) | `doccenter-deveco-studio/ide-debug-errorcode-00404.md` |
| 23 | ohpm 安装错误码 | 官方 | [ohpm install错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-ohpm-install-errorcode) | `doccenter-deveco-studio/ide-ohpm-install-errorcode.md` |
| 24 | ohpm 通用错误码 | 官方 | [ohpm通用错误码](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-ohpm-errorcode-universal) | `doccenter-deveco-studio/ide-ohpm-errorcode-universal.md` |
| 25 | hdc 安装 / 卸载 / bm dump | 官方 | [hdc](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/hdc) | `doccenter-capabilities/hdc.md` |
| 26 | 向用户申请授权 | 官方 | [向用户申请授权](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/request-user-authorization) | `doccenter-capabilities/request-user-authorization.md` |
| 27 | 受限权限 ACL | 官方 | [申请受限权限](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/declare-permissions-in-acl) | `doccenter-capabilities/declare-permissions-in-acl.md` |
| 28 | 应用权限列表 | 官方 | [应用权限列表](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/app-permissions) | `doccenter-capabilities/app-permissions.md` |

## 延伸阅读

- **1.7 调试、日志与排错**：五步法、`hilog`、断点、FaultLog，是本附录的方法底座
- **3C 3.26 命令行构建与 CI**：`hvigorw` 全量命令、流水线里的签名与缓存
- **3B 3.17 权限、安全与隐私**：`user_grant` 全流程、ACL 申请与隐私合规
- **3B 3.14 网络**：错误分类、重试、证书校验的完整实现
- **第 4 部分 4.7 稳定性：崩溃、冻屏与 ANR**：从「定位」走到「预防」
- **附录 C 版本与工具链**：`compatibleSdkVersion` / `targetSdkVersion` 策略与版本对照
