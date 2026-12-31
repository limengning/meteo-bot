# Bot Cloud

imeteo 桌面端自建云：自定义账号体系（开放注册）+ 产物共享 API + 静态官网。
部署于 `39.98.118.35`，域名 `https://bot.6980.site`（与官网同域，nginx 按路径分流）。

## 服务拓扑

| 路径                   | 服务                                     |
| ---------------------- | ---------------------------------------- |
| `/`                    | 静态官网（`/var/www/bot.6980.site/web`） |
| `/v1/desktop/auth/*`   | OAuth/PKCE 认证（授权页含登录/注册）     |
| `/v1/computers*`       | 同账号主机目录、免扫码连接票据           |
| `/v1/server-sign-in/*` | 远程主机网页登录授权                     |
| `/v1/mobile/*`         | 手机端更新清单、下载跳转                 |
| `/v1/artifacts*`       | 产物 CRUD（Bearer accessToken）          |
| `/s/{slug}`            | 公开分享页（HTML，CSP sandbox）          |
| `/console`、`/open`    | 平台账号注册登录、个人中心与公开市场     |
| `/v1/market/*`         | 工作台目录、连接器详情与技能版本下载     |
| `/healthz`             | 健康检查                                 |

- 后端：FastAPI + SQLite（WAL），`/opt/bot-cloud`，systemd 服务 `bot-cloud`（User=botcloud），监听 `127.0.0.1:8721`
- nginx：`/etc/nginx/conf.d/bot.conf`，TLS 由 certbot 管理（webroot 续期已配置）
- 配置：`/opt/bot-cloud/config.json`（600 权限，含 JWT 签名密钥）

## 桌面端接入

未受管打包版默认使用官网账号。开发环境连接自建云时设置以下环境变量：

```bash
ORCA_CLOUD_API_URL=https://bot.6980.site
ORCA_CLOUD_CLIENT_ID=orca-desktop
ORCA_ARTIFACTS_API_URL=https://bot.6980.site
ORCA_ARTIFACTS_EXTRA_ALLOWED_HOSTS=bot.6980.site   # 需含此改动后的 imeteo 构建
```

## 运维

```bash
systemctl restart bot-cloud          # 重启
journalctl -u bot-cloud -f           # 日志
```

契约回归会写入账号和市场数据，请按 [部署手册](deploy/README.md) 在独立环境验证。

## 更新部署

本机（Windows）：

```bash
cd /d/Code/meteo-bot/cloud/apps/botcloud
tar czf /tmp/botcloud.tar.gz --exclude=.venv --exclude=data --exclude=config.json --exclude=__pycache__ .
scp /tmp/botcloud.tar.gz root@39.98.118.35:/tmp/
ssh root@39.98.118.35 'cd /opt/bot-cloud && tar xzf /tmp/botcloud.tar.gz && chown -R botcloud:botcloud . && systemctl restart bot-cloud'
```

数据库备份：`/opt/bot-cloud/data/botcloud.db`（SQLite，可直接 cp，建议停服备份）。
