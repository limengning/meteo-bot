"""Contract test: simulates the exact imeteo desktop flow against a running server.

Usage: .venv/Scripts/python.exe scripts/contract_test.py [base_url]
"""
import base64
import hashlib
import json
import re
import secrets
import sys
import time
import urllib.parse
import urllib.request

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8710").rstrip("/")

failures = []


def check(name: str, condition: bool, detail: str = "") -> None:
    mark = "PASS" if condition else "FAIL"
    print(f"[{mark}] {name}" + (f" — {detail}" if detail and not condition else ""))
    if not condition:
        failures.append(name)


def http(method: str, url: str, body=None, headers=None, form=None, raw=None, timeout=15):
    data = None
    headers = dict(headers or {})
    if raw is not None:
        data = raw
    elif form is not None:
        data = urllib.parse.urlencode(form).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    elif body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, method=method, headers=headers)

    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None

    opener = urllib.request.build_opener(NoRedirect)
    try:
        response = opener.open(request, timeout=timeout)
        raw = response.read()
        return response.status, {k.lower(): v for k, v in response.headers.items()}, raw
    except urllib.error.HTTPError as error:
        raw = error.read()
        return error.code, {k.lower(): v for k, v in error.headers.items()}, raw


# --- desktop PKCE secrets (same construction as profile-cloud-pkce.ts) ---
verifier = base64.urlsafe_b64encode(secrets.token_bytes(32)).rstrip(b"=").decode()
challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
nonce = base64.urlsafe_b64encode(secrets.token_bytes(32)).rstrip(b"=").decode()
state = base64.urlsafe_b64encode(secrets.token_bytes(32)).rstrip(b"=").decode()
redirect_uri = "http://127.0.0.1:41589/auth/callback"

# 1. authorize page
status, headers, raw = http(
    "GET",
    BASE + "/v1/desktop/auth/authorize?" + urllib.parse.urlencode({
        "client_id": "orca-desktop", "response_type": "code", "redirect_uri": redirect_uri,
        "scope": "openid profile email offline_access", "nonce": nonce, "state": state,
        "code_challenge": challenge, "code_challenge_method": "S256", "local_profile_id": "local-1",
    }),
)
check("authorize page 200", status == 200, f"got {status}")
page = raw.decode("utf-8", "replace")
check("authorize page has login form", 'action="/v1/desktop/auth/authorize/login"' in page)

# 2. register -> 302 with code+state
email = f"it_{int(time.time())}@test.local"
password = "correct-horse-battery"
status, headers, raw = http(
    "POST", BASE + "/v1/desktop/auth/authorize/register",
    form={
        "email": email, "password": password, "display_name": "Contract Tester",
        "client_id": "orca-desktop", "redirect_uri": redirect_uri, "scope": "openid",
        "state": state, "nonce": nonce, "code_challenge": challenge,
        "code_challenge_method": "S256", "local_profile_id": "local-1",
    },
)
location = headers.get("location", "")
check("register redirects", status == 302 and location.startswith(redirect_uri), f"{status} {location}")
query = urllib.parse.parse_qs(urllib.parse.urlparse(location).query)
code = query.get("code", [""])[0]
check("code returned", bool(code))
check("state echoed", query.get("state", [""])[0] == state)

# 3. exchange code -> session
status, headers, raw = http("POST", BASE + "/v1/desktop/auth/session", body={
    "code": code, "codeVerifier": verifier, "nonce": nonce, "redirectUri": redirect_uri,
    "state": state, "localProfileId": "local-1",
})
session = json.loads(raw)
check("session 200", status == 200, f"{status} {raw[:200]}")
for key in ("accessToken", "refreshToken", "expiresAt", "cloud", "capabilities"):
    check(f"session has {key}", key in session)
check("session cloud email", session.get("cloud", {}).get("email") == email)
check("session capabilities flags is dict", isinstance(session.get("capabilities", {}).get("flags"), dict))
check("session organizations", isinstance(session.get("organizations"), list) and len(session["organizations"]) >= 1)
access = session["accessToken"]
refresh = session["refreshToken"]

