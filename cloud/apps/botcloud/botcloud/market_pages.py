"""开放平台门户与开发者控制台（服务端渲染）。

门户数据来自 Nacos Skill Registry（经 nacos.py 代理）；开发者用 bot-cloud
统一账号登录控制台，发布动作在服务端串起 上传→提交→流水线→发布→公开 五步。
"""
import html
import io
import re
import time
import zipfile
from urllib.parse import urlencode

import markdown as markdown_lib
from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse

from . import db, market, nacos, security
from .config import config

router = APIRouter()

login_limiter = security.RateLimiter(limit=10, window_s=300)
register_limiter = security.RateLimiter(limit=5, window_s=3600)
publish_limiter = security.RateLimiter(limit=20, window_s=3600)
download_limiter = security.RateLimiter(limit=60, window_s=300)

COOKIE_NAME = "console_session"
NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")

PORTAL_STYLE = """
:root { color-scheme: light; }
* { box-sizing: border-box; margin: 0; }
body {
  font-family: -apple-system, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif;
  background: #f1f5f9; color: #0f172a; min-height: 100vh;
}
.nav {
  background: linear-gradient(160deg, #0f172a 0%, #1e293b 60%, #0c4a6e 100%);
  padding: 14px 24px; display: flex; align-items: center; gap: 18px;
}
.nav .brand { color: #fff; font-weight: 700; font-size: 17px; text-decoration: none; letter-spacing: .5px; }
.nav a.item { color: #cbd5e1; font-size: 14px; text-decoration: none; padding: 6px 10px; border-radius: 8px; }
.nav a.item:hover { color: #fff; background: rgba(255,255,255,.08); }
.nav a.item.active { color: #fff; background: rgba(14,165,233,.25); }
.nav .spacer { flex: 1; }
.wrap { max-width: 960px; margin: 0 auto; padding: 28px 20px 60px; }
.hero {
  background: linear-gradient(160deg, #0f172a 0%, #1e293b 60%, #0c4a6e 100%);
  border-radius: 16px; color: #fff; padding: 36px 32px; margin-bottom: 24px;
}
.hero h1 { font-size: 26px; margin-bottom: 8px; }
.hero p { color: #cbd5e1; font-size: 14px; line-height: 1.7; }
.stats { display: flex; gap: 12px; margin-top: 20px; flex-wrap: wrap; }
.stat { background: rgba(255,255,255,.08); border-radius: 10px; padding: 10px 18px; }
.stat b { font-size: 20px; display: block; }
.stat span { font-size: 12px; color: #94a3b8; }
.typecards { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 28px; }
.typecard { background: #fff; border-radius: 14px; padding: 22px; box-shadow: 0 8px 24px rgba(2,6,23,.06); }
.typecard h2 { font-size: 18px; margin-bottom: 6px; }
.typecard p { font-size: 13px; color: #64748b; line-height: 1.7; margin-bottom: 14px; }
.typecard a {
  display: inline-block; padding: 9px 18px; background: #0ea5e9; color: #fff;
  border-radius: 8px; font-size: 14px; text-decoration: none; font-weight: 600;
}
.typecard .soon { color: #94a3b8; font-size: 13px; }
h2.section { font-size: 18px; margin: 8px 0 14px; }
.toolbar { display: flex; gap: 10px; margin-bottom: 18px; flex-wrap: wrap; align-items: center; }
.toolbar form { display: flex; gap: 8px; flex: 1; }
.toolbar input[type=text] {
  flex: 1; padding: 9px 12px; font-size: 14px; border: 1px solid #cbd5e1; border-radius: 8px; outline: none;
}
.toolbar button { padding: 9px 18px; font-size: 14px; background: #0ea5e9; color: #fff; border: 0; border-radius: 8px; cursor: pointer; }
.chip { padding: 7px 14px; border-radius: 999px; font-size: 13px; text-decoration: none; color: #475569; background: #fff; border: 1px solid #e2e8f0; }
.chip.active { background: #0ea5e9; color: #fff; border-color: #0ea5e9; }
.grid { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }
.card {
  background: #fff; border-radius: 12px; padding: 18px; text-decoration: none; color: #0f172a;
  box-shadow: 0 6px 18px rgba(2,6,23,.05); display: block;
}
.card:hover { box-shadow: 0 10px 26px rgba(2,6,23,.1); }
.card .badges { display: flex; gap: 8px; align-items: center; margin-bottom: 8px; flex-wrap: wrap; }
.badge { font-size: 11px; padding: 3px 9px; border-radius: 999px; background: #e0f2fe; color: #0369a1; }
.badge.gray { background: #f1f5f9; color: #64748b; }
.card h3 { font-size: 16px; margin-bottom: 6px; }
.card p { font-size: 13px; color: #64748b; line-height: 1.6; margin-bottom: 10px; }
.card .meta { font-size: 12px; color: #94a3b8; }
.detail-card { background: #fff; border-radius: 14px; padding: 26px; box-shadow: 0 8px 24px rgba(2,6,23,.06); margin-bottom: 18px; }
.detail-card h1 { font-size: 22px; margin-bottom: 8px; }
.detail-card .desc { color: #475569; font-size: 14px; line-height: 1.7; }
.install { background: #0f172a; border-radius: 12px; padding: 18px; margin: 16px 0; }
.install .btn {
  display: inline-block; background: #0ea5e9; color: #fff; font-weight: 600;
  padding: 10px 22px; border-radius: 8px; text-decoration: none; font-size: 14px;
}
.install pre {
  margin-top: 12px; background: #1e293b; color: #7dd3fc; padding: 12px 14px;
  border-radius: 8px; font-size: 13px; overflow-x: auto; white-space: pre-wrap; word-break: break-all;
}
.readme { background: #fff; border-radius: 14px; padding: 26px; box-shadow: 0 8px 24px rgba(2,6,23,.06); }
.readme h1, .readme h2, .readme h3 { margin: 16px 0 8px; font-size: 17px; }
.readme p, .readme li { font-size: 14px; color: #334155; line-height: 1.8; }
.readme pre { background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 12px; overflow-x: auto; font-size: 13px; }
.readme code { font-size: 13px; }
table { width: 100%; border-collapse: collapse; background: #fff; border-radius: 12px; overflow: hidden; box-shadow: 0 6px 18px rgba(2,6,23,.05); }
th, td { text-align: left; padding: 10px 14px; font-size: 13px; border-bottom: 1px solid #f1f5f9; }
th { color: #64748b; font-weight: 600; background: #f8fafc; }
.cardbox { background: #fff; border-radius: 14px; padding: 26px; box-shadow: 0 8px 24px rgba(2,6,23,.06); margin-bottom: 18px; max-width: 560px; }
.cardbox.wide { max-width: 100%; }
.cardbox h1 { font-size: 20px; margin-bottom: 14px; }
label { display: block; font-size: 12px; color: #475569; margin: 12px 0 6px; }
input, select, textarea {
  width: 100%; padding: 10px 12px; font-size: 14px; border: 1px solid #cbd5e1;
  border-radius: 8px; outline: none; font-family: inherit;
}
input:focus, textarea:focus, select:focus { border-color: #0ea5e9; box-shadow: 0 0 0 3px rgba(14,165,233,.15); }
button.primary {
  margin-top: 18px; padding: 11px 26px; font-size: 15px; font-weight: 600;
  color: #fff; background: #0ea5e9; border: 0; border-radius: 8px; cursor: pointer;
}
button.primary:hover { background: #0284c7; }
button.linkish { background: none; border: 0; color: #0369a1; cursor: pointer; font-size: 13px; padding: 0; text-decoration: underline; }
.error { padding: 10px 12px; font-size: 13px; color: #b91c1c; background: #fef2f2; border: 1px solid #fecaca; border-radius: 8px; margin-bottom: 12px; }
.success { padding: 10px 12px; font-size: 13px; color: #166534; background: #f0fdf4; border: 1px solid #bbf7d0; border-radius: 8px; margin-bottom: 12px; }
.hint { font-size: 12px; color: #94a3b8; margin-top: 4px; }
.empty { color: #94a3b8; font-size: 14px; padding: 30px 0; text-align: center; }
.foot { text-align: center; font-size: 12px; color: #94a3b8; padding: 26px 0 10px; }
"""


