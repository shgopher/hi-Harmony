#!/usr/bin/env python3
"""给每个 Codelab 打上官方版本标签（HarmonyOS 5+ / NEXT / OpenHarmony / 旧版）。

官方在页面 <meta name="keywords"> 里标注适用版本，例如：
    基于List组件实现商品列表,HarmonyOS 5及以上
没有标签的，退回正文里的 SDK 版本（HarmonyOS 6.0.2 Release / Compile SDK 9）。

用法：
    python3 tools/version_codelabs.py
输出：
    cache/official-docs/_index/codelabs_versions.tsv   slug / 标签 / 判定 / 证据
"""
import gzip
import os
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "cache", "official-docs")
SRC = os.path.join(CACHE, "_index", "codelabs.tsv")
OUT = os.path.join(CACHE, "_index", "codelabs_versions.tsv")
BASE = "https://developer.huawei.com/consumer/cn/codelabsPortal/carddetails/"
UA = "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"

lock = threading.Lock()
_next = [0.0]
INTERVAL = float(os.environ.get("VERSION_INTERVAL", "0.25"))


def log(m):
    print(f"[{time.strftime('%H:%M:%S')}] {m}", flush=True)


def classify(tag, body):
    """返回 (verdict, evidence)。verdict: keep / drop / unknown"""
    t = tag or ""
    if re.search(r"HarmonyOS\s*[5-9](\.\d+)?\s*及以上", t) or "NEXT" in t or "5及以上" in t:
        return "keep", t
    if "OpenHarmony" in t:
        return "drop", t
    m = re.search(r"HarmonyOS\s*(\d+)\.\d+(?:\.\d+)?\s*Release", body)
    if m:
        major = int(m.group(1))
        return ("keep" if major >= 5 else "drop"), f"HarmonyOS {m.group(0)}"
    m = re.search(r"Compile SDK[”\"’]?为[”\"’]?(\d+)", body)
    if m:
        api = int(m.group(1))
        return ("keep" if api >= 12 else "drop"), f"Compile SDK {api}"
    return "unknown", ""


def fetch(slug):
    with lock:
        now = time.time()
        slot = max(now, _next[0])
        _next[0] = slot + INTERVAL
    if slot > now:
        time.sleep(slot - now)
    url = BASE + slug
    req = Request(url, headers={"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9",
                                "Accept-Encoding": "gzip"})
    for attempt in range(3):
        try:
            with urlopen(req, timeout=45) as r:
                data = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    data = gzip.decompress(data)
            html = data.decode("utf-8", "ignore")
            m = re.search(r'<meta\s+name="keywords"\s+content="([^"]*)"', html)
            tag = m.group(1) if m else ""
            path = os.path.join(CACHE, "_codelabs", slug + ".md")
            body = ""
            if os.path.exists(path):
                body = open(path, encoding="utf-8", errors="ignore").read()
            verdict, ev = classify(tag, body)
            return slug, tag, verdict, ev
        except HTTPError as e:
            time.sleep(10 * (attempt + 1) if e.code in (429, 503) else 1.5 * (attempt + 1))
        except (URLError, TimeoutError, OSError) as e:  # noqa: BLE001
            time.sleep(1.5 * (attempt + 1))
    return slug, "", "error", "fetch failed"


def main():
    slugs = []
    with open(SRC, encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.split("\t")
            if p and p[0]:
                slugs.append(p[0])
    log(f"slugs: {len(slugs)}")
    rows = []
    with ThreadPoolExecutor(max_workers=6) as pool:
        futs = [pool.submit(fetch, s) for s in slugs]
        for i, fu in enumerate(as_completed(futs), 1):
            rows.append(fu.result())
            if i % 40 == 0:
                log(f"{i}/{len(slugs)}")
    order = {s: i for i, s in enumerate(slugs)}
    rows.sort(key=lambda r: order[r[0]])
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("slug\tverdict\ttag\tevidence\n")
        for slug, tag, verdict, ev in rows:
            f.write(f"{slug}\t{verdict}\t{tag}\t{ev}\n")
    from collections import Counter
    c = Counter(r[2] for r in rows)
    log(f"DONE {dict(c)}")
    for r in rows:
        if r[2] != "keep":
            log(f"  {r[2]:7s} {r[0]}  [{r[3] or r[1]}]")
    return 0


if __name__ == "__main__":
    sys.exit(main())
