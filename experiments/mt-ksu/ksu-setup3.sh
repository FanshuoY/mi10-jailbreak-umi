#!/system/bin/sh
# 精简版 setup：不做 am force-stop/am start 管理器，不重抽 ksud；每步写日志 + sync
LOG=/data/local/tmp/mi10/setup3.log
: > "$LOG" 2>/dev/null
say() { echo "$(date +%H:%M:%S) $*" >> "$LOG"; sync; }

say "== start uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"
if grep -q '^kernelsu ' /proc/modules 2>/dev/null; then
    say "module: present"
else
    say "module: MISSING"
    exit 1
fi
ls -la /data/adb/ksud >> "$LOG" 2>&1; sync
say "ls done"

say "== test su"
su -c 'id; getenforce; cat /proc/self/attr/current' >> "$LOG" 2>&1
say "su rc=$?"

say "== test direct ksud"
/data/adb/ksud --version >> "$LOG" 2>&1
say "ksud rc=$?"

say "== done"
