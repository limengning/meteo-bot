#!/usr/bin/env bash
# Nacos 3.3 Skill 全链路冒烟：init admin -> login -> upload -> submit -> pipeline -> publish -> download
# 用法: bash smoke-skill.sh [console_url] [server_url]
#   默认 CONSOLE=http://127.0.0.1:8080  SERVER=http://127.0.0.1:8848
# 环境变量: NACOS_USER(默认 nacos) NACOS_PASSWORD(默认 DevNacos2026) NACOS_ADMIN_PW(首次初始化用，默认同 NACOS_PASSWORD)
set -u
CONSOLE="${1:-http://127.0.0.1:8080}"
SERVER="${2:-http://127.0.0.1:8848}"
NACOS_USER="${NACOS_USER:-nacos}"
NACOS_PASSWORD="${NACOS_PASSWORD:-DevNacos2026}"
PW="${NACOS_ADMIN_PW:-$NACOS_PASSWORD}"
ART="$(mktemp -d)"
trap 'rm -rf "$ART"' EXIT
PASS=0; FAIL=0
check() { if [ "$1" = "0" ]; then echo "[PASS] $2"; PASS=$((PASS+1)); else echo "[FAIL] $2 -- $3"; FAIL=$((FAIL+1)); fi }

# 1. init admin（幂等：409=已存在）
curl -s -X POST "$SERVER/nacos/v3/auth/user/admin" --data-urlencode "password=$PW" -o "$ART/init.json" || true
echo "init resp: $(head -c 120 "$ART/init.json" 2>/dev/null)"

# 2. login
LOGIN=$(curl -s -X POST "$SERVER/nacos/v3/auth/user/login" --data-urlencode "username=$NACOS_USER" --data-urlencode "password=$NACOS_PASSWORD")
TOKEN=$(echo "$LOGIN" | python -c "import json,sys; print(json.load(sys.stdin).get('accessToken',''))" 2>/dev/null)
[ -n "$TOKEN" ]; check $? "login got accessToken" "$LOGIN"
AUTHH="accessToken: $TOKEN"

# 3. build test skill zip（Windows/Linux 通用：纯 python）
mkdir -p "$ART/skill-demo/scripts"
cat > "$ART/skill-demo/SKILL.md" <<'EOF'
---
name: demo-weather-tip
description: 演示技能：输出天气提示模板
---
# 天气提示技能
当用户询问天气时，输出一段友好的天气提示模板，并调用 scripts/tip.sh 生成正文。
EOF
cat > "$ART/skill-demo/scripts/tip.sh" <<'EOF'
echo "今天天气不错，适合出门散步。"
EOF
python - "$ART" <<'PYEOF'
import os, sys, zipfile
art = sys.argv[1].replace('\\', '/')
base = art + '/skill-demo'
with zipfile.ZipFile(art + '/skill-demo.zip', 'w') as z:
    for r, _, fs in os.walk(base):
        for f in fs:
            p = os.path.join(r, f)
            z.write(p, os.path.relpath(p, base))
PYEOF
[ -f "$ART/skill-demo.zip" ]; check $? "build skill zip" "zip missing"

# 3.5 清理同名旧技能，保证可重复执行
curl -s -H "$AUTHH" -X DELETE "$CONSOLE/v3/console/ai/skills?namespaceId=public&skillName=demo-weather-tip" >/dev/null

# 4. upload（注意：参数只能 multipart form 传一次；uploadAction 合法值是 CREATE_DRAFT，官方文档示例 CREATE 是错的）
UP=$(curl -s -H "$AUTHH" -X POST "$CONSOLE/v3/console/ai/skills/upload" -F "file=@$ART/skill-demo.zip" -F "namespaceId=public" -F "targetVersion=0.1.0" -F "commitMsg=smoke" -F "uploadAction=CREATE_DRAFT" -F "overwrite=true")
echo "upload: $(echo "$UP" | head -c 150)"
echo "$UP" | grep -q '"code":0'; check $? "upload zip" "$UP"

# 5. submit（Pipeline 默认启用，skill-scanner 约需 10s）
SUB=$(curl -s -H "$AUTHH" -X POST "$CONSOLE/v3/console/ai/skills/submit" -d "namespaceId=public&skillName=demo-weather-tip&version=0.1.0")
echo "submit: $(echo "$SUB" | head -c 150)"
echo "$SUB" | grep -q '"code":0'; check $? "submit review" "$SUB"

DET=""
for i in $(seq 1 30); do
  DET=$(curl -s -H "$AUTHH" "$CONSOLE/v3/console/ai/skills?namespaceId=public&skillName=demo-weather-tip")
  echo "$DET" | grep -q 'APPROVED' && break
  sleep 3
done
echo "$DET" | grep -q 'APPROVED'; check $? "pipeline approved" "$(echo "$DET" | head -c 150)"

# 6. publish
PUB=$(curl -s -H "$AUTHH" -X POST "$CONSOLE/v3/console/ai/skills/publish" -d "namespaceId=public&skillName=demo-weather-tip&version=0.1.0")
echo "publish: $(echo "$PUB" | head -c 150)"
echo "$PUB" | grep -q '"code":0'; check $? "publish online" "$PUB"

# 6.5 公开可见
curl -s -H "$AUTHH" -X PUT "$CONSOLE/v3/console/ai/skills/scope" -d 'namespaceId=public&skillName=demo-weather-tip&scope=PUBLIC' >/dev/null

# 7. client 下载 + UTF-8 回读
curl -s -H "$AUTHH" "$SERVER/nacos/v3/client/ai/skills?name=demo-weather-tip" -o "$ART/downloaded.zip" -w ""
head -c 2 "$ART/downloaded.zip" | grep -q "PK"; check $? "download zip via client api" "$(head -c 80 "$ART/downloaded.zip")"
python - "$ART" <<'PYEOF'
import sys, zipfile
art = sys.argv[1].replace('\\', '/')
z = zipfile.ZipFile(art + '/downloaded.zip')
n = z.namelist()
print('zip entries:', n)
content = z.read([x for x in n if x.endswith('SKILL.md')][0]).decode('utf-8')
assert '演示' in content, 'UTF-8 round-trip failed'
print('UTF-8 round-trip OK')
PYEOF
check $? "zip contains SKILL.md + UTF-8 round-trip" "see above"

echo "== RESULT: PASS=$PASS FAIL=$FAIL =="
exit $FAIL
