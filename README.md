# 疯狂 emoji 乱斗 · 海岛战场

用 Godot 4.5.1 制作的第三人称海岛乱斗，支持 2 至 6 人。**累积伤害越高，受击时就飞得越远、越高。** 把对手打出场得 1 分，先拿 5 分获胜。

## 下载 v1.6.0 · 服务器版（协议 12）

[在线游玩](https://62.234.188.16/emoji-rumble/) · [Windows 64 位版](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.6.0/EmojiRumble-Windows.zip) · [单文件网页版](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.6.0/EmojiRumble.html) · [玩法与按键](发行版/怎么玩.txt)

Windows 版解压后双击 `疯狂 emoji 乱斗.exe`。单文件网页版可用电脑上的 Chrome 或 Edge 打开 `EmojiRumble.html`。两版都可以离线打电脑，联机时请使用相同协议的客户端。旧网页提示版本不匹配时，关闭旧标签页并重新打开在线版。

[PlayDock 游戏启动器](https://github.com/QiYe0426/PlayDock) 内置本版游戏，也可以管理其他作者通过 GitHub Releases 发布的游戏。

[旧版 v1.5.0 下载与更新记录](https://github.com/QiYe0426/EmojiRumble/releases/tag/v1.5.0)使用协议 11，无法加入当前好友房间。

[六名英雄全员命中实机演示](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.5.0/all-hit-orbit.mp4) 展示环绕镜头和不同技能的受击动作。[解冻反击特写](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.5.0/thaw-counter.mp4) 用四分之一速展示冰封期间保留蓄力、解冻后释放重拳的过程。

## 开始对战

1. 第一次进入时输入昵称或点「随机」，再点「进入游戏」。昵称最多 8 个字，支持中文。点主页、选人页或房间右上角的昵称即可修改。游戏会在本机保存昵称和鼠标灵敏度。
2. 主页点「单人乱斗」或「好友联机」，再选 2 至 6 人。人数包含你、好友和电脑。选 2 人就能单挑，标有红叉的座位不会参战。
3. 在选人界面点击六边形头像，或按 A、D 左右移动，W、S 上下换行。方向键也能选人。左侧显示技能、冷却、拳距和移速。点「开始乱斗」或按回车开局。

### 和朋友玩

**好友房间由服务器负责战斗判定。** 创建者和好友都直接连接服务器。房主负责选择人数、开始和再来一局。

- 房主点「好友联机」，在顶部选择「游玩人数」，点「创建房间」进入选人界面。把 6 位房间号私发给朋友。朋友输入号码加入，人数上限以房主设置为准。
- 多人可以选同一英雄，重名时会追加座位编号。房主点「开始乱斗」，电脑补齐空位。中途加入的朋友接替电脑。联机时打开菜单，对局仍会继续。网页提示「点击继续战斗」时，点一下画面恢复鼠标控制。
- 有人掉线后，电脑接管该席位。房主离开时，服务器把开局和再来一局的权限交给留在房里的玩家。只要还有人在线，原房间号就能继续用。最后一人离开时房间关闭。
- Windows 版还可选择「局域网」。同一局域网的朋友输入房主的局域网 IPv4 地址加入，双方要使用相同协议版本。局域网由房主电脑主持，房主退出后房间解散。

## 得分与回场

每次上场从 **0%** 开始。受击和中毒都会增加百分比，超过 100% 仍能继续战斗。落海或飞出场外边界会出局。大笑的震波还能直接击飞命中前已达 200% 的对手。得分归出局前 4 秒内最后击中对手或推动其冰块的玩家。自己失足落海且近期无人击中时，其他玩家不得分。

海岛半径 23.76 米，水平出局边界在岛缘外 8 米。海面比岛中央低 7 米。被击飞时角色缩小，身后拖出一串烟。前段处于受击硬直，不能操作。硬直结束后即使没落地也能调整方向，有剩余跳跃次数时可以跳起再冲刺回岛。出局约 1.36 秒后，角色回到岛上并获得短暂无敌。

全场播报首分、4 分赛点和获胜者。两分钟内无人拿到 5 分时，得分最高者获胜。同分时比较整局造成的总伤害。

一招实际命中本局所有对手，才会开启全员特写。双人局命中另一个人就能触发，六人局要命中其余五人。小恶魔外圈成功吸附也算，毒雾按同一团雾首次伤到的不同对手计数。起手霸体能挡控制，受到伤害仍算命中。

全员命中时，镜头从玩家当前视角移向命中位置，先展示全景，再沿弧线绕过每位受击者，最后回到玩家身后。同一帧命中的角色同时受力，魔影和毒雾保留实际先后顺序。双人局特写持续 2.25 秒，每多一名对手增加 0.5 秒。特写期间对局计时、控制和炸弹引信同步暂停，回放不会重复造成伤害。

震波使上身向外倒，心动让双手和上身向施法者前倾。冰封锁住命中时的表情和四肢，搬运、投掷冰块时也会保持。解冻当帧即可操作，角色用约 0.22 秒从冰封姿势恢复到当前动作。出拳或施法可以立即接上。

决胜击飞时，镜头回到得分一击发生的现场。双方从命中时的位置同框，随后重现对手的击飞轨迹，再给获胜者特写。超时获胜时展示赢家。

六人的快拳索敌距离、蓄力拳距、攻速、跑速和技能效果见[角色数据](角色数据.md)。Windows 压缩包内提供可排序的离线对比表 `角色数据.html`。

## 操作

主页点「选项」→「键位设置」，对局里也可按 Esc 打开「键位设置」。每位玩家可以在自己的设备上改 20 个战斗动作，每个动作最多 3 个键位。点击已有键位可替换，点「+」添加备用键，按退格键清除。遇到冲突时可以确认交换。以下是默认操作。

| 按键 | 动作 |
| --- | --- |
| WASD、空格 | 移动、跳跃。空中可再跳一次。 |
| 鼠标、滚轮、Q | 转动视角、拉近拉远、快速转向附近对手。方向键也能调整视角。挡住角色的墙、桥台和木箱会暂时淡化，移开后恢复。 |
| 左键或 J | 轻点出快拳，继续按住给下一拳蓄力，约 0.52 秒蓄满，松开出拳。 |
| 右键、K 或 Shift | 冲刺。可保留蓄力，冲刺中或刚结束时松开左键打出蓄力冲拳。 |
| C 或鼠标中键 | 按住防御。按下后 0.19 秒内挡住正面拳击或下砸，可让对手僵直并重置自己的冲刺冷却。 |
| G 或鼠标侧键 1 | 近身抓投破防，也能举起和投出冰块。 |
| Ctrl、V 或鼠标侧键 2 | 空中下砸。离地至少 0.38 米时可用，4 米时威力最大。 |
| R 或 L | 施放英雄技能。蓄力时也能用另一只手施放。 |
| F、E | 碰到道具自动拾取，也可按 F 拾取附近道具。只有炸弹需要按 E 瞄准投出。 |
| Esc、M、F11 | 打开菜单、切换音效、切换全屏。菜单中可以调灵敏度或查看「玩法与按键」。 |
| F3 | 开关调试模式。默认隐藏拳击和重锤的索敌、命中范围及距离读数。技能预警、防御弧线和炸弹轨迹始终按原规则显示。 |

**红心**降低 45 个百分点，最低到 0%，处于 0% 时会保留红心。**重锤**扩大索敌范围并提高伤害，持续 8 秒。

**红心**拾取后立即减去 45 个百分点，最低降至 0%。**重锤**拾取后立即装备 8 秒，剩余 2 秒以内可再捡一把刷新。手里有炸弹时仍能捡红心、重锤或闪电。

**闪电**拾取即充能，下一次有效命中时，对手立即麻痹 0.5 秒。空挥、被挡、无敌和霸体不会消耗充能。同一招命中多人时，所有有效目标都会麻痹。毒雾只在首次释放时触发，小恶魔只在冲刺内圈造成伤害时触发。炸弹和投出的冰块不会消耗闪电。

硬直、麻痹和撞墙眩晕从各自触发时同时倒计时，最晚结束的效果决定何时恢复操作。再次受控不会缩短之前的长硬直。

**炸弹拾取后立即开始 5 秒倒计时。** 它通常在头顶闪红并轻微缩放，头顶空间不足时挂在背后。越接近爆炸，闪得越快。

按 E 投出。压低视角低抛，落地后向前滚动减速。抬高视角高抛，落点达到 7 米时，落地后原地弹两下。右下角显示抛法和剩余秒数。

对着炸弹按左键或 J。站在地面时会踢走地上的炸弹，空中的炸弹用拳打回。最后击中炸弹的人获得归属。投掷和击回都不会重置倒计时。

炸弹在手里、空中或地面都能爆炸。自己还在爆炸范围内也会受伤，累积伤害增加 38 个百分点。

## 平 A 与下砸

轻拳的前方扇形表示自动索敌范围。角色会优先瞄准距离近、靠近视野中心的对手。**拳头伸到位时，只有命中点附近球形区域内的对手会受伤。** 同一拳可打中挤在一起的几个人。高低差在范围内时可以斜向上打或向下打，角色自身高度仍随跳跃和重力变化。箱子、山脊和堡垒会挡住攻击。

战斗每秒计算 60 帧。以下前摇从起手算到首次判定，蓄力等待和命中停顿另计。

| 出招 | 前摇 | 索敌高差上限 | 命中球半径 |
| --- | --- | --- | --- |
| 快拳 | 9 帧 | 2.45 米 | 1.45 米 |
| 满蓄重拳 | 16 帧 | 直击 | 1.70 米 |
| 冲拳 / 满蓄冲拳 | 8 / 12 帧 | 直击 | 1.70 米 |
| 普通重锤攻击 | 16 帧 | 3.20 米 | 2.05 米 |

快拳索敌距离按三维直线计算，见「六名英雄」。轻拳前 4 帧朝目标迈步，最多跟进 1.05 米。第 5 帧开始伸拳，脚步停下，拳头继续追踪。第 9 帧命中才结算伤害。普通重锤最多跟进 0.95 米。贴身时停止跟进，往后拉可以收住脚步。重锤索敌距离为 7.5 米、开角 168°。

蓄力拳松手时固定方向，地面上向正前方迈出最多 0.78 米。即使没有目标也会迈步，临近悬崖或高台边缘会停步。调试模式下的双线提示出拳方向，侧移可以躲开。蓄力达到 54% 或冲刺接拳时，拳距增加 0.56 米。冲拳不会叠加迈步。

受击不会打断已经开始的蓄力。被击退、冻结、牵引或麻痹时仍可按住继续蓄力。这时松开会保存当时的力度，恢复操作后自动打出一拳。出局、主动防御、抓投或下砸会取消蓄力。

按住 J 或左键蓄力，再按 R，用空着的手施法。继续按住，拳头会在施法时继续蓄力。已经蓄好的拳如果在施法中松开，会保留松开时的力度，技能收招后自动打出一次。

命中快拳时双方通常停顿 3 帧，重击、冲拳、第三段终结拳和下砸停顿 5 帧。青白闪烁表示短暂无敌。下砸先悬停约 0.23 秒，落地震开半径 3.85 米内的近地对手。起手可被打断，落地后约 0.34 秒内头顶冒金星，此时可以反击。

## 六名英雄

技能起手时会有专属动作和立体范围预警。青色标出自己的范围，红色提示迫近的威胁。金色描边表示起手霸体，受击仍会累积伤害，金边消失前可抵抗击退、抓投、冰冻和牵引。

| 英雄 | 快拳距离与开角 | 技能与前摇 | 技能范围和效果 |
| --- | --- | --- | --- |
| 大笑 | 6.225 米 · 112° | 弹力震波 · 16 帧 | 向四周释放半径 4.5 米的球形震波。命中前已达 200% 的对手会被斩杀，免疫或技能起手霸体可抵挡斩杀。 |
| 小恶魔 | 5.91 米 · 122° | 魔影裂隙 · 6 帧 | 用 12 帧冲出最多 5.6 米。锥尖在起点，沿途逐渐变宽。到达最远处时，内圈半径 1.02 米，吸附并造成伤害，外圈到 2.65 米只吸附。 |
| 暴脾气 | 6.735 米 · 104° | 火箭重拳 · 17 帧 | 击飞前方 4.9 米、开角 72° 的对手。只有火箭重拳能让对手在首次撞到实体侧墙时眩晕 0.70 秒，头顶冒金星。快拳、蓄力拳、冲拳和重锤保留普通击飞硬直。 |
| 冰冰 | 7.155 米 · 94° | 冰霜锥 · 22 帧 | 蓄势约 0.37 秒，向前释放长 13 米、末端宽约 3.53 米的冰锥，冻结对手 3 秒。 |
| 晕乎乎 | 6.465 米 · 146° | 毒雾 · 10 帧 | 地面释放形成半球，空中释放形成完整球体，半径 3.65 米。持续 3.2 秒，每 0.4 秒使敌人增加 7 个百分点。 |
| 心动 | 6.06 米 · 132° | 心动牵引 · 13 帧 | 拉近前方 5.8 米、开角 88° 的球形扇区内的对手。每命中一人，自身降低 9 个百分点。 |

试试冰冰的连招。按 R 冻住对手后，走近就能推冰。正对 3 米内的冰块按 G 举起，沿蓝点轨迹瞄准另一名对手，再按 G 投出。砸中会让对手增加 24 个百分点。撞地、撞墙或受到直接攻击时冰块会碎，毒雾会继续累积伤害。

## 竞技场

所有玩家从岛中央附近出发。中场有三件道具，另三件在桥面、堡顶、高台和外侧路线刷新。小地图随镜头旋转，蓝圈是弹跳垫。

西堡可守窄口，也能从背坡或弹跳垫进攻。东桥上方连通两端高坡，桥下能横穿。北侧双翼花墙保护高台，墙中间留出 2.6 米宽的错位通道。南侧木箱一层高 2.60 米，两层高 5.20 米。第一跳约 3.82 米，接近最高点再跳可到约 6.82 米。

## 历史版本与演示

以下链接保留供下载与回看。历史版本使用旧的联机协议，无法加入服务器版房间。

- **v1.4.1**　[发行说明](https://github.com/QiYe0426/EmojiRumble/releases/tag/v1.4.1) · [Windows 64 位版](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.1/EmojiRumble-Windows.zip) · [单文件 HTML](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.1/EmojiRumble.html) · [旧版玩法与按键](https://github.com/QiYe0426/EmojiRumble/blob/v1.4.1/发行版/怎么玩.txt) · [命中顿帧与无敌闪烁演示](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.1/hitstop-invulnerability.mp4)
- **v1.4.0 实机演示**　[实机演示](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/gameplay.mp4) · [六人招式](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/six-fighters.mp4) · [特效同步对比](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/effects-comparison.mp4) · [全场播报](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/announcer.mp4)
- **v1.4.0 招式演示**　[魔影裂隙](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/shadow-rift.mp4) · [出拳与技能](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/punch-skills.mp4) · [冰块与空战](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/ice-air-combat.mp4) · [吸力和连拳](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/pull-combo.mp4) · [蓄力冲拳](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/charged-punch.mp4) · [命中与击飞](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.4.0/knockback.mp4)

![旧版海岛俯瞰](发行版/新版海岛俯瞰.png)

## 本机开发与测试

`main.tscn` 从 `main.gd` 启动。`match.gd` 负责战斗判定，`aim_guide.gd` 和 `telegraph.gd` 绘制索敌与技能预警。`island.gd`、`forts.gd`、`cover.gd` 负责地形和掩体。`momentum.gd` 和 `exit_trail.gd` 绘制击飞烟迹和出局动画。好友联机由 `online.gd` 连接 WSS 服务，`room.gd` 同步人数、选角、昵称和战斗状态。`server/authority.gd` 以每秒 60 帧模拟对局，每秒约 30 次发送常规状态。`guest_motion.gd` 根据最近的输入预估本地移动，命中和分数以服务器为准。局域网单独使用 UDP 28426。

工作区的 Godot 4.5.1 放在 `../GodotTools/`，双击 `打开编辑器.cmd` 可打开工程。在项目目录用 PowerShell 运行以下本机测试，联机测试前请先关闭占用 UDP 28426 的房间。

自动测试保持静音，不捕获鼠标。优先用 `--headless --audio-driver Dummy`。需要显卡渲染时，在隔离桌面运行并加 `--audio-driver Dummy`。直接启动游戏做自动化时，末尾加 `-- --silent-test` 可启用测试模式。网页测试用静音的无头浏览器，在测试页内模拟鼠标和键盘锁定。

```powershell
$engine = '..\GodotTools\Godot_v4.5.1-stable_win64_console.exe'
& $engine --headless --audio-driver Dummy --path . --script res://tests/simulation.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/terrain_impact.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/controls.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/glove_surface.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/camera_motion.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/corner_camera.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/sweep_record.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/sweep_wire.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/skill_state.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/skill_reaction.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/sweep_timing.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/sweep_showcase.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/victory.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/skill_cones.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/charge_showcase.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/local_preview.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/spatial_fx.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/elements.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/announcer.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/room_test.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/lan_scene.gd
```

- `sweep_record.gd` 和 `sweep_wire.gd` 检查每个目标的真实命中记录、连线顺序和重连。`sweep_showcase.gd` 逐一施放六种技能，检查每个受击者入镜、战斗计时暂停和镜头平稳返回。`duel_finish.gd` 和 `victory.gd` 检查决胜回放和超时获胜镜头。`bomb_showcase.gd` 回放地面踢球、高低抛、空中拦截和自伤。
- `click_motion.gd` 比较鼠标左右键与键盘操作。`camera_motion.gd` 和 `corner_camera.gd` 在 30、60、144 Hz 下检查出拳、冲刺、原地转向、坡面和遮挡。
- `bomb_interaction.gd`、`bomb_view.gd` 和 `lightning.gd` 检查炸弹引信、运动、脚尖接触和并行控制计时。`motion_showcase.gd` 用 `--fixed-fps 60` 回放追踪、直拳、炸弹、闪电和斩杀。
- `simulation.gd` 覆盖不同人数、索敌与命中范围、斜向出拳、六种技能、百分比击飞、出界计分和电脑对局。
- `camera_motion.gd` 和 `corner_camera.gd` 检查冲刺衔接、转向、贴墙时的视线与遮挡恢复。`glove_surface.gd` 检查拳套和目标表面之间的距离。
- `terrain_impact.gd` 检查高速穿坡、桥面和桥底、撞墙眩晕与正常出界。`skill_cones.gd` 检查技能范围和单手动作，`charge_showcase.gd` 用按键回放六名英雄的蓄力施法与松手出拳。
- `local_preview.gd` 检查首次取名、人数、选角和对战界面。`spatial_fx.gd` 检查三维预警、斜拳触点、金星、毒雾和击飞烟迹。
- `elements.gd` 检查推冰、举投、空战、下砸和回场。`announcer.gd` 通过同一局中的 5 次真实出界，检查首分、赛点、胜利、结算和重开。
- `room_test.gd` 检查双端状态同步和战斗事件，`lan_scene.gd` 用两个游戏进程验证开房、加入、战斗与退出。房间号联机测试见 [服务器版的本机复测说明](server/README.md#本机复测)。
- 要看实机画面，可在 `local_preview.gd`、`spatial_fx.gd` 或 `announcer.gd` 的命令中去掉 `--headless`，在末尾追加 `-- "$env:TEMP/EmojiRumbleFrames"` 保存 PNG。

其他测试也在 `tests/` 中。`controls.gd` 和 `sensitivity.gd` 验证按键和灵敏度，`strike_matrix.gd` 和 `effects.gd` 检查出拳轨迹与特效。`punch_view.gd`、`skill_view.gd` 和 `showcase.gd` 用 `--fixed-fps 60` 回放战斗。`flow_view.gd` 支持 60、144 和 240 Hz。`performance.gd` 用于观察运行表现。

### 重新导出

在同一 PowerShell 会话中运行以下命令。Windows 和 Web 预设使用 `../GodotTools/templates/` 内的自定义模板。换电脑时请修改模板路径，或安装匹配版本的标准模板并清空自定义路径。

```powershell
& $engine --headless --path . --export-release 'Windows Desktop'
New-Item -ItemType Directory -Force '发行版/web' | Out-Null
& $engine --headless --path . --export-release 'Web'
node web/package.mjs
```

默认导出会写入 `发行版/疯狂 emoji 乱斗.exe`、`发行版/web/` 和 `发行版/疯狂 emoji 乱斗.html`。保留已有文件时，请先备份这些输出。网页使用单线程 Web 模板，中文界面使用 Noto Sans SC Bold 字形子集，许可见 `fonts/License.txt`。新增界面文字时请同步更新字形。
