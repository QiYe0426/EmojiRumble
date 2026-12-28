# 疯狂 emoji 乱斗 · 房间服务

公网客户端通过 `online.gd` 的 `ENDPOINT` 建立 WSS 长连接。Nginx 使用现有 443 端口和证书，只把 `/emoji-rumble/room` 转发到本机 `127.0.0.1:28427/room`。无需对公网开放 28427。服务端文件不会打包进游戏。

网页地址为 https://62.234.188.16/emoji-rumble/ 。静态游戏文件来自 `发行版/web`，部署在 `/var/www/emoji-rumble`，提供原始文件及同名的 `.gz` 文件。更新时务必同时替换两份，防止浏览器获取不一致的版本。更新前请备份自己的站点配置，便于需要时回滚。

房间号为服务器随机分配的 6 位数字。服务端只在内存中保存连接、房间关系和限流计数。知道房间号的人可在有空位时加入，无账号和其他身份校验。请通过私聊分享。房主负责战斗判定，每秒最多发送约 30 个常规状态包，服务端转发给其余玩家。房主退出或服务重启会结束该房间，访客可用有效号码重新加入。该服务适合好友局。

## 部署示例

以下示例使用 Ubuntu、Nginx 与 systemd。用服务器的管理终端执行以下命令可检查状态、开机启动、本机健康检查和最近的日志。

```sh
systemctl is-active emoji-rumble.service nginx
systemctl is-enabled emoji-rumble.service
curl -fsS http://127.0.0.1:28427/health
sudo journalctl -u emoji-rumble.service -n 30 --no-pager
sudo nginx -t
```

- 程序位于 `/opt/emoji-rumble/`，使用独立的 `bin/node` 和锁定版本的 `ws`，由 systemd 分配非特权用户运行。运行时与依赖需随系统维护更新。
- 单元文件在 `/etc/systemd/system/emoji-rumble.service`。修改单元后执行 `sudo systemctl daemon-reload`。在没有对局时可用 `sudo systemctl restart emoji-rumble.service` 重新启动服务。
- Nginx 配置片段在 `/etc/nginx/snippets/emoji-rumble.conf`，由现有 HTTPS 站点引用。仅在反向代理强制覆盖 `X-Real-IP` 且后端只监听回环地址时启用 `TRUST_PROXY=1`。
- 如需下线，仅移除站点中的 `include /etc/nginx/snippets/emoji-rumble.conf;` 一行，执行 `sudo nginx -t && sudo systemctl reload nginx`，然后执行 `sudo systemctl disable --now emoji-rumble.service`。其他站点和证书可保持原样。
- 更换公网地址需要同步修改 `online.gd` 并重新导出游戏。部署时请为自己的站点配置证书续签与 Nginx 重载。

## 本机复测

用 Node.js 24 和 Godot 4.5.1 验证。先在 `server` 目录执行以下命令。中继默认只在本机回环地址运行。

```powershell
npm ci --omit=dev
npm test
npm start
```

再在工程根目录打开另一个 PowerShell 窗口运行以下命令。客户端只有在编辑器版本下才接受本地测试地址。

```powershell
$engine = '..\GodotTools\Godot_v4.5.1-stable_win64_console.exe'
$env:EMOJI_RELAY_URL = 'ws://127.0.0.1:28427/room'
& $engine --headless --path . --script res://tests/online_scene.gd
& $engine --headless --path . --script res://tests/online_rooms.gd
Remove-Item Env:EMOJI_RELAY_URL
```

`online_scene.gd` 运行两个真实的游戏进程，检查开局、访客技能、双方伤害与冰冻、离场和电脑接管。`online_rooms.gd` 使用七条独立连接检查满员、同角色冲突、数据校验、中途加入、重开、房主退出和过期房间号。清除本机测试环境变量后，追加 `-- --public-test` 可显式测试线上服务。
