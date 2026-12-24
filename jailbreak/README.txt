mi10-jailbreak —— 小米10 (umi) 一键临时越狱
============================================

文件
----
mi10_jailbreak.sh     入口脚本（要用 shell 身份跑）
gl12-ndk              GhostLock 载荷（uma 偏移，NDK 构建）——提权到 uid 0
setuproot             提权后的小工具：insmod 模块 → 写 attr/current 切 u:r:ksu:s0 → 跑 ksu-setup.sh
kernelsu-umi.ko       SukiSU-Nova v3.0.0 LKM（vermagic=4.19.157-perf-g8e1dce01cadc，只认 com.sukisu.nova）
ksu-setup.sh          从管理器 APK 抽 ksud 到 /data/adb/ksud、建 /data/adb/ksu/bin

前提
----
· 小米10 umi，HyperOS OS1.0.7.0.TJBCNXM（内核 4.19.157-perf-g8e1dce01cadc）
· 已装 SukiSU-Nova v3.0.0 管理器（包名 com.sukisu.nova，签名 947ae944…）
  —— 装一次就好，重启不会掉
· 用 shell 身份运行（uid 2000，无 seccomp）：
    MT管理器：长按 mi10_jailbreak.sh → 执行 → 「使用系统环境执行」（需 Shizuku 在跑）
    adb shell：sh /sdcard/Download/mi10-jailbreak/mi10_jailbreak.sh
    Termux rish：rish -c 'sh /sdcard/Download/mi10-jailbreak/mi10_jailbreak.sh'
· 每次开机只能跑一次；失败别重试，重启手机再来
· 重启后 root 失效，再跑一遍本脚本即可

脚本会做
--------
1. 检查内核 / uid / Seccomp / perf_event_paranoid / boot_id
2. 等 load 降到 2.0 以下（最多 180 秒）
3. 把 4 个 payload 拷到 /data/local/tmp/mi10 并 sha256 校验
4. gl12-ndk rootd3 setuproot → 拿 uid 0 → 加载 kernelsu → 切 ksu 域 → ksu-setup
5. 检查 /proc/modules，试 su -c 'id; getenforce'

成功后：su -c id → uid=0(root) context=u:r:ksu:s0