def esc(value) -> str:
    return html.escape(str(value if value is not None else ""), quote=True)


def fmt_time(ms) -> str:
    if not ms:
        return "-"
    return time.strftime("%Y-%m-%d", time.localtime(int(ms) / 1000))


def html_response(body: str, status: int = 200) -> HTMLResponse:
    return HTMLResponse(
        body, status_code=status,
        headers={"X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer"},
    )


def page_shell(title: str, active: str, body: str) -> str:
    def item(href, label, key):
        cls = ' class="item active"' if key == active else ' class="item"'
        return f'<a{cls} href="{href}">{label}</a>'

    market_key = "market" if active in ("market", "detail") else active
    console_key = "console" if active.startswith("console") else active
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(title)} · {esc(config.site_name)}</title>
<style>{PORTAL_STYLE}</style>
</head>
<body>
<nav class="nav">
  <a class="brand" href="/">{esc(config.site_name)}</a>
  {item("/open", "开放平台", active)}
  {item("/open/market", "市场", market_key)}
  {item("/console", "开发者控制台", console_key)}
</nav>
<div class="wrap">
{body}
<div class="foot">开放平台 · 技能与连接器 · 由 {esc(config.site_name)} 提供服务</div>
</div>
</body>
</html>"""


def skill_card(item: dict) -> str:
    tags = "".join(
        f'<span class="badge gray">{esc(t)}</span>'
        for t in (item.get("bizTags") or []) if t
    )
    return f"""
