import html
from urllib.parse import urlencode

from .config import config

LOGO = """<a class="logo" href="/" aria-label="imeteo 官网">
  <span class="logo-mark" aria-hidden="true">
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor"
         stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
      <path d="M17.5 19a4.5 4.5 0 1 0-.42-8.98 6 6 0 0 0-11.4 1.42A3.5 3.5 0 0 0 6.5 19z" />
      <circle cx="18" cy="5" r="2" />
    </svg>
  </span>imeteo
</a>"""


def document(title: str, body: str) -> str:
    return f"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)} · imeteo · {html.escape(config.site_name)}</title>
<link rel="stylesheet" href="/assets/site.css">
<link rel="stylesheet" href="/assets/platform.css">
</head>
<body>{body}</body>
</html>"""


def account_shell(title: str, message: str, content: str = "") -> str:
    return document(title, f"""
<main class="wrap account">
  <div class="panel">
    {LOGO}
    <h1>{html.escape(title)}</h1>
    <p class="hint">{html.escape(message)}</p>
    {content}
  </div>
</main>""")


def account_page(active_tab: str, error: str = "", params: dict | None = None) -> str:
    registering = active_tab == "register"
    action = "register" if registering else "login"
    title = "注册 imeteo 账号" if registering else "登录 imeteo 账号"
    message = "官网、桌面端和手机端共用同一个账号。"
    hidden = ""
    if params is None:
        prefix = "/console"
        switch = "/console/login" if registering else "/console/register"
    else:
        prefix = "/v1/desktop/auth/authorize"
        query = urlencode(params if registering else {**params, "tab": "register"})
        switch = f"{prefix}?{html.escape(query)}"
        hidden = "".join(
            f'<input type="hidden" name="{html.escape(key)}" value="{html.escape(value)}">'
            for key, value in params.items()
        )
        if params.get("client_id") == "orca-mobile":
            message = "完成后将返回 imeteo 手机端。使用与电脑相同的账号即可发现设备。"
        else:
            message = "完成后将返回 imeteo 桌面端。请确认登录请求由你在本机发起。"
    error_html = f'<div class="error" role="alert">{html.escape(error)}</div>' if error else ""
    nickname = """<label for="display-name">昵称（可选）</label>
      <input type="text" id="display-name" name="display_name" maxlength="100" autocomplete="nickname">""" if registering else ""
    password_attributes = 'minlength="8" autocomplete="new-password"' if registering else 'autocomplete="current-password"'
    return account_shell(title, message, f"""
    {error_html}
    <form method="post" action="{prefix}/{action}">
      {hidden}
      <label for="email">邮箱</label>
      <input type="email" id="email" name="email" required maxlength="254" autocomplete="username">
      {nickname}
      <label for="password">密码{'（至少 8 位）' if registering else ''}</label>
      <input type="password" id="password" name="password" required maxlength="1024" {password_attributes}>
      <button class="btn btn-primary" type="submit">{'创建账号' if registering else '登录'}</button>
    </form>
    <p class="switch">{'已有账号？' if registering else '还没有账号？'}<a href="{switch}">{'登录' if registering else '注册'}</a></p>
    """)


def error_page(title: str, message: str, status_note: str = "") -> str:
    note = f'<p class="hint">{html.escape(status_note)}</p>' if status_note else ""
    return account_shell(title, message, note)


def share_not_found() -> str:
    return error_page("链接已失效", "该分享内容不存在或已被删除。")
