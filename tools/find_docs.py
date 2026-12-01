#!/usr/bin/env python3
"""检索本地 HarmonyOS 缓存：官方文档 + Codelab + samples 代码。

索引优先：命中 cache/official-docs/_index/search.db（SQLite FTS5 trigram）时毫秒级返回；
索引缺失或查询过短时，退回 grep（自动排除 .git）。

用法：
    python3 find_docs.py "状态管理 V2"
    python3 find_docs.py "onDeviceTest" --limit 5
    python3 find_docs.py "compatibleSdkVersion" --center doccenter-deveco-studio
    python3 find_docs.py "corner_radius_level4" --cases
    python3 find_docs.py "borderRadius" --all
    python3 find_docs.py "LazyForEach" --path
    python3 find_docs.py "createBarcode" --kind sample
    python3 find_docs.py --list-centers
    python3 find_docs.py --status
"""
import argparse
import json
import os
import sqlite3
import subprocess
import sys

SKILL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXCLUDE_DIRS = ("_index", "_landing", "_extra")
CODE_INCLUDES = ("*.ets", "*.ts", "*.json5", "*.json", "*.cpp", "*.h", "*.hpp",
                  "*.c", "*.cc", "*.js", "*.jsx", "*.tsx", "*.java", "*.md")
CASE_KINDS = ("codelab", "sample")
DOC_KINDS = ("doc", "ssr", "codelab", "mirror")
KIND_WEIGHT = {"doc": 14, "ssr": 8, "codelab": 10, "mirror": 2, "sample": 0}


def resolve_cache():
    """按优先级定位缓存目录：环境变量 → 当前目录向上 → config.json → 常见路径。"""
    env = os.environ.get("HARMONY_DOCS_CACHE")
    if env and os.path.isdir(env):
        return env

    d = os.getcwd()
    for _ in range(8):
        cand = os.path.join(d, "cache", "official-docs")
        if os.path.isdir(cand):
            return cand
        parent = os.path.dirname(d)
        if parent == d:
            break
        d = parent

    cfg = os.path.join(SKILL_DIR, "config.json")
    if os.path.exists(cfg):
        try:
            import json as _json
            path = _json.load(open(cfg, encoding="utf-8")).get("cache_dir", "")
            if path and os.path.isdir(path):
                return path
        except (OSError, ValueError):
            pass

    home = os.path.expanduser("~")
    for cand in (
        os.path.join(home, "Desktop", "family", "hi-Harmony", "cache", "official-docs"),
        os.path.join(home, "hi-Harmony", "cache", "official-docs"),
    ):
        if os.path.isdir(cand):
            return cand
    return None


def display_base(cache):
    parent = os.path.dirname(cache)
    if os.path.basename(cache) == "official-docs" and os.path.basename(parent) == "cache":
        return os.path.dirname(parent)
    return os.path.dirname(cache)


def resolve_repo(cache):
    parent = os.path.dirname(cache)
    if os.path.basename(cache) == "official-docs" and os.path.basename(parent) == "cache":
        repo = os.path.dirname(parent)
        if os.path.isdir(os.path.join(repo, "samples")):
            return repo
    d = os.getcwd()
    for _ in range(8):
        if os.path.isdir(os.path.join(d, "samples")):
            return d
        up = os.path.dirname(d)
        if up == d:
            break
        d = up
    return None


def abs_of(rel, cache, repo):
    """docs.rel 相对 cache，samples.rel 相对仓库根。"""
    if rel.startswith("samples" + os.sep) or rel.startswith("samples/"):
        return os.path.join(repo or os.path.dirname(cache), rel)
    return os.path.join(cache, rel)


# ---------- 索引检索 ----------

def db_path(cache):
    return os.path.join(cache, "_index", "search.db")


def fts_phrase(query):
    """整串做短语查询 = grep -F 的子串语义；引号翻倍转义，避免 FTS5 语法注入。"""
    q = query.strip().replace('"', '""')
    return f'"{q}"' if q else ""


def fts_and(query):
    """退路：多词 AND（每词≥3 字符，trigram 要求），用于整串未命中时放宽召回。"""
    parts = [f'"{t.replace(chr(34), chr(34) * 2)}"' for t in query.split() if len(t) >= 3]
    return " AND ".join(parts)