<a class="card" href="/open/p/{esc(item.get('name'))}">
  <div class="badges"><span class="badge">技能</span>{tags}</div>
  <h3>{esc(item.get('name'))}</h3>
  <p>{esc(item.get('description'))}</p>
  <div class="meta">{item.get('downloadCount', 0)} 次下载 · 在线版本 {item.get('onlineCnt', 0)} 个 · {fmt_time(item.get('updateTime'))}</div>
</a>"""


def current_user(request: Request):
    user_id = security.read_session_cookie(request.cookies.get(COOKIE_NAME))
    if not user_id:
        return None
    return db.query_one("SELECT * FROM users WHERE id = ?", (user_id,))


def console_redirect(path: str, cookie: str | None = None) -> RedirectResponse:
    response = RedirectResponse(path, status_code=303)
    if cookie is not None:
        response.set_cookie(
            COOKIE_NAME, cookie, httponly=True, samesite="lax", max_age=12 * 3600, path="/"
        )
    return response


# --- 公开门户 ---


@router.get("/open")
def open_home():
    try:
        page = nacos.list_skills(page_size=100, scope="PUBLIC")
    except nacos.NacosError:
        page = {"pageItems": [], "totalCount": 0}
    items = page.get("pageItems") or []
    total = page.get("totalCount", len(items))
    downloads = sum(i.get("downloadCount", 0) for i in items)
    latest = items[:6]
    cards = "".join(skill_card(i) for i in latest) or '<div class="empty">还没有上架的技能，点右上角「开发者控制台」发布第一个。</div>'
    body = f"""
<div class="hero">
  <h1>开放平台</h1>
  <p>为智能体扩展能力的两个入口：把专业知识与工作方法封装成<b>技能</b>，通过 <b>连接器</b>打通外部工具与业务系统。使用 {esc(config.site_name)} 统一账号即可发布与安装。</p>
  <div class="stats">
    <div class="stat"><b>{total}</b><span>技能</span></div>
    <div class="stat"><b>即将上线</b><span>连接器</span></div>
    <div class="stat"><b>{downloads}</b><span>累计下载</span></div>
  </div>
</div>
<div class="typecards">
  <div class="typecard">
    <h2>技能 Skill</h2>
    <p>将专业知识、工作方法与工具组合封装为可复用的 AI 能力，让特定领域的经验在任务中被反复调用。发布前自动经过安全流水线扫描。</p>
    <a href="/open/market?type=skill">浏览技能</a>
  </div>
  <div class="typecard">
    <h2>连接器 Connector</h2>
    <p>通过 MCP 打通外部工具与业务系统，让智能体在授权后读取数据、调用工具。</p>
    <span class="soon">即将上线</span>
  </div>
</div>
<h2 class="section">最新上架</h2>
<div class="grid">{cards}</div>
"""
    return html_response(page_shell("开放平台", "open", body))


def connector_card(item: dict) -> str:
    return f"""
<a class="card" href="/open/connector/{esc(item.get('name'))}">
  <div class="badges"><span class="badge">连接器</span></div>
  <h3>{esc(item.get('name'))}</h3>
  <p>{esc(item.get('description'))}</p>
  <div class="meta">{fmt_time(item.get('updateTime'))}</div>
