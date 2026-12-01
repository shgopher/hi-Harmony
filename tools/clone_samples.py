#!/usr/bin/env python3
"""把 Codelab 指向的 gitcode 仓库以“代码层”方式镜像到 samples/。

只取源码与配置（.ets/.ts/.json5/.json/.md/.cpp/.h...），不取
resources/media、rawfile、screenshots，所以每个仓库 0.2–6 MB。

用法：
    python3 tools/clone_samples.py              # 全量（跳过已存在）
    python3 tools/clone_samples.py --limit 5    # 试跑
    python3 tools/clone_samples.py --dry-run    # 只打印将要 clone 的仓库

输出：
    samples/<owner>/<name>/          代码层镜像（.git 保留，可自行 pull）
    samples/INDEX.md                 章节 → 仓库 → 本地路径
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE = os.path.join(ROOT, "cache", "official-docs")
TSV = os.path.join(CACHE, "_index", "codelabs.tsv")
DEST = os.path.join(ROOT, "samples")

PATTERNS = [
    "*.md", "**/*.md",
    "**/*.ets", "**/*.ts", "**/*.d.ts",
    "**/*.json5", "**/*.json",
    "**/*.cpp", "**/*.h", "**/*.hpp", "**/*.c", "**/*.cc",
    "**/*.txt", "**/*.cmake", "**/*.yaml", "**/*.yml",
]

lock = threading.Lock()
results = []


def log(m):
    print(f"[{time.strftime('%H:%M:%S')}] {m}", flush=True)


def classify(slug, title):
    """复用 map_codelabs 的规则，保持 INDEX 与覆盖报告一致。"""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import map_codelabs as M
    return M.classify({"slug": slug, "title": title})


def load_targets():
    import map_codelabs as M  # noqa: F401

    by_repo = {}
    with open(TSV, encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) < 3 or not p[2]:
                continue
            slug, title, url = p[0], p[1], p[2].strip()
            m = re.match(r"https?://(?:gitcode\.com|gitee\.com)/([^/]+)/([^/]+?)(?:\.git)?/?$", url)
            if not m:
                continue
            key = f"{m.group(1)}/{m.group(2)}"
            item = by_repo.setdefault(key, {"key": key, "titles": [], "chapters": set()})
            item["titles"].append(title)
            ch = classify(slug, title)
            if ch and ch != "3D.SPECIAL":
                item["chapters"].add(ch)
            elif ch == "3D.SPECIAL":
                item["chapters"].add("3D")
    return list(by_repo.values())


def clone(item):
    owner, name = item["key"].split("/")
    dest = os.path.join(DEST, owner, name)
    if os.path.isdir(os.path.join(dest, ".git")):
        size = du(dest)
        with lock:
            results.append({**item, "path": dest, "size": size, "status": "skip"})
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    url = f"https://gitcode.com/{item['key']}.git"
    try:
        r = subprocess.run(
            ["git", "clone", "--depth=1", "--filter=blob:none", "--sparse", "-q", url, dest],
            capture_output=True, timeout=600)
        if r.returncode != 0:
            err = (r.stderr or b"").decode("utf-8", "ignore").strip().splitlines()
            raise RuntimeError(err[-1] if err else "clone failed")
        r = subprocess.run(["git", "-C", dest, "sparse-checkout", "set", "--no-cone", *PATTERNS],
                           capture_output=True, timeout=600)
        if r.returncode != 0:
            err = (r.stderr or b"").decode("utf-8", "ignore").strip().splitlines()
            raise RuntimeError("sparse: " + (err[-1] if err else "failed"))
        with lock:
            results.append({**item, "path": dest, "size": du(dest), "status": "ok"})
    except Exception as e:  # noqa: BLE001
        shutil.rmtree(dest, ignore_errors=True)
        with lock:
            results.append({**item, "path": dest, "size": 0, "status": "fail", "err": str(e)[:120]})


def du(path):
    total = 0
    for dp, _, fs in os.walk(path):
        for f in fs:
            fp = os.path.join(dp, f)
            if os.path.isfile(fp) and not os.path.islink(fp):
                total += os.path.getsize(fp)
    return total


def human(n):
    for u in ("B", "K", "M", "G"):
        if n < 1024:
            return f"{n:.0f}{u}" if u == "B" else f"{n:.1f}{u}"
        n /= 1024
    return f"{n:.1f}T"


def write_index():
    ok = [r for r in results if r["status"] in ("ok", "skip")]
    bad = [r for r in results if r["status"] == "fail"]
    total = sum(r["size"] for r in ok)
    lines = ["# samples/ 代码层镜像", "",
             f"- 生成：{time.strftime('%Y-%m-%d %H:%M')}",
             f"- 仓库：{len(ok)} 个（失败 {len(bad)}），合计 {human(total)}",
             "- 只含源码与配置；图片、rawfile、screenshots 未取，**不能直接编译**",
             "- 仅收 HarmonyOS 5+（API 12+）的 Codelab 仓库；旧版/OpenHarmony/Android 案例已剔除",
             "- 更新：`git -C samples/<owner>/<name> pull --depth=1`", "",
             "| 章节 | 仓库 | 本地路径 | 大小 |", "| --- | --- | --- | ---: |"]
    for r in sorted(ok, key=lambda x: (sorted(x["chapters"]) or ["~"], x["key"])):
        chs = "、".join(sorted(r["chapters"])) or "-"
        rel = os.path.relpath(r["path"], ROOT)
        lines.append(f"| {chs} | {r['key']} | `{rel}` | {human(r['size'])} |")
    if bad:
        lines += ["", "## 失败", ""]
        for r in bad:
            lines.append(f"- {r['key']}：{r.get('err', '')}")
    with open(os.path.join(DEST, "INDEX.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    return len(ok), len(bad), total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    targets = load_targets()
    if args.limit:
        targets = targets[: args.limit]
    if args.dry_run:
        for t in targets:
            print(f"{t['key']:60s} {'、'.join(sorted(t['chapters'])) or '-'}")
        print(f"共 {len(targets)} 个仓库")
        return 0

    os.makedirs(DEST, exist_ok=True)
    log(f"repos: {len(targets)} workers={args.workers}")
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futs = [pool.submit(clone, t) for t in targets]
        for i, fu in enumerate(as_completed(futs), 1):
            fu.result()
            if i % 15 == 0:
                with lock:
                    done = len([r for r in results if r["status"] != "fail"])
                    big = sum(r["size"] for r in results)
                log(f"{i}/{len(targets)} 完成 {done} 累计 {human(big)}")
    n_ok, n_bad, total = write_index()
    log(f"DONE 成功 {n_ok} 失败 {n_bad} 合计 {human(total)}")
    log(f"索引：{os.path.relpath(os.path.join(DEST, 'INDEX.md'), ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
