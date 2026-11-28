#!/usr/bin/env python3
"""Fetch SPA-only doc pages via Googlebot SSR and store them as readable markdown-ish text.

The Huawei doc site serves full HTML to crawlers but only .md for the
doccenter-* mirrors. JS API reference pages (harmonyos-references/*) have no
.md endpoint, so we fetch the SSR HTML and extract the article body.

Usage:
  python3 tools/cache_ssr_pages.py refs.tsv [workers]
TSV lines: <center>\t<slug>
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

from lxml import html as LH

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "cache", "official-docs", "_ssr"))
UA = "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"
lock = threading.Lock()
_next_slot = [0.0]
MIN_INTERVAL = float(os.environ.get("SSR_INTERVAL", "0.4"))
stats = {"ok": 0, "fail": 0, "skip": 0, "bytes": 0}
fails = []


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
            lvl = int(tag[1])
            out.append("#" * lvl + " " + text_of(ch))
        elif tag == "p":
            t = text_of(ch)
            if t:
                out.append(t)
        elif tag == "pre":
            t = ch.text_content().rstrip()
            if t.strip():
                out.append("```\n" + t + "\n```")
        elif tag == "table":
            out.append(render_table(ch))
        elif tag in ("ul", "ol"):
            for li in ch.xpath("./li"):
                t = text_of(li)
                if t:
                    out.append("- " + t)
        elif tag == "blockquote":
            t = text_of(ch)
            if t:
                out.append("> " + t)
        elif tag in ("div", "section", "article", "main", "span", "a", "strong", "em", "code", "sup", "br"):
            if tag == "br":
                continue
            sub = render(ch, depth + 1)
            if sub:
                out.extend(sub)
            elif tag not in ("div", "section", "article", "main", "span"):
                t = text_of(ch)
                if t:
                    out.append(t)
        else:
            sub = render(ch, depth + 1)
            if sub:
                out.extend(sub)
            else:
                t = text_of(ch)
                if t:
                    out.append(t)
    return out


def html_to_md(data):
    parser = LH.HTMLParser(encoding="utf-8", recover=True)
    doc = LH.document_fromstring(data, parser=parser)
    h1s = doc.xpath("//h1")
    title = text_of(h1s[0]) if h1s else ""
    body = None
    if h1s:
        body = h1s[0].getnext()
    if body is None or len(text_of(body)) < 50:
        candidates = doc.xpath("//div")
        candidates = [c for c in candidates if len(text_of(c)) > 200]
        if candidates:
            body = max(candidates, key=lambda c: len(text_of(c)))
    lines = render(body) if body is not None else []
    text = "\n\n".join(x for x in lines if x.strip())
    text = re.sub(r"\n{3,}", "\n\n", text)
    return title, text


def fetch(center, slug):
    dest = os.path.join(ROOT, center, slug + ".md")
    if os.path.exists(dest) and os.path.getsize(dest) > 200:
        with lock:
            stats["skip"] += 1
        return
    with lock:
        now = time.time()
        slot = max(now, _next_slot[0])
        _next_slot[0] = slot + MIN_INTERVAL
    if slot > now:
        time.sleep(slot - now)
    url = f"https://developer.huawei.com/consumer/cn/doc/{center}/{slug}"
    req = Request(url, headers={"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9",
                                "Accept-Encoding": "gzip"})
    last = None
    for attempt in range(4):
        try:
            with urlopen(req, timeout=60) as r:
                data = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    data = gzip.decompress(data)
            if len(data) < 20000:
                raise ValueError(f"too small ({len(data)})")
            title, text = html_to_md(data)
            if len(text) < 50:
                raise ValueError("empty article")
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            with open(dest, "w", encoding="utf-8") as f:
                f.write(f"<!-- source: {url} -->\n\n# {title}\n\n{text}\n")
            with lock:
                stats["ok"] += 1
                stats["bytes"] += len(text)
            return
        except HTTPError as e:
            last = e
            if e.code in (429, 503):
                time.sleep(20 * (attempt + 1))
            else:
                time.sleep(1.0 * (attempt + 1))
        except (URLError, TimeoutError, OSError, ValueError) as e:
            last = e
            time.sleep(1.5 * (attempt + 1))
    with lock:
        stats["fail"] += 1
        fails.append((center, slug, str(last)))
        log(f"FAIL {center}/{slug} :: {last}")


def main():
    path = sys.argv[1]
    workers = int(sys.argv[2]) if len(sys.argv) > 2 else 8
    rows = []
    seen = set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or "\t" not in line:
                continue
            c, s = line.split("\t")[:2]
            if (c, s) in seen:
                continue
            seen.add((c, s))
            rows.append((c, s))
    log(f"pages: {len(rows)} workers={workers}")
    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = [pool.submit(fetch, c, s) for c, s in rows]
        last = time.time()
        for i, fu in enumerate(as_completed(futs), 1):
            fu.result()
            if time.time() - last > 15:
                log(f"{i}/{len(rows)} ok={stats['ok']} skip={stats['skip']} fail={stats['fail']}")
                last = time.time()
    with open(os.path.join(ROOT, "_failures.txt"), "w", encoding="utf-8") as f:
        for c, s, e in fails:
            f.write(f"{c}\t{s}\t{e}\n")
    log(f"DONE ok={stats['ok']} skip={stats['skip']} fail={stats['fail']} text_bytes={stats['bytes']}")


if __name__ == "__main__":
    main()
