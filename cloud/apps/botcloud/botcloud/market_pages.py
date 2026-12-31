"""开放平台门户与个人中心（服务端渲染）。

门户数据来自 Nacos Skill Registry（经 nacos.py 代理）；用户登录平台账号后，
发布动作在服务端串起 上传→提交→流水线→发布→公开 五步。
"""
import html
import re
import time
from urllib.parse import urlencode

import markdown as markdown_lib
from fastapi import APIRouter, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.routing import APIRoute

from . import db, market, market_publish, nacos, pages, security, web_account
from .config import config


class ConsoleRoute(APIRoute):
    def get_route_handler(self):
        handle = super().get_route_handler()

        async def protected(request: Request):
            origin = request.headers.get("origin")
            fetch_site = request.headers.get("sec-fetch-site")
            if request.method == "POST" and (
                (origin is not None and origin != config.base_url)
                or (fetch_site is not None and fetch_site != "same-origin")
            ):
                response = html_response("请从 imeteo 开放平台提交表单。", 403)
            else:
                response = await handle(request)
            response.headers["Cache-Control"] = "no-store"
            response.headers["Referrer-Policy"] = "same-origin"
            return response

        return protected


router = APIRouter()
console = APIRouter(prefix="/console", route_class=ConsoleRoute)

COOKIE_NAME = "console_session"
SESSION_TTL_S = 12 * 3600


def esc(value) -> str:
    return html.escape(str(value if value is not None else ""), quote=True)


def fmt_time(ms) -> str:
    if not ms:
        return "-"
    return time.strftime("%Y-%m-%d", time.localtime(int(ms) / 1000))


def html_response(body: str, status: int = 200) -> HTMLResponse:
    return HTMLResponse(
        body, status_code=status,
        headers={
            "X-Content-Type-Options": "nosniff",
            "Referrer-Policy": "no-referrer",
            "Content-Security-Policy": "script-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
        },
    )


def portal_page(request: Request, title: str, active: str, body: str, status: int = 200) -> HTMLResponse:
    def item(href, label, key):
        current = ' aria-current="page"' if key == active else ''
        return f'<a{current} href="{href}">{label}</a>'

    if active == "console" or current_user(request):
        actions = '<a class="btn btn-primary" href="/console">个人中心</a>'
    else:
        actions = '<a class="btn btn-ghost" href="/console/login">登录</a><a class="btn btn-primary" href="/console/register">注册</a>'
    content = f"""
<nav class="nav" aria-label="主导航">
  <div class="wrap nav-inner">
    {pages.LOGO}
    <div class="nav-links">
      {item("/open", "开放平台", "open")}
      {item("/open/market", "资源市场", "market")}
      <a href="/#download">下载</a>
    </div>
    <div class="nav-cta">{actions}</div>
  </div>
</nav>
<main class="wrap platform">{body}</main>
<footer>
  <div class="wrap foot-grid">
    <a href="/"><b>imeteo</b> · 服务气象业务的 AI 数字员工平台</a>
    <div class="foot-links">
      <a href="/open">开放平台</a><a href="/open/market">资源市场</a>
      <a href="/console">个人中心</a><a href="/#download">下载</a>
    </div>
  </div>
</footer>"""
    response = html_response(pages.document(title, content), status)
    response.headers["Cache-Control"] = "private, no-cache"
    return response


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
  <div class="meta">{esc(item.get('downloads') or 0)} 次下载 · 在线版本 {esc(item.get('onlineCnt') or 0)} 个 · {fmt_time(item.get('updateTime'))}</div>
</a>"""


def current_user(request: Request):
    try:
        user_id = security.read_session_cookie(request.cookies.get(COOKIE_NAME))
    except (TypeError, ValueError):
        return None
    if not user_id:
        return None
    return db.query_one("SELECT id, email, display_name FROM users WHERE id = ?", (user_id,))


def console_redirect(path: str, cookie: str | None = None) -> RedirectResponse:
    response = RedirectResponse(path, status_code=303)
    if cookie is not None:
        response.set_cookie(
            COOKIE_NAME, cookie, httponly=True, samesite="lax", max_age=SESSION_TTL_S, path="/",
            secure=config.base_url.startswith("https://"),
        )
    return response


# --- 公开门户 ---


@router.get("/open")
def open_home(request: Request):
    try:
        page = market.market_catalog("skill", "", 1, 6)
        cards = "".join(skill_card(item) for item in page["packages"]) or '<div class="empty">暂无已上线的技能。</div>'
    except nacos.NacosError:
        cards = '<div class="empty">暂时无法读取技能市场。</div>'
    body = f"""
