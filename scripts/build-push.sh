#!/usr/bin/env bash
# build -> scan -> push แม่พิมพ์ counter ตามรุ่นใน .env
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
IMAGE="$REGISTRY/counter:$APP_VERSION"

# 1) ห้ามเขียนทับรุ่นที่มีในคลังแล้ว (บทเรียน Day 5 Lab 4)
if curl -sf "http://$REGISTRY/v2/counter/tags/list" | grep -q "\"$APP_VERSION\""; then
  echo "ERROR: $IMAGE มีในคลังแล้ว ห้ามเขียนทับ ให้เพิ่มเลขรุ่นใน .env" >&2
  exit 1
fi

# 2) build
docker build -t "$IMAGE" ./app

# 2.5) โค้ดต้องอ่านออก ไม่อย่างนั้นแอปพังตั้งแต่เปิด (บทเรียนจาก 3.0.1 / 3.0.2)
if ! docker run --rm "$IMAGE" python -c "import ast; ast.parse(open('app.py').read())"; then
  echo "ERROR: app.py มี syntax error ไม่ push" >&2
  exit 1
fi

# 3) scan: เจอ CRITICAL = หยุด ไม่ push
docker save "$IMAGE" -o scan.tar
if ! docker run --rm -v "$PWD":/work -v trivycache:/root/.cache \
     aquasec/trivy:0.69.3 image --input /work/scan.tar \
     --scanners vuln --severity CRITICAL --exit-code 1 --quiet; then
  rm -f scan.tar
  echo "ERROR: เจอช่องโหว่ CRITICAL ไม่ push" >&2
  exit 1
fi
rm -f scan.tar

# 4) push
docker push "$IMAGE"
echo "OK: push $IMAGE แล้ว"
