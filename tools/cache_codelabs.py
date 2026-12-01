#!/usr/bin/env python3
"""抓取官方 Codelabs（codelabsPortal）到本地，补齐 samples 代码层。

背景：cache/official-docs 只有文档，没有可运行的示例工程。官方 Codelabs
门户（developer.huawei.com/consumer/cn/codelabsPortal）每个页面都带
“源码下载(.zip)”与 gitcode 仓库地址，可作为第 5 部分复刻的底稿。

用法：
    python3 tools/cache_codelabs.py              # 全量抓取（跳过已存在）
    python3 tools/cache_codelabs.py --limit 5    # 只抓前 5 个，验证用

输出：
    cache/official-docs/_codelabs/<slug>.md      正文 + 源码链接
    cache/official-docs/_index/codelabs.tsv      机器可读索引
    cache/official-docs/_index/CODELABS_INDEX.md 人读索引
"""
import argparse
import gzip
import os
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from lxml import html as LH

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "cache", "official-docs"))
DEST = os.path.join(ROOT, "_codelabs")
INDEX_DIR = os.path.join(ROOT, "_index")
SITEMAP = os.path.join(ROOT, "_extra", "sitemap-codelabs.xml")
SKIP_SLUGS = {
    "EduKit",                                  # 门户落地页，不是 codelab
    "tutorials_AGCPreparation-OpenHarmony",    # Compile SDK 9，鸿蒙 5 以下
    "tutorials_Health_Industry_Sdk_Android",   # Android SDK，不是鸿蒙案例
}
BASE = "https://developer.huawei.com/consumer/cn/codelabsPortal/carddetails/"
UA = "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"
lock = threading.Lock()
_next_slot = [0.0]
MIN_INTERVAL = float(os.environ.get("CODELAB_INTERVAL", "0.35"))
stats = {"ok": 0, "fail": 0, "skip": 0, "bytes": 0}
fails = []
meta = {}


def log(m):
    print(f"[{time.strftime('%H:%M:%S')}] {m}", flush=True)


def text_of(el):
    return re.sub(r"\s+", " ", el.text_content()).strip()


def render_table(tbl):
    rows = []
    for tr in tbl.xpath(".//tr"):
        cells = [text_of(td) for td in tr.xpath("./td|./th")]
        if any(cells):
            rows.append("| " + " | ".join(cells) + " |")
    return "\n".join(rows)


def render(el, depth=0):
    out = []
    for ch in el:
        if not isinstance(ch.tag, str):
            continue
        tag = ch.tag.lower()
        if tag in ("script", "style", "nav", "footer", "header"):
            continue
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            out.append("#" * int(tag[1]) + " " + text_of(ch))
        elif tag == "p":
            t = text_of(ch)
            if t:
                out.append(t)
        elif tag == "pre":
            t = ch.text_content().rstrip()
            if t.strip():
                out.append("```\n" + t + "\n```")
        elif tag == "table":
            r = render_table(ch)
            if r:
                out.append(r)
        elif tag in ("ul", "ol"):
            for li in ch.xpath("./li"):
                t = text_of(li)
                if t:
                    out.append("- " + t)
        elif tag == "blockquote":
            t = text_of(ch)
            if t:
                out.append("> " + t)
        elif tag == "br":
            continue
        else:
            sub = render(ch, depth + 1)
            if sub:
                out.extend(sub)
            elif tag not in ("div", "section", "article", "main", "span", "a"):
                t = text_of(ch)
                if t:
                    out.append(t)
    return out


def parse_page(data, slug):
    doc = LH.document_fromstring(data, parser=LH.HTMLParser(encoding="utf-8", recover=True))
    title = ""
    for t in doc.xpath("//title"):
        title = text_of(t)
    title = re.sub(r"-\s*(Codelabs-华为开发者联盟|Codelabs|HarmonyOS.*)$", "", title).strip()
    if not title:
        h1s = doc.xpath("//h1")
        title = text_of(h1s[0]) if h1s else slug

    desc, keywords = "", ""
    for m in doc.xpath("//meta"):
        name = (m.get("name") or "").lower()
        if name == "description":
            desc = (m.get("content") or "").strip()
        elif name == "keywords":
            keywords = (m.get("content") or "").strip()

    body = doc.xpath('//div[@id="detail_container"]')
    body = body[0] if body else None
    text = "\n\n".join(render(body)) if body is not None else ""
    if len(text) < 200:
        # 兜底：取正文最长的 div（少数页面没有 detail_container）
        best = None
        for d in doc.xpath("//div"):
            t = text_of(d)
            if len(t) > 300 and (best is None or len(t) > len(text_of(best))):
                best = d
        if best is not None:
            text = "\n\n".join(render(best))
    text = re.sub(r"\n{3,}", "\n\n", text)

    repo, zips = "", []
    for a in doc.xpath("//a"):
        href = (a.get("href") or "").strip()
        if "gitcode.com" in href or "gitee.com" in href:
            repo = repo or href
        elif href.lower().endswith(".zip") or ".zip" in href.split("?")[0]:
            zips.append(href)

    updated = re.search(r"更新时间\s*[:：]?\s*(\d{4}-\d{2}-\d{2})", text)
    duration = re.search(r"预计学习时长\s*[:：]?\s*([0-9]+分钟)", text)
    return {
        "slug": slug,
        "title": title,
        "desc": desc,
        "keywords": keywords,
        "repo": repo,
        "zip": zips[0] if zips else "",
        "updated": updated.group(1) if updated else "",
        "duration": duration.group(1) if duration else "",
        "body": text,
    }


