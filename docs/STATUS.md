# 各文件状态说明（2026-12-24 深夜实测）

图例：✅ 能用（真机验证过） / ⚠️ 半成品或有缺陷 / ❌ 不能用（实测失败/已废弃）

## 一、最终可用（jailbreak/ 与 apk/）

| 文件 | 状态 | 说明 |
|---|---|---|
| `jailbreak/mi10_jailbreak.sh` | ✅ | 一键脚本。2026-12-25 00:30 通过 APK 在全新开机上跑通（等 load 降到 2.0 → 推 payload → 跑 gl12 → 校验 → su 测试）。注意：`load` 判断用 `awk` 比较浮点，修过 1.81 被误判成 181 的坑 |
| `jailbreak/gl12-ndk` | ✅ | umi 的 GhostLock 载荷，NDK r29 编译（带 debug info，2.1MB）。提权链 r1/r2/r3 全部 verified；源码来自 LeslieChou7/GhostLock-umi-mi10 |
| `jailbreak/setuproot` | ✅ | 原创 C 工具（setuproot5.c）。读 gl12.log 的 text → 算 kln（`text + 0x1235e0`）→ 读 ko + `init_module` → **`open(O_WRONLY)` 写 `/proc/self/attr/current` 切 `u:r:ksu:s0`**（不用 mksh 重定向，避开 O_TRUNC/权限问题）→ exec ksu-setup.sh。附带先把上一轮 pstore 导出到 `pstore_dump.bin` |
| `jailbreak/kernelsu-umi.ko` | ✅ | SukiSU-Nova v3.0.0 LKM（vermagic `4.19.157-perf-g8e1dce01cadc`，认 `com.sukisu.nova` / 签名 `947ae944…`）。⚠️ 是 alioth 的 ko 等长改 vermagic 得来，未按 umi kheaders 重编 |
| `jailbreak/ksu-setup.sh` | ✅ | 精简版收尾：查模块在 → 查 `/data/adb/ksud` → **`kill -STOP $$` 自我挂起**保活。这是修复「成功之后进程退出 → rb_erase_cached panic」的关键 |
| `apk/mi10-jailbreak.apk` | ✅ | `cn.eta.mi10jb` v1.1（vc2）。Shizuku UserService 拿 shell 身份 → 推 assets 里 5 个载荷到 `/data/local/tmp/mi10-jb` → 跑 mi10_jailbreak.sh → 显示日志。真机验证：新开机点「开始越狱」→ ~2 分钟后 root 成功 |
| `apk/` 源码 | ✅ | `RunActivity.java` + `ShellService.java`。要点：manifest 必须声明 `moe.shizuku.manager.permission.API_V23`，否则 Shizuku 服务器不给发 binder；`ShizukuProvider` 用 authority `${applicationId}.shizuku` |

## 二、实验产物（experiments/）—— 大部分不能用

