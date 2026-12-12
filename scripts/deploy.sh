#!/usr/bin/env bash
# deploy รุ่นใน .env แล้ว smoke test
# ถ้าไม่ผ่าน ย้อนกลับเป็นรุ่นที่ผู้ใช้ใช้อยู่ก่อนหน้าเอง แล้วจบด้วย exit 1 (build ต้องแดง)
set -uo pipefail
cd "$(dirname "$0")/.."
source .env

PREV=$(docker inspect -f '{{.Config.Image}}' p2-counter-1 2>/dev/null | sed 's/.*://')
echo "$(date +%T) ก่อน deploy ผู้ใช้ใช้รุ่น: ${PREV:-ไม่มี}"
echo "$(date +%T) deploy: $APP_VERSION"

if docker compose up -d --wait --wait-timeout 60 && ./scripts/smoke-test.sh; then
  echo "$(date +%T) OK: ผู้ใช้ได้ $APP_VERSION แล้ว"
  exit 0
fi

echo "$(date +%T) FAIL: $APP_VERSION ไม่ผ่าน" >&2
if [ -z "$PREV" ] || [ "$PREV" = "$APP_VERSION" ]; then
  echo "ERROR: ไม่มีรุ่นก่อนหน้าให้ย้อน ต้องมีคนเข้ามาดู" >&2
  exit 1
fi

echo "$(date +%T) ROLLBACK: ย้อนกลับเป็น $PREV" >&2
if APP_VERSION="$PREV" docker compose up -d --wait --wait-timeout 60 && ./scripts/smoke-test.sh; then
  echo "$(date +%T) ROLLBACK OK: ผู้ใช้กลับไปใช้ $PREV แล้ว" >&2
else
  echo "$(date +%T) ROLLBACK FAIL: ย้อนแล้วก็ยังไม่ผ่าน ต้องมีคนเข้ามาดู" >&2
fi
exit 1
