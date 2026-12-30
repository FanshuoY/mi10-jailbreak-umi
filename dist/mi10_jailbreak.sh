#!/system/bin/sh
# mi10_jailbreak.sh — 小米10 (umi) 一键临时越狱
#   GhostLock(CVE-2026-43499) -> uid 0 -> SukiSU-Nova LKM -> su
#
# 运行身份必须是无 seccomp 的 uid 2000 shell：
#   · MT管理器：长按本脚本 → 执行 → 「使用系统环境执行」（Shizuku 已授权时）
#   · adb shell：sh /sdcard/Download/mi10-jailbreak/mi10_jailbreak.sh
#   · Termux rish：rish -c 'sh /sdcard/Download/mi10-jailbreak/mi10_jailbreak.sh'
#
# 每次开机只能跑一次；失败不要重试，重启手机再跑。
# 重启后 root 消失，重开无线调试/Shizuku 后再跑一遍即可。

set -u

TAG="[mi10-jailbreak]"
say() { echo "$TAG $*"; }
die() { echo "$TAG [!] $*"; exit 1; }

W=/data/local/tmp/mi10
STATE=$W/.attempted_boot_id
P_GL12_SHA=a214b06f3a440041e96e2b86734edfc5e97b937f74b90b62e3fdbd39f983f578
P_SETUP_SHA=caa360747bb3e8e236d54f0cd1587391b6596cbf518acddc1a69da6edaf9084c
P_KO_SHA=94b9394ec0b989d815d73dd66648bd6a212a8f038c14155710eadd4dcef7de7f
P_KSC_SHA=cc656731dcd60232d5c1b8c5649bb37235c0f8815f9bf969c5cfee3040a9bf6d

# ---------- 0. 找 payload 目录 ----------
SELF="$0"
DIR="${SELF%/*}"
[ "$DIR" = "$SELF" ] && DIR="."
if [ ! -f "$DIR/gl12-ndk" ]; then
    for d in /sdcard/Download/mi10-jailbreak /storage/emulated/0/Download/mi10-jailbreak /sdcard/Download/mi10-ksu; do
        [ -f "$d/gl12-ndk" ] && { DIR="$d"; break; }
    done
fi
[ -f "$DIR/gl12-ndk" ] || die "找不到 payload 目录（应含 gl12-ndk / setuproot / k.ko / ksu-setup.sh）"
say "payload: $DIR"

# ---------- 1. 环境检查 ----------
REL=$(uname -r 2>/dev/null)
say "kernel=$REL uid=$(id -u) se=$(getenforce 2>/dev/null)"
case "$REL" in
    4.19.157-perf-g8e1dce01cadc*) ;;
    *) die "内核不是 4.19.157-perf-g8e1dce01cadc（umi）；偏移只对这一版有效，中止" ;;
esac

U=$(id -u 2>/dev/null)
[ "$U" = "0" ] || [ "$U" = "2000" ] || die "当前 uid=$U，请在 MT管理器里用「使用系统环境执行」(Shizuku) 或 adb shell 运行"
SC=$(grep '^Seccomp:' /proc/self/status 2>/dev/null | awk '{print $2}')
[ "$SC" = "0" ] || die "Seccomp=$SC，不是 shell 域；请用 Shizuku / adb shell 运行"

# 已经越狱：不重复跑
if grep -q '^kernelsu ' /proc/modules 2>/dev/null; then
    say "kernelsu 模块已加载（本 boot 已越狱）"
    say "su -c id -> $(su -c id 2>&1 | head -1)"
    exit 0
fi

# 管理器（SukiSU-Nova，模块按签名 crown 的就是它）
if ! pm path com.sukisu.nova >/dev/null 2>&1; then
    die "没装 SukiSU-Nova 管理器 (com.sukisu.nova)；先装 SukiSU_Nova_v3.0.0_35000 APK 再来"
fi

# perf_event_paranoid <= 1
P=$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null | tr -d ' \n')
[ -n "$P" ] || P=99
say "perf_event_paranoid=$P"
if [ "$P" -gt 1 ] 2>/dev/null; then
    echo -1 > /proc/sys/kernel/perf_event_paranoid 2>/dev/null || true
    P=$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null | tr -d ' \n')
    [ -n "$P" ] && [ "$P" -le 1 ] 2>/dev/null || die "perf_event_paranoid=$P (>1)，perf 采样被拒；重启后试试，或先解决它"
fi

