#!/usr/bin/env python3
"""在正式 clone 之前，先探测 127 个 gitcode 仓库的“体积画像”。

做法：用 `--filter=blob:none --no-checkout` 只取 tree（每个仓库约 100KB），
拿到完整文件清单后删除临时目录。这样不下载任何图片/视频，却能知道：
  - 文件总数、图片/视频/音频数量
  - 是否带 screenshots/、docs/ 这类大目录
  - 哪些仓库大概率很占空间

用法：
    python3 tools/scan_samples.py            # 全量扫描
    python3 tools/scan_samples.py --limit 10 # 先扫 10 个

输出：
    cache/official-docs/_index/SAMPLES_SIZE_SCAN.md
    cache/official-docs/_index/samples_scan.tsv
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "cache", "official-docs")
TSV = os.path.join(CACHE, "_index", "codelabs.tsv")
OUT_MD = os.path.join(CACHE, "_index", "SAMPLES_SIZE_SCAN.md")
OUT_TSV = os.path.join(CACHE, "_index", "samples_scan.tsv")

IMG = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp", ".svg", ".ico")
VID = (".mp4", ".mov", ".avi", ".mkv", ".webm")
AUD = (".mp3", ".wav", ".aac", ".m4a", ".ogg")
HEAVY_DIRS = ("screenshots", "screenshot", "docs", "doc", "preview", "media", "resources/rawfile")

lock = threading.Lock()
rows = []


def log(m):
    print(f"[{time.strftime('%H:%M:%S')}] {m}", flush=True)


def list_repos():
    seen, out = set(), []
    with open(TSV, encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) < 3 or not p[2]:
                continue
            url = p[2].strip()
            m = re.match(r"https?://(?:gitcode\.com|gitee\.com)/([^/]+)/([^/]+?)(?:\.git)?/?$", url)
            if not m:
                continue
            owner, name = m.group(1), m.group(2)
            key = f"{owner}/{name}"
            if key in seen:
                continue
            seen.add(key)
            out.append({"key": key, "owner": owner, "name": name,
                        "url": f"https://gitcode.com/{owner}/{name}.git",
                        "slug": p[0], "title": p[1]})
    return out


def scan(repo):
    tmp = tempfile.mkdtemp(prefix="scan_")
    try:
        r = subprocess.run(
            ["git", "clone", "--depth=1", "--filter=blob:none", "--no-checkout",
             "-q", repo["url"], tmp],
            capture_output=True, timeout=180)
        if r.returncode != 0:
            err = (r.stderr or b"").decode("utf-8", "ignore").strip().splitlines()
            raise RuntimeError(err[-1] if err else "clone failed")
        r = subprocess.run(["git", "-C", tmp, "ls-tree", "-r", "--name-only", "HEAD"],
                           capture_output=True, timeout=120)
        if r.returncode != 0:
            raise RuntimeError("ls-tree failed")
        files = [x for x in r.stdout.decode("utf-8", "ignore").split("\n") if x]
        low = [f.lower() for f in files]
        imgs = sum(1 for f in low if f.endswith(IMG))
        vids = sum(1 for f in low if f.endswith(VID))
        auds = sum(1 for f in low if f.endswith(AUD))
        heavy = [d for d in ("screenshots", "docs", "preview") if any(f.startswith(d + "/") for f in low)]
        raw = any("resources/rawfile" in f for f in low)
        top = sorted({f.split("/")[0] for f in files})
        return {"ok": True, "files": len(files), "imgs": imgs, "vids": vids,
                "auds": auds, "heavy": ",".join(heavy + (["rawfile"] if raw else [])),
                "top": ",".join(top[:8]), **repo}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "err": str(e)[:160], **repo}
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--workers", type=int, default=6)
    args = ap.parse_args()

    repos = list_repos()
    if args.limit:
        repos = repos[: args.limit]
    log(f"repos: {len(repos)} workers={args.workers}")

    results = []
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futs = {pool.submit(scan, r): r for r in repos}
        for i, fu in enumerate(as_completed(futs), 1):
            res = fu.result()
            results.append(res)
            if i % 20 == 0:
                log(f"{i}/{len(repos)}")

    ok = [r for r in results if r["ok"]]
    bad = [r for r in results if not r["ok"]]

    # 粗略风险分：媒体文件越多、越可能有截图目录，越占空间
    for r in ok:
        r["risk"] = r["imgs"] + r["vids"] * 8 + r["auds"] * 4
    ok.sort(key=lambda r: (-r["risk"], -r["files"]))

    with open(OUT_TSV, "w", encoding="utf-8") as f:
        f.write("repo\ttitle\tfiles\timages\tvideos\taudio\theavy_dirs\ttop_dirs\n")
        for r in ok:
            f.write("\t".join([r["key"], r["title"], str(r["files"]), str(r["imgs"]),
                               str(r["vids"]), str(r["auds"]), r["heavy"], r["top"]]) + "\n")

    total_img = sum(r["imgs"] for r in ok)
    total_vid = sum(r["vids"] for r in ok)
    withimg = sum(1 for r in ok if r["imgs"])
    withshot = sum(1 for r in ok if "screenshots" in r["heavy"])

    lines = ["# Samples 体积画像（clone 前扫描）", "",
             f"- 扫描时间：{time.strftime('%Y-%m-%d %H:%M')}",
             f"- 仓库：{len(repos)} 个（成功 {len(ok)}，失败 {len(bad)}）",
             f"- 含图片的仓库：{withimg}；含 screenshots/ 的：{withshot}",
             f"- 图片文件合计：{total_img}；视频：{total_vid}",
             "- 注：本扫描只取 git tree，不下载文件内容，所以这里是**文件数**不是字节数",
             "", "## 媒体最重的 20 个仓库", "",
             "| 仓库 | Codelab | 文件 | 图 | 视频 | 音频 | 大目录 |",
             "| --- | --- | ---: | ---: | ---: | ---: | --- |"]
    for r in ok[:20]:
        lines.append(f"| {r['key']} | {r['title'][:34]} | {r['files']} | {r['imgs']} | "
                     f"{r['vids']} | {r['auds']} | {r['heavy']} |")
    if bad:
        lines += ["", "## 扫描失败", ""]
        for r in bad:
            lines.append(f"- {r['key']}：{r['err']}")

    with open(OUT_MD, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    log(f"DONE ok={len(ok)} bad={len(bad)} imgs={total_img} vids={total_vid}")
    log(f"报告：{os.path.relpath(OUT_MD, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
