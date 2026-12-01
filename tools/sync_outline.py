#!/usr/bin/env python3
"""根据 目录.md 生成章节文件映射 book/INDEX.md，并检查文件与目录是否对得上。

用法：
    python3 tools/sync_outline.py            # 生成/刷新 book/INDEX.md
    python3 tools/sync_outline.py --check    # 额外检查重号、未登记文件，异常时退出码 1

约定：
    book/part1/1.1-十分钟建立鸿蒙地图.md
    book/part3b/3.11-Ability-与应用框架.md
    book/part5/5.2-商用实战.md
文件名前缀 = 目录中的章号；标题只用于生成索引。
"""
import argparse
import os
import re
import sys
from datetime import datetime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUTLINE = os.path.join(ROOT, "目录.md")
BOOK = os.path.join(ROOT, "book")

PART_DIRS = {
    "第 1 部分": "part1",
    "第 2 部分": "part2",
    "3A": "part3a",
    "3B": "part3b",
    "3C": "part3c",
    "3D": "part3d",
    "3E": "part3e",
    "第 4 部分": "part4",
    "第 5 部分": "part5",
    "附录": "appendix",
}
PART_TITLES = {
    "part1": "第 1 部分 入门",
    "part2": "第 2 部分 设计",
    "part3a": "3A 语言与 UI",
    "part3b": "3B 框架与核心能力",
    "part3c": "3C 工程与发布",
    "part3d": "3D 专题补全",
    "part3e": "3E 连接与商业化",
    "part4": "第 4 部分 最佳实践",
    "part5": "第 5 部分 示例代码与实战",
    "appendix": "附录",
}

PART_RE = re.compile(r"^##\s+(第\s*[1-5]\s*部分|3[A-E]|附录)\b")
CHAP_RE = re.compile(r"^###\s+((?:\d+[A-E]?\.\d+)|[A-E]\.)\s+(.+?)\s*$")
MARK_RE = re.compile(r"[●◐○]|【[^】]*】")


def clean_title(title):
    return MARK_RE.sub("", title).strip()


def slugify(title):
    title = clean_title(title)
    title = re.sub(r"[\s：:，,、/|（）()【】\[\]]+", "-", title)
    title = re.sub(r"[^\w\u4e00-\u9fff.-]", "", title)
    title = re.sub(r"-{2,}", "-", title)
    return title.strip("-")


def parse_outline():
    chapters = []
    current = None
    with open(OUTLINE, encoding="utf-8") as f:
        for line in f:
            m = PART_RE.match(line)
            if m:
                key = re.sub(r"\s+", " ", m.group(1)).strip()
                current = PART_DIRS.get(key)
                continue
            m = CHAP_RE.match(line)
            if m and current:
                num, title = m.group(1), clean_title(m.group(2))
                chapters.append({"num": num, "title": title, "part": current})
    return chapters


def find_file(chapter):
    d = os.path.join(BOOK, chapter["part"])
    if not os.path.isdir(d):
        return None
    prefix = chapter["num"].rstrip(".") + "-"
    hits = [f for f in os.listdir(d) if f.endswith(".md") and f.startswith(prefix)]
    if not hits:
        return None
    hits.sort(key=len)
    return os.path.join(d, hits[0])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    chapters = parse_outline()
    seen = {}
    for c in chapters:
        if c["num"] in seen:
            print(f"[重号] {c['num']}：{seen[c['num']]} / {c['title']}")
        seen[c["num"]] = c["title"]

    rows = []
    written = 0
    known_files = set()
    for c in chapters:
        path = find_file(c)
        exists = path is not None
        if exists:
            written += 1
            known_files.add(os.path.relpath(path, BOOK))
        rows.append((c, path, exists))

    # 未登记文件
    orphans = []
    for part in PART_DIRS.values():
        d = os.path.join(BOOK, part)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".md"):
                rel = os.path.join(part, f)
                if rel not in known_files:
                    orphans.append(rel)

    lines = [
        "# 章节文件映射",
        "",
        "> 由 `tools/sync_outline.py` 根据 `目录.md` 自动生成，**不要手改**。",
        f"> 更新时间：{datetime.now().strftime('%Y-%m-%d %H:%M')}",
        f"> 进度：**{written} / {len(chapters)}**（{written / len(chapters):.0%}）",
        "",
        "状态说明：✅ 已写 ｜ ⬜ 未写",
        "",
    ]

    current_part = None
    for c, path, exists in rows:
        if c["part"] != current_part:
            current_part = c["part"]
            lines += ["", f"## {PART_TITLES[current_part]}", "",
                      "| 编号 | 标题 | 状态 | 文件 |", "| --- | --- | --- | --- |"]
        if exists:
            rel = os.path.relpath(path, BOOK)
            lines.append(f"| {c['num']} | {c['title']} | ✅ | [{os.path.basename(rel)}]({rel}) |")
        else:
            expected = f"{c['part']}/{c['num'].rstrip('.')}-{slugify(c['title'])}.md"
            lines.append(f"| {c['num']} | {c['title']} | ⬜ | `{expected}` |")

    if orphans:
        lines += ["", "## 未登记文件", "",
                  "以下文件存在，但目录中没有对应章号（可能是草稿或编号写错）：", ""]
        lines += [f"- `{o}`" for o in orphans]

    with open(os.path.join(BOOK, "INDEX.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(f"章节：{len(chapters)}，已写：{written}，未写：{len(chapters) - written}")
    print(f"映射已写入：book/INDEX.md")
    if orphans:
        print(f"未登记文件：{len(orphans)}")
        for o in orphans:
            print(f"  - {o}")

    if args.check and (orphans or len(seen) != len(chapters)):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
