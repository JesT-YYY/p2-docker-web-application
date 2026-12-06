#!/usr/bin/env bash
# เช็คว่าระบบตอบถูกต้องหลัง deploy  ผ่านหมด = exit 0
set -uo pipefail
URL="${1:-http://localhost:8080}"
fail=0

check() {
  local name="$1" want="$2" path="$3" got
  got=$(curl -s -o /dev/null -w '%{http_code}' "$URL$path")
  if [ "$got" = "$want" ]; then
    echo "PASS  $name ($got)"
  else
    echo "FAIL  $name (ได้ $got ต้องได้ $want)"
    fail=1
  fi
}

check "nginx health" 200 /nginx-health
check "app health"   200 /health
check "หน้าแรก"      200 /

a=$(curl -s "$URL/" | grep -o 'visits=[0-9]*' | cut -d= -f2)
b=$(curl -s "$URL/" | grep -o 'visits=[0-9]*' | cut -d= -f2)
if [ -n "$a" ] && [ "$b" = "$((a + 1))" ]; then
  echo "PASS  นับเพิ่ม ($a -> $b)"
else
  echo "FAIL  นับเพิ่ม ($a -> $b)"
  fail=1
fi

echo "เวอร์ชัน: $(curl -s "$URL/" | cut -d'|' -f2)"
[ "$fail" = 0 ] && echo "ผลรวม: ผ่าน" || echo "ผลรวม: ไม่ผ่าน"
exit "$fail"
