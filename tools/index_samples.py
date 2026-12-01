#!/usr/bin/env python3
"""给 samples/ 下的每个仓库打能力标签，生成写教程用的检索索引。

标签来源（都来自代码/配置实测，不看仓库名）：
  - Kit：`.ets/.ts` 里 `from '@kit.XxxKit'`、`from '@ohos.xxx'` 的 import 统计
  - 组件：ArkUI 组件构造函数（`WaterFlow(`、`Tabs(`…）出现次数
  - 类目：Kit + 关键词 + 目录结构（多端看 products/{pc,tv,wearable}）推导
  - 关键词：API 描述 + README 标题 + 顶层目录 + 主要 Kit/组件名

用法：
    python3 tools/index_samples.py                 # 全量重建（约 1–2 分钟）
    python3 tools/index_samples.py --only HarmonyOS_Samples
输出：
    cache/official-docs/_index/samples_tags.tsv   机器可读（find_docs.py 用）
    samples/SAMPLES_INDEX.md                      人读（按类目分组）
"""
import argparse
import json
import os
import re
import sys
from collections import Counter, defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SAMPLES = os.path.join(ROOT, "samples")
CACHE = os.path.join(ROOT, "cache", "official-docs")
OUT_TSV = os.path.join(CACHE, "_index", "samples_tags.tsv")
OUT_MD = os.path.join(SAMPLES, "SAMPLES_INDEX.md")
DESC = "/tmp/repos_all.jsonl"

CODE_EXT = {".ets", ".ts", ".js", ".tsx", ".jsx", ".cpp", ".h", ".hpp", ".c", ".cc", ".java", ".py", ".sh"}
SKIP_DIRS = {".git", "node_modules", "oh_modules", "build"}

# ArkUI 常用组件（构造函数形式出现）
COMPONENTS = """Text Image Button List Grid Swiper Tabs Navigation WaterFlow Scroll Stack Flex Column Row
RelativeContainer TextInput TextArea Search Web XComponent Canvas Video Progress Slider Toggle Checkbox
Radio Select Menu Dialog CustomDialogController Picker DatePicker TimePicker Refresh Badge SymbolGlyph
Shape Path Circle Line Rect Polygon Marquee Stepper Rating Counter Divider Blank LoadingProgress QRCode
PatternLock Calendar AlertDialog ActionSheet GridItem ListItem SwiperController TabsController
ScrollableCommon RefreshComponent FormComponent EffectComponent""".split()

# Kit → 能力类目
KIT_CATS = {
    "媒体": ["MediaKit", "AudioKit", "CameraKit", "AVSessionKit", "MediaLibraryKit", "AVCodecKit",
             "ImageKit", "VideoProcessingKit"],
    "图形": ["ArkGraphics2D", "GraphicsAccelerateKit", "XEngineKit", "SpatialReconKit", "AREngine"],
    "网络": ["NetworkKit", "RemoteCommunicationKit", "ArkWeb", "CloudFoundationKit", "NetworkBoostKit"],
    "数据": ["ArkData", "DataProtectionKit", "DistributedDataKit", "DataAugmentationKit"],
    "安全": ["CryptoArchitectureKit", "UniversalKeystoreKit", "DeviceSecurityKit", "AssetStoreKit",
             "DeviceCertificateKit", "EnterpriseThreatProtectionKit", "DataLossPreventionKit",
             "AntiFraudKit"],
    "AI": ["CoreVisionKit", "CoreSpeechKit", "MindSporeLiteKit", "NaturalLanguageKit", "IntentsKit",
           "VisionKit", "SpeechKit"],
    "位置地图": ["LocationKit", "MapKit", "MapKitCore"],
    "账号支付": ["AccountKit", "PaymentKit", "IAPKit", "WalletKit", "OnlineAuthenticationKit"],
    "推送通知": ["PushKit", "NotificationKit", "ReminderAgentKit"],
    "卡片实况": ["FormKit", "LiveViewKit", "ServiceNotificationKit"],
    "分布式协同": ["DistributedServiceKit", "CollaborationKit", "DistributedHardwareKit",
                   "ServiceCollaborationKit", "NearLinkKit", "CastPlus"],
    "多设备": ["MultimodalAwarenessKit", "WearableKit"],
    "企业办公": ["EnterpriseSpaceKit", "EnterpriseDataGuardKit", "FileManagerServiceKit"],
    "游戏": ["GameServiceKit", "GamePerformanceKit", "OpenGTX"],
    "广告推荐": ["AdsKit", "ScenarioFusionKit", "AppGalleryKit"],
    "端云/云开发": ["CloudDB", "CloudFoundationKit", "AGCKit"],
    "输入编辑": ["IMEKit", "Penkit", "PenKit"],
    "文档阅读": ["ReaderKit", "PDFKit", "PrintKit"],
    "窗口系统": ["StatusBarExtensionKit", "DeskTopExtensionKit", "WindowManager", "FormKit"],
    "连接外设": ["ConnectivityKit", "NearLinkKit", "BluetoothKit", "NFCKit"],
    "通话通信": ["CallKit", "CallServiceKit", "RTCKit", "VoIPKit"],
    "健康运动": ["HealthServiceKit", "WearableKit"],
    "预览扫码": ["PreviewKit", "ScanKit", "CodeScannerKit"],
    "文件存储": ["CoreFileKit", "FileManagerServiceKit", "FileKit"],
    "UI设计": ["UIDesignKit", "ArkUI"],
}