<header class="sec-head">
  <div class="sec-kicker">OPEN PLATFORM</div>
  <h1>开放平台</h1>
  <p>在市场查找技能和连接器，登录后前往<a href="/console">个人中心</a>即可发布。</p>
</header>
<div class="grid-2">
  <a class="card" href="/open/market?type=skill">
    <span class="icon-tile" aria-hidden="true">
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round">
        <path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M12 12l8-4.5M12 12v9M12 12L4 7.5"/>
      </svg>
    </span>
    <h2>技能市场</h2>
    <p>把会商分析、预报制作等常用工作流程封装成技能，在气象工作台中重复使用。</p>
    <span class="card-link">浏览技能 <span aria-hidden="true">→</span></span>
  </a>
  <a class="card violet" href="/open/market?type=connector">
    <span class="icon-tile" aria-hidden="true">
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
        <path d="M9 7V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v3M7 7h10v4a5 5 0 0 1-5 5 5 5 0 0 1-5-5zM12 16v3M9 21h6"/>
      </svg>
    </span>
    <h2>连接器市场</h2>
    <p>通过 MCP 接入业务系统和外部工具，让数字员工在授权后查询数据、调用服务。</p>
    <span class="card-link">浏览连接器 <span aria-hidden="true">→</span></span>
  </a>
</div>
<div class="section-title"><h2>最新上架的技能</h2><a class="text-link" href="/open/market">查看全部</a></div>
<div class="grid-3">{cards}</div>
"""
    return portal_page(request, "开放平台", "open", body)


def connector_card(item: dict) -> str:
    return f"""
<a class="card" href="/open/connector/{esc(item.get('name'))}">
  <div class="badges"><span class="badge">连接器</span></div>
  <h3>{esc(item.get('name'))}</h3>
  <p>{esc(item.get('description'))}</p>
  <div class="meta">{fmt_time(item.get('updateTime'))}</div>
</a>"""


@router.get("/open/market")
def open_market(request: Request, type: str = "skill", q: str = "", pageNo: int = 1):
    kind = "connector" if type == "connector" else "skill"
    if kind == "connector":
        chip_skill = '<a class="chip" href="/open/market">技能</a>'
        chip_conn = '<span class="chip" aria-current="page">连接器</span>'
        placeholder = "搜索连接器"
        card = connector_card
    else:
        chip_skill = '<span class="chip" aria-current="page">技能</span>'
        chip_conn = '<a class="chip" href="/open/market?type=connector">连接器</a>'
        placeholder = "搜索技能"
        card = skill_card
    q = q[:128]
    try:
        page = market.market_catalog(kind, q, pageNo, 24)
        cards = "".join(card(item) for item in page["packages"]) or '<div class="empty">本页没有匹配的上架内容。</div>'
        links = []
        for label, target in (("上一页", page["pageNo"] - 1), ("下一页", page["nextPage"])):
            if target:
                query = urlencode({"type": kind, "q": q, "pageNo": target})
                links.append(f'<a class="btn btn-ghost" href="/open/market?{esc(query)}">{label}</a>')
        pagination = " ".join(links)
    except nacos.NacosError:
        cards = '<div class="empty">暂时无法读取市场，请稍后重试。</div>'
        pagination = ""
    q_value = esc(q)
    body = f"""
<h1>资源市场</h1>
<div class="toolbar">
  <nav aria-label="资源类型">{chip_skill}{chip_conn}</nav>
  <form role="search" method="get" action="/open/market">
    <input type="hidden" name="type" value="{kind}">
    <input type="search" name="q" value="{q_value}" placeholder="{placeholder}" aria-label="{placeholder}" maxlength="128">
    <button class="btn btn-primary" type="submit">搜索</button>
  </form>
</div>
<div class="grid-3">{cards}</div>
<div class="pagination">{pagination}</div>
"""
    return portal_page(request, "资源市场", "market", body)


@router.get("/open/connector/{name}")
def open_connector_detail(request: Request, name: str):
    if not market.NAME_RE.fullmatch(name):
        return portal_page(request, "未找到", "market", '<div class="empty">该连接器不存在或已下架。</div>', 404)
    try:
        detail = market.public_connector(name)
    except nacos.NacosError:
        return portal_page(request, "暂不可用", "market", '<div class="empty">暂时无法读取此连接器。</div>', 502)
    if not detail:
        return portal_page(request, "未找到", "market", '<div class="empty">该连接器不存在或已下架。</div>', 404)
    body = f"""
