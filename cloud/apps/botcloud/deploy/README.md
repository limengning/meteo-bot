# bot-cloud 部署手册

服务：官网 + 统一账号 + 产物共享 + 开放平台门户（代理 Nacos AI Registry）。
原单机部署说明见 [README.md](../README.md)（更新部署 / 运维 / 契约回归各节仍适用）。

## 1. 部署 Nacos（首次）

```bash
# 服务器上
mkdir -p /opt/nacos && cd /opt/nacos
# 上传 deploy/nacos/{docker-compose.yml,.env.example}
cp .env.example .env
openssl rand -base64 48   # → NACOS_AUTH_TOKEN
openssl rand -base64 24   # → NACOS_AUTH_IDENTITY_VALUE
docker compose up -d
docker logs -f nacos      # 等待 "Nacos started successfully"
```

初始化管理员（首次打开控制台会要求）：

```bash
ssh -L 8080:127.0.0.1:8080 <server>   # 本地浏览器打开 http://localhost:8080
# 按提示初始化 nacos 用户密码（与 /opt/bot-cloud/config.json 中 nacosPassword 保持一致）
```

三个端口只绑 127.0.0.1，严禁经 nginx 暴露公网。

Nacos 进程启动不代表连接器已可发布。Nacos 3.3 会自动校验并迁移 MCP 目录，
新实例可能需要等下一轮（默认约 5 分钟）。可用管理凭据只读查询
`GET /v3/console/ai/mcp/version?namespaceId=public&mcpName=imeteo-readiness-check&version=1.0.0`（控制台端口）。
返回资源不存在（404）说明生命周期接口已就绪；返回包含 `LIFECYCLE_MANAGED cutover` 的 409 表示仍在初始化。

## 2. bot-cloud 接入 Nacos

`/opt/bot-cloud/config.json` 增加：

```json
"nacosServerUrl": "http://127.0.0.1:8848",
"nacosConsoleUrl": "http://127.0.0.1:8080",
"nacosUsername": "nacos",
"nacosPassword": "<第 1 步初始化的密码>",
"nacosNamespace": "public",
"marketMaxPackageBytes": 20971520
```

可选：`"marketDir"`（包存储目录，默认 data/market）。
改完 `systemctl restart bot-cloud`。

## 3. 代码更新

上传本目录全量代码到 `/opt/bot-cloud`（排除 `config.json`、`data/`、`.venv/`、`__pycache__/`），
同时更新 nginx 静态站点目录中的 `web/index.html` 和 `web/assets/`。先发布 `site.css` 与 `platform.css`，再切换页面和后端。配置 `baseUrl` 为用户访问的 HTTPS 源；
nginx 将 `/console`、`/open`、`/v1/market/` 代理给 FastAPI。使用默认 20 MiB 技能上限时，
为 `/console/publish` 和 `/v1/market/publish/skills` 设置 `client_max_body_size 22m` 和 `proxy_read_timeout 200s`，
为 `/console/publish-connector` 和 `/v1/market/publish/connectors` 设置 `proxy_read_timeout 120s`。
发布会等待 Nacos 工作流完成；保留单个 FastAPI worker，让官网与桌面共享同名发布互斥和账号限流。
手机端还需要把 `/v1/desktop/auth/`、`/v1/computers`（含子路径）、`/v1/mobile/` 和 `/v1/server-sign-in/` 代理给 FastAPI。
自定义部署也要转发 `/.well-known/jwks.json`，供主机校验手机通行证。安装包放在 HTTPS 站点的 `/downloads/` 下，由 nginx 提供静态下载。
requirements 有新增（如 PyJWT[crypto]）时先升级 venv 再重启：

```bash
/opt/bot-cloud/.venv/bin/pip install -r /opt/bot-cloud/requirements.txt
systemctl restart bot-cloud
```

## 4. 验收

```bash
# 指向独立验收环境；此脚本会注册和发布数据。
python scripts/contract_test.py http://127.0.0.1:8710
```

契约测试还会创建 `contract-test-*` 技能和 `contract-connector-*` 连接器，不要对生产直接运行。
市场客户端需要服务端提供 `/v1/market/connectors/{name}`、绑定版本的技能下载响应头，以及以下桌面 Bearer 发布接口。
应先更新 bot-cloud，再发布工作台更新。

