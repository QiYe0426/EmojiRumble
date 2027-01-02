# 疯狂 emoji 乱斗

[立即开玩](https://qiye0426.github.io/EmojiRumble/) · [原站](https://62.234.188.16/emoji-rumble/) · [Windows 64 位](https://github.com/QiYe0426/EmojiRumble/releases/latest/download/EmojiRumble-Windows.zip) · [单文件 HTML](https://github.com/QiYe0426/EmojiRumble/releases/latest/download/EmojiRumble.html)

[![疯狂 emoji 乱斗 · 海岛战场](docs/covers/cover.webp)](https://qiye0426.github.io/EmojiRumble/)

2 至 6 人的第三人称海岛乱斗。受击百分比越高，被打飞得越远。把对手打出海岛得 1 分，先拿 5 分获胜。两分钟内无人拿到 5 分时，先比得分，再比总伤害。

## 和朋友开一局

1. 选择「好友联机」，设定人数并创建房间。把六位房间号发给朋友，空位由电脑补齐。
2. 客人选好角色后点「准备」。所有客人就绪后，房主点「开始乱斗」。房主免准备，仅在选人时可移出玩家。
3. 每局结束有 10 秒投票。超过半数真人选择重选就返回选人界面，否则沿用当前阵容。

**当前正式版为 v1.7.5（协议 18）。** 网页和 Windows 版需使用同协议版本联机。旧版玩家请更新 PlayDock 中的游戏或刷新网页。Windows 压缩包要完整解压，让 EXE 和同名 PCK 留在一起。单文件 HTML 可用桌面版 Chrome 或 Edge 打开。

<img src="docs/covers/island.webp" width="49%" alt="海岛竞技场俯瞰"> <img src="docs/covers/action.webp" width="49%" alt="冰冰蓄力瞄准">

WASD 移动，空格跳跃，左键出拳或蓄力，右键冲刺，R 释放角色技能，G 抓投，E 扔炸弹，按住 Tab 查看排行。

v1.7.5 更新了炸弹、红心、闪电和重锤的模型、待机和使用动作。红心会在手中捏碎，移动时也能举手接雷。重锤挥击会留下星芒和冲击波。炸弹从捡起开始倒数 5 秒，投出和击回都不会重置引信，越接近引爆，弹壳闪红越快。

v1.7.2 新增 4/6 人三回合「海克斯乱斗」模式与首批 17 张海克斯、抓边攀爬和出拳目标提示。发光白圈标出下一拳预计命中的目标。

v1.7.4 更新了六名英雄的模型与动作，重做主页、选人和联机大厅，并加入蹬墙跳。主页「选项」和对局暂停菜单都能分别设置抓边方式与抓住后的操作。默认下落时朝墙面或岛内移动抓边，也可按住 F 手动抓边或关闭抓边。

| 抓住后的操作（默认键位） | 翻越 | 蹬墙跳 | 松手 |
|---|---|---|---|
| 方向组合（默认） | 空格 | 向外＋空格 | 按住向外 |
| 独立按键 | 重新按 W | 空格，可配合 A 或 D 斜蹬 | 按住 S |

独立按键下，按住 W 抓住后先松开再按 W 才会翻上。只贴直墙下落时，两种方案都用向外＋空格蹬跳。落地前可蹬一次，悬挂累计最多 2 秒。

[玩法与按键](docs/怎么玩.txt) · [六名英雄数据](docs/角色数据.md) · [版本更新](https://github.com/QiYe0426/EmojiRumble/releases) · [房间服务器](server/README.md)

## 从源码运行

用 Godot 4.5.1 导入 `project.godot`，按 F5 启动。场景位于 `scenes/`，游戏脚本按模块整理在 `scripts/`，客户端资源位于 `assets/`。封面图与离线文档放在 [docs](docs/)，不打入客户端。

### 重新导出

安装 Node.js 和匹配的 Godot 导出模板。两个预设默认使用 `../GodotTools/templates/` 中的模板。使用标准模板时请在预设中清空自定义模板路径。将 Godot 加入 PATH，打开 PowerShell，在项目根目录运行以下命令。

```powershell
godot --headless --path . --import
New-Item -ItemType Directory -Force 'dist/web' | Out-Null
godot --headless --path . --export-release 'Windows Desktop'
node tools/bundle_windows.mjs
godot --headless --path . --export-release 'Web'
node web/package.mjs
```

导出结果在 `dist/` 内（纯构建产出，不纳入 Git 追踪）。Windows 包需包含 EXE、同名 PCK、说明文档和许可文件（已由 `tools/bundle_windows.mjs` 自动复制）。原站使用 `dist/web/` 下的静态资源，单文件 HTML 也可以独立分发。中文使用 Noto Sans SC Bold 的字形子集，新增界面文字时请同步更新字体，详见[字体许可](assets/fonts/License.txt)。
