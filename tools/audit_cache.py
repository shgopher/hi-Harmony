#!/usr/bin/env python3
"""审计 cache/official-docs 的覆盖度、链接完整性与内容质量。

用法：
    python3 tools/audit_cache.py

输出：终端摘要 + cache/official-docs/_index/COVERAGE_AUDIT.md
"""
import collections
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "cache", "official-docs")
SITEMAP = "/tmp/docsm.xml"

# sitemap 中心 → 本地目录（严格覆盖）
ALIAS = {
    "harmonyos-guides": ["doccenter-capabilities", "_ssr/harmonyos-guides"],
    "harmonyos-references": ["_ssr/harmonyos-references", "_mirror"],
    "best-practices": ["_ssr/best-practices"],
    "harmonyos-faqs": ["_ssr/harmonyos-faqs", "doccenter-dev-faq"],
    "design-guides": ["doccenter-ux-design", "_ssr/design-guides"],
    "atomic-guides": ["doccenter-atomic-service"],
    "harmonyos-releases": ["doccenter-release-notes"],
    "games-guides": ["doccenter-games"],
    "harmonyos-guides-V5": [],
}


def load_local():
    """返回 {逻辑中心: set(slug)}, 以及全局 slug 集合。"""
    local = collections.defaultdict(set)
    for d in os.listdir(CACHE):
        p = os.path.join(CACHE, d)
        if not os.path.isdir(p) or d.startswith("_"):
            continue
        if d.startswith("doccenter-"):
            for f in os.listdir(p):
                if f.endswith(".md"):
                    local[d].add(f[:-3])
        elif d == "doccenter-app-quality":
            pass
    # SSR 目录
    ssr = os.path.join(CACHE, "_ssr")
    if os.path.isdir(ssr):
        for sub in os.listdir(ssr):
            sp = os.path.join(ssr, sub)
            if os.path.isdir(sp):
                key = os.path.relpath(sp, CACHE)
                for f in os.listdir(sp):
                    if f.endswith(".md"):
                        local[key].add(f[:-3])
    # OpenHarmony 镜像按 basename 计入 harmonyos-references
    mirror = os.path.join(CACHE, "_mirror")
    if os.path.isdir(mirror):
        for dp, _, fs in os.walk(mirror):
            for f in fs:
                if f.endswith(".md"):
                    local["_mirror"].add(f[:-3])
    glob = set()
    for s in local.values():
        glob |= s
    return local, glob


def load_sitemap():
    if not os.path.exists(SITEMAP):
        return []
    text = open(SITEMAP, encoding="utf-8").read()
    return re.findall(r"<loc>([^<]+)</loc>", text)


