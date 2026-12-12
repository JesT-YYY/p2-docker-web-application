#!/usr/bin/env bash
# build แม่พิมพ์ counter ตามรุ่นใน .env แล้วเช็คว่าโค้ดอ่านออก
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
IMAGE="$REGISTRY/counter:$APP_VERSION"

# ห้ามเขียนทับรุ่นที่มีในคลังแล้ว (บทเรียน Day 5 Lab 4)
if curl -sf "http://$REGISTRY/v2/counter/tags/list" | grep -q "\"$APP_VERSION\""; then
  echo "ERROR: $IMAGE มีในคลังแล้ว ห้ามเขียนทับ" >&2
  exit 1
fi

docker build -t "$IMAGE" ./app

# โค้ดต้องอ่านออก (บทเรียนจาก 3.0.1 / 3.0.2)
if ! docker run --rm "$IMAGE" python -c "import ast; ast.parse(open('app.py').read())"; then
  echo "ERROR: app.py มี syntax error หยุดตรงนี้" >&2
  exit 1
fi
echo "OK: build $IMAGE แล้ว"
