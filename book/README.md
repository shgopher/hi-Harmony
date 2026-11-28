# book/ 章节文件

本目录存放正文，文件名与 `../目录.md` 的章号一一对应。

## 命名约定

```
book/part1/1.1-十分钟建立鸿蒙地图.md
book/part3b/3.11-Ability-与应用框架.md
book/part5/5.2-商用实战.md
book/appendix/A-速查表.md
```

- 目录：part1、part2、part3a、part3b、part3c、part3d、part4、part5、appendix
- 文件名：`<章号>-<标题>.md`，章号必须与目录一致
- 标题可简写，脚本只认章号前缀

## 映射与进度

`INDEX.md` 由脚本生成，不要手改：

```bash
python3 tools/sync_outline.py          # 刷新映射
python3 tools/sync_outline.py --check  # 检查重号/未登记文件
```

`INDEX.md` 里 ✅ 表示已写，⬜ 表示未写，并给出建议文件名。

## 写新章节

1. 先确认 `目录.md` 有对应章号与标题
2. 按约定建文件（或直接看 INDEX 里的建议路径）
3. 用 `harmony-tutorial-writing` skill 的模板写
4. 跑检查：

```bash
python3 ~/.dsh/skills/harmony-tutorial-writing/scripts/check_chapter.py book/partX/X.Y-标题.md --expect X.Y
python3 tools/sync_outline.py
```
