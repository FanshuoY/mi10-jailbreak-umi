#!/system/bin/sh
# gl12-ndk rootd3 root 子进程（uid 0, u:r:kernel:s0, SELinux permissive）:
#   insmod ksu (allow_shell=1) -> 立刻用 mksh 内建 print 写 attr/current 切 u:r:ksu:s0
#   -> 再跑 ksu-setup.sh（会从 KernelSU 管理器 APK 抽 ksud 到 /data/adb/ksud）
LOG=/data/local/tmp/mi10/root_cmd.out
exec >>"$LOG" 2>&1
echo "== start $(date) boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
id 2>&1
echo "uid=$(id -u) se=$(getenforce 2>/dev/null) ctx=$(cat /proc/self/attr/current 2>/dev/null)"

TXT=$(grep -o 'text=0x[0-9a-f]*' /data/local/tmp/gl12.log 2>/dev/null | tail -1 | cut -d= -f2)
echo "text=$TXT"
if [ -z "$TXT" ]; then echo NO_TEXT; exit 1; fi
T=${TXT#0x}
HI=${T%????????}
LO=${T#????????}
NEW=$(printf '%08x' $((0x$LO + 0x1235e0)) 2>/dev/null)
NEW=${NEW#????????}
KLN="0x$HI$NEW"
echo "kln=$KLN"

echo "== insmod"
/system/bin/insmod /data/local/tmp/mi10/k.ko "kln=$KLN" level=3 allow_shell=1
echo "insmod_rc=$?"

# ---- 以下只用 mksh 内建（模块 init 会恢复 enforcing，普通外部命令可能不可用）----
echo "== setcon"
print -n 'u:r:ksu:s0' > /proc/self/attr/current 2>/dev/null || echo -n 'u:r:ksu:s0' > /proc/self/attr/current
echo "setcon_rc=$?"
echo "ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"

echo "== modules"
grep '^kernelsu ' /proc/modules 2>/dev/null || echo NO_MODULE

echo "== ksu-setup.sh"
/system/bin/sh /data/local/tmp/mi10/ksu-setup.sh
echo "setup_rc=$?"

echo "== after"
id 2>&1
ls -la /data/adb/ksu /data/adb/ksud 2>&1 | head
su -c 'id; cat /proc/self/attr/current; getenforce' 2>&1 | head -5
echo "== done"
