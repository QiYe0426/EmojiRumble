# 疯狂 emoji 乱斗

[立即开玩](https://qiye0426.github.io/EmojiRumble/) · [原站](https://62.234.188.16/emoji-rumble/) · [Windows 64 位](https://github.com/QiYe0426/EmojiRumble/releases/latest/download/EmojiRumble-Windows.zip) · [单文件 HTML](https://github.com/QiYe0426/EmojiRumble/releases/latest/download/EmojiRumble.html)

[![疯狂 emoji 乱斗 · 海岛战场](docs/covers/cover.webp)](https://qiye0426.github.io/EmojiRumble/)

2 至 6 人的第三人称海岛乱斗。受击百分比越高，被打飞得越远。把对手打出海岛得 1 分，先拿 5 分获胜。两分钟内无人拿到 5 分时，先比得分，再比总伤害。

## 和朋友开一局

1. 选择「好友联机」，设定人数并创建房间。把六位房间号发给朋友，空位由电脑补齐。
2. 客人选好角色后点「准备」。所有客人就绪后，房主点「开始乱斗」。房主免准备，仅在选人时可移出玩家。
3. 每局结束有 10 秒投票。超过半数真人选择重选就返回选人界面，否则沿用当前阵容。

**当前正式版为 v1.7.1（协议 15）；当前架构重构分支源码已升级至协议 16。** 网页和 Windows 版需使用同协议版本联机。旧版玩家请更新 PlayDock 中的游戏或刷新网页。Windows 压缩包要完整解压，让 EXE 和同名 PCK 留在一起。单文件 HTML 可用桌面版 Chrome 或 Edge 打开。

<img src="docs/covers/island.webp" width="49%" alt="海岛竞技场俯瞰"> <img src="docs/covers/action.webp" width="49%" alt="冰冰蓄力瞄准">

WASD 移动，空格跳跃，左键出拳或蓄力，右键冲刺，R 释放角色技能，G 抓投，E 扔炸弹，按住 Tab 查看排行。

源码版新增抓边攀爬和出拳目标提示。下落时朝墙面或岛内移动抓住边缘，按空格上拉，反向移动松手。发光白圈标出下一拳预计命中的目标。体验新玩法可从源码运行单人模式，或使用同版本的客户端和自建房间服务器。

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
