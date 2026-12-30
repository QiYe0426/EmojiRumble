# 疯狂 emoji 乱斗 · 服务器版（协议 14）

`authority.gd` 用一个无界面的 Godot 4.5.1 进程运行多场好友对局。每个房间独立计算移动、技能命中、道具、电脑玩家和胜负。服务器每秒模拟 60 次，每秒约 30 次发送对局状态。全员特写期间暂停对局并同步回放进度，结算后以较低频率同步最终状态。

## 房间规则

- 所有玩家，包括创建者，都用 `online.gd` 建立 WebSocket 连接，发送选角、昵称、方向和操作。服务器按连接分配身份。客户端会预估自己行走时的位置，伤害和分数由服务器决定。
- 每房 2 到 6 个席位，空位由电脑补齐。6 位房间号只用于加入房间，没有账号验证，请私下分享。中途加入可以接替电脑。
- 只有当前房主能请求开始或再来一局。服务器核对当前局编号，拒绝局中重开和重复请求。房主离开后，其余玩家继续比赛，最早加入且仍在房内的人接任房主。
- 服务器在内存中保存对局。最后一人离开会关闭房间，重启服务会中断所有房间。对局期间超过 0.5 秒未收到玩家操作，角色会停止持续输入。全员特写期间保留输入。对局中 30 秒、选人和结算界面 10 分钟没有客户端消息时，服务器会关闭该连接。
- 协议 14 在状态快照中同步小恶魔的隐身剩余时间和接近 ±90° 的攻击俯仰角。客户端和服务端需要一起更新，已发布的 v1.6.0 下载包采用协议 12。局域网仍使用玩家主持的 ENet 连接。

## 本机复测

在项目根目录运行以下 PowerShell 命令。第一个终端运行服务器，使用 Godot 4.5.1 编辑器可执行文件。无需先打开工程，也无需启动 Node 中继。

```powershell
$engine = '..\GodotTools\Godot_v4.5.1-stable_win64_console.exe'
$env:EMOJI_PORT = '28428'
$env:EMOJI_MAX_ROOMS = '4'
& $engine --headless --audio-driver Dummy --path . --script res://server/authority.gd
```

第二个终端检查本机健康状态，确认 `version` 为 `14` 后运行测试。需要两个空闲房间。如果改用其他本机端口，同时修改 WebSocket 地址和健康检查端口。只有编辑器版本接受 `EMOJI_RELAY_URL` 指向本机回环地址。

```powershell
$engine = '..\GodotTools\Godot_v4.5.1-stable_win64_console.exe'
$env:EMOJI_RELAY_URL = 'ws://127.0.0.1:28428/arena'
Invoke-RestMethod 'http://127.0.0.1:28429/health'
& $engine --headless --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/stealth.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/relay_timing.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/guest_motion.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/online_scene.gd
& $engine --headless --audio-driver Dummy --path . --script res://tests/online_rooms.gd
Remove-Item Env:EMOJI_RELAY_URL
```

- `stealth.gd` 检查隐身与近垂直瞄准的协议同步。`relay_timing.gd` 检查输入发送时机和连续快照处理顺序。`guest_motion.gd` 检查不同延迟下的本地移动表现。
- `online_scene.gd` 启动两个游戏进程，验证开局、技能、伤害、冰冻和离场。
- `online_rooms.gd` 同时检查六人房和双人房，覆盖权限、拒绝超员、对局隔离、中途加入、全员特写、电脑接管、房主移交和房间回收。在这条命令末尾加 `-- --full-round` 可等一局自然结束，验证新房主发起再来一局。

## 配置与维护

| 配置 | 默认值 | 用途 |
| --- | --- | --- |
| `EMOJI_PORT` | 28428 | 只在本机回环地址监听 WebSocket，路径为 `/arena`。相邻的下一个端口提供 HTTP `GET /health`。 |
| `EMOJI_MAX_ROOMS` | 4 | 同时保留的房间数，包含等待开局和结算中的房间。达到上限后拒绝新建房间，仍可加入有空位的已有房间。 |

1. 服务端需要 Godot 4.5.1、`project.godot`、项目根目录的 `*.gd` 和 `server/authority.gd`。参照 [systemd 单元](emoji-arena.service) 配置运行目录和无界面启动命令。
2. 将 [限流配置](emoji-limits.conf) 放在 Nginx 的 `http` 上下文，在 HTTPS 站点内引入[路由配置](emoji-rumble.conf)。公网只提供 HTTPS 和 WSS。精确路径 `/emoji-rumble/arena` 转发到本机 WebSocket，旧路径 `/emoji-rumble/room` 也转到该服务，让旧客户端收到版本提示。健康检查只供本机使用。
3. 自建服务需将 `online.gd` 的 `ENDPOINT` 设为自己的 WSS 地址，再按[导出说明](../README.md#重新导出)构建客户端。静态文件来自 `发行版/web`。先放好带内容哈希的资源和对应压缩文件，再切换入口页及其压缩文件。保留上一套客户端、程序和代理配置，方便一起恢复。
4. 更新前检查健康状态，尽量在 `rooms` 为 0 时重启。更新后核对协议版本、房间上限和日志，验证创建、加入和开局。更换协议时需同步更新客户端和服务端。

健康检查中的 `version` 表示联机协议，`rooms` 和 `players` 分别统计房间和已入座玩家，`connections` 还包括正在握手的连接。`ticks` 应随时间增长。`peak_tick_us` 是进程启动以来单次处理耗时的最大值，单位为微秒。`over_budget` 累计超过约 16.67 毫秒的次数。`skipped_states` 累计因发送队列积压跳过的普通状态包。排查卡顿时可比较两次采样间的增量，再结合客户端网络和帧率判断。