</a>"""


@router.get("/open/market")
def open_market(type: str = "", q: str = ""):
    if type == "connector":
        try:
            page = nacos.mcp_list(keyword=q, page_size=100)
        except nacos.NacosError:
            page = {"pageItems": []}
        items = page.get("pageItems") or []
        cards = "".join(connector_card(i) for i in items) or '<div class="empty">没有匹配的连接器</div>'
        chip_skill = '<a class="chip" href="/open/market">技能</a>'
        chip_conn = '<span class="chip active">连接器</span>'
        placeholder = "搜索连接器"
    else:
        try:
            page = nacos.list_skills(keyword=q, page_size=100, scope="PUBLIC")
        except nacos.NacosError:
            page = {"pageItems": [], "totalCount": 0}
        items = page.get("pageItems") or []
        cards = "".join(skill_card(i) for i in items) or '<div class="empty">没有匹配的技能</div>'
        chip_skill = '<span class="chip active">技能</span>'
        chip_conn = '<a class="chip" href="/open/market?type=connector">连接器</a>'
        placeholder = "搜索技能"
    q_value = esc(q)
    body = f"""
<div class="toolbar">
  {chip_skill}
  {chip_conn}
  <form method="get" action="/open/market">
    <input type="hidden" name="type" value="{esc(type)}">
    <input type="text" name="q" value="{q_value}" placeholder="{placeholder}">
    <button type="submit">搜索</button>
  </form>
</div>
<div class="grid">{cards}</div>
"""
    return html_response(page_shell("市场", "market", body))


@router.get("/open/connector/{name}")
def open_connector_detail(name: str):
    if not NAME_RE.match(name):
        return html_response(page_shell("未找到", "detail", '<div class="empty">该连接器不存在或已下架。</div>'), 404)
    try:
        detail = nacos.mcp_detail(name)
    except nacos.NacosError:
        return html_response(page_shell("未找到", "detail", '<div class="empty">该连接器不存在或已下架。</div>'), 404)
    versions = detail.get("allVersions") or []
    rows = "".join(
        f"""<tr><td>v{esc(v.get('version'))}</td><td>{esc(v.get('status') or '')}</td>
<td>{fmt_time(v.get('createTime'))}</td><td>{esc(v.get('description') or '')}</td></tr>"""
        for v in versions
    ) or '<tr><td colspan="4" style="color:#94a3b8;">暂无版本</td></tr>'
    body = f"""
<div class="detail-card">
  <div class="badges" style="display:flex;gap:8px;margin-bottom:10px;">
    <span class="badge">连接器</span><span class="badge gray">{esc(detail.get('protocol') or 'mcp-sse')}</span>
  </div>
  <h1>{esc(detail.get('name'))}</h1>
  <div class="desc">{esc(detail.get('description'))}</div>
  <div class="hint" style="margin-top:10px;">状态：{esc(detail.get('status') or '-')} · owner: {esc(detail.get('owner') or '-')}</div>
  <div class="install">
    <div class="hint" style="color:#cbd5e1;">在 imeteo 桌面端「设置 → 连接器」中以 MCP 方式添加此服务；后续版本将支持一键安装。</div>
  </div>
</div>
<h2 class="section" style="margin-top:18px;">版本</h2>
<table><tr><th>版本</th><th>状态</th><th>日期</th><th>说明</th></tr>{rows}</table>
"""
    return html_response(page_shell(str(detail.get("name") or name), "detail", body))


def render_readme(zip_bytes: bytes) -> str:
    try:
        with zipfile.ZipFile(io.BytesIO(zip_bytes)) as z:
            entry = next((n for n in z.namelist() if n.endswith("SKILL.md")), None)
            if not entry:
                return "<p>该技能包未包含 SKILL.md。</p>"
            text = z.read(entry).decode("utf-8", "replace")
    except Exception:
        return "<p>技能包内容无法读取。</p>"
    text = re.sub(r"^---\s*\n.*?\n---\s*\n?", "", text, count=1, flags=re.S)
    return markdown_lib.markdown(text.replace("<", "&lt;"), extensions=["fenced_code", "tables"])


@router.get("/open/p/{name}")
def open_detail(name: str):
    if not NAME_RE.match(name):
        return html_response(page_shell("未找到", "detail", '<div class="empty">该技能不存在或已下架。</div>'), 404)
    try:
        detail = nacos.skill_detail(name)
    except nacos.NacosError:
        return html_response(page_shell("未找到", "detail", '<div class="empty">该技能不存在或已下架。</div>'), 404)
    versions = detail.get("versions") or []
    latest_version = versions[0].get("version") if versions else None
    try:
        zip_bytes = nacos.download_skill_zip(name)
        readme_html = render_readme(zip_bytes)
        has_package = True
    except nacos.NacosError:
        readme_html = "<p>当前没有可下载的在线版本。</p>"
        has_package = False
    tags = "".join(
        f'<span class="badge gray">{esc(t)}</span>' for t in (detail.get("bizTags") or []) if t
    )
    install_inner = ""
    if latest_version and has_package:
        proxy_url = market.download_url(name)
        install_inner = f"""
