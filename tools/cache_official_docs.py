#!/usr/bin/env python3
"""Download and cache official HarmonyOS documentation linked from the tutorial references.

Sources: the llms/docs-*.txt site maps (capabilities, ux-design, multi-device,
architecture, getting-started, atomic-service, references) plus the landing pages
the user supplied (arkts / arkui / design / samples).

Layout:
  cache/official-docs/<center>/<slug>.md
  cache/official-docs/_landing/<name>.html
  cache/official-docs/_index/llms-*.txt
  cache/official-docs/_index/manifest.jsonl
  cache/official-docs/_index/INDEX.md
"""
import json
import os
import re
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from urllib.error import HTTPError, URLError
from urllib.parse import urldefrag, urlparse
from urllib.request import Request, urlopen

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "cache", "official-docs"))
INDEX_DIR = os.path.join(ROOT, "_index")
LANDING_DIR = os.path.join(ROOT, "_landing")
MANIFEST = os.path.join(INDEX_DIR, "manifest.jsonl")
UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/124 Safari/537.36"

CENTERS = {
    "llms-capabilities.txt": "doccenter-capabilities",
    "llms-ux-design.txt": "doccenter-ux-design",
    "llms-multi-device.txt": "doccenter-multi-device",
    "llms-architecture.txt": "doccenter-architecture",
    "llms-getting-started.txt": "doccenter-getting-started",
    "llms-atomic-service.txt": "doccenter-atomic-service",
    "llms-references.txt": "doccenter-references",
    "llms-distribution.txt": "doccenter-distribution",
    "llms-submission.txt": "doccenter-submission",
    "llms-release-notes.txt": "doccenter-release-notes",
    "llms-deveco-studio.txt": "doccenter-deveco-studio",
    "llms-dev-faq.txt": "doccenter-dev-faq",
    "llms-app-quality.txt": "doccenter-app-quality",
    "llms-games.txt": "doccenter-games",
    "llms-celia.txt": "doccenter-celia",
    "llms-feature-dev.txt": "doccenter-feature-dev",
}

LANDING = {
    "arkts": "https://developer.huawei.com/consumer/cn/arkts/",
    "arkui": "https://developer.huawei.com/consumer/cn/arkui/",
    "design": "https://developer.huawei.com/consumer/cn/design/",
    "samples": "https://developer.huawei.com/consumer/cn/samples/",
}

lock = threading.Lock()
stats = {"ok": 0, "fail": 0, "skip": 0, "bytes": 0}
failures = []
DONE = threading.Event()


def log(msg):
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


def load_urls():
    urls = {}
    for fname, center in CENTERS.items():
        path = os.path.join(INDEX_DIR, fname)
        if not os.path.exists(path):
            log(f"missing index {fname}")
            continue
        with open(path, encoding="utf-8") as f:
            for line in f:
                m = re.match(r"^- \[(.*?)\]\((https://[^)]+)\)", line.strip())
                if not m:
                    continue
                title, url = m.group(1), m.group(2)
                url = urldefrag(url)[0].split("?")[0]
                urls.setdefault(url, {"title": title, "center": center})
    return urls


def dest_for(url, center):
    p = urlparse(url)
    path = p.path
    doc = re.search(r"/doc/([^/]+)/(.+)$", path)
    if doc:
        c, slug = doc.group(1), doc.group(2)
        slug = re.sub(r"[^A-Za-z0-9._-]+", "_", slug)
        if not slug.endswith(".md"):
            slug += ".md"
        return os.path.join(ROOT, c, slug)
    return None