<a class="text-link back" href="/open/market?type=connector">返回连接器市场</a>
<div class="panel detail">
  <div class="badges">
    <span class="badge">连接器</span><span class="badge gray">Streamable HTTP</span>
  </div>
  <h1>{esc(detail.get('name'))}</h1>
  <div class="desc">{esc(detail.get('description'))}</div>
  <div class="hint">在线版本：{esc(detail['version'])} · {esc(detail['url'])}</div>
  <div class="install">
    在气象工作台「设置 → 连接器 → 添加连接器 → 连接器市场」中搜索名称，确认地址和目标主机后添加。
  </div>
</div>
"""
    return portal_page(request, str(detail.get("name") or name), "market", body)


def render_readme(zip_bytes: bytes) -> str:
    try:
        with zipfile.ZipFile(io.BytesIO(zip_bytes)) as z:
            entry = next((item for item in z.infolist() if item.filename.split("/")[-1] == "SKILL.md"), None)
            if not entry or entry.file_size > 1024 * 1024:
                return "<p>该技能包未包含可预览的 SKILL.md。</p>"
            text = z.read(entry).decode("utf-8", "replace")
    except Exception:
        return "<p>技能包内容无法读取。</p>"
    text = re.sub(r"^---\s*\n.*?\n---\s*\n?", "", text, count=1, flags=re.S)
    return markdown_lib.markdown(text.replace("<", "&lt;"), extensions=["fenced_code", "tables"])


@router.get("/open/p/{name}")
def open_detail(request: Request, name: str):
    if not market.NAME_RE.fullmatch(name):
        return portal_page(request, "未找到", "market", '<div class="empty">该技能不存在或已下架。</div>', 404)
    try:
        detail = nacos.skill_detail(name)
    except nacos.NacosError:
        return portal_page(request, "未找到", "market", '<div class="empty">该技能不存在或已下架。</div>', 404)
    versions = market.public_skill_versions(detail)
    if detail.get("name") != name or not versions:
        return portal_page(request, "未找到", "market", '<div class="empty">该技能不存在或已下架。</div>', 404)
    latest_version = market.latest_skill_version(detail, versions)
    try:
        zip_bytes = nacos.download_skill_zip(name, latest_version)
        readme_html = render_readme(zip_bytes)
        has_package = True
    except nacos.NacosError:
        readme_html = "<p>当前没有可下载的在线版本。</p>"
        has_package = False
    tags = "".join(
        f'<span class="badge gray">{esc(t)}</span>' for t in (detail.get("bizTags") or []) if t
    )
    install_inner = ""
    if has_package:
        proxy_url = esc(market.download_url(name, latest_version))
        install_inner = f"""
<a class="btn btn-primary" href="orca://market/install/{esc(name)}">在 imeteo 中安装</a>
<a class="text-link" href="{proxy_url}">下载 {esc(latest_version)} 版 ZIP</a>"""
    rows = "".join(
        f"""<tr><td>{esc(v.get('version'))}</td><td>{esc(v.get('downloadCount') or 0)}</td>
<td>{fmt_time(v.get('createTime'))}</td><td>{esc(v.get('commitMsg') or '')}</td></tr>"""
        for v in versions
    ) or '<tr><td class="empty" colspan="4">暂无版本</td></tr>'
    body = f"""
<a class="text-link back" href="/open/market">返回技能市场</a>
<div class="panel detail">
  <div class="badges">
    <span class="badge">技能</span>{tags}
  </div>
  <h1>{esc(detail.get('name'))}</h1>
  <div class="desc">{esc(detail.get('description'))}</div>
  <div class="hint">{esc(detail.get('downloadCount') or 0)} 次下载</div>
  <div class="install">{install_inner}</div>
</div>
<div class="panel readme">{readme_html}</div>
<div class="section-title"><h2>版本</h2></div>
<div class="panel table-wrap"><table><tr><th>版本</th><th>下载</th><th>日期</th><th>说明</th></tr>{rows}</table></div>
"""
    return portal_page(request, str(detail.get("name") or name), "market", body)


@console.get("")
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
            status = "已上线" if market.public_connector(r["resource_name"]) else "未上线"
        except nacos.NacosError:
            status = "未知"
        mcp_items.append(
            f"""<tr><td><a href="/open/connector/{esc(r['resource_name'])}">{esc(r['resource_name'])}</a></td>