<a class="btn" href="orca://market/install/{esc(name)}">在 imeteo 中安装</a>
<div class="hint" style="color:#cbd5e1;margin-top:10px;">或 <a style="color:#7dd3fc" href="/v1/market/skills/{esc(name)}/download">直接下载 zip</a></div>
<div class="hint">也可以直接下载：<a style="color:#7dd3fc" href="/v1/market/skills/{esc(name)}/download">{esc(name)}.zip</a></div>"""
    rows = "".join(
        f"""<tr><td>v{esc(v.get('version'))}</td><td>{v.get('downloadCount', 0)}</td>
<td>{fmt_time(v.get('createTime'))}</td><td>{esc(v.get('commitMsg') or '')}</td></tr>"""
        for v in versions
    ) or '<tr><td colspan="4" style="color:#94a3b8;">暂无版本</td></tr>'
    body = f"""
<div class="detail-card">
  <div class="badges" style="display:flex;gap:8px;margin-bottom:10px;">
    <span class="badge">技能</span>{tags}
  </div>
  <h1>{esc(detail.get('name'))}</h1>
  <div class="desc">{esc(detail.get('description'))}</div>
  <div class="hint" style="margin-top:10px;">owner: {esc(detail.get('owner') or '-')} · {detail.get('downloadCount', 0)} 次下载</div>
  <div class="install">{install_inner}</div>
</div>
<div class="readme">{readme_html}</div>
<h2 class="section" style="margin-top:18px;">版本</h2>
<table><tr><th>版本</th><th>下载</th><th>日期</th><th>说明</th></tr>{rows}</table>
"""
    return html_response(page_shell(str(detail.get("name") or name), "detail", body))


# --- 开发者控制台 ---


@router.get("/console")
def console_home(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    rows = db.query(
        "SELECT resource_name, created_at FROM market_attributions"
        " WHERE user_id = ? AND resource_type = 'skill' ORDER BY created_at DESC",
        (user["id"],),
    )
    mcp_rows = db.query(
        "SELECT resource_name, created_at FROM market_attributions"
        " WHERE user_id = ? AND resource_type = 'mcp' ORDER BY created_at DESC",
        (user["id"],),
    )
    mcp_items = []
    for r in mcp_rows:
        try:
            nacos.mcp_detail(r["resource_name"])
            status = "已发布"
        except nacos.NacosError:
            status = "未知"
        mcp_items.append(
            f"""<tr><td><a href="/open/connector/{esc(r['resource_name'])}">{esc(r['resource_name'])}</a></td>
<td>{status}</td><td>{fmt_time(r['created_at'] * 1000)}</td></tr>"""
        )
    mcp_rows_html = "".join(mcp_items) or (
        '<tr><td colspan="3" style="color:#94a3b8;">还没有发布连接器。</td></tr>'
    )
    items = []
    for r in rows:
        try:
            detail = nacos.skill_detail(r["resource_name"])
            status = "已上线" if detail.get("onlineCnt", 0) > 0 else "未上线"
            downloads = detail.get("downloadCount", 0)
        except nacos.NacosError:
            status, downloads = "未知", "-"
        items.append(
            f"""<tr><td><a href="/open/p/{esc(r['resource_name'])}">{esc(r['resource_name'])}</a></td>
<td>{status}</td><td>{downloads}</td><td>{fmt_time(r['created_at'] * 1000)}</td></tr>"""
        )
    rows_html = "".join(items) or (
        '<tr><td colspan="4" style="color:#94a3b8;">还没有发布技能，点击「发布新技能」开始。</td></tr>'
    )
    body = f"""
