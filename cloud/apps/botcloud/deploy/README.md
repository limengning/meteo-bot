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

上传本目录全量代码到 `/opt/bot-cloud`（排除 `config.json`、`data/`、`.venv/`、`__pycache__/`）。
requirements 有新增（如 PyJWT[crypto]）时先升级 venv 再重启：

```bash
/opt/bot-cloud/.venv/bin/pip install -r /opt/bot-cloud/requirements.txt
systemctl restart bot-cloud
```

## 4. 验收

```bash
# 在任意机器（能访问 https://bot.6980.site）：
.venv/Scripts/python scripts/contract_test.py https://bot.6980.site
# 或 Linux：python3 scripts/contract_test.py https://bot.6980.site
```

51 项检查全部 PASS 即验收通过。注意：契约测试会在市场发布
`contract-test-*` 技能与 `contract-connector-*` 连接器测试数据，
生产验收后请到官网控制台（或 Nacos 控制台 AI Registry）删除。

## 5. 桌面端接入

- 打包/开发环境变量（未受管构建生效）：
  - `ORCA_ARTIFACTS_API_URL=https://bot.6980.site`（市场默认跟随此地址）
  - `ORCA_MARKET_API_URL=https://bot.6980.site`（可选显式覆盖）
  - `ORCA_ARTIFACTS_EXTRA_ALLOWED_HOSTS=bot.6980.site`（产物/技能下载白名单）
  - `ORCA_RELAY_URL=https://relay.6980.site`（手机中继走自建，见第 6 节）
- 技能市场入口：设置 → 技能 → 右上菜单「技能市场」；
  深链 `orca://market/install/<技能名>` 直达该技能的安装弹窗。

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
`/v1/desktop/auth/capabilities` 的 flags 出现 `"relay.use": true`（桌面端据此启用中继）。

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
.venv/Scripts/python scripts/contract_test.py https://bot.6980.site   # relay 段全 PASS
```

桌面端加 `ORCA_RELAY_URL=https://relay.6980.site` 后重新配对，手机在非局域网走自建中继。