# 4. code is single-use
status, _, _raw = http("POST", BASE + "/v1/desktop/auth/session", body={
    "code": code, "codeVerifier": verifier, "nonce": nonce, "redirectUri": redirect_uri,
    "state": state, "localProfileId": "local-1",
})
check("code reuse rejected", status == 400, f"got {status}")

# 5. wrong verifier rejected (second flow end-to-end)
verifier2 = base64.urlsafe_b64encode(secrets.token_bytes(32)).rstrip(b"=").decode()
challenge2 = base64.urlsafe_b64encode(hashlib.sha256(verifier2.encode()).digest()).rstrip(b"=").decode()
status, headers, raw = http(
    "GET", BASE + "/v1/desktop/auth/authorize?" + urllib.parse.urlencode({
        "client_id": "orca-desktop", "response_type": "code", "redirect_uri": redirect_uri,
        "scope": "openid", "nonce": nonce + "x", "state": state + "x",
        "code_challenge": challenge2, "code_challenge_method": "S256", "local_profile_id": "local-1",
    }),
)
match = re.search(r'name="state" value="([^"]+)"', raw.decode("utf-8", "replace"))
status, headers, raw = http(
    "POST", BASE + "/v1/desktop/auth/authorize/login",
    form={
        "email": email, "password": password, "client_id": "orca-desktop",
        "redirect_uri": redirect_uri, "scope": "openid", "state": match.group(1),
        "nonce": nonce + "x", "code_challenge": challenge2, "code_challenge_method": "S256",
        "local_profile_id": "local-1",
    },
)
code2 = urllib.parse.parse_qs(urllib.parse.urlparse(headers.get("location", "")).query).get("code", [""])[0]
status, _, raw = http("POST", BASE + "/v1/desktop/auth/session", body={
    "code": code2, "codeVerifier": verifier, "nonce": nonce + "x", "redirectUri": redirect_uri,
    "state": match.group(1), "localProfileId": "local-1",
})
check("wrong verifier rejected", status == 400, f"got {status}")

# 6. capabilities
status, _, raw = http("POST", BASE + "/v1/desktop/auth/capabilities", body={}, headers={
    "Authorization": f"Bearer {access}",
})
caps = json.loads(raw)
check("capabilities 200", status == 200, f"{status}")
check("capabilities shape", isinstance(caps.get("capabilities", {}).get("flags"), dict))