| 文件 | 状态 | 说明 |
|---|---|---|
| `experiments/gl12_umi` | ❌ | 用 alioth 的 gl12.c 移植到 umi 的版本（改 OFF_SCHEDULE/OFF_SYS_GETUID/hot/win）。真机在 `r1-start` 之后 stage 里 panic（`rb_erase_cached` → `remove_waiter`）——**偏移/栈几何不对，别用** |
| `experiments/gl12_umi_allowsh` | ❌ | 同上，insmod 参数里加了 `allow_shell=1` 重编译。同样在 r1 阶段崩，没用上 |
| `experiments/kernelsu-umi-v3.0.0.ko` | ⚠️ | 从 alioth SukiSU-Nova ko 等长改 vermagic 的原版（认 com.sukisu.nova）。加载成功过；是最终可用 ko 的前身 |
| `experiments/kernelsu-umi-v3.0.0-ksu332.ko` | ⚠️ | 又把内置管理器包名改成 `me.weishu.kernelsu` + 官方 KernelSU v3.3.2 证书 hash。insmod 成功、模块 Live，但官方 v3.3.2 管理器与驱动(version 30000)是否兼容**未验证**；后来改用 nova 管理器就没再用它 |
| `experiments/mt-ksu/mi10_ksu.sh` | ❌ | 第一版「MT管理器 + Shizuku 身份」脚本：按 com.sukisu.nova 写、用 gl12_umi_allowsh。在 MT管理器里没有「选身份」选项，Shell You 也没走 Shizuku，没成功运行过 |
| `experiments/mt-ksu/mi10_ksu_one.sh` | ❌ | 把 4 个载荷 base64+gzip 内嵌进脚本的单文件版（726KB）。同样基于坏掉的 gl12_umi，连带 `rm -f setuproot.out` 碰到坏 inode 报错，未成功过 |
| `experiments/mt-ksu/root_cmd.sh` | ❌ | 早期「gl12 rootd3 的 root 子进程里 insmod + 切域」的 shell 版本。三个坑：① `grep kallsyms` 在 shell 下全是 0；② mksh 算术是 32 位，`text+0x1235e0` 算错；③ 模块 init 恢复 Enforcing 后 kernel 域里外部命令全 `inaccessible`。都被 setuproot (C) 取代 |
| `experiments/mt-ksu/ksu-setup.sh` | ⚠️ | 从 Repobor 搬来的完整收尾脚本（抽 ksud / 建软链 / 拉起管理器 / 自检）。能跑，但结尾进程退出 → 触发内核清理悬垂 waiter → panic。已被 `jailbreak/ksu-setup.sh`（STOP 保活版）取代 |
| `experiments/mt-ksu/ksu-setup3.sh` | ❌ | 诊断用精简版：不拉起管理器，只测 `su`/`ksud`。发现成功路径后**退出仍会 panic**，证明问题在进程退出而非脚本内容 |
| `experiments/mt-ksu/ksu-setup4.sh` | ❌ | 诊断版 + `sleep 1800`。等 30 分钟才退出，期间稳定；但时间到还是会退。最终改为 `kill -STOP $$` |
| `experiments/mt-ksu/ksu-setup-final.sh` | ✅ | 即 `jailbreak/ksu-setup.sh` 同一文件（STOP 版） |
| `experiments/mt-ksu/src/setuproot.c` | ❌ | 第 1 版：gl12.log 取 text → insmod → setcon → exec ksu-setup.sh（旧版）。没有 pstore dump。配合旧 ksu-setup.sh 时进程退出 panic |
| `experiments/mt-ksu/src/setuproot2.c` | ❌ | 第 2 版：日志改名 setuproot2.out 避开坏 inode，其他同上。同一退出 panic |
| `experiments/mt-ksu/src/setuproot3.c` | ❌ | 第 3 版：配合 ksu-setup3.sh 诊断。跑通并确认 su 可用，但脚本结束即 panic（`rb_erase_cached+0x110`，Call trace 见 README） |
| `experiments/mt-ksu/src/setuproot4.c` | ✅ | 第 4 版：加了 pstore dump（`/sys/fs/pstore` 两个文件导到 `pstore_dump.bin`），也就是靠它读到 panic 栈定位根因 |
| `experiments/mt-ksu/src/setuproot5.c` | ✅ | 第 5 版：就是最终的 `jailbreak/setuproot`（源文件改名了） |
| `experiments/setuproot`…`setuproot5` | — | 对应 1~5 版的预编译二进制；只有 `setuproot5` 是最终版（与 jailbreak/setuproot 同 sha256 `caa3607…`） |

## 三、关键失败/修复记录

1. **r1 阶段 panic（gl12_umi / gl12_umi_allowsh）**：alioth 移植的 umi 偏移/栈几何不正确，`futex_lock_pi` 走 `remove_waiter → rb_erase_cached` 直接 panic。换 LeslieChou7 的 umi 源码（NDK 编译）后 r1/r2/r3 全过。
2. **kallsyms 读不到**（shell uid2000 下 `/proc/kallsyms` 全 0）：改为从 gl12.log 的 `text=` 算 kln（固定偏移 0x1235e0）。注意 mksh 算术只有 32 位，`0xffffff…+0x1235e0` 会溢出算错，得拆高低位。
3. **模块 init 后 SELinux 恢复 Enforcing，kernel 域里 `sh`/`id` 都 inaccessible**：必须立刻用 C 的 `open(O_WRONLY)+write` 写 `/proc/self/attr/current` 切 `u:r:ksu:s0`（mksh 重定向会带 O_TRUNC 失败）。即 setuproot 的核心。
4. **提权成功后进程退出 panic**（`pc: rb_erase_cached+0x110, lr: rt_mutex_adjust_prio_chain+0x32c`，Call trace: `rb_erase_cached → remove_waiter → rt_mutex_cleanup_proxy_lock → futex_lock_pi`）：不是 exploit 阶段挂了，而是 gl12 进程树退出时内核清理还挂在 futex 上的线程触碰悬垂 waiter。修法：ksu-setup.sh 结尾 `kill -STOP $$` 自我挂起，让 gl12 的 wait4 永不返回，整个进程树活着。
5. **Shizuku 不给 binder**：新 app 必须在 manifest 声明 `<uses-permission android:name="moe.shizuku.manager.permission.API_V23"/>`，否则服务端 `BinderSender` 不认，`pingBinder()` 永为 false。
6. **f2fs 坏 inode**：多次 panic 后 `/data/local/tmp/mi10/setuproot.out` 变成 `-?????????`（不可删不可读），后续 `open(..., O_APPEND)` 或 `rm` 都会失败/报错。换文件名并清理目录可绕开。
