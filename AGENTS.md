# AGENTS.md

## 开始工作前

- **先同步远端**：每次开始工作前，先检查 `git status` 并与远端仓库同步（`git fetch` / `git pull`），确保基于最新代码开展工作；若本地有未提交改动或与远端分叉，先确认状态再处理。

## 控制与战斗效果系统

《疯狂 emoji 乱斗》已有统一的控制与战斗效果系统。**所有 Agent 在新增或修改效果、涉及战斗效果的游戏功能、英雄技能、道具、场地机制或海克斯前，都要先阅读[《战斗效果标签》](docs/战斗效果标签.md)**，按文档区分控制、强制位移、伤害、增益、保护、自身动作和属性修正等效果。与战斗效果无关的功能无需阅读该文档。

- 优先复用 [效果总表](scripts/sim/core/effect_catalog.gd) 中的效果编号和标签。同一次命中的伤害、位移和控制应分别登记。流血属于易伤和追击标记，不计入控制。
- 涉及控制时，先核对 [控制分类](scripts/sim/core/control_rules.gd) 和 [控制计时](scripts/sim/core/control_system.gd)。标签用于查询和记录，不能仅凭标签推导或更改霸体、免疫、解控和打断规则。
- 新增或修改战斗效果时，同步维护效果总表、相应的来源映射、[状态查询与实际触发通知](scripts/sim/core/effect_system.gd)、分类文档和相关测试。海克斯的效果映射在 [海克斯效果表](scripts/sim/augments/augment_effects.gd)。区分来源可能产生的效果和实战中已生效的效果。

## 架构与维护约定

- **服务端依赖收敛**：保持 `server/authority.gd` 的传递依赖全部留在 `scripts/sim/` 与 `scripts/net/` 内；双端共用的规则与计时逻辑统一沉淀在 `scripts/sim/`。
- **字体子集同步**：`assets/fonts/IslandSC.ttf` 是按需裁剪的字形子集；新增或修改界面中文文案时，按 `assets/fonts/License.txt` 同步核对并更新字体。
- **脚本与资源迁移**：通过命令行移动或重命名 `.gd` 与资源文件时，成对迁移配套 `.gd.uid` / `.import`，并运行 `--import` 刷新索引。
- **文档与协议联动**：调整角色数值、技能帧数或按键时，同步更新 `docs/角色数据.md`、`docs/角色数据.html` 与 `docs/怎么玩.txt`；变更联机协议字段或版本时，同步更新客户端、`server/authority.gd`、版本号与 `server/README.md`。
- **构建产物归口**：受追踪的分发说明书、离线数据表与第三方许可统一维护在 `docs/`，`dist/` 保持为纯临时导出目录；导出 Windows 版后运行 `node tools/bundle_windows.mjs` 生成完整分发包。

## 改动验证

在根目录使用 `godot`（Windows 下用带 `_console` 后缀的可执行文件可看到终端日志）按改动范围执行对应检查：

```powershell
# 脚本与资源导入校验
godot --headless --path . --import

# 主场景无头启动冒烟
godot --headless --audio-driver Dummy --path . --quit-after 3

# 控制、战斗效果与海克斯回归检查
godot --headless --audio-driver Dummy --path . --script res://tools/verify_controls.gd
godot --headless --audio-driver Dummy --path . --script res://tools/verify_effects.gd
godot --headless --audio-driver Dummy --path . --script res://tools/verify_augment_effects.gd

# 权威房服启动与健康检查（在另一终端或同进程后台请求）
$env:EMOJI_PORT = '28428'
godot --headless --audio-driver Dummy --path . --script res://server/authority.gd
Invoke-RestMethod 'http://127.0.0.1:28429/health'
```

## Git 提交风格

- Commit message 使用简洁的中文单行描述，直述本次改动意图与范围（例：`按模块整理仓库目录，分离文档与构建产物并解耦服务端回放依赖`）。
