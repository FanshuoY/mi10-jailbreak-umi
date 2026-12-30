#!/system/bin/sh
# ksu-setup.sh — 模块加载后的收尾脚本（waiter-cleanup 修复版）
#
# 与旧版（ddrfj5696 原版）唯一区别：删掉了末尾的 kill -STOP $$ 自我挂起。
# 旧版靠把本脚本冻住，让 gl12 的 wait4 永不返回、整棵进程树（含悬垂 waiter 的
# stage-W 线程）一直活着，避免退出时踩悬垂 waiter -> rb_erase_cached panic。
# 修复版 gl12 在每个 stage 收尾时已让 W 线程自己清掉 pi_blocked_on
# （stage_cleanup -> cal-ret=-110），所以本脚本正常退出 -> setuproot 退出 ->
# gl12 wait4 返回 -> main-exit 正常退出。
LOG=/data/local/tmp/mi10/setup.log
: > "$LOG" 2>/dev/null
say() { echo "$(date +%H:%M:%S) $*" >> "$LOG"; sync; }
say "== start uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"
grep -q '^kernelsu ' /proc/modules 2>/dev/null && say "module: present" || { say "module: MISSING"; exit 1; }
ls -la /data/adb/ksud >> "$LOG" 2>&1; sync
say "ls done"
say "== done (normal exit)"
exit 0
