#!/usr/bin/env bash
# สแกนช่องโหว่: เก็บรายงาน HIGH + CRITICAL ไว้ที่ reports/trivy.txt แต่หยุดเฉพาะเมื่อเจอ CRITICAL
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
IMAGE="$REGISTRY/counter:$APP_VERSION"
mkdir -p reports

# ทุก build ใช้ cache ของ Trivy ก้อนเดียวกัน ให้สแกนได้ทีละงาน ไม่อย่างนั้นชนกัน
exec 9>"/tmp/p2-trivy-$(id -u).lock"
flock 9

trivy() {
  docker run --rm -v "$PWD":/work -v trivycache:/root/.cache aquasec/trivy:0.69.3 "$@"
}

docker save "$IMAGE" -o scan.tar
trap 'rm -f scan.tar' EXIT

trivy image --input /work/scan.tar --scanners vuln --severity HIGH,CRITICAL --quiet > reports/trivy.txt
cat reports/trivy.txt

if ! trivy image --input /work/scan.tar --scanners vuln --severity CRITICAL --exit-code 1 --quiet > /dev/null; then
  echo "ERROR: เจอช่องโหว่ CRITICAL หยุดตรงนี้ (ดู reports/trivy.txt)" >&2
  exit 1
fi
echo "OK: ไม่เจอ CRITICAL"
