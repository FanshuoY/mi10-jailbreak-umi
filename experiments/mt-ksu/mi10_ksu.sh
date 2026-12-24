#!/system/bin/sh
# mi10_ksu.sh — 小米10 (umi)：GhostLock 载荷 → SukiSU-Nova 内核模块 → 临时 root/su
#
# 用法：把整个 mi10-ksu 文件夹放进 /sdcard/Download/，在 MT管理器里长按
#       mi10_ksu.sh → 执行 → 选「Shizuku / shell（uid 2000）」身份。
#       （应用域 uid 10xxx 有 Seccomp 过滤，perf_event_open 会被拦，跑不了载荷）
#
# 每次开机只能跑一次；失败不要重试，重启手机后再跑。
# 模块参数带 allow_shell=1 → 跑完 shell(uid 2000) 直接可以 `su`。
# 管理器自动识别：官方 KernelSU v3.3.2（me.weishu.kernelsu）用 -ksu332.ko，
#                SukiSU-Nova（com.sukisu.nova）用原版 ko。

set -u

TAG="[mi10-ksu]"
say() { echo "$TAG $*"; }
die() { echo "$TAG [!] $*"; exit 1; }

W=/data/local/tmp/mi10
BOOT_STATE=$W/.attempted_boot_id
LOG1=/data/local/tmp/gl12.log
LOG2=/data/local/tmp/gl12.out

H_PAY=962ec40272cf7c97995b2873dc5e463b482627796f86ffd480d4b0164d64a440
H_KO_KS=e9b1cee3506fd4615b796cd7221e08f961873d7a1da8dfcf5c14ec7f05ba257f
H_KO_NV=94b9394ec0b989d815d73dd66648bd6a212a8f038c14155710eadd4dcef7de7f
H_SETUP=f4783137df4f6b4e6f2543e751491a5b1cac0a7f6b13c553c83400eb450f0a82

