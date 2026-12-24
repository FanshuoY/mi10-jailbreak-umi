#!/system/bin/sh
# ksu-setup-final.sh — 模块加载后收尾；末尾 kill -STOP $$ 自我挂起，
# 让 gl12 的 wait4 永远不返回、进程树（含悬垂 waiter 的线程）活着 → 不触发 exit 清理崩溃
LOG=/data/local/tmp/mi10/setup.log
: > "$LOG" 2>/dev/null
say() { echo "$(date +%H:%M:%S) $*" >> "$LOG"; sync; }
say "== start uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"
grep -q '^kernelsu ' /proc/modules 2>/dev/null && say "module: present" || { say "module: MISSING"; exit 1; }
ls -la /data/adb/ksud >> "$LOG" 2>&1; sync
say "ls done"
say "== STOP self to keep process tree alive"
kill -STOP $$