# 6b. mobile relay: JWKS + relay-token exchange (gated on server relay key being configured)
status, _, raw = http("GET", BASE + "/v1/desktop/auth/jwks.json")
jwks = json.loads(raw)
relay_keys = jwks.get("keys", [])
relay_ready = bool(relay_keys)
check("relay jwks 200", status == 200, f"{status} {raw[:200]}")
if relay_ready:
    jwk = relay_keys[0]
    check(
        "relay jwk shape",
        jwk.get("kty") == "EC"
        and jwk.get("crv") == "P-256"
        and jwk.get("use") == "sig"
        and jwk.get("alg") == "ES256"
        and bool(jwk.get("kid"))
        and bool(jwk.get("x"))
        and bool(jwk.get("y")),
        str({k: jwk.get(k) for k in ("kty", "crv", "use", "alg")}),
    )
    check("relay.use flag on", caps["capabilities"]["flags"].get("relay.use") is True)
    host_public = secrets.token_bytes(32)
    relay_host_id = base64.urlsafe_b64encode(hashlib.sha256(host_public).digest()).rstrip(b"=").decode()[:16]
    status, _, raw = http("POST", BASE + "/v1/desktop/auth/relay-token", body={
        "relayHostId": relay_host_id,
        "hostPublicKeyB64": base64.b64encode(host_public).decode(),
    }, headers={"Authorization": f"Bearer {access}"})
    relay = json.loads(raw)
    check("relay-token 200", status == 200, f"{status} {raw[:200]}")
    check("relay-token shape", set(relay) == {"relayToken", "expiresAt"} and isinstance(relay.get("expiresAt"), int))
    header, payload_b64, _sig = relay.get("relayToken", "..").split(".")
    relay_header = json.loads(base64.urlsafe_b64decode(header + "=="))
    relay_payload = json.loads(base64.urlsafe_b64decode(payload_b64 + "=="))
    check("relay jwt alg ES256", relay_header.get("alg") == "ES256" and relay_header.get("kid") == jwk["kid"], str(relay_header))
    check(
        "relay jwt claims",
        relay_payload.get("purpose") == "host-control"
        and relay_payload.get("aud") == "orca-relay"
        and relay_payload.get("relayHostId") == relay_host_id
        and relay_payload.get("sub") == session["cloud"]["userId"]
        and relay_payload.get("prof") == session["cloud"]["cloudProfileId"]
        and isinstance(relay_payload.get("exp"), int)
        and abs(relay.get("expiresAt") - relay_payload["exp"] * 1000) < 2000,
        json.dumps(relay_payload, ensure_ascii=False)[:200],
    )
    # mismatched host key is rejected
    other = secrets.token_bytes(32)
    status, _, _ = http("POST", BASE + "/v1/desktop/auth/relay-token", body={
        "relayHostId": relay_host_id,
        "hostPublicKeyB64": base64.b64encode(other).decode(),
    }, headers={"Authorization": f"Bearer {access}"})
    check("relay-token host mismatch 400", status == 400, f"got {status}")
    status, _, _ = http("POST", BASE + "/v1/desktop/auth/relay-token", body={
        "relayHostId": relay_host_id,
        "hostPublicKeyB64": base64.b64encode(host_public).decode(),
    })
    check("relay-token unauthenticated 401", status == 401, f"got {status}")
else:
    check("relay.use flag off when unconfigured", caps["capabilities"]["flags"].get("relay.use") is None)
    status, _, _ = http("POST", BASE + "/v1/desktop/auth/relay-token", body={
        "relayHostId": "AAAAAAAAAAAAAAAA", "hostPublicKeyB64": base64.b64encode(secrets.token_bytes(32)).decode(),
    }, headers={"Authorization": f"Bearer {access}"})
    check("relay-token unconfigured 503", status == 503, f"got {status}")

# 7. create artifact (markdown) with idempotency key
md = "# 标题\n\n**加粗** 与正文。\n\n- 列表项\n"
idem = secrets.token_hex(8)
status, _, raw = http("POST", BASE + "/v1/artifacts", body={
    "content": md, "contentType": "text/markdown", "fileName": "报告.md", "title": "契约测试",
}, headers={"Authorization": f"Bearer {access}", "Idempotency-Key": idem})
created = json.loads(raw)
check("create artifact 200", status == 200, f"{status} {raw[:200]}")
artifact = created.get("artifact", {})
check("artifact metadata shape", all(
    key in artifact for key in ("version", "slug", "title", "originalFileName", "sourceContentType",
                                "renderedContentType", "createdAt", "updatedAt", "expiresAt",
                                "byteSize", "deletedAt")
))
check("editToken returned", bool(created.get("editToken")))
check("shareUrl shape", created.get("shareUrl", "").startswith(BASE + "/s/"))
slug = artifact["slug"]

status, _, raw = http("POST", BASE + "/v1/artifacts", body={
    "content": md, "contentType": "text/markdown", "fileName": "报告.md", "title": "契约测试",
}, headers={"Authorization": f"Bearer {access}", "Idempotency-Key": idem})
replayed = json.loads(raw)
check("idempotent replay same slug", replayed.get("artifact", {}).get("slug") == slug)

# 8. share page serves rendered markdown with sandbox CSP
status, headers, raw = http("GET", BASE + f"/s/{slug}")
body_text = raw.decode("utf-8", "replace")
check("share page 200", status == 200, f"{status}")
check("markdown rendered", "<h1>" in body_text and "<strong>加粗</strong>" in body_text)
check("CSP sandbox header", headers.get("content-security-policy") == "sandbox")

