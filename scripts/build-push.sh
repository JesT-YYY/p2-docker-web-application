#!/usr/bin/env bash
# ทางสำรองตอน Jenkins ล่ม: ทำด่านเดียวกับ pipeline ตามลำดับเดิม แล้วค่อย push
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
./scripts/scan.sh
./scripts/pretest.sh
./scripts/push.sh