- `POST /v1/market/publish/skills`：`multipart/form-data`，字段 `file`（ZIP）、`version`、`commitMsg`（可选）。
- `POST /v1/market/publish/connectors`：`application/x-www-form-urlencoded`，字段 `name`、`version`、`url`、`description`（可选）。
- 两者成功返回 `201` 和 `{"release":{"type":"skill 或 connector","name":"资源名","version":"实际上架版本"}}`；失败返回 `{"error":"错误码"}`。
  收到 `publish_unconfirmed` 或请求超时时，应先在个人中心确认结果，不要自动重试。

## 5. 桌面端接入

- 未受管打包版默认使用官网账号服务。旧版 Orca 账号不会作为 imeteo 账号使用，升级后可用官网账号重新登录。
  受管打包版继续使用原有组织账号端点。
- 开发环境和自定义部署：
  - `ORCA_CLOUD_API_URL=https://bot.6980.site`、`ORCA_CLOUD_CLIENT_ID=orca-desktop`（统一账号；自定义地址切换前先退出旧账号）
  - `ORCA_ARTIFACTS_API_URL=https://bot.6980.site`（市场默认跟随此地址）
  - `ORCA_MARKET_API_URL=https://bot.6980.site`（可选显式覆盖）
  - `ORCA_ARTIFACTS_EXTRA_ALLOWED_HOSTS=bot.6980.site`（产物/技能下载白名单）
  - `ORCA_RELAY_URL=https://relay.6980.site`（手机中继走自建，见第 6 节）
- 官网、工作台和手机端共用一个 imeteo 账号。登录后进入「个人中心」，即可发布包含 `SKILL.md` 的 ZIP 或 HTTPS Streamable HTTP MCP 服务。
- 工作台入口：侧栏「技能 → 技能市场」，或「设置 → 技能与连接器 → 连接器 → 添加连接器 → 连接器市场」。
  深链 `orca://market/install/<技能名>` 打开技能市场并搜索该名称，不会自动安装。
- 两个市场均可在桌面直接发布。使用当前桌面登录的官网账号，而不是所选执行主机的账号；账号和市场 API 必须同源。
  桌面技能 ZIP 限 20 MiB。发布后与官网共享目录和资源归属；配对网页不借用宿主账号发布。
- 浏览目录无需登录，添加或安装需要在工作台确认。配对网页和远程桌面操作在所选主机执行，
  该主机须运行支持市场的新版本，并能访问市场以及连接器的 MCP 服务。
  第三方连接器的授权独立于官网账号；需要自定义鉴权请求头的服务可通过「自定义服务器」配置。

Windows 官网包使用 `IMETEO_WINDOWS_WEBSITE_RELEASE=1` 和 `electron-builder --win nsis --x64 --publish never` 打包。
该渠道通过官网下载页手动更新。发布时先校验安装包和 SHA-256，再备份并替换 `/downloads/orca-windows-setup.exe` 和首页的 Windows 版本号。

## 6. 手机中继（relay）私有部署

手机与电脑的云端中转走独立子域 `relay.6980.site`，relayed 流量端到端加密，服务器只做密文转发。

### botcloud 侧（签发 relay token）

```bash
# 生成 ES256 签名密钥（P-256，泄密可重签，JWKS 会随之更新）
openssl ecparam -name prime256v1 -genkey -noout -out /opt/bot-cloud/relay-signing-key.pem
chmod 600 /opt/bot-cloud/relay-signing-key.pem
```

`/opt/bot-cloud/config.json` 增加：

```json
"relaySigningKeyPath": "/opt/bot-cloud/relay-signing-key.pem",
"relayIssuer": "https://bot.6980.site",
"relayTokenTtlSeconds": 300
```

`systemctl restart bot-cloud` 后：`GET /v1/desktop/auth/jwks.json` 返回公钥，
`POST /v1/desktop/auth/capabilities` 的 flags 出现 `"relay.use": true` 和 `"mobile.signInWithPass": true`。
`relayIssuer` 必须与 Relay 的 `ORCA_RELAY_AUTH_ISSUER` 一致；手机通行证的签发方使用 `baseUrl`。

### relay 服务器（独立容器）

