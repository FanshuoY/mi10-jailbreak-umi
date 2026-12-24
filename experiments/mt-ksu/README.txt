mi10-ksu —— 小米10 (umi) GhostLock 载荷 → SukiSU-Nova LKM → 临时 su
====================================================================

文件
----
mi10_ksu.sh                        MT管理器里执行的入口脚本（POSIX sh，选 Shizuku/shell 身份）
gl12_umi_allowsh                   GhostLock载荷（umi 标定），sukisu 模式，insmod 参数带 allow_shell=1
kernelsu-umi-v3.0.0-ksu332.ko      SukiSU-Nova ko，已把内置管理器改成官方 KernelSU v3.3.2
                                   （包名 me.weishu.kernelsu + 其签名证书 sha256）
kernelsu-umi-v3.0.0.ko             SukiSU-Nova ko，原版内置管理器 com.sukisu.nova
ksu-setup.sh                       模块加载后的 uid 0 收尾脚本（从已装管理器 APK 抽 ksud、建 /data/adb/ksu）
gl12_umi / gl12_umi_asls etc.      旧文件，可忽略

前提（缺一不可）
----------------
1. 小米10 umi，内核 4.19.157-perf-g8e1dce01cadc（HyperOS OS1.0.7.0 / Android 13）
2. /proc/sys/kernel/perf_event_paranoid <= 1
3. 执行身份 shell（uid 2000）：MT管理器里选 Shizuku 身份；应用域 uid 10xxx 有 Seccomp 跑不了
4. 每次开机只能跑一次：失败不要重试，重启手机再来

管理器怎么选
------------
脚本自动识别已装的管理器：
  · 有 me.weishu.kernelsu（官方 KernelSU v3.3.2）→ 用 kernelsu-umi-v3.0.0-ksu332.ko
  · 有 com.sukisu.nova（SukiSU-Nova v3.0.0）  → 用 kernelsu-umi-v3.0.0.ko
  · 都没有 → 仍按官方 KernelSU 处理；allow_shell=1 让 shell 直接拿到 su

ko 的两处二进制改动（相对 alioth 原版）
-------------------------------------
1. vermagic: 4.19.157-perf-g92c089fc2d37 → 4.19.157-perf-g8e1dce01cadc（等长替换）
2. -ksu332.ko 另改：内置管理器包名 com.sukisu.nova → me.weishu.kernelsu，
   期望签名 sha256 → c371061b19d8c7d7d6133c6a9bafe198fa944e50c1b31c9d8daa8d7f1fc2d2d6
   （官方 KernelSU v3.3.2 APK 的签名证书，apksigner 实测）
模块其余部分仍是 alioth 重编译的 SukiSU-Nova v3.0.0，未按 umi kheaders 重编。

用法
----
把整个 mi10-ksu 文件夹拷到 /sdcard/Download/mi10-ksu，在 MT管理器里长按
mi10_ksu.sh → 执行 → 选 Shizuku（shell）身份。
流程：检查环境 → 复制文件到 /data/local/tmp/mi10 并校验 sha256 →
gl12_umi_allowsh sukisu <ko> ksu-setup.sh → 检查 /proc/modules →
试 su -c id。

关于 allow_shell=1
------------------
SukiSU-Nova 驱动的 __ksu_is_allow_uid_for_current() 里：allow_shell=1 时
uid 2000 直接放行（反汇编 0xbfe4 处可见）。所以模块一加载，shell 里跑
`su -c id` 就会被 sucompat 钩子重定向到 /data/adb/ksud，拿到 root。

风险
----
· 每次开机只跑一次；重复跑会 panic。
· ko 是给 alioth 编的，umi 上能不能 init_module 成功、会不会 panic 未知。
· 官方 KernelSU 管理器(v3.3.2) 对驱动版本(30000) 是否接受，未实机验证。