<td>{status}</td><td>{fmt_time(r['created_at'] * 1000)}</td></tr>"""
        )
    mcp_rows_html = "".join(mcp_items) or (
        '<tr><td class="empty" colspan="3">还没有发布连接器。</td></tr>'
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
<td>{status}</td><td>{esc(downloads)}</td><td>{fmt_time(r['created_at'] * 1000)}</td></tr>"""
        )
    rows_html = "".join(items) or (
        '<tr><td class="empty" colspan="4">还没有发布技能。</td></tr>'
    )
    body = f"""
<h1>个人中心</h1>
<div class="panel profile">
  <div>
    <strong>{esc(user['display_name'] or user['email'].split('@')[0])}</strong>
    <p class="hint">{esc(user['email'])}</p>
  </div>
  <form method="post" action="/console/logout">
    <button class="btn btn-ghost" type="submit">退出登录</button>
  </form>
</div>
<div class="section-title">
  <h2>我的技能</h2><a class="btn btn-ghost" href="/console/publish">发布技能</a>
</div>
<div class="panel table-wrap">
  <table><tr><th>名称</th><th>状态</th><th>下载</th><th>发布时间</th></tr>{rows_html}</table>
</div>
<div class="section-title">
  <h2>我的连接器</h2><a class="btn btn-ghost" href="/console/publish-connector">发布连接器</a>
</div>
<div class="panel table-wrap">
  <table><tr><th>名称</th><th>状态</th><th>发布时间</th></tr>{mcp_rows_html}</table>
</div>
"""
    return portal_page(request, "个人中心", "console", body)


@console.get("/login")
def console_login_page(request: Request, error: str = ""):
    if current_user(request):
        return console_redirect("/console")
    return html_response(pages.account_page("login", error))


@console.post("/login")
async def console_login(request: Request):
    form = await request.form()
    try:
        user_id = await web_account.login_account(request, str(form.get("email", "")), str(form.get("password", "")))
    except web_account.AccountError as exc:
        return console_redirect(f"/console/{exc.tab}?{urlencode({'error': str(exc)})}")
    return console_redirect("/console", security.sign_session_cookie(user_id, SESSION_TTL_S))


@console.get("/register")
def console_register_page(request: Request, error: str = ""):
    if current_user(request):
        return console_redirect("/console")
    return html_response(pages.account_page("register", error))


@console.post("/register")
async def console_register(request: Request):
    form = await request.form()
    try:
        user_id = await web_account.register_account(
            request, str(form.get("email", "")), str(form.get("password", "")), str(form.get("display_name", "")),
        )
    except web_account.AccountError as exc:
        return console_redirect(f"/console/{exc.tab}?{urlencode({'error': str(exc)})}")
    return console_redirect("/console", security.sign_session_cookie(user_id, SESSION_TTL_S))


@console.post("/logout")
async def console_logout():
    response = RedirectResponse("/console/login", status_code=303)
    response.delete_cookie(COOKIE_NAME, path="/", httponly=True, secure=config.base_url.startswith("https://"))
    return response


PUBLISH_ERRORS = {
    "invalid_form": "发布表单无效。",
    "invalid_zip": "请选择技能 ZIP 包。",
    "package_too_large": "包文件超过大小限制。",
    "invalid_version": "版本号格式不正确。",
    "invalid_skill_manifest": "ZIP 必须包含一个有效的 SKILL.md，并在 frontmatter 中填写 name。",
    "invalid_name": "连接器名称格式不正确。",
    "invalid_endpoint": "请输入使用公开域名、且不含用户名、密码、查询参数或片段的 HTTPS MCP 地址。",
    "name_taken": "名称已被占用，只有原发布账号可以更新。",
    "publish_in_progress": "该资源正在发布，请稍后在个人中心查看结果。",
    "too_many_requests": "发布过于频繁，请稍后再试。",
    "market_initializing": "市场正在初始化，请稍后再试。",
    "publish_unconfirmed": "暂时无法确认发布结果，请先在个人中心检查，再决定是否重新提交。",
}