# 泛用 Kit：几乎每个应用都有，不参与“能力占比”计算，也不单独成类
GENERIC_KITS = {"AbilityKit", "ArkUI", "ArkTS", "BasicServicesKit", "TestKit", "LocalizationKit",
                "PerformanceAnalysisKit", "AccessibilityKit", "hilog", "BackgroundTasksKit",
                "CoreFileKit", "SyncKit"}

CAT_RULES = [
    ("多端/一多", r"多端|一多|一次开发|\bpc\b|2in1|平板|折叠|穿戴|手表|\btv\b|大屏|响应式|breakpoint|横竖屏"),
    ("性能", r"性能|优化|卡顿|启动速度|内存|泄漏|耗时|流畅|掉帧|刷新率|预热|预加载|\btrace\b|着色器预编译"),
    ("组件", r"组件库|组件示例|自定义组件|布局|动画|动效|交互|滑动|列表|长按|弹窗"),
    ("媒体", r"音频|视频|相机|拍照|图像|图片|播放|录制|音效|\bpcm\b|\baudio\b|\bvideo\b|\bcamera\b"),
    ("图形", r"图形|3d|渲染|绘制|画布|\bopengl\b|\bvulkan\b|纹理|\bxengine\b|\bgles\b"),
    ("网络", r"网络|\bhttp\b|\bsocket\b|\bweb\b|\bcookie\b|下载|上传|请求|\bcdn\b"),
    ("数据", r"数据库|\brdb\b|\bpreferences\b|\bkv\b|存储|序列化|数据迁移|沙箱文件"),
    ("安全", r"安全|隐私|加密|证书|密钥|权限申请|防窥|风控|\battest\b"),
    ("AI", r"\bai\b|智能体|识别|\bocr\b|语音|图像分割|大模型|\bmindspore\b|推理|机器学习"),
    ("位置地图", r"定位|地图|导航|\blocation\b|\bmap\b"),
    ("账号支付", r"账号|登录|支付|订单|\biap\b|\bwallet\b|认证"),
    ("推送通知", r"推送|通知|\bpush\b|\bnotification\b"),
    ("卡片实况", r"服务卡片|实况窗|卡片刷新|\bform\b|\bliveview\b"),
    ("分布式协同", r"分布式|协同|跨设备|流转|接力|投屏|共享|互联|碰一碰"),
    ("应用框架", r"ability|生命周期|路由|状态管理|窗口|上下文|启动框架|\bmodule\b"),
    ("连接外设", r"蓝牙|\bnfc\b|近场通信|星闪|外设|投屏|键盘|鼠标"),
    ("工具/工程", r"脚手架|工程化|命令行|\bcli\b|代码检查|上架工具"),
]

def log(m):
    print(m, flush=True)


def load_descriptions():
    """仓库说明：优先组织 API 的 description，其次 codelabs.tsv 的标题。"""
    out = {}
    tsv = os.path.join(CACHE, "_index", "codelabs.tsv")
    if os.path.exists(tsv):
        with open(tsv, encoding="utf-8") as f:
            next(f, None)
            for line in f:
                p = line.rstrip("\n").split("\t")
                if len(p) < 3 or not p[2]:
                    continue
                m = re.match(r"https?://(?:gitcode|gitee)\.com/([^/]+)/([^/?#]+)", p[2].strip())
                if m:
                    key = (m.group(1) + "/" + re.sub(r"\.git$", "", m.group(2))).lower()
                    out.setdefault(key, p[1])
    if os.path.exists(DESC):
        for line in open(DESC, encoding="utf-8"):
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if r.get("description"):
                out["harmonyos_samples/" + r["path"].lower()] = r["description"]
    return out


