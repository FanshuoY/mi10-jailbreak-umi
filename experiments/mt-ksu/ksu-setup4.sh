#!/system/bin/sh
# 精简 setup，末尾长睡：让持有 init_cred 的进程树别退出（防 exit_creds 递减 usage 触发 panic）
LOG=/data/local/tmp/mi10/setup4.log
: > "$LOG" 2>/dev/null
say() { echo "$(date +%H:%M:%S) $*" >> "$LOG"; sync; }
say "== start uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"
grep -q '^kernelsu ' /proc/modules 2>/dev/null && say "module: present" || { say "module: MISSING"; exit 1; }
ls -la /data/adb/ksud >> "$LOG" 2>&1; sync
say "ls done"
say "== sleep 1800 (keep process tree alive)"
sleep 1800
say "== sleep done"
