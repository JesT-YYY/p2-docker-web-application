#!/usr/bin/env bash
# แกล้งระบบ 2 แบบ แล้ววัดว่ารู้ตัวและฟื้นเร็วแค่ไหน (นับจากเวลาที่เกิดเหตุ)
set -uo pipefail
cd "$(dirname "$0")/.."
URL=http://localhost:8080

health_of() { docker inspect -f '{{.State.Health.Status}}' "p2-$1-1" 2>/dev/null; }

wait_health() {   # wait_health <service> <สถานะที่รอ> <เวลาเกิดเหตุ> -> วินาทีนับจากเกิดเหตุ
  while true; do
    [ "$(health_of "$1")" = "$2" ] && { echo "$(( $(date +%s) - $3 ))"; return 0; }
    [ $(( $(date +%s) - $3 )) -ge 120 ] && { echo "เกิน 120"; return 1; }
    sleep 1
  done
}

visits() { curl -s "$URL/" | grep -o 'visits=[0-9]*' | cut -d= -f2; }

echo "== 1) database ล่ม"
before=$(visits)
docker compose stop redis >/dev/null
t0=$(date +%s); echo "$(date +%T) ปิด redis แล้ว"
echo "ผู้ใช้เห็น: หน้าแรก $(curl -s -o /dev/null -w '%{http_code} หลังรอ %{time_total} วินาที' "$URL/")"
echo "counter เป็น unhealthy ใน $(wait_health counter unhealthy "$t0") วินาทีหลังล่ม ($(date +%T))"
docker compose start redis >/dev/null
t1=$(date +%s); echo "$(date +%T) เปิด redis แล้ว"
echo "counter กลับมา healthy ใน $(wait_health counter healthy "$t1") วินาทีหลังเปิด redis ($(date +%T))"
echo "ข้อมูล: ก่อนล่ม visits=$before หลังฟื้น visits=$(visits)"

echo "== 2) แอปพัง"
r0=$(docker inspect -f '{{.RestartCount}}' p2-counter-1)
t2=$(date +%s)
curl -s -o /dev/null "$URL/crash"
while [ "$(docker inspect -f '{{.RestartCount}}' p2-counter-1)" = "$r0" ]; do sleep 1; done
wait_health counter healthy "$t2" >/dev/null
echo "restart $r0 -> $(docker inspect -f '{{.RestartCount}}' p2-counter-1)  ฟื้นจนใช้งานได้ใน $(( $(date +%s) - t2 )) วินาที"
echo "หน้าแรกหลังฟื้น: $(curl -s -o /dev/null -w '%{http_code}' "$URL/")"
