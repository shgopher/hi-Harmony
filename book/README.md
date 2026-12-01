# book/ 章节文件

本目录存放正文，文件名与 `../目录.md` 的章号一一对应。

## 命名约定

```
book/part1/1.1-十分钟建立鸿蒙地图.md
book/part3b/3.11-Ability-与应用框架.md
book/part5/5.2-商用实战.md
book/appendix/A-速查表.md
```

- 目录：part1、part2、part3a、part3b、part3c、part3d、part3e、part4、part5、appendix
- 文件名：`<章号>-<标题>.md`，章号必须与目录一致
- 标题可简写，脚本只认章号前缀

## 映射与进度

`INDEX.md` 由脚本生成，不要手改：

```bash
python3 tools/sync_outline.py          # 刷新映射
python3 tools/sync_outline.py --check  # 检查重号/未登记文件
```

`INDEX.md` 里 ✅ 表示已写，⬜ 表示未写，并给出建议文件名。

## 配套教程与分工

本书只覆盖 **HarmonyOS 客户端（北向）**。服务端、分布式、系统架构、工程效能、团队治理与技术变现，由《鲁班讲系统设计》（`github.com/shgopher/luban`，13 篇 87 章）承接。

- 分工表 + “按本书章节查 luban 章节”的映射：`../目录.md` 的 **0.7**
- 完整能力对照：`../能力对照.md`
- 写需要后端的章节（如 3E.1 登录）时：**接口形状、客户端调用、错误处理写在本书；服务端实现只给一行指针**
- 南向（系统应用 / 驱动 / 内核）不属于这两本
- 跨端框架：本书主张原生（AI 辅助下已够用），不作为默认方案

## 写新章节

1. 先确认 `目录.md` 有对应章号与标题
2. 按约定建文件（或直接看 INDEX 里的建议路径）
3. 用 `harmony-tutorial-writing` skill 的模板写
4. 跑检查：

```bash
python3 ~/.dsh/skills/harmony-tutorial-writing/scripts/check_chapter.py book/partX/X.Y-标题.md --expect X.Y
python3 tools/sync_outline.py
```
