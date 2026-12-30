# 疯狂 emoji 乱斗 · 海岛战场

用 Godot 4.5.1 制作的第三人称海岛乱斗，支持 2 至 6 人。**累积伤害越高，受击时就飞得越远、越高。** 把对手打出场得 1 分，先拿 5 分获胜。

## v1.7.0 · 海岛乱斗

[用浏览器直接玩](https://qiye0426.github.io/EmojiRumble/) · [下载离线网页版](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.7.0/EmojiRumble.html) · [下载 Windows 64 位版](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.7.0/EmojiRumble-Windows.zip) · [更新记录与校验值](https://github.com/QiYe0426/EmojiRumble/releases/tag/v1.7.0)

用电脑上的 Chrome 或 Edge 打开游戏即可单人乱斗。也可以下载 `EmojiRumble.html` 离线玩。Windows 版请**先完整解压**，保留同名的 `.exe` 和 `.pck` 在同一文件夹里，再双击 `疯狂 emoji 乱斗.exe`。

冰冰现在能边蓄力边在空中飘移。看准蓝色光柱，松开 R 立即冻结目标。按住 Tab 看实时排名，每局结束后可重选角色。详见[玩法与按键](发行版/怎么玩.txt)和[角色数据](角色数据.md)。

**好友联机需要版本一致。** v1.7.0 使用协议 14，支持同版本 Windows 局域网。GitHub Pages 只托管游戏网页，公网房间还需要协议 14 的[房间服务器](server/README.md)。旧版 [v1.6.0](https://github.com/QiYe0426/EmojiRumble/releases/tag/v1.6.0) 和[原公网入口](https://62.234.188.16/emoji-rumble/)使用协议 12，两个协议不能混用。

### Windows 打不开时

- 本版 EXE 尚未签名。[SmartScreen 可能提示无法识别应用](https://learn.microsoft.com/zh-cn/windows/apps/package-and-deploy/smartscreen-reputation)。保留系统防护，直接使用网页版即可。
- 若启动后没有窗口或发生闪退，请先检查是否完整解压。在 Windows 安全中心查看同一时间的[保护历史记录](https://support.microsoft.com/en-us/windows/security/windows-security/protection-history-in-the-windows-security-app)。在文件资源管理器地址栏输入 `%APPDATA%\Godot\app_userdata\疯狂 emoji 乱斗\logs`，检查 `godot.log` 的修改时间是否与本次启动一致。
- [反馈问题](https://github.com/QiYe0426/EmojiRumble/issues/new)时请注明 Windows 版本、显卡、游戏版本、启动方式，以及是否生成了新日志。可附上去除个人信息后的最后 20 行和报错截图。

[PlayDock 游戏启动器](https://github.com/QiYe0426/PlayDock) 可以从 GitHub Releases 安装和更新游戏。

[六名英雄全员命中实机演示](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.5.0/all-hit-orbit.mp4) 展示环绕镜头和不同技能的受击动作。[解冻反击特写](https://github.com/QiYe0426/EmojiRumble/releases/download/v1.5.0/thaw-counter.mp4) 用四分之一速展示冰封期间保留蓄力、解冻后释放重拳的过程。

## 开始对战

1. 第一次进入时输入昵称或点「随机」，再点「进入游戏」。昵称最多 8 个字，支持中文。点主页、选人页或房间右上角的昵称即可修改。游戏会在本机保存昵称和鼠标灵敏度。
2. 主页点「单人乱斗」或「好友联机」，再选 2 至 6 人。人数包含你、好友和电脑。选 2 人就能单挑，标有红叉的座位不会参战。
3. 在选人界面点击六边形头像，或按 A、D 左右移动，W、S 上下换行。方向键也能选人。左侧显示技能、冷却、拳距和移速。点「开始乱斗」或按回车开局。
4. 每局结束后，获胜回放和成绩页都有两个按钮。点「重选角色」回到选人页，点「继续下一局」沿用当前角色。联机时重选会留在原房间，由房主开始下一局。

### 和朋友玩

**好友房间由服务器负责战斗判定。** 创建者和好友都直接连接服务器。房主负责选择人数、开始和再来一局。

- 房主点「好友联机」，在顶部选择「游玩人数」，点「创建房间」进入选人界面。把 6 位房间号私发给朋友。朋友输入号码加入，人数上限以房主设置为准。
- 多人可以选同一英雄，重名时会追加座位编号。房主点「开始乱斗」，电脑补齐空位。中途加入的朋友接替电脑。联机时打开菜单，对局仍会继续。网页提示「点击继续战斗」时，点一下画面恢复鼠标控制。
- 有人掉线后，电脑接管该席位。房主离开时，服务器把开局和再来一局的权限交给留在房里的玩家。只要还有人在线，原房间号就能继续用。最后一人离开时房间关闭。
- Windows 版还可选择「局域网」。同一局域网的朋友输入房主的局域网 IPv4 地址加入，双方要使用相同协议版本。局域网由房主电脑主持，房主退出后房间解散。

## 得分与回场

左下角显示你的受击百分比、昵称和得分，底部中央是冲刺、角色技能和抓投。计时器两侧按座次显示头像、昵称和受击百分比，黄色「我」标记代表自己。同名玩家的昵称后会附上座位号，和 Tab 排行一致。出局时头像上会显示剩余回场秒数。右上角是小地图。

每次上场从 **0%** 开始。受击和中毒都会增加百分比，超过 100% 仍能继续战斗。落海或飞出场外边界会出局。大笑的震波还能直接击飞命中前已达 200% 的对手。得分归出局前 4 秒内最后击中对手或推动其冰块的玩家。自己失足落海且近期无人击中时，其他玩家不得分。

海岛半径 23.76 米，水平出局边界在岛缘外 8 米。海面比岛中央低 7 米。被击飞时角色缩小，身后拖出一串烟。前段处于受击硬直，不能操作。硬直结束后即使没落地也能调整方向，有剩余跳跃次数时可以跳起再冲刺回岛。出局约 1.36 秒后，角色回到岛上并获得短暂无敌。

全场播报首分、4 分赛点和获胜者。两分钟内无人拿到 5 分时，得分最高者获胜。同分时比较整局造成的总伤害。

按住 **Tab** 展开实时排行，松开收起，对局照常进行。先按得分排名，同分看累计造成的伤害，两项都相同时按座次排列。拿到 4 分后，顶部头像上会有高光从左上扫到右下，旁边会亮起一簇金星。复活期间也会保留赛点标记。

一次施放伤害或牵引技能命中本局所有对手，才会开启全员特写。冰冰点按减速不会触发特写。双人局命中另一个人就能触发，六人局要命中其余五人。小恶魔外圈成功吸附也算，毒雾按同一团雾首次伤到的不同对手计数。起手霸体能挡控制，受到伤害仍算命中。

全员命中时，镜头从玩家当前视角移向命中位置，先展示全景，再沿弧线绕过每位受击者，最后回到玩家身后。同一帧命中的角色同时受力，魔影和毒雾保留实际先后顺序。双人局特写持续 2.25 秒，每多一名对手增加 0.5 秒。特写期间对局计时、控制和炸弹引信同步暂停，回放不会重复造成伤害。

震波使上身向外倒，心动让双手和上身向施法者前倾。冰封锁住命中时的表情和四肢，搬运、投掷冰块时也会保持。解冻当帧即可操作，角色用约 0.22 秒从冰封姿势恢复到当前动作。出拳或施法可以立即接上。

决胜击飞时，镜头回到得分一击发生的现场。双方从命中时的位置同框，随后重现对手的击飞轨迹，再给获胜者特写。超时获胜时展示赢家。

六人的快拳索敌距离、蓄力拳距、攻速、跑速和技能效果见[角色数据](角色数据.md)。也可打开[离线对比表](发行版/角色数据.html)，按拳距、伤害、攻速或移速排序。

## 操作

主页点「选项」→「键位设置」，对局里也可按 Esc 打开「键位设置」。每位玩家可以在自己的设备上改 18 个战斗动作，每个动作最多 3 个键位。点击已有键位可替换，点「+」添加备用键，按退格键清除。遇到冲突时可以确认交换。以下是默认操作。

| 按键 | 动作 |
| --- | --- |
| WASD、空格 | 移动、跳跃。空中可再跳一次。 |
| 鼠标、滚轮、Q | 转动视角、拉近拉远、快速转向附近对手。方向键也能调整视角。挡住角色的墙、桥台和木箱会暂时淡化，移开后恢复。 |
| 左键或 J | 轻点出快拳，继续按住给下一拳蓄力，约 0.52 秒蓄满，松开出拳。 |
| 右键、K 或 Shift | 冲刺。可保留蓄力，冲刺中或刚结束时松开左键打出蓄力冲拳。 |
| G 或鼠标侧键 1 | 近身抓投，也能举起和投出冰块。 |
| Ctrl、V 或鼠标侧键 2 | 空中下砸。离地至少 0.38 米时可用，4 米时威力最大。 |
| R 或 L | 按住预览，松手施放，也可以点按。小恶魔首次按下立即隐身，二段可预览。冰冰按住蓄力，松手沿淡蓝色光柱释放。 |
| E | 瞄准后投出手中的炸弹。所有道具都靠触碰拾取。 |
| Tab | 按住查看实时排行，松开收起。 |
| Esc、M、F11 | 打开菜单、切换音效、切换全屏。菜单中可以调灵敏度或查看「玩法与按键」。 |
| F3 | 开关调试模式。默认隐藏拳击和重锤的索敌、命中范围及距离读数。准星、技能预警和炸弹轨迹不受此开关影响。 |

## 道具与炸弹

走到道具 **1.95 米**内、高差不超过 1.3 米且中间没有障碍时自动拾取。多人同时靠近时，距离最近且能使用该道具的玩家优先。手里有炸弹时仍能捡红心、重锤或闪电。

**红心**立即减去 45 个百分点，最低降至 0%。已经是 0% 时红心留在原地。**重锤**扩大索敌范围并提高伤害，立即装备 8 秒，剩余 2 秒以内可再捡一把刷新。

**闪电**拾取即充能，下一次有效命中时，对手立即麻痹 0.5 秒。空挥、冰冰点按减速或打中无敌、霸体目标时会保留充能。同一招命中多人时，所有有效目标都会麻痹。毒雾只在首次释放时触发，小恶魔只在冲刺内圈造成伤害时触发。炸弹和投出的冰块不会消耗闪电。

硬直、麻痹和眩晕从各自触发时同时倒计时，最晚结束的效果决定何时恢复操作。再次受控不会缩短之前的长硬直。

**炸弹拾取后立即开始 5 秒倒计时。** 它通常在头顶闪红并轻微缩放，头顶空间不足时挂在背后。越接近爆炸，闪得越快。

按 E 投出。压低视角低抛，落地后向前滚动减速。抬高视角高抛，落点达到 7 米时，落地后原地弹两下。右下角显示抛法和剩余秒数。

瞄准炸弹按左键或 J，在地面可以把炸弹踢飞，在空中可以用拳打回。两种方式都会让炸弹向上弹起，落地后弹跳、滚动。最后击中炸弹的人获得归属。投掷和击回都不会重置倒计时。

炸弹在手里、空中或地面都能爆炸。爆炸半径 3.8 米，命中增加 **55 个百分点**，基础击退力度为 **22**。投弹者也会受伤，记得提前拉开距离。

## 平 A 与下砸

**用鼠标瞄准，WASD 控制走位。** 普攻和有方向的技能沿屏幕中心准星瞄准，冰冰蓄力时以淡蓝色光柱为准。向上、向下都能转到接近 90°，可以瞄准头顶或脚下的对手。大笑的震波和晕乎乎的毒雾以自身为中心。

快拳和普通重锤会根据准星附近对手的远近调整伸出距离，前摇时仍可转动准星。对手向侧面躲开时，拳头不会拐弯追过去。**拳头伸到位时，只有落点附近球形区域内的对手会受伤。** 同一拳可打中挤在一起的几个人。箱子、山脊和堡垒会挡住拳头。

战斗每秒计算 60 帧。以下前摇从起手算到首次判定，蓄力等待和命中停顿另计。

| 出招 | 前摇 | 相对准星的高差上限 | 命中球半径 |
| --- | --- | --- | --- |
| 快拳 | 9 帧 | 2.45 米 | 1.45 米 |
| 满蓄重拳 | 16 帧 | 直击 | 1.70 米 |
| 冲拳 / 满蓄冲拳 | 8 / 12 帧 | 直击 | 1.70 米 |
| 普通重锤攻击 | 16 帧 | 3.20 米 | 2.05 米 |

快拳索敌距离按三维直线计算，见「六名英雄」。前 4 帧最多跟进 1.05 米，第 5 帧停步伸拳，第 9 帧判定命中。普通重锤最多跟进 0.95 米，索敌距离为 7.5 米、开角 168°。贴身时停止跟进，往后拉可以收住脚步。

蓄力拳和冲拳在松手时锁定准星方向，不追踪目标。地面蓄力拳最多迈出 0.78 米。即使没有目标也会迈步，临近悬崖或高台边缘会停步。调试模式下的双线提示出拳方向，侧移可以躲开。蓄力达到 54% 或冲刺接拳时，拳距增加 0.56 米。冲拳不会叠加迈步。

受击不会打断已经开始的拳头蓄力。被击退、冻结、牵引或麻痹时仍可按住继续蓄力。这时松开会保存当时的力度，恢复操作后自动打出一拳。出局、抓投或下砸会取消蓄力。

按住 J 或左键蓄力时也能用空着的手施法。点按 R 直接出招，或按住 R 预览后松手。继续按住，拳头会在施法时继续蓄力。已经蓄好的拳如果在施法中松开，会保留松开时的力度，技能收招后自动打出一次。

普通快拳命中时，出拳者停顿 3 帧，受击者停顿 2 帧。重击、冲拳、第三段终结拳和下砸命中时，双方分别停顿 5 帧、3 帧。受击后不超过 90% 时，普通快拳造成的硬直最多 **6 帧（0.1 秒）**，可以更早冲刺或跳跃脱离连击。超过 90% 后，硬直随百分比逐渐延长。青白闪烁表示短暂无敌。

下砸先悬停约 0.23 秒，落地震开半径 3.85 米内的近地对手。起手可被打断，落地后约 0.34 秒内头顶冒金星，此时可以反击。

## 六名英雄

**按住 R 预览，松开 R 施放。** 按住时可以调整瞄准。视野内此刻能命中的对手会泛起蓝光，只有你能看到这个提示。完全被挡住或隐身的对手不会发光。前摇期间，对手仍可能躲开。

魔影裂隙、火箭重拳和心动牵引在松手起招时锁定方向。点按也能正常施放，预览不计入前摇。青色标出自己的范围，红色提示迫近的威胁。金色描边表示起手霸体，受击仍会累积伤害，金边消失前可抵抗击退、抓投、冰冻和牵引。

| 英雄 | 快拳距离与开角 | 技能与前摇 | 技能范围和效果 |
| --- | --- | --- | --- |
| 大笑 | 6.225 米 · 112° | 弹力震波 · 16 帧 | 向四周释放半径 4.5 米的球形震波。命中前已达 200% 的对手会被斩杀，免疫或技能起手霸体可抵挡斩杀。 |
| 小恶魔 | 5.91 米 · 122° | 魔影裂隙 · 二段前摇 6 帧 | 首按立即隐身 6 秒，二段按住预览，松手沿准星穿墙冲刺。锥体全长 5.6 米，末端内圈半径 1.50 米，吸附并造成 23 点伤害。外圈半径 3.45 米，只吸附。 |
| 暴脾气 | 6.735 米 · 104° | 火箭重拳 · 17 帧 | 技能就绪时，受击停顿或受控中点按 R 可立即解控并带霸体反击。预览时被击中，松开 R 也能反击。击飞前方 6.6 米、开角 96° 内的对手，造成 35 点伤害。空中起手命中地面目标立即眩晕 0.70 秒。被击飞后首次撞墙也会触发或刷新眩晕。 |
| 冰冰 | 7.155 米 · 94° | 冰霜锥 · 松手释放 | 点按使前方 13 米、180° 扇形内的对手减速 50%，持续 1 秒，无伤害。长按释放 50 米圆台形光柱，命中增加 16 个百分点并冻结 0.5～4 秒。 |
| 晕乎乎 | 6.465 米 · 146° | 毒雾 · 10 帧 | 地面释放形成半球，空中释放形成完整球体，半径 3.65 米。持续 3.2 秒，每 0.4 秒使敌人增加 7 个百分点。 |
| 心动 | 6.06 米 · 132° | 心动牵引 · 13 帧 | 拉近前方 5.8 米、开角 88° 的球形扇区内的对手。每命中一人，自身降低 9 个百分点。 |

**小恶魔隐身时**，你看到的角色会变淡，压低镜头时更淡。技能栏显示隐身倒计时。对手看不到你的本体、头顶标记和小地图位置，但始终能看到一只紫色幽灵。它先停在隐身起点，随后沿你的路线连续移动，比你慢 0.45 秒。幽灵由一团紫色粒子和两只尖耳组成，没有手脚和五官，移动时身后的粒子拖尾逐渐消散。

隐身时仍可被打中。伤到对手、隐身超时或启动二段时，立即现身并开始 3.8 秒冷却。

隐身期间再次按住 R 预览冲刺范围。松手锁定方向，经过 6 帧前摇，用 12 帧冲刺 5.6 米。可以向上、向下冲，也能穿过墙和木箱。落点在障碍物内时会升到顶部，向下冲会受地面阻挡。**岛边不会自动停下**，朝外冲可能出岛，也可以反向冲回。

**冰冰蓄力时看淡蓝色光柱。** 按住 R 蓄力时，镜头从右肩后方推近，冰冰和冰晶占据画面左侧，准星移到右上方。镜头灵敏度降至平时的 38%，转向时有轻微缓动。光柱每秒最多转动 56°，快速转身后会稍晚跟上准星。

半透明的淡蓝色圆台显示实际命中范围，边缘稍亮。地面会映出冰冰的脸，视野内此刻能命中的对手会泛起蓝光。瞄准移动中的对手时，可以先把准星移到对手前方，等光柱覆盖目标再松手。松开 R 时沿光柱方向立即判定，没有额外转向或飞行时间。

蓄力光柱呈圆台形，射程 50 米，略长于海岛直径 47.52 米。半径从近端 1 米线性增至远端 2.6 米，直径从 2 米增至 5.2 米，总开角约 3.67°。如果建筑只挡住部分光柱，从墙边或墙顶通过的光束仍能命中后方对手。

按住 R 蓄到 22 帧（约 0.37 秒）松手可冻结 0.5 秒，蓄到 192 帧（3.2 秒）可冻结 4 秒，中间按蓄力时长线性增加。前 22 帧有霸体，之后可能被打断。空中蓄力保留起跳惯性，越过最高点后缓降。蓄力越久，下落越慢，从每秒 0.8 米降到 0.15 米。用 WASD 飘移，最高每秒 4.5 米。满蓄时冰晶向外扩散，松手瞬间发射并轻微后坐。松手后开始计算 5.6 秒冷却。

冻住对手后，走近就能推冰。正对 3 米内的冰块按 G 举起，沿蓝点轨迹瞄准另一名对手，再按 G 投出。砸中会让对手增加 24 个百分点。撞地、撞墙或受到直接攻击时冰块会碎，毒雾会继续累积伤害。

## 竞技场

所有玩家从岛中央附近出发。中场有三件道具，另三件在桥面、堡顶、高台和外侧路线刷新。小地图随镜头旋转，蓝圈是弹跳垫。踩到距风柱中心 1.65 米以内的地面就会弹起。

西堡可守窄口，也能从背坡或弹跳垫进攻。东桥上方连通两端高坡，桥下能横穿。北侧双翼花墙保护高台，墙中间留出 2.6 米宽的错位通道。南侧木箱一层高 2.60 米，两层高 5.20 米。第一跳约 3.82 米，接近最高点再跳可到约 6.82 米。

## 历史版本与演示

以下链接保留供下载与回看。历史版本使用旧的联机协议，无法加入服务器版房间。

- **v1.5.0**　[下载与更新记录](https://github.com/QiYe0426/EmojiRumble/releases/tag/v1.5.0) · 协议 11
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
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/aim_and_skills.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/sightline.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/stealth.gd
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/rounds.gd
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
- `sightline.gd` 检查准星和攻击方向，`stealth.gd` 检查隐身、二段技能和垂直瞄准。`terrain_impact.gd` 检查穿墙冲刺、空对地和撞墙眩晕、坡面、桥梁与出界。
- `skill_cones.gd` 检查技能范围和单手动作，`charge_showcase.gd` 用按键回放六名英雄的蓄力施法与松手出拳。
- `local_preview.gd` 检查首次取名、人数、选角和对战界面。`spatial_fx.gd` 检查三维预警、斜拳触点、金星、毒雾和击飞烟迹。
- `live_ranking.gd` 检查按住 Tab 时的实时得分排序、多人赛点、复活倒计时、暂停和重开。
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

默认导出会写入 `发行版/疯狂 emoji 乱斗.exe`、同名的 `.pck`、`发行版/web/` 和 `发行版/疯狂 emoji 乱斗.html`。Windows 发行包必须同时包含 EXE、同名 PCK 和许可文件。保留已有文件时，请先备份这些输出。网页使用单线程 Web 模板，中文界面使用 Noto Sans SC Bold 字形子集，许可见 `fonts/License.txt`。新增界面文字时请同步更新字形。