def snippet_of(path, query, width=90, max_lines=400000):
    """返回 (行号, 片段, 命中行数)。多词查询要求同一行包含全部词。"""
    first_line, first_snip, count = 0, "", 0
    toks = [t.lower() for t in query.split() if t]
    if not toks:
        return 0, "", 0
    try:
        with open(path, encoding="utf-8", errors="ignore") as f:
            for i, line in enumerate(f, 1):
                if i > max_lines:
                    break
                low = line.lower()
                if not all(t in low for t in toks):
                    continue
                count += 1
                if not first_line:
                    first_line = i
                    s = line.strip()
                    first_snip = (s[:width] + "…") if len(s) > width else s
                if count >= 5:
                    break
    except OSError:
        pass
    return first_line, first_snip, count


def snippet_cover(path, wins, width=100, max_bytes=512 * 1024):
    """模糊模式：整文件统计 3-gram 覆盖度，覆盖≥60% 才认。返回 (行号, 片段, 覆盖数)。"""
    try:
        with open(path, "rb") as f:
            text = f.read(max_bytes).decode("utf-8", errors="ignore")
    except OSError:
        return 0, "", 0
    cov = sum(1 for w in wins if w in text)
    need = max(2, (len(wins) * 3 + 4) // 5)
    if cov < need:
        return 0, "", 0
    best_line, best_snip, best_n = 0, "", 0
    for i, line in enumerate(text.split("\n"), 1):
        n = sum(1 for w in wins if w in line)
        if n > best_n:
            s = line.strip()
            best_line, best_n = i, n
            best_snip = (s[:width] + "…") if len(s) > width else s
            if n == len(wins):
                break
    if not best_snip:
        best_snip = text.strip()[:width]
    return best_line, best_snip, cov


def search_meta_like(cache, query, limit, center=None, kinds=None):
    """回退：标题/面包屑/描述 LIKE 扫描（~29k 行，毫秒级）。用于 <3 字符的短查询。"""
    path = db_path(cache)
    if not os.path.exists(path):
        return None
    conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    try:
        like = f"%{query}%"
        kind_sql = ""
        args = [like, like, like]
        if kinds:
            kind_sql = f" AND kind IN ({','.join('?' * len(kinds))})"
        center_sql = ""
        if center:
            center_sql = " AND (center = ? OR rel LIKE ?)"
            args += [center, center + "/%"]
        rows = conn.execute(
            f"SELECT rel,kind,center,title,breadcrumb,desc FROM docs "
            f"WHERE (title LIKE ? OR breadcrumb LIKE ? OR desc LIKE ?){kind_sql}{center_sql} "
            f"ORDER BY length(title) LIMIT ?",
            args + list(kinds or []) + ([center, center + "/%"] if center else []) + [limit * 3],
        ).fetchall()
    finally:
        conn.close()
    out = []
    for rel, kind, cnt, title, crumb, desc in rows:
        score = 120 + (40 if query in (title or "") else 0) - min(len(title or ""), 40) // 2
        out.append({"rel": rel, "kind": kind, "center": cnt, "title": title,
                    "breadcrumb": crumb, "score": score, "line": 0, "snip": ""})
    return out


def search_index(cache, repo, query, limit, center=None, kinds=None):
    path = db_path(cache)
    if not os.path.exists(path):
        return None
    conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    try:
        kind_sql, kind_args = "", []
        if kinds:
            kind_sql = f" AND d.kind IN ({','.join('?' * len(kinds))})"
            kind_args = list(kinds)
        center_sql, center_args = "", []
        if center:
            center_sql = " AND (d.center = ? OR d.rel LIKE ?)"
            center_args = [center, center + "/%"]

        def run(q):
            hits = {}
            if not q:
                return hits
            rows = conn.execute(
                f"SELECT d.id,d.rel,d.kind,d.center,d.title,d.breadcrumb,"
                f"       bm25(body_fts, 1.0) AS rk "
                f"FROM body_fts JOIN docs d ON d.id = body_fts.rowid "
                f"WHERE body_fts MATCH ?{kind_sql}{center_sql} "
                f"ORDER BY rk LIMIT ?",
                [q] + kind_args + center_args + [limit * 6],
            ).fetchall()
            for _did, rel, kind, cnt, title, crumb, rk in rows:
                hits[rel] = {"rel": rel, "kind": kind, "center": cnt, "title": title,
                             "breadcrumb": crumb,
                             "score": 40 - min(abs(rk), 20) + KIND_WEIGHT.get(kind, 0),
                             "line": 0, "snip": ""}

            meta_rows = conn.execute(
                f"SELECT d.id,d.rel,d.kind,d.center,d.title,d.breadcrumb,"
                f"       bm25(meta_fts, 1.0) AS rk "
                f"FROM meta_fts JOIN docs d ON d.id = meta_fts.rowid "
                f"WHERE meta_fts MATCH ?{kind_sql}{center_sql} "
                f"ORDER BY rk LIMIT ?",
                [q] + kind_args + center_args + [limit * 3],
            ).fetchall()
            ql = query.lower()
            for _did, rel, kind, cnt, title, crumb, rk in meta_rows:
                score = 120 - min(abs(rk) * 10, 40) + KIND_WEIGHT.get(kind, 0)
                tl = (title or "").strip().lower()
                if tl == ql:
                    score += 80
                elif ql in tl:
                    score += 40
                cur = hits.get(rel)
                if cur:
                    cur["score"] = max(cur["score"], score)
                else:
                    hits[rel] = {"rel": rel, "kind": kind, "center": cnt, "title": title,
                                 "breadcrumb": crumb, "score": score, "line": 0, "snip": ""}
            return hits

        has_cjk = any("\u4e00" <= ch <= "\u9fff" for ch in query)
        variants = [query]
        if has_cjk and " " in query:
            collapsed = query.replace(" ", "")
            if collapsed != query:
                variants.append(collapsed)   # 中文习惯加空格，索引里常无空格

        hits = {}
        for v in variants:
            for rel, h in run(fts_phrase(v)).items():
                cur = hits.get(rel)
                if cur is None or h["score"] > cur["score"]:
                    hits[rel] = h
        if not hits:
            for v in variants:
                alt = fts_and(v)
                if alt and alt != fts_phrase(v):
                    for rel, h in run(alt).items():
                        cur = hits.get(rel)
                        if cur is None or h["score"] > cur["score"]:
                            hits[rel] = h
        if not hits and len(query) > 3:
            hits = fuzzy(conn, query, kind_sql, kind_args, center_sql, center_args)
    finally:
        conn.close()

    # 精确子串校验 + 行号/片段（trigram 只负责召回）
    out = []
    for h in sorted(hits.values(), key=lambda x: -x["score"])[: limit * 3]:
        p = abs_of(h["rel"], cache, repo)
        if not os.path.exists(p):
            continue
        line, snip, count = snippet_of(p, query)
        if not count:
            toks = [query[i:i + 3] for i in range(len(query) - 2)]
            line, snip, count = snippet_cover(p, toks)
        if not count:
            continue
        h["path"], h["line"], h["snip"] = p, line, snip
        h["score"] += min(count, 10)
        out.append(h)
    out.sort(key=lambda x: -x["score"])
    return out[:limit]


def fuzzy(conn, query, kind_sql="", kind_args=(), center_sql="", center_args=(), cap=300):
    """三字窗覆盖召回：整串与分词都没命中时，用重叠 3-gram 统计覆盖度。"""
    wins = [query[i:i + 3] for i in range(len(query) - 2)][:8]
    counts = {}
    meta = {}
    for w in wins:
        try:
            rows = conn.execute(
                f"SELECT d.rel,d.kind,d.center,d.title,d.breadcrumb "
                f"FROM body_fts JOIN docs d ON d.id = body_fts.rowid "
                f"WHERE body_fts MATCH ?{kind_sql}{center_sql} LIMIT ?",
                [f'"{w}"'] + list(kind_args) + list(center_args) + [cap],
            ).fetchall()
        except sqlite3.Error:
            continue
        for rel, kind, cnt, title, crumb in rows:
            counts[rel] = counts.get(rel, 0) + 1
            meta.setdefault(rel, (kind, cnt, title, crumb))
    if not counts:
        return {}
    need = max(1, (len(wins) * 3 + 4) // 5)      # 覆盖 60%
    hits = {}
    for rel, n in sorted(counts.items(), key=lambda x: -x[1])[: cap]:
        if n < need:
            continue
        kind, cnt, title, crumb = meta[rel]
        hits[rel] = {"rel": rel, "kind": kind, "center": cnt, "title": title,
                     "breadcrumb": crumb, "score": 30 + n * 8 + KIND_WEIGHT.get(kind, 0),
                     "line": 0, "snip": ""}
    return hits


# ---------- grep 兜底 ----------

def grep_files(cache, query, center=None):
    root = os.path.join(cache, center) if center else cache
    if not os.path.isdir(root):
        return []
    try:
        p = subprocess.run(
            ["grep", "-rIl", "-F", "--include=*.md", "--exclude-dir=.git", "--exclude-dir=_index",
             query, root],
            capture_output=True, text=True, timeout=90,
        )
    except (subprocess.TimeoutExpired, OSError):
        return []
    out = []
    for line in p.stdout.splitlines():
        if not line.endswith(".md"):
            continue
        rel = os.path.relpath(line, cache)
        if rel.split(os.sep)[0] in EXCLUDE_DIRS:
            continue
        out.append(line)
    return out


def load_tags(cache):
    """优先读 search.db 的 repo_tags；没有表/库时回退 samples_tags.tsv。"""
    db = db_path(cache)
    if os.path.exists(db):
        try:
            conn = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
            cur = conn.execute("SELECT repo,path,cats,kits,comps,kw,files,bytes FROM repo_tags")
            rows = cur.fetchall()
            conn.close()
            if rows:
                return [{"repo": r[0], "path": r[1],
                         "cats": [c for c in (r[2] or "").split("|") if c],
                         "kits": r[3] or "", "comps": r[4] or "", "kw": r[5] or "",
                         "files_n": r[6] or 0, "bytes": r[7] or 0} for r in rows]
        except sqlite3.Error:
            pass
    path = os.path.join(cache, "_index", "samples_tags.tsv")
    rows = []
    if not os.path.exists(path):
        return rows
    with open(path, encoding="utf-8") as f:
        next(f, None)
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) < 8:
                continue
            rows.append({"repo": p[0], "path": p[1],
                         "cats": [c for c in p[2].split("|") if c],
                         "kits": p[3], "comps": p[4], "kw": p[5],
                         "files_n": int(p[6]) if p[6].isdigit() else 0,
                         "bytes": int(p[7]) if p[7].isdigit() else 0})
    return rows


def tag_score(row, query, tokens):
    """仓库名 > 关键词/描述 > 类目 > Kit/组件名。"""
    q, name, kw = query.lower(), row["repo"].lower(), row["kw"].lower()
    score = 90 if q in name else (45 if q in kw else 0)
    for t in tokens:
        t = t.lower()
        if t in name:
            score += 30
        elif t in kw:
            score += 12
        if any(t == c.lower() for c in row["cats"]):
            score += 25
    return score


def search_tags(cache, query, limit=3):
    tokens = [t for t in query.split() if t]
    scored = [(tag_score(r, query, tokens), r) for r in load_tags(cache)]
    scored = [x for x in scored if x[0] > 0]
    scored.sort(key=lambda x: (-x[0], x[1]["repo"]))
    return scored[:limit]


def db_repo_files(cache, repo_rel, query, limit=3):
    """在 search.db 里直接定位该仓库内命中查询的文件（trigram 子串语义）。"""
    db = db_path(cache)
    prefix = repo_rel.rstrip("/") + "/"
    if not os.path.exists(db) or len(query.strip()) < 3:
        return None
    try:
        conn = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
        rows = conn.execute(
            "SELECT d.rel FROM body_fts JOIN docs d ON d.id = body_fts.rowid "
            "WHERE body_fts MATCH ? AND d.kind = 'sample' AND substr(d.rel, 1, ?) = ? "
            "LIMIT ?",
            (fts_phrase(query), len(prefix), prefix, limit * 4)).fetchall()
        conn.close()
    except sqlite3.Error:
        return None
    return [r[0] for r in rows]


def tag_case_hits(cache, repo, query, limit=3):
    """按能力标签定位仓库，再在仓库内找具体文件，供 --cases 使用。"""
    if not repo:
        return []
    out = []
    for sc, row in search_tags(cache, query, limit):
        root = os.path.join(repo, row["path"])
        files = db_repo_files(cache, row["path"], query, limit=3) or []
        if files:
            def prio_db(f):
                ext = os.path.splitext(f)[1].lower()
                return ({".ets": 0, ".ts": 1, ".cpp": 2, ".h": 3, ".java": 4,
                         ".js": 5, ".json5": 6, ".json": 7, ".md": 8}.get(ext, 9), len(f))
            files = sorted(files, key=prio_db)[:3]
        if not files and os.path.isdir(root):
            cmd = ["grep", "-rIl", "-m", "1", "-F", "--exclude-dir=.git"]
            for pattern in CODE_INCLUDES:
                cmd.append(f"--include={pattern}")
            cmd += [query, root]
            try:
                pr = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
                raw = [os.path.relpath(x, repo) for x in pr.stdout.splitlines() if x]

                def prio(f):
                    ext = os.path.splitext(f)[1].lower()
                    return ({".ets": 0, ".ts": 1, ".cpp": 2, ".h": 3, ".java": 4,
                             ".js": 5, ".json5": 6, ".json": 7, ".md": 8}.get(ext, 9), len(f))

                files = sorted(raw, key=prio)[:3]
            except (subprocess.TimeoutExpired, OSError):
                files = []
        out.append({"kind": "repo", "path": root, "line": 0, "files": files,
                    "snip": "类目：" + ("、".join(row["cats"]) or "—")
                            + "｜Kit：" + (row["kits"][:80] or "—"),
                    "score": 60 + min(sc, 90)})
    return out


def search_cases_grep(cache, repo, query, limit=8):
    targets = []
    codelab = os.path.join(cache, "_codelabs")
    if os.path.isdir(codelab):
        targets.append(("codelab", codelab))
    samples = os.path.join(repo, "samples") if repo else None
    if samples and os.path.isdir(samples):
        targets.append(("sample", samples))

    hits = []
    seen = set()
    for kind, root in targets:
        cmd = ["grep", "-rIn", "-m", "3", "-F", "--exclude-dir=.git"]
        for pattern in CODE_INCLUDES:
            cmd.append(f"--include={pattern}")
        cmd += [query, root]
        try:
            p = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
        except (subprocess.TimeoutExpired, OSError):
            continue
        for line in p.stdout.splitlines():
            parts = line.split(":", 2)
            if len(parts) != 3:
                continue
            path, lineno, content = parts
            if path in seen:
                continue
            seen.add(path)
            idx = content.find(query)
            start, end = max(0, idx - 40), min(len(content), idx + len(query) + 40)
            snip = content[start:end].strip()
            hits.append({"kind": kind, "path": path,
                         "line": int(lineno) if lineno.isdigit() else 0, "snip": snip,
                         "score": 30 if kind == "codelab" else 20})
            if len(hits) >= limit * 6:
                break
        if len(hits) >= limit * 6:
            break
    hits.sort(key=lambda x: (-x["score"], x["path"], x["line"]))
    return hits[:limit]


# ---------- 输出 ----------

def print_docs(rows, base):
    for i, r in enumerate(rows, 1):
        title = r.get("title") or os.path.basename(r.get("path", r["rel"]))[:-3]
        rel = r.get("rel") or os.path.relpath(r["path"], base)
        print(f"{i}. {title}")
        print(f"   {rel}")
        if r.get("breadcrumb"):
            print(f"   🧭 {r['breadcrumb'][:110]}")
        if r.get("snip"):
            print(f"   L{r['line']}: {r['snip']}")
        print()


def print_cases(hits, base, repo):
    if not hits:
        print("案例未命中：_codelabs 与 samples 都没有直接写法。")
        print("建议：换 API 名或组件名再试；仍无命中就在正文标注“案例未覆盖”。")
        return
    for i, hit in enumerate(hits, 1):
        if hit.get("kind") == "repo":
            print(f"{i}. [Repo] {os.path.relpath(hit['path'], repo or base)}")
            print(f"   {hit['snip']}")
            for f in hit.get("files", []):
                print(f"   · {f}")
            print()
            continue
        label = "Codelab" if hit["kind"] == "codelab" else "Sample"
        root = base if hit["kind"] == "codelab" else (repo or base)
        print(f"{i}. [{label}] {os.path.relpath(hit['path'], root)}")
        print(f"   L{hit['line']}: {hit['snip']}")
        print()


def print_status(cache):
    path = db_path(cache)
    if not os.path.exists(path):
        print("无索引（find_docs 将回退 grep）。构建：python3 tools/build_search_index.py")
        return 0
    conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    meta = dict(conn.execute("SELECT key,value FROM meta"))
    kinds = conn.execute("SELECT kind,count(*) FROM docs GROUP BY kind").fetchall()
    print(f"索引 {path}")
    print(f"  构建于 {meta.get('built_at')}  {meta.get('files')} 文件  "
          f"{int(meta.get('bytes', 0))/1048576:.0f}MB 源  {os.path.getsize(path)/1048576:.0f}MB 库")
    for k, c in kinds:
        print(f"  {k:8s} {c}")
    try:
        n_tag = conn.execute("SELECT count(*) FROM repo_tags").fetchone()[0]
        print(f"  repo_tags {n_tag}（--tag / --tags 走此表）")
    except sqlite3.Error:
        print("  repo_tags 无（先跑 tools/build_search_index.py --tags-only）")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("query", nargs="?")
    ap.add_argument("--limit", type=int, default=8)
    ap.add_argument("--center", default=None)
    ap.add_argument("--path", action="store_true", help="只输出路径")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--cases", action="store_true", help="只检索 Codelab 与 samples 代码")
    ap.add_argument("--all", action="store_true", help="文档与案例一起检索")
    ap.add_argument("--kind", default=None,
                    help="限定类型：doc/codelab/ssr/mirror/sample")
    ap.add_argument("--no-index", action="store_true", help="强制 grep 兜底")
    ap.add_argument("--list-centers", action="store_true")
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--tag", default=None, help="按能力类目列仓库，如 --tag 媒体")
    ap.add_argument("--tags", action="store_true", help="列出所有能力类目及仓库数")
    args = ap.parse_args()

    cache = resolve_cache()
    if not cache:
        print("未找到官方文档缓存。", file=sys.stderr)
        print("请设置 HARMONY_DOCS_CACHE，或在 skill 目录的 config.json 里写 cache_dir。", file=sys.stderr)
        return 2
    base = display_base(cache)
    repo = resolve_repo(cache)

    if args.status:
        return print_status(cache)

    if args.tags or args.tag:
        rows = load_tags(cache)
        if not rows:
            print("无标签索引：先跑 python3 tools/index_samples.py", file=sys.stderr)
            return 1
        if args.tags:
            from collections import Counter
            c = Counter()
            for r in rows:
                for x in r["cats"]:
                    c[x] += 1
            for k, v in c.most_common():
                print(f"{k}\t{v}")
            return 0
        want = args.tag
        sel = [r for r in rows if any(want.lower() in c.lower() for c in r["cats"])]
        if not sel:
            print(f"没有类目包含 “{want}”，用 --tags 看全量", file=sys.stderr)
            return 1
        for r in sorted(sel, key=lambda x: -x["bytes"]):
            print(f"{r['repo']}\t{'、'.join(r['cats'])}\t{r['path']}\t{r['files_n']} files")
        print(f"\n共 {len(sel)} 个仓库", file=sys.stderr)
        return 0

    if args.list_centers:
        conn = sqlite3.connect(f"file:{db_path(cache)}?mode=ro", uri=True) \
            if os.path.exists(db_path(cache)) else None
        if conn:
            for center, n in conn.execute(
                    "SELECT center,count(*) FROM docs WHERE kind!='sample' "
                    "GROUP BY center ORDER BY center"):
                print(f"{center}\t{n}")
            repos, files = conn.execute(
                "SELECT count(DISTINCT center),count(*) FROM docs WHERE kind='sample'").fetchone()
            print(f"samples\t{repos} 个仓库 / {files} 个文件")
            conn.close()
        else:
            for d in sorted(os.listdir(cache)):
                p = os.path.join(cache, d)
                if os.path.isdir(p) and not d.startswith("_"):
                    n = sum(1 for f in os.listdir(p) if f.endswith(".md"))
                    print(f"{d}\t{n}")
        return 0

    if not args.query:
        ap.error("需要查询词，或使用 --list-centers / --status")

    query = args.query.strip()
    kinds = DOC_KINDS
    if args.cases:
        kinds = CASE_KINDS
    elif args.kind:
        kinds = tuple(k.strip() for k in args.kind.split(",") if k.strip())
    elif args.all:
        kinds = None

    has_index = not args.no_index and os.path.exists(db_path(cache))
    use_index = has_index and len(query) >= 3

    if args.cases:
        hits = None
        if use_index:
            hits = search_index(cache, repo, query, args.limit * 2, args.center, kinds)
        elif has_index and len(query) < 3:
            hits = search_meta_like(cache, query, args.limit, args.center, kinds)
            for hit in hits:
                p = abs_of(hit["rel"], cache, repo)
                if os.path.exists(p):
                    hit["path"] = p
                    line, snip, _cnt = snippet_of(p, query)
                    hit["line"], hit["snip"] = line, snip
            hits = [h for h in hits if h.get("path") and h.get("snip")][: args.limit]
        # 索引覆盖全部 md + 样例代码；缺失/--no-index 才用 grep
        if not hits and not has_index:
            hits = search_cases_grep(cache, repo, query, args.limit)
        hits = tag_case_hits(cache, repo, query, min(3, args.limit)) + list(hits or [])
        if args.json:
            print(json.dumps(hits, ensure_ascii=False, indent=2))
        elif args.path:
            for hit in hits:
                print(os.path.relpath(hit["path"], repo or base))
        else:
            print_cases(hits, base, repo or base)
        return 0

    docs = None
    if use_index:
        docs = search_index(cache, repo, query, args.limit, args.center, kinds)
    elif has_index and len(query) < 3:
        # 短查询（如 2 字中文）：trigram 不支持，走标题/面包屑 LIKE，毫秒级
        docs = search_meta_like(cache, query, args.limit, args.center, kinds)[: args.limit]
        for d in docs:
            p = abs_of(d["rel"], cache, repo)
            if os.path.exists(p):
                d["path"] = p
                line, snip, _cnt = snippet_of(p, query)
                d["line"], d["snip"] = line, snip

    if not docs and not (has_index and len(query) >= 3):
        # grep 兜底（索引已覆盖全部 md 时不再全量扫；短查询仍需要）
        results = {}
        for path in grep_files(cache, query, args.center):
            line, snip, count = snippet_of(path, query)
            rel = os.path.relpath(path, base)
            results[path] = {"rel": rel, "title": os.path.basename(path)[:-3],
                             "center": os.path.relpath(path, cache).split(os.sep)[0],
                             "score": 10 + min(count, 20), "line": line, "snip": snip}
        docs = sorted(results.values(), key=lambda x: (-x["score"], x["rel"]))[: args.limit]
        for d in docs:
            d["path"] = os.path.join(base, d["rel"])

    if args.json:
        print(json.dumps(docs, ensure_ascii=False, indent=2))
        return 0

    if args.path:
        for d in docs:
            print(d.get("rel") or os.path.relpath(d["path"], base))
        return 0

    if not docs:
        print(f"文档未找到：{query}")
        print("建议：换更短的关键词，或去掉 --center 再试")
        if args.all:
            alt = search_index(cache, repo, query, args.limit, None, CASE_KINDS) if has_index else None
            if not alt and not has_index:
                alt = search_cases_grep(cache, repo, query, args.limit)
            print("\n—— 案例（_codelabs / samples）——\n")
            print_cases(tag_case_hits(cache, repo, query, min(3, args.limit)) + list(alt or []),
                        base, repo or base)
        return 0

    print_docs(docs, base)

    if args.all:
        cases = search_index(cache, repo, query, args.limit, None, CASE_KINDS) \
            or search_cases_grep(cache, repo, query, args.limit)
        cases = tag_case_hits(cache, repo, query, min(3, args.limit)) + list(cases or [])
        print("—— 案例（_codelabs / samples）——\n")
        print_cases(cases, base, repo or base)
    return 0


if __name__ == "__main__":
    sys.exit(main())
