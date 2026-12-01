#!/usr/bin/env python3
"""为 HarmonyOS 文档/案例缓存构建 SQLite FTS5 倒排索引。

产物：cache/official-docs/_index/search.db
  docs(id, rel, kind, center, title, breadcrumb, desc, bytes)
  body_fts(body)   -- trigram, contentless，正文全文检索（子串语义）
  meta_fts(meta)   -- trigram, contentless，标题/面包屑/描述检索

同时重建：
  _index/titles.tsv      -- 4 列（center/slug/title/bytes），覆盖率 100%
  _index/breadcrumbs.tsv -- 4 列（center/slug/breadcrumb/desc）
  _index/TITLES.md       -- 人类可读版

用法：
    python3 tools/build_search_index.py                # 全量
    python3 tools/build_search_index.py --limit 300    # 冒烟
    python3 tools/build_search_index.py --no-samples   # 只建文档
    python3 tools/build_search_index.py --status       # 只看索引状态
"""
import argparse
import os
import re
import sqlite3
import sys
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(REPO, "cache", "official-docs")
INDEX_DIR = os.path.join(CACHE, "_index")
DB_PATH = os.path.join(INDEX_DIR, "search.db")

EXCLUDE_TOP = {"_index", "_landing", "_extra"}
CODE_EXTS = (".ets", ".ts", ".json5", ".json", ".cpp", ".h", ".hpp",
             ".c", ".cc", ".js", ".jsx", ".tsx", ".java", ".md")
MAX_BODY = 512 * 1024          # 单文件最多索引 512KB
LLMS_GLOB = "llms-"
WS = re.compile(r"\s+")
H1 = re.compile(r"^#\s+(.+?)\s*$", re.M)


def log(msg):
    print(msg, flush=True)


# ---------- 元数据：面包屑 ----------

def load_llms():
    """解析 _index/llms-*.txt → {basename: (breadcrumb, desc)}"""
    out = {}
    pattern = re.compile(r"^- \[(.+?)\]\((https://[^)]+)\):(.*)$")
    for name in sorted(os.listdir(INDEX_DIR)):
        if not name.startswith(LLMS_GLOB) or not name.endswith(".txt"):
            continue
        with open(os.path.join(INDEX_DIR, name), encoding="utf-8", errors="ignore") as f:
            for line in f:
                m = pattern.match(line.strip())
                if not m:
                    continue
                crumb, url, desc = m.group(1), m.group(2), m.group(3).strip()
                base = os.path.basename(url)
                if base.endswith(".md"):
                    out.setdefault(base, (crumb, desc))
    return out


def first_h1(text):
    m = H1.search(text[:4000])
    return m.group(1).strip() if m else ""


# ---------- 收集文件 ----------

def discover_docs():
    """返回 [(rel, abs, kind, center)]，rel 相对 cache 目录。"""
    rows = []
    for root, dirs, files in os.walk(CACHE):
        rel_root = os.path.relpath(root, CACHE)
        top = rel_root.split(os.sep)[0]
        if rel_root == ".":
            top = ""
        if top in EXCLUDE_TOP:
            dirs[:] = []
            continue
        dirs[:] = sorted(d for d in dirs if d not in EXCLUDE_TOP and not d.startswith("."))
        for fn in sorted(files):
            if not fn.endswith(".md"):
                continue
            abs_path = os.path.join(root, fn)
            if not os.path.isfile(abs_path):   # 跳过断链软链
                continue
            rel = os.path.relpath(abs_path, CACHE)
            parts = rel.split(os.sep)
            if parts[0] == "_codelabs":
                kind = "codelab"
            elif parts[0] == "_ssr":
                kind = "ssr"
            elif parts[0] == "_mirror":
                kind = "mirror"
            else:
                kind = "doc"
            rows.append((rel, abs_path, kind, parts[0]))
    return rows


def discover_samples():
    """返回 [(rel, abs, 'sample', '<owner>/<repo>')]，rel 相对仓库根。"""
    samples = os.path.join(REPO, "samples")
    rows = []
    if not os.path.isdir(samples):
        return rows
    for root, dirs, files in os.walk(samples):
        dirs[:] = sorted(d for d in dirs if d != ".git" and not d.startswith("."))
        for fn in sorted(files):
            if not fn.endswith(CODE_EXTS):
                continue
            abs_path = os.path.join(root, fn)
            if not os.path.isfile(abs_path):
                continue
            rel = os.path.relpath(abs_path, REPO)
            parts = rel.split(os.sep)
            center = "/".join(parts[1:3]) if len(parts) > 2 else "samples"
            rows.append((rel, abs_path, "sample", center))
    return rows


# ---------- 仓库能力标签 ----------

TAGS_TSV = os.path.join(INDEX_DIR, "samples_tags.tsv")