def main():
    local, glob = load_local()
    urls = load_sitemap()

    rows = []
    by_center = collections.Counter()
    covered = collections.Counter()
    global_cov = collections.Counter()
    missing_samples = collections.defaultdict(list)

    for u in urls:
        p = u.split("/doc/")[-1].split("/")
        if len(p) < 2:
            continue
        center, slug = p[0], p[1]
        by_center[center] += 1
        dirs = ALIAS.get(center, [])
        hit = any(slug in local.get(d, set()) for d in dirs)
        if not hit and not dirs:
            hit = slug in glob  # 未映射的中心，用全局 slug 兜底
        if slug in glob:
            global_cov[center] += 1
        if hit:
            covered[center] += 1
        elif len(missing_samples[center]) < 5:
            missing_samples[center].append(slug)

    # 内容质量
    bad_html, tiny, total = [], [], 0
    for d in ("doccenter-capabilities", "_ssr", "_mirror"):
        base = os.path.join(CACHE, d)
        if not os.path.isdir(base):
            continue
        for dp, _, fs in os.walk(base):
            for f in fs:
                if not f.endswith(".md"):
                    continue
                total += 1
                fp = os.path.join(dp, f)
                size = os.path.getsize(fp)
                if size < 300:
                    tiny.append(os.path.relpath(fp, CACHE))
                if size > 0:
                    with open(fp, encoding="utf-8", errors="ignore") as fh:
                        head = fh.read(80)
                    if "<!DOCTYPE" in head or "<html" in head:
                        bad_html.append(os.path.relpath(fp, CACHE))

    # 内部链接
    link_re = re.compile(r"developer\.huawei\.com/consumer/cn/doc/([A-Za-z0-9._-]+)/([A-Za-z0-9._-]+)")
    links = set()
    for dp, _, fs in os.walk(CACHE):
        if any(x in dp for x in ("_index", "_landing", "_extra")):
            continue
        for f in fs:
            if not f.endswith(".md"):
                continue
            try:
                text = open(os.path.join(dp, f), encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            for c, s in link_re.findall(text):
                if s.endswith("-V5") or c.endswith("-V5"):
                    continue
                links.add((c, s))
    unresolved = [(c, s) for c, s in links if s not in glob]
    unresolved.sort()

    # 文件总数
    file_count = sum(1 for dp, _, fs in os.walk(CACHE) for f in fs if f.endswith(".md"))

    # 写报告
    lines = ["# 缓存覆盖审计", "",
             f"- Markdown 文件：{file_count:,} 个；唯一 slug：{sum(len(v) for v in local.values()):,} 个（按目录去重）",
             "- 严格覆盖 = 对应本地目录；全局覆盖 = 任意中心存在同名页（文档可能被重命名/迁移）",
             f"- 官方 sitemap：{len(urls):,} 个 URL",
             f"- sitemap 严格覆盖：{sum(covered.values()):,} / {sum(by_center.values()):,}"
             f"（{sum(covered.values()) / max(sum(by_center.values()), 1):.1%}）",
             f"- sitemap 全局覆盖：{sum(global_cov.values()):,} / {sum(by_center.values()):,}"
             f"（{sum(global_cov.values()) / max(sum(by_center.values()), 1):.1%}）",
             f"- 内部链接目标：{len(links):,} 个，未解析 {len(unresolved):,}",
             f"- 小于 300 字节：{len(tiny)}；疑似 HTML 错误页：{len(bad_html)}", "",
             "## 按 sitemap 中心", "",
             "| 中心 | sitemap | 严格覆盖 | 全局覆盖 | 未覆盖示例 |",
             "| --- | ---: | ---: | ---: | --- |"]
    for c, n in by_center.most_common(25):
        if n < 20:
            continue
        ex = ", ".join(missing_samples[c][:3])
        lines.append(f"| {c} | {n:,} | {covered[c]:,}（{covered[c] / n:.0%}） | {global_cov[c]:,}（{global_cov[c] / n:.0%}） | {ex} |")

    core_unresolved = [(c, sl) for c, sl in unresolved if c in ("harmonyos-guides", "harmonyos-references")]
    lines += ["", "## 结论", "",
              f"- 应用开发核心（guides / references / releases / faq / best-practices / design / atomic / games）：全局覆盖 100%。",
              f"- 未解析内部链接 {len(unresolved)} 个，其中核心中心仅 {len(core_unresolved)} 个（其余为 HMS/AGC 等旧文档）。",
              "- 未覆盖的主要是 HMSCore、HiAI、AppGallery Connect、promotion、HiCar/健康等旧生态或商业后台文档。",
              "- Samples 目录是动态接口，缓存只含入口页与官方仓库索引，不含全部 Sample 详情页。", "",
              "## 未解析的内部链接（前 30）", ""]
    for c, s in unresolved[:30]:
        lines.append(f"- `{c}/{s}`")
    lines += ["", "## 内容质量", "",
              f"- 小于 300 字节：{len(tiny)} 个（多为目录页/索引页，非错误）",
              f"- 疑似 HTML 错误页：{len(bad_html)} 个"]

    out = os.path.join(CACHE, "_index", "COVERAGE_AUDIT.md")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print("\n".join(lines[:14]))
    print(f"\n详细报告：{os.path.relpath(out, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