<div class="cardbox wide">
  <h1>我的技能</h1>
  <div style="margin-bottom:14px;">
    <a href="/console/publish" style="display:inline-block;background:#0ea5e9;color:#fff;padding:9px 18px;border-radius:8px;text-decoration:none;font-size:14px;font-weight:600;">发布新技能</a>
    <a href="/console/publish-connector" style="display:inline-block;background:#0284c7;color:#fff;padding:9px 18px;border-radius:8px;text-decoration:none;font-size:14px;font-weight:600;margin-left:10px;">发布新连接器</a>
  </div>
  <table><tr><th>名称</th><th>状态</th><th>下载</th><th>发布时间</th></tr>{rows_html}</table>
  <h2 class="section" style="margin-top:20px;">连接器</h2>
  <table><tr><th>名称</th><th>状态</th><th>发布时间</th></tr>{mcp_rows_html}</table>
  <form method="post" action="/console/logout" style="margin-top:18px;">
    <button class="primary" type="submit">退出登录（{esc(user['email'])}）</button>
  </form>
</div>
"""
    return html_response(page_shell("开发者控制台", "console", body))


@router.get("/console/login")
def console_login_page(error: str = ""):
    error_html = f'<div class="error">{esc(error)}</div>' if error else ""
    body = f"""
<div class="cardbox">
  <h1>登录开发者控制台</h1>
  {error_html}
  <form method="post" action="/console/login">
    <label>邮箱</label>
    <input type="email" name="email" required autocomplete="email">
    <label>密码</label>
    <input type="password" name="password" required autocomplete="current-password">
    <button class="primary" type="submit">登录</button>
  </form>
  <div class="hint" style="margin-top:14px;">还没有账号？<a href="/console/register">注册</a>。与桌面端共享产物共用同一账号体系。</div>
</div>
"""
    return html_response(page_shell("登录", "console-login", body))


def _login_error_redirect(error: str) -> RedirectResponse:
    return RedirectResponse(f"/console/login?{urlencode({'error': error})}", status_code=303)


@router.post("/console/login")
async def console_login(request: Request):
    form = await request.form()
    email = str(form.get("email", ""))
    password = str(form.get("password", ""))
    client_ip = request.client.host if request.client else "unknown"
    if not login_limiter.allow(client_ip):
        return _login_error_redirect("尝试过于频繁，请 5 分钟后再试")
    row = db.query_one("SELECT * FROM users WHERE email = ?", (email.strip().lower(),))
    if not row or not security.verify_password(password, row["password_hash"]):
        return _login_error_redirect("邮箱或密码不正确")
    return console_redirect("/console", security.sign_session_cookie(row["id"]))


@router.get("/console/register")
def console_register_page(error: str = ""):
    error_html = f'<div class="error">{esc(error)}</div>' if error else ""
    body = f"""
<div class="cardbox">
  <h1>注册开发者账号</h1>
  {error_html}
  <form method="post" action="/console/register">
    <label>邮箱</label>
    <input type="email" name="email" required autocomplete="email">
    <label>昵称（可选）</label>
    <input type="text" name="display_name" autocomplete="nickname">
    <label>密码（至少 8 位）</label>
    <input type="password" name="password" required minlength="8" autocomplete="new-password">
    <button class="primary" type="submit">创建账号</button>
  </form>
  <div class="hint" style="margin-top:14px;">已有账号？<a href="/console/login">直接登录</a>。</div>