def build_tags(conn):
    """把 samples_tags.tsv 灌进 repo_tags（幂等；全量建库后与 --tags-only 共用）。"""
    if not os.path.exists(TAGS_TSV):
        log("跳过 repo_tags：samples_tags.tsv 不存在（先跑 tools/index_samples.py）")
        return 0
    rows = []
    with open(TAGS_TSV, encoding="utf-8") as f:
        next(f, None)
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) < 8:
                continue
            rows.append((p[0], p[1], p[2], p[3], p[4], p[5],
                         int(p[6]) if p[6].isdigit() else 0,
                         int(p[7]) if p[7].isdigit() else 0))
    conn.execute("DROP TABLE IF EXISTS repo_tags")
    conn.execute("""CREATE TABLE repo_tags(
        repo TEXT PRIMARY KEY, path TEXT, cats TEXT, kits TEXT, comps TEXT,
        kw TEXT, files INTEGER, bytes INTEGER)""")
    conn.executemany("INSERT INTO repo_tags(repo,path,cats,kits,comps,kw,files,bytes)"
                     " VALUES(?,?,?,?,?,?,?,?)", rows)
    conn.execute("CREATE INDEX IF NOT EXISTS idx_repo_tags_cats ON repo_tags(cats)")
    conn.execute("CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT)")
    conn.execute("INSERT OR REPLACE INTO meta(key,value) VALUES(?,?)",
                 ("tags_built_at", time.strftime("%Y-%m-%dT%H:%M:%S")))
    conn.execute("INSERT OR REPLACE INTO meta(key,value) VALUES(?,?)",
                 ("tag_repos", str(len(rows))))
    conn.commit()
    log(f"repo_tags：{len(rows)} 个仓库")
    return len(rows)


def tags_only():
    if not os.path.exists(DB_PATH):
        log("索引不存在，先全量建：python3 tools/build_search_index.py")
        return 2
    conn = sqlite3.connect(DB_PATH)
    build_tags(conn)
    conn.execute("PRAGMA journal_mode=DELETE")
    conn.close()
    log(f"完成：{DB_PATH}  {os.path.getsize(DB_PATH)/1048576:.0f}MB")
    return 0


# ---------- 构建 ----------

def read_text(abs_path):
    try:
        with open(abs_path, "rb") as f:
            raw = f.read(MAX_BODY)
    except OSError:
        return ""
    try:
        return raw.decode("utf-8", errors="ignore")
    except Exception:
        return ""


def build(args):
    if not os.path.isdir(CACHE):
        log(f"缓存目录不存在：{CACHE}")
        return 2
    if os.path.exists(DB_PATH):
        for suf in ("", "-wal", "-shm"):
            p = DB_PATH + suf
            if os.path.exists(p):
                os.remove(p)
    t_start = time.time()
    llms = load_llms()
    log(f"面包屑条目：{len(llms)}")

    docs = discover_docs()
    if not args.no_samples:
        docs += discover_samples()
    if args.limit:
        docs = docs[: args.limit]
    log(f"待索引文件：{len(docs)}")

    conn = sqlite3.connect(DB_PATH)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=OFF")
    conn.execute("""CREATE TABLE docs(
        id INTEGER PRIMARY KEY, rel TEXT UNIQUE, kind TEXT, center TEXT,
        title TEXT, breadcrumb TEXT, desc TEXT, bytes INTEGER)""")
    conn.execute("CREATE VIRTUAL TABLE body_fts USING fts5(body, content='', tokenize='trigram')")
    conn.execute("CREATE VIRTUAL TABLE meta_fts USING fts5(meta, content='', tokenize='trigram')")

    rows_docs, rows_body, rows_meta = [], [], []
    sidecar = []
    total_bytes = 0
    seen = 0
    t0 = time.time()

    def flush():
        nonlocal rows_docs, rows_body, rows_meta
        if not rows_docs:
            return
        conn.executemany("INSERT INTO docs(id,rel,kind,center,title,breadcrumb,desc,bytes)"
                         " VALUES(?,?,?,?,?,?,?,?)", rows_docs)
        conn.executemany("INSERT INTO body_fts(rowid,body) VALUES(?,?)", rows_body)
        conn.executemany("INSERT INTO meta_fts(rowid,meta) VALUES(?,?)", rows_meta)
        conn.commit()
        rows_docs, rows_body, rows_meta = [], [], []

    for i, (rel, abs_path, kind, center) in enumerate(docs, 1):
        text = read_text(abs_path)
        if not text.strip():
            continue
        base = os.path.basename(rel)
        crumb, desc = llms.get(base, ("", ""))
        title = ""
        if kind in ("doc", "codelab", "ssr", "mirror"):
            title = first_h1(text)
        if not title:
            title = crumb.split("-")[-1] if crumb else os.path.splitext(base)[0]
        doc_id = i
        nbytes = os.path.getsize(abs_path)
        rows_docs.append((doc_id, rel, kind, center, title, crumb, desc, nbytes))
        rows_body.append((doc_id, text))
        meta = " ".join(x for x in (crumb, title, desc) if x)
        rows_meta.append((doc_id, meta))
        if kind != "sample":
            sidecar.append((center, rel[:-3], title, nbytes, crumb, desc))
        total_bytes += len(text.encode())
        seen += 1
        if len(rows_docs) >= 500:
            flush()
            el = time.time() - t0
            log(f"  {seen:6d} 篇 / {total_bytes/1048576:6.1f}MB  已用 {el:5.1f}s"
                f"  {total_bytes/1048576/max(el,0.01):.1f}MB/s")
    flush()

    log("优化 FTS 段（optimize）…")
    conn.execute("INSERT INTO body_fts(body_fts) VALUES('optimize')")
    conn.execute("INSERT INTO meta_fts(meta_fts) VALUES('optimize')")
    conn.execute("CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT)")
    conn.executemany("INSERT INTO meta(key,value) VALUES(?,?)", [
        ("built_at", time.strftime("%Y-%m-%dT%H:%M:%S")),
        ("files", str(seen)),
        ("scanned", str(len(docs))),
        ("bytes", str(total_bytes)),
        ("version", "1"),
    ])
    conn.commit()
    build_tags(conn)
    conn.execute("PRAGMA journal_mode=DELETE")
    conn.close()

    db_mb = os.path.getsize(DB_PATH) / 1048576
    log(f"完成：{seen} 篇，源 {total_bytes/1048576:.0f}MB → 索引 {db_mb:.0f}MB，"
        f"总耗时 {time.time()-t_start:.0f}s")

    if not args.no_sidecar and not args.limit:
        write_title_sidecars(sidecar)
    return 0