# 9. update via edit token
status, _, raw = http("PUT", BASE + f"/v1/artifacts/{slug}", body={
    "content": "# 更新\n", "contentType": "text/markdown", "fileName": "报告.md",
}, headers={"Authorization": f"Bearer {access}", "X-Orca-Edit-Token": created["editToken"]})
updated = json.loads(raw)
check("update 200", status == 200, f"{status} {raw[:200]}")
check("updatedAt advanced", updated["artifact"]["updatedAt"] >= artifact["updatedAt"])

# 10. update rejected without edit token
status, _, _ = http("PUT", BASE + f"/v1/artifacts/{slug}", body={
    "content": "# 更新\n", "contentType": "text/markdown", "fileName": "报告.md",
}, headers={"Authorization": f"Bearer {access}"})
check("update without edit token 403", status == 403, f"got {status}")

# 11. list
status, _, raw = http("GET", BASE + "/v1/artifacts", headers={"Authorization": f"Bearer {access}"})
listing = json.loads(raw)
check("list contains artifact", any(item["artifact"]["slug"] == slug for item in listing.get("artifacts", [])))

# 12. refresh rotation
status, _, raw = http("POST", BASE + "/v1/desktop/auth/refresh", body={"refreshToken": refresh})
rotated = json.loads(raw)
check("refresh 200", status == 200, f"{status} {raw[:200]}")
check("refresh rotates token", rotated.get("refreshToken") not in (None, refresh))
status, _, _ = http("POST", BASE + "/v1/desktop/auth/refresh", body={"refreshToken": refresh})
check("old refresh revoked", status == 401, f"got {status}")

# 13. delete
status, _, _ = http("DELETE", BASE + f"/v1/artifacts/{slug}", headers={
    "Authorization": f"Bearer {rotated.get('accessToken', access)}",
})
check("delete 204", status == 204, f"got {status}")
status, _, raw = http("DELETE", BASE + f"/v1/artifacts/{slug}", headers={
    "Authorization": f"Bearer {rotated.get('accessToken', access)}",
})
check("delete missing 404 code", status == 404 and json.loads(raw).get("code") == "artifact_not_found")
status, _, _ = http("GET", BASE + f"/s/{slug}")
check("share gone after delete", status == 404, f"got {status}")

# 14. logout revokes refresh
status, _, _ = http("POST", BASE + "/v1/desktop/auth/logout", body={
    "refreshToken": rotated.get("refreshToken", ""),
}, headers={"Authorization": f"Bearer {rotated.get('accessToken', access)}"})
check("logout 200", status == 200, f"got {status}")
status, _, _ = http("POST", BASE + "/v1/desktop/auth/refresh", body={
    "refreshToken": rotated.get("refreshToken", ""),
})
check("refresh after logout rejected", status == 401, f"got {status}")

# 15. bad token rejected
status, _, _ = http("GET", BASE + "/v1/artifacts", headers={"Authorization": "Bearer not-a-jwt"})
check("bad bearer rejected", status == 401, f"got {status}")


# --- 16. 开放平台市场（控制台一键发布 → 目录 → 下载代理 → 门户） ---
import uuid as _uuid

