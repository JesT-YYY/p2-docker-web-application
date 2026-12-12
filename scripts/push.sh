#!/usr/bin/env bash
# ส่งแม่พิมพ์ที่ผ่านทุกด่านแล้วเข้าคลัง
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
IMAGE="$REGISTRY/counter:$APP_VERSION"
docker push "$IMAGE"
echo "OK: push $IMAGE แล้ว"