def write_title_sidecars(rows):
    """重写 titles.tsv / breadcrumbs.tsv / TITLES.md（文档覆盖率 100%）。"""
    if not rows:
        return
    tsv = sorted((c, slug, title or os.path.basename(slug), str(nb))
                 for c, slug, title, nb, _cr, _de in rows)
    with open(os.path.join(INDEX_DIR, "titles.tsv"), "w", encoding="utf-8") as f:
        f.write("center\tslug\ttitle\tbytes\n")
        for row in tsv:
            f.write("\t".join(row) + "\n")

    crumbs = sorted({(c, slug, cr, de) for c, slug, _t, _nb, cr, de in rows if cr})
    with open(os.path.join(INDEX_DIR, "breadcrumbs.tsv"), "w", encoding="utf-8") as f:
        f.write("center\tslug\tbreadcrumb\tdesc\n")
        for row in crumbs:
            f.write("\t".join(row) + "\n")

    lines = ["# 页面标题索引", ""]
    cur = None
    for c, slug, title, _nb in tsv:
        if c != cur:
            lines.append(f"\n## {c}\n")
            cur = c
        lines.append(f"- [{title}]({slug}.md)")
    with open(os.path.join(INDEX_DIR, "TITLES.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    log(f"titles.tsv {len(tsv)} 行 / breadcrumbs.tsv {len(crumbs)} 行 / TITLES.md 已重建")


def status(check=False):
    if not os.path.exists(DB_PATH):
        log("索引不存在。运行：python3 tools/build_search_index.py")
        return 1
    conn = sqlite3.connect(DB_PATH)
    meta = dict(conn.execute("SELECT key,value FROM meta"))
    n = conn.execute("SELECT count(*) FROM docs").fetchone()[0]
    by_kind = conn.execute("SELECT kind,count(*) FROM docs GROUP BY kind").fetchall()
    db_mb = os.path.getsize(DB_PATH) / 1048576
    log(f"索引：{DB_PATH}")
    log(f"  构建于 {meta.get('built_at')}  文件 {meta.get('files')}  源 {int(meta.get('bytes',0))/1048576:.0f}MB  库 {db_mb:.0f}MB")
    log(f"  docs 行数 {n}")
    for k, c in by_kind:
        log(f"    {k:8s} {c}")
    if check:
        disk = len(discover_docs()) + len(discover_samples())
        recorded = int(meta.get("scanned") or meta.get("files", 0) or 0)
        if disk == recorded:
            log(f"  新鲜度：磁盘 {disk} 个文件 = 索引记录，未过期")
        else:
            log(f"  新鲜度：磁盘 {disk} 个文件 vs 索引 {recorded} 个 → **已过期**，"
                f"跑 python3 tools/build_search_index.py 重建")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--no-samples", action="store_true")
    ap.add_argument("--no-sidecar", action="store_true", help="不重写 titles.tsv")
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--tags-only", action="store_true", help="只增量刷新 repo_tags（秒级）")
    ap.add_argument("--check", action="store_true", help="配合 --status：对比磁盘文件数判断过期")
    args = ap.parse_args()
    if args.status:
        return status(args.check)
    if args.tags_only:
        return tags_only()
    return build(args)


if __name__ == "__main__":
    sys.exit(main())