def multipart(fields, file_field, filename, file_bytes):
    boundary = "----contract" + _uuid.uuid4().hex
    parts = []
    for name, value in fields.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
        )
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="{file_field}"; filename="{filename}"\r\n'
        "Content-Type: application/zip\r\n\r\n".encode()
    )
    parts.append(file_bytes + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    body = b"".join(parts)
    return body, f"multipart/form-data; boundary={boundary}"

import zipfile as _zipfile
import io as _io
import time as _time

skill_name = f"contract-test-{int(_time.time())}"
zip_buffer = _io.BytesIO()
with _zipfile.ZipFile(zip_buffer, "w") as bundle:
    bundle.writestr(
        "contract-test-skill/SKILL.md",
        f"---\nname: {skill_name}\ndescription: 契约测试技能\n---\n# 契约测试\n正文。",
    )
status, headers, raw = http(
    "POST",
    BASE + "/console/register",
    form={"email": f"contract-{int(_time.time())}@test.local", "password": "ContractPass1", "display_name": "契约"},
)
cookie_line = headers.get("set-cookie", "")
console_cookie = cookie_line.split(";")[0] if "console_session=" in cookie_line else ""
check("console register sets session", bool(console_cookie), cookie_line[:80])

status, _, raw = http("GET", BASE + "/console", headers={"Cookie": console_cookie})
check("console home 200", status == 200 and "我的技能".encode() in raw, f"{status} {raw[:80]}")

body, content_type = multipart(
    {"version": "1.0.0", "commitMsg": "contract"}, "file", "skill.zip", zip_buffer.getvalue()
)
status, headers, raw = http(
    "POST",
    BASE + "/console/publish",
    raw=body,
    headers={"Cookie": console_cookie, "Content-Type": content_type},
    timeout=120,
)
redirect = headers.get("location", "")
check("console publish redirects ok", status == 303 and "ok=" in redirect, f"{status} {redirect[:120]}")

status, _, raw = http("GET", BASE + "/v1/market/catalog?type=skill")
check("catalog lists published skill", skill_name.encode() in raw, f"{raw[:120]}")

status, _, raw = http("GET", BASE + f"/v1/market/skills/{skill_name}")
check("market detail 200", status == 200 and b'"latest"' in raw, f"{status} {raw[:120]}")

status, headers, raw = http("GET", BASE + f"/v1/market/skills/{skill_name}/download?version=1.0.0")
sha_header = headers.get("x-market-archive-sha256", "")
check("market download zip + version + sha", status == 200 and raw[:2] == b"PK" and len(sha_header) == 64 and headers.get("x-market-version") == "1.0.0", f"{status} {raw[:40]}")

status, _, raw = http("GET", BASE + f"/open/p/{skill_name}")
check("portal detail renders", status == 200 and "契约测试".encode() in raw, f"{status} {raw[:80]}")

status, _, raw = http("GET", BASE + "/open/market?q=contract-test")
check("portal market search", status == 200 and skill_name.encode() in raw, f"{status} {raw[:80]}")


# --- 17. 连接器（MCP Registry 代理：控制台发布 → 目录） ---
conn_name = f"contract-connector-{int(_time.time())}"
status, _, raw = http(
    "POST",
    BASE + "/console/publish-connector",
    form={
        "name": conn_name,
        "version": "1.0.0",
        "description": "contract connector",
        "url": "https://contract.example.com/mcp/v1",
    },
    headers={"Cookie": console_cookie},
    timeout=90,
)
check("connector publish redirects ok", status == 303 and "ok=" in headers.get("location", ""), f"{status} {headers.get('location', '')}")

status, _, raw = http("GET", BASE + "/v1/market/catalog?type=connector")
check("connector catalog lists it", conn_name.encode() in raw, f"{raw[:150]}")

status, _, raw = http("GET", BASE + f"/v1/market/connectors/{conn_name}")
detail = json.loads(raw).get("package", {}) if status == 200 else {}
check("connector install detail preserves address and transport", detail.get("url") == "https://contract.example.com/mcp/v1" and detail.get("transport") == "streamable-http", f"{status} {raw[:150]}")

status, _, raw = http("GET", BASE + f"/open/connector/{conn_name}")
check("connector portal detail 200", status == 200 and b"contract connector" in raw, f"{status} {raw[:80]}")

status, _, raw = http("GET", BASE + "/console", headers={"Cookie": console_cookie})
check("console lists connector", conn_name.encode() in raw, f"{status} {raw[:80]}")

print()
if failures:
    print(f"{len(failures)} FAILED: {failures}")
    sys.exit(1)
print("ALL PASS")
