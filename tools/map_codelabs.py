#!/usr/bin/env python3
"""把已抓取的 Codelab 映射到《目录.md》的章节，输出覆盖率报告。

用法：
    python3 tools/map_codelabs.py

输入：
    cache/official-docs/_index/codelabs.tsv
    cache/official-docs/_codelabs/<slug>.md
    目录.md
输出：
    cache/official-docs/_index/CODELABS_BY_CHAPTER.md

注意：规则是“关键词初判”，用于找覆盖缺口，不代表最终归属；
进正文前需人工复核。
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "cache", "official-docs")
TSV = os.path.join(CACHE, "_index", "codelabs.tsv")
OUT = os.path.join(CACHE, "_index", "CODELABS_BY_CHAPTER.md")
OUTLINE = os.path.join(ROOT, "目录.md")

# 顺序敏感：先匹配到的规则生效
RULES = [
    # —— Kit 专属能力优先，避免被 ArkTS/Native 等宽词抢走 ——
    (r"状态管理V2|status-managementV2|shopping-cart-v2", "3.4"),
    (r"ScanKit|扫码", "3E.2"),
    (r"AdsKit|广告", "3E.4"),
    (r"AccountKit|minors_mode|minorsMode|免密登录|验证码登录|一键登录|未成年人|LoginDemo", "3E.1"),
    (r"WalletKit|钱包", "3E.5"),
    (r"IAPKit|Paymentkit|支付", "3D.2"),
    (r"Map|地图|OHMapDemo", "3D.3"),
    (r"GameService|Gameobe|Gamemme|OpenGTX|XEngineKit|GraphicsAccelerate|CANNKit|"
     r"联机对战|超分|VRS|图形加速", "3D.6"),
    (r"AtomicService|元服务|ASCF", "3E.6"),
    # —— 性能 / 稳定性 先于“Native”“ArkTS”等宽词 ——
    (r"Profiler|HWASan|MemoryCorruption|Appfreeze|ResourceLeak|memory-leak|"
     r"踩内存|冻屏|资源泄漏|冷启动|滑动场景|转场场景|启动加速|性能工具|性能优化", "4.4"),
    (r"DevEcoTesting|Hypium|回归测试|场景化性能测试", "3.24"),
    (r"DevEcoStudio|DevEco Code|DevEcoCode|高效开发|开发前的准备", "1.2"),
    # —— 语言 / UI ——
    (r"ArkTSBasicSyntax|ArkTSIntermediateSyntax|ArkTSAlgorithm|ArkTS语法|ArkTS基础", "3.1"),
    (r"PageAndData0[1-4]|HelloWorld|QuickStart|从简单页面|构建更加丰富", "1.4"),
    (r"MultipleDialog|多种样式弹窗", "3.9"),
    (r"SimpleCalculator|简易计算器", "1.5"),
    (r"AGCPreparation|AppGalleryKit|AppGallery Connect", "3.25"),
    (r"Worker", "3.2"),
    (r"AnimateRefresh|下拉刷新动画|Animation|显式动画", "3.8"),
    (r"ElectronicAlbum|电子相册|ImageEdit|图片编辑", "3.15"),
    (r"Pedometer|计步", "3E.3"),
    (r"SettingUpComponentNavigation|组件导航", "3.7"),
    (r"TransitionAnimation|ImmersiveAndDarkModeFit|Transition", "3.8"),
    (r"Canvas|抽奖转盘|XComponent|Kaleidoscope|万花筒", "3.10"),
    (r"LayoutAlign|MultiAdaptiveLayout|GridAndList|WaterFlow|List|BuildItem|SwiperBanner|"
     r"SecondLevelLinkage|DataDrivenUIUpdates|Setting_Font_Size|自适应布局|商品列表|瀑布流", "3.5"),
    # —— 框架 / 核心能力 ——
    (r"UIAbilityLifeCycle|LaunchUIAbility|UIAbility|生命周期", "3.11"),
    (r"AppLinkingKit|延迟链接", "3.12"),
    (r"ShareKit|华为分享", "3.12"),
    (r"Rdb|Preferences|FilesManger|File-Bckup|FileManager|AssetDownload|保存应用数据|"
     r"用户首选项|文件管理|本地备份|回收站|键值数据库", "3.13"),
    (r"HttpsRequest|obtain-network-data|RCP|Network-Boost|CloudFoundationKit|Prefetch|"
     r"网络获取|远场HTTP|网络加速", "3.14"),
    (r"Live-View|实况窗|Push|推送|Notification|通知|DownloadNotification", "3.16"),
    (r"DeviceSecurity|SafetyDetect|TrustedApp|BusinessRisk|OnlineAuthentication|FIDO|"
     r"IFAA|SOTER|EnterpriseDataGuard|数据保护|安全检测|设备状态", "3.17"),
    (r"DistributedFlow|DistributedMail|DistributedContacts|application-continuation|"
     r"CrossDevice|MultiDeviceLocation|分布式|接续|流转|跨设备", "3.19"),
    (r"Speech|Voice|TTS|语音|Vision|视觉|NaturalLanguage|自然语言|LocalChat|rag_email|"
     r"问答|智能朗读", "3.20"),
    (r"Arkweb|WebCookie|H5|ArkwebPageAdaptation", "3.21"),
    (r"NAPI|NativeCase|本地库|C标准库|Native交互|ArkTS与Native", "3.22"),
    (r"BasicArchitectureDesign|MVVM|三层架构", "3.23"),
    (r"DevelopOnceDeployAnywhere|MultiWeather|Conmmunication|一多|多端部署", "2.7"),
    # —— 兜底：Kit 专题 ——
    (r"PenKit|ReaderKit|PDFKit|Weather|Ringtone|StatusBar|CarKit|CallKit|ScreenTimeGuard|"
     r"EnterpriseSpace|scenariofusionkit|UIDesignKit|IntentsKit|PreviewKit|"
     r"RemoteCommunication|Nearlink|Health|Wear|穿戴|心率|手写笔|电子书|PDF|天气|"
     r"铃声|车联|通话|屏幕时间|空间互传|意图|预览|星闪|健康|"
     r"AREngine|AR引擎|OxHornCampus|溪村小镇|NewsRelease|新闻发布|NewsData|新闻数据",
     "3D.SPECIAL"),
]

SPECIAL = "3D.SPECIAL"


def load_chapters():
    chaps = []
    pat = re.compile(r"^###\s+((?:\d+[A-E]?\.\d+)|[A-E]\.)\s+(.+?)\s*$")
    with open(OUTLINE, encoding="utf-8") as f:
        for line in f:
            m = pat.match(line)
            if m and not m.group(1).startswith("0.") and not re.match(r"^[A-E]\.$", m.group(1)):
                title = re.sub(r"[●◐○]|【[^】]*】", "", m.group(2)).strip()
                chaps.append((m.group(1), title))
    return chaps


def load_rows():
    rows = []
    with open(TSV, encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) >= 2:
                rows.append({"slug": p[0], "title": p[1],
                             "repo": p[2] if len(p) > 2 else ""})
    return rows


def classify(row):
    hay = row["slug"] + " " + row["title"]
    for pat, ch in RULES:
        if re.search(pat, hay, re.I):
            return ch
    return ""


def main():
    chaps = load_chapters()
    rows = load_rows()
    buckets = {}
    for r in rows:
        ch = classify(r)
        buckets.setdefault(ch, []).append(r)

    lines = ["# Codelab → 章节覆盖报告", "",
             f"- 来源：`cache/official-docs/_codelabs/`（{len(rows)} 个官方 Codelab）",
             "- 归类规则：标题/slug 关键词初判，**仅供参考**，写正文前需人工复核",
             f"- 无法归类的：{len(buckets.get('', []))} 个；Kit 专题：{len(buckets.get(SPECIAL, []))} 个",
             "", "## 已覆盖章节", "",
             "| 章节 | 标题 | 数量 | Codelab |", "| --- | --- | ---: | --- |"]
    covered = 0
    total = 0
    for num, title in chaps:
        items = buckets.get(num, [])
        total += 1
        if not items:
            continue
        covered += 1
        names = "、".join(i["title"] for i in items[:6])
        if len(items) > 6:
            names += f" 等 {len(items)} 个"
        lines.append(f"| {num} | {title} | {len(items)} | {names} |")

    lines += ["", f"覆盖率：**{covered} / {total}** 章有至少一个 Codelab。", "",
              "## 没有 Codelab 的章节", ""]
    for num, title in chaps:
        if not buckets.get(num):
            lines.append(f"- {num} {title}")

    if buckets.get(SPECIAL):
        lines += ["", "## Kit 专题（暂未对应章节）", ""]
        for i in buckets[SPECIAL]:
            lines.append(f"- {i['title']}（`{i['slug']}`）")
    if buckets.get(""):
        lines += ["", "## 未归类", ""]
        for i in buckets[""]:
            lines.append(f"- {i['title']}（`{i['slug']}`）")

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"章节 {total}，有 Codelab {covered}，Kit 专题 {len(buckets.get(SPECIAL, []))}，"
          f"未归类 {len(buckets.get('', []))}")
    print(f"报告：{os.path.relpath(OUT, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