# ---------- 0. 找 payload 目录 ----------
SELF="$0"
BASE=""
case "$SELF" in
  */*) BASE="${SELF%/*}" ;;
esac
SRC=""
for d in "$BASE" /sdcard/Download/mi10-ksu /storage/emulated/0/Download/mi10-ksu "$W"; do
  [ -n "$d" ] || continue
  if [ -f "$d/gl12_umi_allowsh" ] && [ -f "$d/ksu-setup.sh" ]; then
    SRC="$d"; break
  fi
done
[ -n "$SRC" ] || die "找不到 payload：请把 mi10-ksu 整个文件夹放到 /sdcard/Download/mi10-ksu"
say "payload: $SRC"

# ---------- 1. 环境检查 ----------
REL=$(uname -r 2>/dev/null)
say "kernel=$REL uid=$(id -u) se=$(getenforce 2>/dev/null)"
case "$REL" in
  4.19.157-perf-g8e1dce01cadc*) ;;
  *) die "内核不是 4.19.157-perf-g8e1dce01cadc（umi）；偏移只对这一版有效，中止" ;;
esac

U=$(id -u 2>/dev/null)
if [ "$U" != "0" ] && [ "$U" != "2000" ]; then
  die "当前 uid=$U（应用域）。请在 MT管理器里选 Shizuku / shell(uid 2000) 身份执行"
fi

SC=$(grep '^Seccomp:' /proc/self/status 2>/dev/null | awk '{print $2}')
[ "$SC" = "0" ] || die "Seccomp=$SC，不是 shell 域；请用 Shizuku 身份执行"

# 模块已加载：不重复跑
if grep -q '^kernelsu ' /proc/modules 2>/dev/null; then
  say "kernelsu 模块已加载（本 boot 已有），不再跑载荷"
  say "试 su：$(su -c id 2>&1 | head -2 | tr '\n' ' ')"
  exit 0
fi

# perf_event_paranoid 必须 <= 1（perf 采样泄漏的前提）
P=$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null | tr -d ' \n')
[ -n "$P" ] || P=99
say "perf_event_paranoid=$P"
if [ "$P" -gt 1 ] 2>/dev/null; then
  echo -1 > /proc/sys/kernel/perf_event_paranoid 2>/dev/null || true
  P=$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null | tr -d ' \n')
  [ -n "$P" ] && [ "$P" -le 1 ] 2>/dev/null || die "perf_event_paranoid=$P (>1)，perf 采样会被内核拒绝。只有 root 能写这个 sysctl，解决后再跑"
fi

# 每次开机只能跑一次：用 boot_id 记已尝试
BID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d ' \n')
[ -n "$BID" ] || die "读不到 boot_id"
if [ -f "$BOOT_STATE" ] && [ "$(cat "$BOOT_STATE" 2>/dev/null)" = "$BID" ]; then
  die "本 boot($BID) 已经跑过一次载荷。同一 boot 重复利用会 panic（约第 3 发），请重启手机再跑"
fi
say "boot_id=$BID"

# ---------- 2. 管理器识别 ----------
MGR=""; KO=""; H_KO=""
if pm path me.weishu.kernelsu >/dev/null 2>&1; then
  MGR=me.weishu.kernelsu; KO=kernelsu-umi-v3.0.0-ksu332.ko; H_KO=$H_KO_KS
fi
if [ -z "$MGR" ] && pm path com.sukisu.nova >/dev/null 2>&1; then
  MGR=com.sukisu.nova; KO=kernelsu-umi-v3.0.0.ko; H_KO=$H_KO_NV
fi
if [ -z "$MGR" ]; then
  MGR=me.weishu.kernelsu; KO=kernelsu-umi-v3.0.0-ksu332.ko; H_KO=$H_KO_KS
  say "[!] 没装 KernelSU 管理器（me.weishu.kernelsu / com.sukisu.nova 都没找到）"
  say "    allow_shell=1 仍然会让 shell 直接拿到 su；管理器等装好后再打开"
fi
say "manager=$MGR ko=$KO"
[ -f "$SRC/$KO" ] || die "缺少 $SRC/$KO"

# ---------- 3. 部署到 /data/local/tmp/mi10（/sdcard 不可执行） ----------
mkdir -p "$W" || die "无法创建 $W"
if [ "$SRC" != "$W" ]; then
  for f in gl12_umi_allowsh "$KO" ksu-setup.sh; do
    cat "$SRC/$f" > "$W/$f" || die "复制 $f 失败"
  done
fi
chmod 755 "$W/gl12_umi_allowsh" "$W/ksu-setup.sh"
chmod 644 "$W/$KO"
echo "$MGR" > "$W/mgr_pkg"

sum_ok() {
  want="$1"; file="$2"
  if command -v sha256sum >/dev/null 2>&1; then
    got=$(sha256sum "$file" 2>/dev/null | awk '{print $1}')
    [ "$got" = "$want" ] || die "$file sha256 不符: $got != $want（重新拷贝文件）"
  fi
}
sum_ok "$H_PAY" "$W/gl12_umi_allowsh"
sum_ok "$H_KO"  "$W/$KO"
sum_ok "$H_SETUP" "$W/ksu-setup.sh"
say "文件校验 OK"

# SukiSU-Nova 的 ksud 有 temporary-root 子命令；自检段会顺手给 shell 授权。
# 官方 KernelSU ksud 没这个子命令 → 靠模块参数 allow_shell=1。
if [ "$MGR" = "com.sukisu.nova" ]; then : > /data/local/tmp/selftest; else rm -f /data/local/tmp/selftest; fi

# ---------- 4. 注入载荷 + 加载模块 + 跑 ksu-setup.sh ----------
echo "$BID" > "$BOOT_STATE"
rm -f "$LOG1" "$LOG2"

say "开始注入载荷：gl12_umi_allowsh sukisu ..."
cd "$W" || die "cd $W 失败"
./gl12_umi_allowsh sukisu "$W/$KO" "$W/ksu-setup.sh" > "$LOG2" 2>&1
RC=$?
say "gl12 返回码=$RC"

echo "---- gl12.out（末 25 行）----"
tail -n 25 "$LOG2" 2>/dev/null
echo "---- gl12.log（末 25 行）----"
tail -n 25 "$LOG1" 2>/dev/null

# ---------- 5. 结果 ----------
if grep -q '^kernelsu ' /proc/modules 2>/dev/null; then
  say "OK: kernelsu 模块已加载（allow_shell=1）"
  [ -x /data/adb/ksud ] && say "ksud: $(/data/adb/ksud --version 2>&1 | head -1)"
  R=$(su -c 'id; getenforce' 2>&1 | head -3 | tr '\n' ' ')
  say "su 测试: $R"
  exit 0
fi
say "[!] 模块未加载（失败）——不要重试，重启手机后再跑"
exit 1