@console.get("/publish")
def console_publish_page(request: Request, error: str = "", ok: str = ""):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    error_html = f'<div class="error" role="alert">{esc(error)}</div>' if error else ""
    ok_html = f'<div class="success" role="status">{esc(ok)}</div>' if ok else ""
    max_mb = config.market_max_package_bytes // (1024 * 1024)
    body = f"""
<div class="panel publish">
  <h1>发布技能</h1>
  <p class="hint">上传包含 SKILL.md 的 ZIP 文件。安全扫描通过后，技能将发布到公开市场。</p>
  {error_html}{ok_html}
  <form method="post" action="/console/publish" enctype="multipart/form-data">
    <label for="skill-file">技能包（ZIP，最大 {max_mb} MB）</label>
    <input id="skill-file" type="file" name="file" accept=".zip" required>
    <p class="hint">在 SKILL.md 的 frontmatter 中填写 name，最多 64 个小写字母、数字或连字符。只有原发布账号可以更新同名技能。</p>
    <label for="skill-version">目标版本号</label>
    <input id="skill-version" type="text" name="version" required maxlength="32" placeholder="1.0.0">
    <label for="skill-message">版本说明（可选）</label>
    <input id="skill-message" type="text" name="commitMsg" maxlength="200">
    <div class="actions"><button class="btn btn-primary" type="submit">发布技能</button><a href="/console">取消</a></div>
  </form>
</div>
"""
    return portal_page(request, "发布技能", "console", body)


@console.post("/publish")
async def console_publish(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    try:
        market_publish.check_publish_limit(user["id"])
        upload = await market_publish.read_skill_upload(request)
        release = await run_in_threadpool(market_publish.publish_skill, user["id"], *upload)
    except market_publish.PublishError as exc:
        return console_redirect(f"/console/publish?{urlencode({'error': PUBLISH_ERRORS[exc.code]})}")
    message = f"已发布 {release['name']}（{release['version']}），可在市场查看。"
    return console_redirect(f"/console/publish?{urlencode({'ok': message})}")


@console.post("/offline")
async def console_offline(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    form = await request.form()
    name = str(form.get("name", ""))
    owner = market_publish.market_owner("skill", name)
    if not owner or owner["user_id"] != user["id"]:
        return console_redirect(f"/console?{urlencode({'error': '只能操作自己发布的技能'})}")
    try:
        await run_in_threadpool(nacos.offline_skill, name)
    except nacos.NacosError as exc:
        return console_redirect(f"/console?{urlencode({'error': f'下线失败：{exc.message}'})}")
    return console_redirect("/console")


@console.get("/publish-connector")
def console_publish_connector_page(request: Request, error: str = "", ok: str = ""):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    error_html = f'<div class="error" role="alert">{esc(error)}</div>' if error else ""
    ok_html = f'<div class="success" role="status">{esc(ok)}</div>' if ok else ""
    body = f"""
<div class="panel publish">
  <h1>发布连接器</h1>
  <p class="hint">发布公网可访问的 MCP Streamable HTTP 服务。地址将在市场公开，不要填写令牌、密钥或签名参数。需要授权的服务可在工作台连接后单独授权。</p>
  {error_html}{ok_html}
  <form method="post" action="/console/publish-connector">
    <label for="connector-name">连接器名称</label>
    <input type="text" id="connector-name" name="name" required maxlength="128" placeholder="weather-observations">
    <label for="connector-version">版本号</label>
    <input type="text" id="connector-version" name="version" required maxlength="32" placeholder="1.0.0">
    <label for="connector-description">公开描述</label>
    <textarea id="connector-description" name="description" maxlength="2000"></textarea>
    <label for="connector-url">HTTPS MCP 地址（含路径）</label>
    <input type="url" id="connector-url" name="url" required maxlength="2048" placeholder="https://weather.example.com/mcp">
    <div class="actions"><button class="btn btn-primary" type="submit">发布连接器</button><a href="/console">取消</a></div>
  </form>
</div>
"""
    return portal_page(request, "发布连接器", "console", body)


@console.post("/publish-connector")
async def console_publish_connector(request: Request):
    user = current_user(request)
    if not user:
        return console_redirect("/console/login")
    try:
        market_publish.check_publish_limit(user["id"])
        fields = await market_publish.read_connector_fields(request)
        release = await run_in_threadpool(market_publish.publish_connector, user["id"], fields)
    except market_publish.PublishError as exc:
        return console_redirect(f"/console/publish-connector?{urlencode({'error': PUBLISH_ERRORS[exc.code]})}")
    message = f"已发布连接器 {release['name']} v{release['version']}。"
    return console_redirect(f"/console/publish-connector?{urlencode({'ok': message})}")


router.include_router(console)
