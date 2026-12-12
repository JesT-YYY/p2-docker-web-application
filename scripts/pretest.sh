#!/usr/bin/env bash
# ทดสอบแม่พิมพ์ใหม่ในชุดแยก ก่อนแตะระบบจริง
#   ใช้ compose.yaml ตัวเดียวกับของจริง (mem_limit, healthcheck, env เหมือนกัน) แต่คนละ project
#   เปิดแค่ counter + redis ไม่มี nginx จึงไม่ชนประตู 8080 และไม่ยุ่งกับ volume ของจริง
set -uo pipefail
cd "$(dirname "$0")/.."
source .env

ID=$(printf 'pt-%s' "${BUILD_TAG:-manual-$$}" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9_-' '-')
dc() { docker compose -p "$ID" "$@"; }
cleanup() { dc unpause redis >/dev/null 2>&1; dc down -v --remove-orphans >/dev/null 2>&1; }
trap cleanup EXIT
trap 'exit 1' INT TERM

fail=0
pass() { echo "PASS  $*"; }
bad()  { echo "FAIL  $*"; fail=1; }

# เรียก path ในกล่อง counter แล้วพิมพ์ HTTP status (000 = เรียกไม่ได้เลย)
status() {
  dc exec -T counter python -c "
import sys, urllib.request as u, urllib.error as e
try:
    print(u.urlopen('http://localhost:5000' + sys.argv[1], timeout=60).status)
except e.HTTPError as x:
    print(x.code)
except Exception:
    print('000')" "$1" 2>/dev/null || echo 000
}
# เรียก path แล้วพิมพ์เนื้อหา
body() {
  dc exec -T counter python -c "
import sys, urllib.request as u
sys.stdout.write(u.urlopen('http://localhost:5000' + sys.argv[1], timeout=5).read().decode())" "$1" 2>/dev/null
}

echo "ชุดทดสอบ: $ID   แม่พิมพ์: $REGISTRY/counter:$APP_VERSION"

# 1) เปิดได้และ healthy ภายใต้ข้อจำกัดเดียวกับของจริง
if dc up -d --wait --wait-timeout 60 counter; then
  pass "เปิดได้และ healthy"
else
  bad "เปิดไม่ขึ้น หรือไม่ healthy ภายใน 60 วินาที"
  dc ps -a
  dc logs --tail 30 counter
  echo "ผลรวม pretest: ไม่ผ่าน"
  exit 1
fi

# 1.5) ใส่ข้อมูลตัวอย่างให้หน้าตาเหมือนของจริง (ของจริงมี visits เป็นตัวเลขอยู่แล้ว)
dc exec -T redis redis-cli set visits 100 >/dev/null

# 2) หน้าแรกตอบ 200 และเลขรุ่นตรงกับที่ build
got=$(status /)
if [ "$got" = 200 ]; then pass "หน้าแรก ($got)"; else bad "หน้าแรก (ได้ $got ต้องได้ 200)"; fi
case "$(body /)" in
  *"| $APP_VERSION |"*) pass "เลขรุ่นตรง ($APP_VERSION)" ;;
  *) bad "เลขรุ่นไม่ตรง หรืออ่านหน้าแรกไม่ได้" ;;
esac

# 3) นับเพิ่มทีละ 1
a=$(body / | grep -o 'visits=[0-9]*' | cut -d= -f2)
b=$(body / | grep -o 'visits=[0-9]*' | cut -d= -f2)
if [ -n "$a" ] && [ "$b" = "$((a + 1))" ]; then pass "นับเพิ่ม ($a -> $b)"; else bad "นับเพิ่ม ($a -> $b)"; fi

# 4) redis ค้าง: /health ต้องตอบ 503 และแอปต้องไม่ตาย
dc pause redis >/dev/null 2>&1
got=$(status /health)
if [ "$got" = 503 ]; then pass "redis ค้าง /health ตอบ 503"; else bad "redis ค้าง /health ได้ $got ต้องได้ 503"; fi
if [ "$(docker inspect -f '{{.State.Running}}' "$ID-counter-1" 2>/dev/null)" = true ]; then
  pass "redis ค้างแล้วแอปยังไม่ตาย"
else
  bad "redis ค้างแล้วแอปตาย"
fi

if [ "$fail" = 0 ]; then
  echo "ผลรวม pretest: ผ่าน"
else
  echo "ผลรวม pretest: ไม่ผ่าน"
  dc logs --tail 20 counter
fi
exit "$fail"
