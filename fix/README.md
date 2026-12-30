# fix/ — GhostLock-umi 静置重启根治补丁（waiter cleanup）

对应问题：小米10 (umi) 用 ddrfj5696/mi10-jailbreak-umi 的 APK/脚本拿到 root 后，
静置一段时间会自动重启一次。根因是 gl12 每个 stage 的 W 线程留下了悬垂的
`pi_blocked_on`，原方案靠 `ksu-setup.sh` 末尾 `kill -STOP $$` 把整个进程树一直
吊着；进程树一旦被系统回收/退出，内核清理路径踩悬垂 waiter →
`rb_erase_cached` panic → 重启。

本目录是照搬 thyme / alioth 870 上游已验证做法的移植版：

- `patches/gl12-waiter-cleanup.patch`：给 LeslieChou7 的 `src/core/gl12.c` 打 5 处补丁
  1. `w_thr()`：stamp 后的纯自旋改为等 `stage_cleanup` 的 `cl_req` → 调 `dangle_drop(fs)`
     （W 线程自己在带超时的 PI futex 锁里走 `remove_waiter()` 清掉 `pi_blocked_on`）
  2. `run_stage()`：成功路径 trigger 窗口(`ms(300)`)后调用 `stage_cleanup(g_fs)`，
     非 0（无 `cal-ret=-110`）则本阶段失败返回 3
  3. 新增 `g_root_ok` 标志：r1/r2/r3 全部 verified 后才置 1
  4. `main()`：只有 `g_root_ok` 时才 `exec_root_cmd(argv[2])`（失败不再继续跑 setuproot）
  5. `main()` 结尾加 `mark("main-exit")`，正常 return 退出
- `ksu-setup.sh`：删掉 `kill -STOP $$`，正常结束
- `mi10_jailbreak.sh`：脚本模板（`__GL12_SHA256__` / `__KSC_SHA256__` 占位，
  由 `.github/workflows/build-gl12.yml` 编译后回填），并加了 cleanup 结果输出

## 用法

push 本目录或 `.github/workflows/build-gl12.yml` 即触发 Actions：
拉 LeslieChou7 源码 → 打补丁 → NDK API29 编译 → 生成 `dist/` 与
`mi10-jailbreak-fixed.zip`（含 gl12-ndk / setuproot / kernelsu-umi.ko /
ksu-setup.sh / mi10_jailbreak.sh / sha256.txt）→ 上传 artifact 并提交回仓库。

## 验证要点（真机，一次开机只跑一发）

1. `gl12.log` 应出现 3 个 `cal-ret=-110`、`r1-verified` / `r2-verified` /
   `r3-verified`、`exec-ret=0`、`main-exit`
2. `/proc/modules` 有 `kernelsu`，SukiSU-Nova 管理器能授权
3. 静置 2 小时以上（跨过之前 ~46 分钟的崩溃节点）不重启
4. `ps -A | grep gl12` 无残留

## 回退

保留旧版 4 文件/旧 APK；新版若失败，重启后装回旧版即可（root 只在内存）。
