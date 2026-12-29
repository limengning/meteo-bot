import html

from .config import config

STYLE = """
:root { color-scheme: light; }
* { box-sizing: border-box; margin: 0; }
body {
  font-family: -apple-system, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif;
  min-height: 100vh; display: flex; align-items: center; justify-content: center;
  background: linear-gradient(160deg, #0f172a 0%, #1e293b 60%, #0c4a6e 100%);
  padding: 24px;
}
.card {
  width: 100%; max-width: 380px; background: #fff; border-radius: 16px;
  box-shadow: 0 24px 60px rgba(2, 6, 23, .45); overflow: hidden;
}
.head { padding: 28px 28px 12px; text-align: center; }
.logo { font-size: 26px; font-weight: 700; color: #0f172a; letter-spacing: .5px; }
.sub { margin-top: 6px; font-size: 13px; color: #64748b; }
.tabs { display: flex; margin: 16px 28px 0; border-bottom: 1px solid #e2e8f0; }
.tabs a {
  flex: 1; text-align: center; padding: 10px 0; font-size: 14px;
  color: #64748b; text-decoration: none; border-bottom: 2px solid transparent;
}
.tabs a.active { color: #0f172a; font-weight: 600; border-bottom-color: #0ea5e9; }
form { padding: 20px 28px 28px; display: none; }
form.active { display: block; }
label { display: block; font-size: 12px; color: #475569; margin: 12px 0 6px; }
input {
  width: 100%; padding: 10px 12px; font-size: 14px; border: 1px solid #cbd5e1;
  border-radius: 8px; outline: none;
}
input:focus { border-color: #0ea5e9; box-shadow: 0 0 0 3px rgba(14, 165, 233, .15); }
button {
  width: 100%; margin-top: 20px; padding: 11px 0; font-size: 15px; font-weight: 600;
  color: #fff; background: #0ea5e9; border: 0; border-radius: 8px; cursor: pointer;
}
button:hover { background: #0284c7; }
.error {
  margin: 0 28px; padding: 10px 12px; font-size: 13px; color: #b91c1c;
  background: #fef2f2; border: 1px solid #fecaca; border-radius: 8px;
}
.foot { padding: 14px; text-align: center; font-size: 12px; color: #94a3b8; background: #f8fafc; }
"""


def _hidden_fields(params: dict) -> str:
    out = []
    for key in (
        "client_id", "redirect_uri", "scope", "state", "nonce",
        "code_challenge", "code_challenge_method", "local_profile_id",
    ):
        value = params.get(key)
        if value:
            out.append(
                f'<input type="hidden" name="{key}" value="{html.escape(value, quote=True)}">'
            )
    return "\n".join(out)


def _tabs(active: str, params: dict) -> str:
    query = "&".join(f"{k}={html.escape(v, quote=True)}" for k, v in params.items() if v)
    login_active = " active" if active == "login" else ""
    register_active = " active" if active == "register" else ""
    return f"""
<div class="tabs">
  <a class="{login_active.strip()}" href="/v1/desktop/auth/authorize?{query}">登录</a>
  <a class="{register_active.strip()}" href="/v1/desktop/auth/authorize?{query}&amp;tab=register">注册</a>
</div>"""


def authorize_page(params: dict, active_tab: str = "login", error: str | None = None) -> str:
    hidden = _hidden_fields(params)
    tabs = _tabs(active_tab, params)
    error_html = f'<div class="error">{html.escape(error)}</div>' if error else ""
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(config.site_name)} · 登录</title>
<style>{STYLE}</style>
</head>
<body>
<div class="card">
  <div class="head">
    <div class="logo">{html.escape(config.site_name)}</div>
    <div class="sub">登录后即可在桌面端共享产物</div>
  </div>
  {tabs}
  {error_html}
  <form class="{'active' if active_tab == 'login' else ''}" method="post" action="/v1/desktop/auth/authorize/login">
    {hidden}
    <label>邮箱</label>
    <input type="email" name="email" required autocomplete="email">
    <label>密码</label>
    <input type="password" name="password" required autocomplete="current-password">
    <button type="submit">登录</button>
  </form>
  <form class="{'active' if active_tab == 'register' else ''}" method="post" action="/v1/desktop/auth/authorize/register">
    {hidden}
    <label>邮箱</label>
    <input type="email" name="email" required autocomplete="email">
    <label>昵称（可选）</label>
    <input type="text" name="display_name" autocomplete="nickname">
    <label>密码（至少 8 位）</label>
    <input type="password" name="password" required minlength="8" autocomplete="new-password">
    <button type="submit">创建账号</button>
  </form>
  <div class="foot">授权请求来自 imeteo 桌面端 · 请确认浏览器地址栏的跳转目标为本机回环地址</div>
</div>
<script>
const params = new URLSearchParams(location.search);
if (params.get('tab') === 'register') {{
  document.querySelectorAll('form').forEach(f => f.classList.toggle('active'));
  document.querySelectorAll('.tabs a').forEach(a => a.classList.toggle('active'));
}}
</script>
</body>
</html>"""


def error_page(title: str, message: str, status_note: str = "") -> str:
    return f"""<!DOCTYPE html>
<html lang="zh-CN">
<head><meta charset="utf-8"><title>{html.escape(title)}</title>
<style>{STYLE}</style></head>
<body>
<div class="card">
  <div class="head">
    <div class="logo">{html.escape(title)}</div>
    <div class="sub">{html.escape(message)}</div>
    <div class="sub">{html.escape(status_note)}</div>
  </div>
</div>
</body>
</html>"""


def share_not_found() -> str:
    return error_page("链接已失效", "该分享内容不存在或已被删除。")