```bash
# 本机构建并推送（构建上下文必须是 cloud/）：
#   cd cloud && docker build -f apps/relay/Dockerfile -t orca-relay:private .
#   docker save orca-relay:private | ssh <server> docker load
mkdir -p /opt/orca-relay/data && chown 1000:1000 /opt/orca-relay/data

cat > /opt/orca-relay/relay.env <<'EOF'
ORCA_RELAY_PUBLIC_URL=https://relay.6980.site
ORCA_RELAY_CELL_URL=https://relay.6980.site
ORCA_RELAY_AUTH_ISSUER=https://bot.6980.site
ORCA_RELAY_JWKS_URL=https://bot.6980.site/v1/desktop/auth/jwks.json
ORCA_RELAY_ASSIGNMENT_SIGNING_KEY=<openssl rand -base64 48，>=32字符>
ORCA_RELAY_PUBLIC_ASSIGNMENTS_ENABLED=true
ORCA_RELAY_ADMIN_AUDIENCE=https://admin.bot.6980.site
ORCA_RELAY_DEPLOY_SERVICE_ACCOUNT=deploy@bot.6980.site
ORCA_RELAY_DATA_DIR=/data/relay
EOF
chmod 600 /opt/orca-relay/relay.env

docker run -d --name orca-relay --restart unless-stopped \
  -p 127.0.0.1:8730:8080 --env-file /opt/orca-relay/relay.env \
  -v /opt/orca-relay/data:/data orca-relay:private
```

无 DATABASE_URL 时 relay 用 SQLite（数据在 `/opt/orca-relay/data`，随容器卷持久化）。
`ORCA_RELAY_ADMIN_AUDIENCE` / `ORCA_RELAY_DEPLOY_SERVICE_ACCOUNT` 仅 admin 路由使用，私有部署占位即可。

### nginx（/etc/nginx/conf.d/relay.conf）

先签证书再写 443 配置（证书未生成前不得在配置中引用，否则 nginx -t 失败）：
`certbot certonly --nginx -d relay.6980.site`。443 反代 `127.0.0.1:8730`，
**必须带 WebSocket 升级头**（`Upgrade`/`Connection`），`proxy_read_timeout` 拉长（长连接）。

### 验收

```bash
curl -s https://relay.6980.site/health     # {"ok":true}
curl -s https://relay.6980.site/ready      # JWKS + SQL 就绪
curl -fsS https://bot.6980.site/v1/desktop/auth/jwks.json
curl -fsS https://bot.6980.site/v1/desktop/auth/clients/orca-mobile
curl -fsS https://bot.6980.site/v1/desktop/auth/clients/orca-server
```

在新版桌面端登录官网账号，或在 `orca serve` 主机上执行 `orca auth login` 并在浏览器里授权。手机登录同一账号后即可发现主机。旧扫码配对使用的是创建时的地址；要切换到自建中继，可以用账号列表重新连接主机，或用新版主机的二维码重新配对。

## 7. 手机更新和验收

发布签名产物后，在 `/opt/bot-cloud/config.json` 中增加 `mobileReleases`。下面是结构示例，版本和地址以实际发布为准；尚未发布的渠道不要填写：

```json
"mobileReleases": {
  "android": { "version": "1.2.3", "url": "https://bot.6980.site/downloads/imeteo-android-1.2.3.apk" },
  "androidPlay": { "version": "1.2.3", "url": "https://play.google.com/store/apps/details?id=site.imeteo.mobile" },
  "harmony": { "version": "1.2.3", "url": "https://bot.6980.site/downloads/imeteo-harmony-1.2.3.hap" },
  "ios": { "version": "1.2.3", "url": "https://apps.apple.com/app/<imeteo-app-store-id>" }
}
```

重启 `bot-cloud`。客户端用 `GET /v1/mobile/updates/{android,harmony,ios}` 检查版本，使用 `/v1/mobile/downloads/` 下的同名路由更新；Play 渠道在两类路由上都带 `?channel=play`。未配置的清单返回 `{"update":null}`，下载入口显示尚未发布。

在验收环境使用 imeteo 自有签名与商店配置，分别安装 Android、iOS 和 HarmonyOS：

1. 用同一测试账号登录电脑和各手机，确认系统浏览器能返回 `imeteo://auth`，首次打开无需扫码。
2. 在主机上创建会话。用不同手机分别打开同一会话，再切到蜂窝网络验证自建中继和断线重连。
3. 用另一账号登录，确认看不到前一个账号的主机；从主机撤销某台手机后，确认该手机断开且无法继续访问。
4. 验证更新版本和下载按钮；Play 安装包应跳到 Google Play。确认上架所需的隐私政策与账号管理要求已就绪。

账号、会话连接和更新不需要推送。要启用推送，另行接入 imeteo 自有 Firebase/APNs 和 `ORCA_PUSH_GATEWAY_URL`；不复用 Orca 的服务配置。