# 每次开机只能跑一次
BID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d ' \n')
[ -n "$BID" ] || die "读不到 boot_id"
if [ -f "$STATE" ] && [ "$(cat "$STATE" 2>/dev/null)" = "$BID" ]; then
    die "本 boot ($BID) 已经跑过一次；同一 boot 重复跑会 panic，请重启手机再跑"
fi
say "boot_id=$BID"

# 负载：< 2.0 再跑（最多等 180 秒）
i=0
while [ $i -lt 18 ]; do
    L=$(cut -d' ' -f1 /proc/loadavg 2>/dev/null)
    if awk -v l="$L" 'BEGIN{exit !(l+0 < 2.0)}' 2>/dev/null; then break; fi
    say "load=$L，等降到 2.0 以下…（$((i*10))s）"
    sleep 10
    i=$((i+1))
done
say "load=$(cut -d' ' -f1 /proc/loadavg 2>/dev/null)"

# ---------- 2. 部署 payload 到 /data/local/tmp/mi10 ----------
mkdir -p "$W" || die "无法创建 $W"
for f in gl12-ndk setuproot ksu-setup.sh; do
    src="$DIR/$f"
    [ -e "$src" ] || die "缺少文件 $src"
    cat "$src" > "$W/$f" || die "复制 $f 失败"
done
# setuproot 固定读 /data/local/tmp/mi10/k.ko：直接把 kernelsu-umi.ko 落盘成 k.ko，不保留冗余副本
[ -e "$DIR/kernelsu-umi.ko" ] || die "缺少文件 $DIR/kernelsu-umi.ko"
cat "$DIR/kernelsu-umi.ko" > "$W/k.ko" || die "复制 k.ko 失败"
rm -f "$W/kernelsu-umi.ko"
chmod 755 "$W/gl12-ndk" "$W/setuproot" "$W/ksu-setup.sh"
chmod 644 "$W/k.ko"
echo -n com.sukisu.nova > "$W/mgr_pkg"

if command -v sha256sum >/dev/null 2>&1; then
    for pair in "gl12-ndk:$P_GL12_SHA" "setuproot:$P_SETUP_SHA" "k.ko:$P_KO_SHA" "ksu-setup.sh:$P_KSC_SHA"; do
        f=${pair%%:*}; want=${pair#*:}
        got=$(sha256sum "$W/$f" 2>/dev/null | awk '{print $1}')
        [ "$got" = "$want" ] || die "$W/$f sha256 不符（$got）；拷贝损坏，重拷再试"
    done
    say "文件 sha256 校验 OK"
fi

# ---------- 3. 开跑 ----------
echo "$BID" > "$STATE"   # 动手前先记，哪怕 panic 也不许本 boot 再跑
rm -f /data/local/tmp/gl12.log /data/local/tmp/gl12.out
rm -f "$W/setuproot.out"

say "开始：gl12-ndk rootd3 setuproot （后台跑，约 20~40 秒）"
cd "$W" || die "cd $W 失败"
# 后台跑：修复版 gl12 会在 setuproot 完成后自行正常退出（无需再 STOP 保活）
(./gl12-ndk rootd3 "$W/setuproot" </dev/null >/dev/null 2>&1 &)
sleep 2
say "已后台启动"

# 等 setuproot 把模块装好、ksud 建好（最多 15 秒）
j=0
while [ $j -lt 15 ]; do
    grep -q '^kernelsu ' /proc/modules 2>/dev/null && break
    sleep 1
    j=$((j+1))
done

# 等 gl12 自己走完 main-exit（修复版会正常退出，最多等 10 秒）
k=0
while [ $k -lt 10 ]; do
    grep -q 'main-exit' /data/local/tmp/gl12.log 2>/dev/null && break
    sleep 1
    k=$((k+1))
done
echo "---- cleanup 校验（修复版应有 3 个 cal-ret=-110） ----"
grep 'cal-ret=' /data/local/tmp/gl12.log 2>/dev/null
echo "---- gl12 最后几步 ----"
tail -n 12 /data/local/tmp/gl12.log 2>/dev/null
echo "---- setuproot 输出 ----"
tail -n 20 "$W/setuproot.out" 2>/dev/null

# ---------- 4. 结果 ----------
if grep -q '^kernelsu ' /proc/modules 2>/dev/null; then
    say "OK: kernelsu 模块已加载"
    sleep 2
    R=$(su -c 'id; getenforce' 2>&1 | head -3 | tr '\n' ' ')
    say "su 测试: $R"
    say "SukiSU-Nova 管理器已装好，打开它即可管理 su / 模块；重启后 root 失效，重新跑本脚本"
    exit 0
fi
say "[!] 没成功（模块没加载）——不要重试，重启手机后再跑"
exit 1