def clean_md(path):
    """Strip trailing navigation noise that the doc renderer appends."""
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except Exception:
        return
    text = re.split(r"\n#{0,2}\s*$", text)[0]
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def fetch_one(url, meta):
    dest = dest_for(url, meta["center"])
    if not dest:
        return
    if os.path.exists(dest) and os.path.getsize(dest) > 200:
        with lock:
            stats["skip"] += 1
        return
    req = Request(url, headers={"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9"})
    last = None
    for attempt in range(3):
        try:
            with urlopen(req, timeout=40) as r:
                data = r.read()
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            tmp = dest + ".tmp"
            with open(tmp, "wb") as f:
                f.write(data)
            os.replace(tmp, dest)
            title = meta["title"]
            body = data.decode("utf-8", "ignore")
            m = re.search(r"^#\s+(.+)$", body, re.M)
            if m:
                title = m.group(1).strip()
            rec = {"url": url, "file": os.path.relpath(dest, ROOT), "bytes": len(data),
                   "title": title, "center": meta["center"]}
            with lock:
                stats["ok"] += 1
                stats["bytes"] += len(data)
                with open(MANIFEST, "a", encoding="utf-8") as mf:
                    mf.write(json.dumps(rec, ensure_ascii=False) + "\n")
            return
        except (HTTPError, URLError, TimeoutError, OSError) as e:
            last = e
            time.sleep(0.6 * (attempt + 1))
        except Exception as e:  # noqa: BLE001
            last = e
            break
    with lock:
        stats["fail"] += 1
        failures.append((url, str(last)))
        log(f"FAIL {url} :: {last}")


def fetch_landing():
    for name, url in LANDING.items():
        dest = os.path.join(LANDING_DIR, f"{name}.html")
        if os.path.exists(dest) and os.path.getsize(dest) > 500:
            continue
        try:
            req = Request(url, headers={"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9"})
            with urlopen(req, timeout=40) as r:
                data = r.read()
            os.makedirs(LANDING_DIR, exist_ok=True)
            with open(dest, "wb") as f:
                f.write(data)
            log(f"landing {name} {len(data)} bytes")
        except Exception as e:  # noqa: BLE001
            log(f"landing FAIL {url} :: {e}")


def write_index(urls):
    lines = ["# 官方文档缓存索引", "",
             f"- 生成时间：{time.strftime('%Y-%m-%d %H:%M:%S')}",
             f"- 页面总数：{len(urls)}",
             f"- 成功：{stats['ok']}，跳过：{stats['skip']}，失败：{stats['fail']}",
             f"- 缓存体积：{stats['bytes']/1024/1024:.1f} MB", ""]
    lines.append("## 按文档中心统计")
    lines.append("")
    lines.append("| 文档中心 | 页面数 | 缓存目录 |")
    lines.append("| --- | --- | --- |")
    counts = {}
    for u in urls:
        counts[urls[u]["center"]] = counts.get(urls[u]["center"], 0) + 1
    for c, n in sorted(counts.items(), key=lambda x: -x[1]):
        lines.append(f"| {c} | {n} | `{c}/` |")
    lines.append("")
    lines.append("## 入口页")
    lines.append("")
    for name, url in LANDING.items():
        lines.append(f"- [{name}]({url}) -> `_landing/{name}.html`")
    lines.append("")
    lines.append("## 失败清单")
    lines.append("")
    if failures:
        for u, e in failures[:500]:
            lines.append(f"- `{u}` :: {e}")
    else:
        lines.append("无")
    with open(os.path.join(INDEX_DIR, "INDEX.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def main():
    os.makedirs(INDEX_DIR, exist_ok=True)
    open(MANIFEST, "w", encoding="utf-8").close()
    urls = load_urls()
    log(f"index urls: {len(urls)}")
    fetch_landing()
    workers = int(os.environ.get("WORKERS", "12"))
    log(f"downloading with {workers} workers")
    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = [pool.submit(fetch_one, u, m) for u, m in urls.items()]
        last = time.time()
        for i, f in enumerate(as_completed(futs), 1):
            f.result()
            if time.time() - last > 15:
                log(f"progress {i}/{len(futs)} ok={stats['ok']} skip={stats['skip']} fail={stats['fail']}")
                last = time.time()
    write_index(urls)
    log(f"DONE ok={stats['ok']} skip={stats['skip']} fail={stats['fail']} bytes={stats['bytes']}")


if __name__ == "__main__":
    main()