</div>
"""
    return html_response(page_shell("注册", "console-login", body))


@router.post("/console/register")
async def console_register(request: Request):
    from .web_account import new_user

    form = await request.form()
    email = str(form.get("email", ""))
    password = str(form.get("password", ""))
    display_name = str(form.get("display_name", ""))
    client_ip = request.client.host if request.client else "unknown"
    if not register_limiter.allow(client_ip):
        return console_redirect(f"/console/register?{urlencode({'error': '注册过于频繁，请稍后再试'})}")
    email = email.strip().lower()
    if "@" not in email or len(email) > 254:
        return console_redirect(f"/console/register?{urlencode({'error': '邮箱格式不正确'})}")
    if len(password) < 8:
        return console_redirect(f"/console/register?{urlencode({'error': '密码至少 8 位'})}")
    if db.query_one("SELECT id FROM users WHERE email = ?", (email,)):
        return console_redirect(f"/console/register?{urlencode({'error': '该邮箱已注册，请直接登录'})}")
    user_id = new_user(email, password, display_name.strip() or None)
    return console_redirect("/console", security.sign_session_cookie(user_id))


@router.post("/console/logout")
async def console_logout():
    response = RedirectResponse("/console/login", status_code=303)
    response.delete_cookie(COOKIE_NAME, path="/")
    return response


def skill_name_from_zip(zip_bytes: bytes) -> str | None:
    try:
        with zipfile.ZipFile(io.BytesIO(zip_bytes)) as z:
            entry = next((n for n in z.namelist() if n.endswith("SKILL.md")), None)
            if not entry:
                return None
            text = z.read(entry).decode("utf-8", "replace")
    except Exception:
        return None
    block = text
    m = re.search(r"^---\s*\n(.*?)\n---", text, re.S)
    if m:
        block = m.group(1)
    m2 = re.search(r"^name:\s*(.+)$", block, re.M)
    if not m2:
        return None
    name = m2.group(1).strip()
    return name if NAME_RE.match(name) else None


@router.get("/console/publish")
def console_publish_page(request: Request, error: str = "", ok: str = ""):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    error_html = f'<div class="error">{esc(error)}</div>' if error else ""
    ok_html = f'<div class="success">{esc(ok)}</div>' if ok else ""
    max_mb = config.market_max_package_bytes // (1024 * 1024)
    body = f"""
<div class="cardbox" style="max-width:640px;">
  <h1>发布技能</h1>
  <div class="hint" style="margin-bottom:10px;">上传含 SKILL.md 的 zip 包。发布将自动完成：上传草稿 → 提交安全流水线 → 发布上线 → 公开可见（约 15~30 秒）。</div>
  {error_html}{ok_html}
  <form method="post" action="/console/publish" enctype="multipart/form-data">
    <label>技能包（zip，需含 SKILL.md，最大 {max_mb} MB）</label>
    <input type="file" name="file" accept=".zip" required>
    <label>目标版本号</label>
    <input type="text" name="version" required placeholder="1.0.0">
    <label>版本说明（可选）</label>
    <input type="text" name="commitMsg" maxlength="200">
    <button class="primary" type="submit">发布（自动走完流水线）</button>
  </form>
  <div class="hint" style="margin-top:14px;">技能名称取自 SKILL.md 的 frontmatter name 字段；同一技能名只能由首个发布者更新。</div>
</div>
"""
    return html_response(page_shell("发布技能", "console", body))


@router.post("/console/publish")
async def console_publish(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    client_ip = request.client.host if request.client else "unknown"
    if not publish_limiter.allow(user["id"] + "|" + client_ip):
        return console_redirect(f"/console/publish?{urlencode({'error': '发布过于频繁，请稍后再试'})}")

    def fail(message: str) -> RedirectResponse:
        return console_redirect(f"/console/publish?{urlencode({'error': message})}")

    form = await request.form()
    upload = form.get("file")
    if upload is None or getattr(upload, "filename", "") == "":
        return fail("请选择技能 zip 包")
    zip_bytes = upload.file.read()
    if not zip_bytes.startswith(b"PK"):
        return fail("包文件必须是 zip 格式")
    if len(zip_bytes) > config.market_max_package_bytes:
        return fail("包文件超过大小限制")
    version = str(form.get("version", "")).strip()
    if not re.match(r"^[0-9A-Za-z][0-9A-Za-z._+-]{0,31}$", version):
        return fail("版本号格式不正确")
    commit_msg = str(form.get("commitMsg", "")).strip()[:200]

    name = skill_name_from_zip(zip_bytes)
    if not name:
        return fail("无法从 SKILL.md 读取 name 字段（frontmatter）")

    owner = db.query_one(
        "SELECT user_id FROM market_attributions WHERE resource_type = 'skill' AND resource_name = ?",
        (name,),
    )
    if owner and owner["user_id"] != user["id"]:
        return fail(f"技能 {name} 已被其他开发者占用")

    try:
        nacos.upload_skill_zip(
            zip_bytes, f"{name}.zip", target_version=version,
            commit_msg=commit_msg or "publish from console", overwrite=True,
        )
        nacos.submit_skill(name, version)
        nacos.publish_when_ready(name, version)
    except nacos.NacosError as exc:
        return fail(f"Nacos 发布失败：{exc.message}")
    db.execute(
        "INSERT OR IGNORE INTO market_attributions (user_id, resource_type, resource_name, created_at)"
        " VALUES (?, 'skill', ?, ?)",
        (user["id"], name, int(time.time())),
    )
    return console_redirect(f"/console/publish?{urlencode({'ok': f'已发布 {name} v{version}，可在市场查看。'})}")


@router.post("/console/offline")
async def console_offline(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    form = await request.form()
    name = str(form.get("name", ""))
    owner = db.query_one(
        "SELECT user_id FROM market_attributions WHERE resource_type = 'skill' AND resource_name = ?",
        (name,),
    )
    if not owner or owner["user_id"] != user["id"]:
        return console_redirect(f"/console?{urlencode({'error': '只能操作自己发布的技能'})}")
    try:
        nacos.offline_skill(name)
    except nacos.NacosError as exc:
        return console_redirect(f"/console?{urlencode({'error': f'下线失败：{exc.message}'})}")
    return console_redirect("/console")


@router.get("/console/publish-connector")
def console_publish_connector_page(request: Request, error: str = "", ok: str = ""):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    error_html = f'<div class="error">{esc(error)}</div>' if error else ""
    ok_html = f'<div class="success">{esc(ok)}</div>' if ok else ""
    body = f"""