def fetch(slug):
    dest = os.path.join(DEST, slug + ".md")
    if os.path.exists(dest) and os.path.getsize(dest) > 200:
        with lock:
            stats["skip"] += 1
        meta[slug] = read_meta(dest)
        return
    with lock:
        now = time.time()
        slot = max(now, _next_slot[0])
        _next_slot[0] = slot + MIN_INTERVAL
    if slot > now:
        time.sleep(slot - now)
    url = BASE + slug
    req = Request(url, headers={"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9",
                                "Accept-Encoding": "gzip"})
    last = None
    for attempt in range(4):
        try:
            with urlopen(req, timeout=60) as r:
                data = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    data = gzip.decompress(data)
            if len(data) < 5000:
                raise ValueError(f"too small ({len(data)})")
            info = parse_page(data, slug)
            if len(info["body"]) < 100:
                raise ValueError("empty body")
            os.makedirs(DEST, exist_ok=True)
            head = [f"<!-- source: {url} -->", f"# {info['title']}", ""]
            if info["desc"]:
                head.append(f"> {info['desc']}")
            facts = []
            if info["updated"]:
                facts.append(f"更新 {info['updated']}")
            if info["duration"]:
                facts.append(f"时长 {info['duration']}")
            if info["repo"]:
                facts.append(f"源码仓库 {info['repo']}")
            if info["zip"]:
                facts.append(f"源码包 {info['zip']}")
            if facts:
                head += ["", "> " + " ｜ ".join(facts)]
            with open(dest, "w", encoding="utf-8") as f:
                f.write("\n".join(head) + "\n\n" + info["body"] + "\n")
            with lock:
                stats["ok"] += 1
                stats["bytes"] += len(info["body"])
                meta[slug] = info
            return
        except HTTPError as e:
            last = e
            time.sleep(20 * (attempt + 1) if e.code in (429, 503) else 1.0 * (attempt + 1))
        except (URLError, TimeoutError, OSError, ValueError) as e:
            last = e
            time.sleep(1.5 * (attempt + 1))
    with lock:
        stats["fail"] += 1
        fails.append((slug, str(last)))
        log(f"FAIL {slug} :: {last}")


def read_meta(path):
    """已存在文件时，从首部注释/引用还原索引字段。"""
    with open(path, encoding="utf-8") as f:
        head = f.read(2000)
    title = re.search(r"^# (.+)$", head, re.M)
    desc = re.search(r"^> (.+)$", head, re.M)
    repo = re.search(r"源码仓库\s+(\S+)", head)
    zipu = re.search(r"源码包\s+(\S+)", head)
    return {"slug": os.path.basename(path)[:-3],
            "title": title.group(1).strip() if title else "",
            "desc": desc.group(1).strip() if desc else "",
            "keywords": "",
            "repo": repo.group(1) if repo else "",
            "zip": zipu.group(1) if zipu else "",
            "updated": "", "duration": "", "body": ""}


def load_slugs(limit=0):
    text = open(SITEMAP, encoding="utf-8").read()
    slugs = []
    for u in re.findall(r"<loc>([^<]+)</loc>", text):
        if "carddetails" in u:
            slugs.append(u.rstrip("/").split("/")[-1])
    seen, out = set(), []
    for s in slugs:
        if s in SKIP_SLUGS:
            continue
        if s not in seen:
            seen.add(s)
            out.append(s)
    return out[:limit] if limit else out


def write_index(rows):
    os.makedirs(INDEX_DIR, exist_ok=True)
    tsv = os.path.join(INDEX_DIR, "codelabs.tsv")
    with open(tsv, "w", encoding="utf-8") as f:
        f.write("slug\ttitle\trepo\tupdated\tduration\tdesc\n")
        for r in rows:
            f.write("\t".join([r["slug"], r["title"], r["repo"], r["updated"],
                               r["duration"], r["desc"].replace("\t", " ")]) + "\n")

    md = os.path.join(INDEX_DIR, "CODELABS_INDEX.md")
    with_repo = sum(1 for r in rows if r["repo"])
    with_zip = sum(1 for r in rows if r["zip"])
    lines = ["# 官方 Codelabs 索引", "",
             f"- 抓取时间：{time.strftime('%Y-%m-%d %H:%M')}",
             f"- 条目：{len(rows)} 个；带 gitcode 仓库：{with_repo}；带源码包：{with_zip}",
             f"- 正文目录：`cache/official-docs/_codelabs/`（每个 slug 一个 md）",
             f"- 机器可读索引：`cache/official-docs/_index/codelabs.tsv`", "",
             "| # | 标题 | 更新 | 时长 | 源码 | 本地文件 |",
             "| ---: | --- | --- | --- | --- | --- |"]
    for i, r in enumerate(rows, 1):
        link = f"[{r['slug']}](../_codelabs/{r['slug']}.md)"
        src = f"[gitcode]({r['repo']})" if r["repo"] else ""
        lines.append(f"| {i} | {r['title']} | {r['updated']} | {r['duration']} | {src} | {link} |")
    with open(md, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    return md


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--workers", type=int, default=6)
    args = ap.parse_args()

    slugs = load_slugs(args.limit)
    log(f"codelabs: {len(slugs)} workers={args.workers}")
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futs = [pool.submit(fetch, s) for s in slugs]
        last = time.time()
        for i, fu in enumerate(as_completed(futs), 1):
            fu.result()
            if time.time() - last > 15:
                log(f"{i}/{len(slugs)} ok={stats['ok']} skip={stats['skip']} fail={stats['fail']}")
                last = time.time()

    rows = [meta[s] for s in slugs if s in meta]
    rows.sort(key=lambda r: (r["updated"] or "0000"), reverse=True)
    md = write_index(rows)
    log(f"DONE ok={stats['ok']} skip={stats['skip']} fail={stats['fail']} "
        f"text_bytes={stats['bytes']} index={os.path.relpath(md, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
