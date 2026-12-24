# 小米10 (umi) 临时越狱 —— GhostLock CVE-2026-43499 + SukiSU-Nova LKM

在 **BL 锁着、dm-verity enforcing、分区零改动** 的小米10（umi / SM8250 / HyperOS OS1.0.7.0.TJBCNXM /
内核 `4.19.157-perf-g8e1dce01cadc`）上，从 Shizuku 的 shell(uid 2000) 身份出发，拿到可用的临时 `su`。
**一次开机一个机会，重启即失效。**

> 仅供自有设备的安全研究与学习。

## 效果

```
su -c "id; getenforce"
uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0
Enforcing
```

- `/proc/modules` 可见 `kernelsu ... Live`（SukiSU-Nova v3.0.0 LKM，uapi 6）
- `/data/adb/ksud`、`/data/adb/ksu/bin/{ksud,su,resetprop,busybox,bootctl}` 已就位
- SukiSU-Nova 管理器（com.sukisu.nova v3.0.0）可管理 su
- 全程不改分区；重启后内核内存复原

## 目录

| 路径 | 内容 | 状态 |
|---|---|---|
| `jailbreak/` | 一键脚本 + 4 个载荷（已验证） | ✅ 可用 |
| `apk/` | Shizuku 授权点击即越狱的 Android App 源码与 APK（已验证） | ✅ 可用 |
| `experiments/` | 今晚迭代过程的中间产物（大部分不可用，留作复盘） | ⚠️ 见 docs/STATUS.md |
| `docs/STATUS.md` | **每个文件的能用 / 有缺陷 / 不能用 逐项说明** | — |

## 快速开始

### 方式 A：APK（推荐）

1. 安装 `apk/mi10-jailbreak.apk`（包名 `cn.eta.mi10jb`），装好后打开「小米10越狱」
2. 启动 Shizuku（无线调试 / adb），在弹窗里给「小米10越狱」授权
3. 点「开始越狱」，等它跑完（会自动等 load 降到 2.0 以下，约 1~3 分钟）
4. 成功后 `su -c id` 即可用

### 方式 B：脚本（adb shell / 带 Shizuku 的 shell 身份）

把 `jailbreak/` 里的 5 个文件放到 `/sdcard/Download/mi10-jailbreak/`，然后

```sh
sh /sdcard/Download/mi10-jailbreak/mi10_jailbreak.sh
```

前提：`perf_event_paranoid <= 1`（小米10 是 -1）、已装 SukiSU-Nova 管理器（com.sukisu.nova v3.0.0）、
用 uid 2000 shell 身份（无 seccomp）。

## 原理一句话

1. `gl12-ndk`（LeslieChou7 的 umi GhostLock 实现 + NDK 编译版）：perf 泄漏 KASLR → futex PI 悬垂 waiter →
   栈写入 → `rb_erase_cached` 受控写 → r1 `selinux_state=init_stack`（permissive）/ r2 `cur->cred=init_cred` / r3 `real_cred`。
2. `setuproot`：在 r3 后的 root 进程里 `init_module(kernelsu.ko, kln=… level=3 allow_shell=1)` →
   写 `/proc/self/attr/current` 切 `u:r:ksu:s0` → exec `ksu-setup.sh`。
3. `ksu-setup.sh`：建 `/data/adb/ksu` 软链后 **`kill -STOP $$` 自我挂起**，让 gl12 的 `wait4` 永不返回。
   ——这是治「提权成功后进程退出 → 内核去清理悬垂 waiter → `rb_erase_cached` panic」的关键。
4. `allow_shell=1`：SukiSU-Nova 的 `__ksu_is_allow_uid_for_current` 对 uid 2000 直接放行，所以 shell 里 `su` 可用。

## 已知限制

- **临时 root**：重启失效，每次开机需重新跑；重启后 Shizuku 也要重新启动
- **每次开机只能跑一次 exploit**；失败（panic/重启）别重试，重启再来
- **成功率不是 100%**：修掉 exit 清理 panic 之后，仍有个别轮次在 `r1/r2/r3` 阶段 panic（见 docs/STATUS.md 中失败记录）
- 没装任何隐藏模块；`/proc/modules`、`/data/adb/ksu` 对检测可见
- ko 是从 alioth 的 SukiSU-Nova v3.0.0 编译产物等长改 vermagic 得到（未按 umi kheaders 重编）

## 上游 / 致谢

- [LeslieChou7/GhostLock-umi-mi10](https://github.com/LeslieChou7/GhostLock-umi-mi10) — umi 的 GhostLock 载荷源码（`gl12-ndk` 由其编译）
- [Repobor/ghostlock-cve-2026-43499-4.19-thyme](https://github.com/Repobor/ghostlock-cve-2026-43499-4.19-thyme) / [ccp-p/...-4.19-k40](https://github.com/ccp-p/ghostlock-cve-2026-43499-4.19-k40) — 4.19 移植与 SukiSU-Nova LKM 方案
- [SukiSU-Nova/SukiSU-Nova](https://github.com/SukiSU-Nova/SukiSU-Nova) — 4.19 LKM 内核模块
- [RikkaApps/Shizuku-API](https://github.com/RikkaApps/Shizuku-API) — Shizuku UserService API（MIT）

## 许可

本仓库代码 Apache-2.0；二进制组分归属见 NOTICE。