COMP_RE = re.compile(r"(?<![\w.])(" + "|".join(sorted(COMPONENTS, key=len, reverse=True)) + r")\s*\(")
KIT_RE = re.compile(r"import\s+\w+\s+from\s+['\"]@kit\.([A-Za-z0-9_]+)['\"]")
KIT_SYM_RE = re.compile(r"import\s*\{([^}]*)\}\s*from\s*['\"]@kit\.([A-Za-z0-9_]+)['\"]")
OHOS_RE = re.compile(r"from\s+['\"]@ohos\.([A-Za-z0-9_.]+)['\"]")


def scan_repo(path):
    kits, comps = Counter(), Counter()
    exts = Counter()
    readme_text = ""
    top_dirs = []
    for entry in os.scandir(path):
        if entry.is_dir() and entry.name not in SKIP_DIRS:
            top_dirs.append(entry.name)
    for dp, dn, fs in os.walk(path):
        dn[:] = [d for d in dn if d not in SKIP_DIRS]
        for f in fs:
            p = os.path.join(dp, f)
            ext = os.path.splitext(f)[1].lower()
            exts[ext] += 1
            if ext not in CODE_EXT and not f.lower().startswith("readme"):
                continue
            try:
                txt = open(p, encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            if f.lower().startswith("readme"):
                readme_text += txt[:6000] + "\n"
                continue
            if ext in (".ets", ".ts", ".js", ".tsx", ".jsx"):
                for syms, kit in KIT_SYM_RE.findall(txt):
                    if kit == "PerformanceAnalysisKit" and "hilog" in syms and not any(
                            x in syms for x in ("hiTraceMeter", "hiAppEvent", "hiChecker", "hidebug", "hiviewdfx")):
                        kits["hilog"] += 1
                    else:
                        kits[kit] += 1
                for kit in KIT_RE.findall(txt):
                    kits[kit] += 1
                for m in OHOS_RE.findall(txt):
                    kits["ohos:" + m] += 1
                for c in COMP_RE.findall(txt):
                    comps[c] += 1
    return kits, comps, exts, readme_text, top_dirs


def categories(kits, comps, readme, desc, name, top_dirs, exts):
    """类目 = Kit 占比（>=12% 且 >=3 次） + 名称/描述关键词 + 目录结构。"""
    cats = set()
    real = {k: v for k, v in kits.items() if k not in GENERIC_KITS and not k.startswith("ohos:")}
    total_kit = sum(real.values()) or 0
    if total_kit >= 3:  # Kit 样本太少时容易误判，只看关键词
        for cat, ks in KIT_CATS.items():
            hit = sum(real.get(k, 0) for k in ks)
            share = hit / total_kit
            if (hit >= 2 and share >= 0.25) or (hit >= 5 and share >= 0.12):
                cats.add(cat)
    head = ""
    for line in readme.splitlines():
        if line.startswith("#"):
            head = line.lstrip("# ").strip()
            break
    if desc:
        blob = (" ".join([name, desc])).lower()
    else:
        blob = (" ".join([name, head, " ".join(top_dirs)])).lower()
    for cat, pat in CAT_RULES:
        if re.search(pat, blob):
            cats.add(cat)
    if sum(comps.values()) >= 100:
        cats.add("组件")
    if not any(exts.get(e) for e in (".ets", ".ts", ".cpp", ".java", ".js")):
        cats.add("文档/清单")
    if exts.get(".java", 0) > 5:
        cats.add("服务端")
    if any(d in ("pc", "tv", "wearable", "tablet") for d in top_dirs):
        cats.add("多端/一多")
    if not cats:
        cats.add("未分类")
    return sorted(cats)


def build(only=None):
    descs = load_descriptions()
    rows = []
    owners = sorted(d for d in os.listdir(SAMPLES) if os.path.isdir(os.path.join(SAMPLES, d)))
    for owner in owners:
        if only and owner.lower() != only.lower():
            continue
        for name in sorted(os.listdir(os.path.join(SAMPLES, owner))):
            path = os.path.join(SAMPLES, owner, name)
            if not os.path.isdir(os.path.join(path, ".git")):
                continue
            kits, comps, exts, readme, top_dirs = scan_repo(path)
            desc = descs.get(f"{owner}/{name}".lower()) or descs.get(f"harmonyos_samples/{name}".lower(), "")
            if not desc:
                desc = descs.get(name.lower(), "")
            cats = categories(kits, comps, readme, desc, name, top_dirs, exts)
            nbytes = nfiles = 0
            for dp, dn, fs in os.walk(path):
                dn[:] = [d for d in dn if d not in SKIP_DIRS]
                for f in fs:
                    fp = os.path.join(dp, f)
                    try:
                        if os.path.isfile(fp) and not os.path.islink(fp):
                            nbytes += os.path.getsize(fp)
                            nfiles += 1
                    except OSError:
                        pass
            show_kits = [(k, v) for k, v in kits.most_common(10) if not k.startswith("ohos:")]
            if not show_kits:
                show_kits = kits.most_common(6)
            top_kits = [f"{k.split(':')[-1]}({v})" for k, v in show_kits[:6]]
            top_comps = [f"{k}({v})" for k, v in comps.most_common(6)]
            kw = " ".join([
                name, desc, " ".join(top_dirs),
                " ".join(k.split("(")[0] for k in top_kits),
                " ".join(c.split("(")[0] for c in top_comps),
            ])
            rows.append({"repo": f"{owner}/{name}", "owner": owner, "name": name,
                         "path": os.path.relpath(path, ROOT),
                         "cats": cats, "kits": top_kits, "comps": top_comps,
                         "kw": re.sub(r"\s+", " ", kw).strip(),
                         "files": nfiles, "bytes": nbytes})
            log(f"  {owner}/{name}  [{', '.join(cats)}]")
    return rows


def write_tsv(rows):
    os.makedirs(os.path.dirname(OUT_TSV), exist_ok=True)
    with open(OUT_TSV, "w", encoding="utf-8") as f:
        f.write("repo\tpath\tcats\tkits\tcomps\tkeywords\tfiles\tbytes\n")
        for r in rows:
            f.write("\t".join([r["repo"], r["path"], "|".join(r["cats"]), "|".join(r["kits"]),
                               "|".join(r["comps"]), r["kw"], str(r["files"]), str(r["bytes"])]) + "\n")


def write_md(rows):
    by_cat = defaultdict(list)
    for r in rows:
        for c in r["cats"]:
            by_cat[c].append(r)
    total = sum(r["bytes"] for r in rows)
    lines = ["# samples/ 能力标签索引", "",
             f"- 生成：{len(rows)} 个仓库，代码+配置 {total/1048576:.0f} MB；来源 `cache/official-docs/_index/samples_tags.tsv`",
             "- 标签来自实测：Kit = `.ets/.ts` 的 `@kit.*` / `@ohos.*` import；组件 = ArkUI 构造函数出现次数；类目 = Kit+关键词+目录结构",
             "- 用法：`python3 ~/.dsh/skills/harmony-docs-cache/scripts/find_docs.py \"关键词\" --cases`（会自动命中本索引）",
             "", "## 按类目", "", "| 类目 | 仓库数 |", "| --- | ---: |"]
    for c in sorted(by_cat, key=lambda x: -len(by_cat[x])):
        lines.append(f"| {c} | {len(by_cat[c])} |")
    for c in sorted(by_cat, key=lambda x: -len(by_cat[x])):
        lines += ["", f"## {c}", "", "| 仓库 | Kit（前 3） | 组件（前 3） | 体积 |", "| --- | --- | --- | ---: |"]
        for r in sorted(by_cat[c], key=lambda x: -x["bytes"]):
            kb = r["bytes"] / 1024
            size = f"{kb/1024:.1f}M" if kb > 1024 else f"{kb:.0f}K"
            spec = [k for k in r["kits"] if k.split("(")[0] not in GENERIC_KITS
                    and k.split("(")[0] != "hilog" and not k.startswith("ohos:")]
            if not spec:
                spec = [k for k in r["kits"] if not k.startswith("ohos:") and k.split("(")[0] != "hilog"]
            lines.append(f"| `{r['repo']}` | {', '.join(k.split('(')[0] for k in (spec or ["—"])[:3]) or '—'} | "
                         f"{', '.join(x.split('(')[0] for x in r['comps'][:3]) or '—'} | {size} |")
    open(OUT_MD, "w", encoding="utf-8").write("\n".join(lines) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default=None, help="只索引某个 owner，如 HarmonyOS_Samples")
    args = ap.parse_args()
    log(f"索引 samples/ …（only={args.only or '全部'}）")
    rows = build(args.only)
    write_tsv(rows)
    write_md(rows)
    log(f"DONE {len(rows)} 个仓库 → {os.path.relpath(OUT_TSV, ROOT)} / {os.path.relpath(OUT_MD, ROOT)}")
    # 顺手同步进 search.db 的 repo_tags（库存在时秒级完成）
    db = os.path.join(CACHE, "_index", "search.db")
    if os.path.exists(db):
        try:
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            import build_search_index as B
            B.tags_only()
        except Exception as e:  # noqa: BLE001
            log(f"repo_tags 同步跳过：{e}")
    c = Counter()
    for r in rows:
        for x in r["cats"]:
            c[x] += 1
    log("类目分布：" + ", ".join(f"{k}={v}" for k, v in c.most_common()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
