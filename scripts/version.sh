#!/usr/bin/env bash
# พิมพ์เลขรุ่นของ build นี้
#   main        -> b(เลข build)-(sha 7 ตัว)          เช่น b3-ceaa132
#   branch อื่น -> (ชื่อ branch)-b(เลข build)-(sha)   เช่น try-crash-b1-2ab7735
set -euo pipefail
sha=$(git rev-parse --short=7 HEAD)
n="${BUILD_NUMBER:-0}"
branch="${BRANCH_NAME:-main}"
if [ "$branch" = "main" ]; then
  echo "b${n}-${sha}"
else
  safe=$(printf '%s' "$branch" | tr -c 'A-Za-z0-9_.-' '-' | cut -c1-40)
  echo "${safe}-b${n}-${sha}"
fi
