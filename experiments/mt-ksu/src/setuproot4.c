/*
 * setuproot.c — 由 gl12-ndk rootd3 的 uid=0 子进程（u:r:kernel:s0, permissive）执行
 *
 * 1) 从 /data/local/tmp/gl12.log 取最新 "text=0x..."，算 kallsyms_lookup_name 地址
 *    （umi: OFF_KALLSYMS_LOOKUP_NAME = 0x1235e0）
 * 2) init_module(kernelsu-umi.ko, "kln=0x... level=3 allow_shell=1")
 * 3) 立刻 open("/proc/self/attr/current", O_WRONLY) + write("u:r:ksu:s0",11)
 *    （照 alioth gl12 sukisu 模式；不走 mksh 重定向，避免 O_TRUNC 问题）
 * 4) execl("/system/bin/sh","sh","/data/local/tmp/mi10/ksu-setup4.sh")
 */
#define _GNU_SOURCE
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>

#define KO_PATH    "/data/local/tmp/mi10/k.ko"
#define SETUP_PATH "/data/local/tmp/mi10/ksu-setup4.sh"
#define LOG_PATH   "/data/local/tmp/mi10/setuproot4.out"
#define GL12_LOG   "/data/local/tmp/gl12.log"
#define OFF_KALLSYMS_LOOKUP_NAME 0x1235e0ULL

static int lfd = -1;

static void lg(const char *fmt, ...)
{
    char b[512];
    va_list ap;
    int n;
    va_start(ap, fmt);
    n = vsnprintf(b, sizeof(b), fmt, ap);
    va_end(ap);
    if (n > 0) {
        if (lfd >= 0) { (void)write(lfd, b, n); fsync(lfd); }
        (void)write(2, b, n);
    }
}

static unsigned char *read_all(const char *path, size_t *len)
{
    int fd = open(path, O_RDONLY);
    struct stat st;
    unsigned char *buf;
    ssize_t r;
    size_t got = 0;
    if (fd < 0) return NULL;
    if (fstat(fd, &st) != 0) { close(fd); return NULL; }
    buf = malloc((size_t)st.st_size + 1);
    if (!buf) { close(fd); return NULL; }
    while (got < (size_t)st.st_size) {
        r = read(fd, buf + got, (size_t)st.st_size - got);
        if (r <= 0) break;
        got += (size_t)r;
    }
    close(fd);
    buf[got] = 0;
    *len = got;
    return buf;
}

int main(void)
{
    unsigned char *ko = NULL, *log = NULL, *cur = NULL;
    size_t kolen = 0, loglen = 0, curlen = 0;
    unsigned long long text = 0, kln = 0;
    char params[96];
    char *p, *last = NULL;
    long ir; int ie;

    lfd = open(LOG_PATH, O_WRONLY | O_CREAT | O_APPEND, 0644);
    lg("== setuproot start uid=%d euid=%d\n", getuid(), geteuid());

    /* ctx */
    cur = read_all("/proc/self/attr/current", &curlen);
    if (cur) { lg("ctx=%.*s\n", (int)curlen, cur); free(cur); }

    /* 1. text base from gl12.log */
    log = read_all(GL12_LOG, &loglen);
    if (!log) { lg("no gl12.log errno=%d\n", errno); return 1; }
    p = (char *)log;
    while ((p = strstr(p, "text=0x")) != NULL) { last = p; p += 7; }
    if (!last) { lg("no text= line\n"); free(log); return 1; }
    text = strtoull(last + 7, NULL, 16);
    kln = text + OFF_KALLSYMS_LOOKUP_NAME;
    lg("text=0x%llx kln=0x%llx\n", text, kln);
    free(log);

    /* 2. read ko + init_module */
    ko = read_all(KO_PATH, &kolen);
    if (!ko || kolen == 0) { lg("cannot read ko errno=%d\n", errno); return 1; }
    snprintf(params, sizeof(params), "kln=0x%llx level=3 allow_shell=1", kln);
    lg("ko=%zu params=%s\n", kolen, params);
    errno = 0;
    ir = syscall(__NR_init_module, ko, (unsigned long)kolen, params);
    ie = errno;
    lg("init_module=%ld errno=%d (%s)\n", ir, ir ? ie : 0, ir ? strerror(ie) : "ok");
    free(ko);
    if (ir != 0) return 5;

    /* 2.5 dump previous pstore (panic trace) to file for later reading */
    {
        DIR *pd = opendir("/sys/fs/pstore");
        struct dirent *de;
        if (pd) {
            int out = open("/data/local/tmp/mi10/pstore_dump.bin", O_WRONLY|O_CREAT|O_TRUNC, 0644);
            lg("pstore dump out fd=%d\n", out);
            while ((de = readdir(pd)) != NULL) {
                char pp[256];
                if (de->d_name[0] == '.') continue;
                snprintf(pp, sizeof(pp), "/sys/fs/pstore/%s", de->d_name);
                int f = open(pp, O_RDONLY);
                if (f < 0) { lg("pstore open %s errno=%d\n", de->d_name, errno); continue; }
                char chunk[4096]; ssize_t r; size_t tot = 0;
                if (out >= 0) {
                    const char *h = "\n===== FILE: "; write(out, h, strlen(h)); write(out, de->d_name, strlen(de->d_name)); write(out, " =====\n", 8);
                }
                while ((r = read(f, chunk, sizeof(chunk))) > 0) { tot += (size_t)r; if (out >= 0) write(out, chunk, (size_t)r); }
                lg("pstore %s bytes=%zu\n", de->d_name, tot);
                close(f);
            }
            if (out >= 0) { fsync(out); close(out); }
            closedir(pd);
        } else lg("pstore opendir errno=%d\n", errno);
    }

    /* 3. setcon -> u:r:ksu:s0 (no O_TRUNC) */
    {
        int cf = open("/proc/self/attr/current", O_WRONLY);
        if (cf < 0) {
            lg("open attr/current errno=%d (%s)\n", errno, strerror(errno));
            return 6;
        }
        errno = 0;
        ssize_t w = write(cf, "u:r:ksu:s0", 11);
        ie = errno;
        close(cf);
        lg("setcon write=%zd errno=%d (%s)\n", w, w < 0 ? ie : 0, w < 0 ? strerror(ie) : "ok");
        if (w != 11) return 7;
    }

    /* 4. exec ksu-setup.sh in the module's permissive domain */
    lg("exec %s\n", SETUP_PATH);
    execl("/system/bin/sh", "sh", SETUP_PATH, (char *)NULL);
    lg("execl failed errno=%d (%s)\n", errno, strerror(errno));
    return 127;
}