<div class="cardbox" style="max-width:640px;">
  <h1>发布连接器</h1>
  <div class="hint" style="margin-bottom:10px;">注册一个 MCP 服务（http/sse 托管形态）。发布将自动完成：创建草稿 → 提交 → 发布上线 → 公开可见。</div>
  {error_html}{ok_html}
  <form method="post" action="/console/publish-connector">
    <label>连接器名称（小写字母/数字/连字符/点）</label>
    <input type="text" name="name" required pattern="[A-Za-z0-9][A-Za-z0-9._-]*">
    <label>版本号</label>
    <input type="text" name="version" required placeholder="1.0.0">
    <label>描述（会展示在市场）</label>
    <textarea name="description" maxlength="2000"></textarea>
    <label>服务地址（host 或 IP，不含端口）</label>
    <input type="text" name="address" required placeholder="crm.example.com">
    <label>服务端口</label>
    <input type="text" name="port" required pattern="[0-9]+" placeholder="443">
    <button class="primary" type="submit">发布（自动走完流水）</button>
  </form>
</div>
"""
    return html_response(page_shell("发布连接器", "console", body))


@router.post("/console/publish-connector")
async def console_publish_connector(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    client_ip = request.client.host if request.client else "unknown"
    if not publish_limiter.allow(user["id"] + "|" + client_ip):
        return console_redirect(f"/console/publish-connector?{urlencode({'error': '发布过于频繁，请稍后再试'})}")

    def fail(message: str) -> RedirectResponse:
        return console_redirect(f"/console/publish-connector?{urlencode({'error': message})}")

    form = await request.form()
    name = str(form.get("name", "")).strip()
    version = str(form.get("version", "")).strip()
    description = str(form.get("description", "")).strip()[:2000]
    address = str(form.get("address", "")).strip()
    port = str(form.get("port", "")).strip()
    if not NAME_RE.match(name):
        return fail("连接器名称格式不正确")
    if not re.match(r"^[0-9A-Za-z][0-9A-Za-z._+-]{0,31}$", version):
        return fail("版本号格式不正确")
    if not address or len(address) > 200 or re.search(r"\s", address):
        return fail("服务地址无效")
    if not port.isdigit() or not (1 <= int(port) <= 65535):
        return fail("端口无效")

    owner = db.query_one(
        "SELECT user_id FROM market_attributions WHERE resource_type = 'mcp' AND resource_name = ?",
        (name,),
    )
    if owner and owner["user_id"] != user["id"]:
        return fail(f"连接器 {name} 已被其他开发者占用")

    try:
        nacos.mcp_publish_flow(name, version, description or name, address, port)
    except nacos.NacosError as exc:
        return fail(f"Nacos 发布失败：{exc.message}")
    db.execute(
        "INSERT OR IGNORE INTO market_attributions (user_id, resource_type, resource_name, created_at)"
        " VALUES (?, 'mcp', ?, ?)",
        (user["id"], name, int(time.time())),
    )
    return console_redirect(f"/console/publish-connector?{urlencode({'ok': f'已发布连接器 {name} v{version}。'})}")
