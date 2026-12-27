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

上传本目录全量代码到 `/opt/bot-cloud`（排除 `config.json`、`data/`、`.venv/`、`__pycache__/`），
依赖无新增（纯标准库 + 原有 requirements），`systemctl restart bot-cloud`。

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
- 技能市场入口：设置 → 技能 → 右上菜单「技能市场」；
  深链 `orca://market/install/<技能名>` 直达该技能的安装弹窗。
