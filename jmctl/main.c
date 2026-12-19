#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <sys/types.h>
#include <sys/sysctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <sys/proc.h>
#include "libproc.h"
#include <dirent.h>
#include <errno.h>
#include <time.h>
#include <fcntl.h>
#include <pwd.h>
#include <spawn.h>
extern char **environ;

/* ---------------- 简单 JSON 输出 ---------------- */
static void json_escape(const char *in, char *out, size_t n) {
    size_t o = 0;
    for (size_t i = 0; in[i] && o + 2 < n; i++) {
        unsigned char c = (unsigned char)in[i];
        if (c == '"' || c == '\\') { out[o++] = '\\'; out[o++] = c; }
        else if (c < 0x20) { o += snprintf(out + o, n - o, "\\u%04x", c); }
        else out[o++] = c;
    }
    out[o] = 0;
}

/* ---------------- 进程表 ---------------- */
typedef struct {
    int pid, ppid;
    char name[64];
    char path[PATH_MAX];
    char owner[32];
    unsigned long long cpu_ns, phys, rss;
    unsigned long long energy_ns;
    double cpu_pct;
} pinfo_t;

struct jm_rusage_v6 {
    uint8_t  ri_uuid[16];
    uint64_t ri_user_time, ri_system_time, ri_pkg_idle_wkups, ri_interrupt_wkups;
    uint64_t ri_pageins, ri_wired_size, ri_resident_size, ri_phys_footprint;
    uint64_t ri_proc_start_abstime, ri_proc_exit_abstime;
    uint64_t ri_child_user_time, ri_child_system_time, ri_child_pkg_idle_wkups,
             ri_child_interrupt_wkups, ri_child_pageins, ri_child_elapsed_abstime;
    uint64_t ri_diskio_bytesread, ri_diskio_byteswritten;
    uint64_t ri_cpu_time_qos_default, ri_cpu_time_qos_maintenance,
             ri_cpu_time_qos_background, ri_cpu_time_qos_utility,
             ri_cpu_time_qos_legacy, ri_cpu_time_qos_user_initiated,
             ri_cpu_time_qos_user_interactive;
    uint64_t ri_billed_system_time, ri_serviced_system_time;
    uint64_t ri_logical_writes, ri_lifetime_max_phys_footprint;
    uint64_t ri_instructions, ri_cycles;
    uint64_t ri_billed_energy, ri_serviced_energy;
    uint64_t ri_interval_max_phys_footprint, ri_runnable_time;
};

static int list_procs(pinfo_t **out, int *count) {
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t sz = 0;
    if (sysctl(mib, 4, NULL, &sz, NULL, 0) != 0) return -1;
    sz += sz / 8;
    struct kinfo_proc *kp = malloc(sz);
    if (!kp) return -1;
    if (sysctl(mib, 4, kp, &sz, NULL, 0) != 0) { free(kp); return -1; }
    int n = (int)(sz / sizeof(struct kinfo_proc));
    pinfo_t *arr = calloc(n, sizeof(pinfo_t));
    int m = 0;
    for (int i = 0; i < n; i++) {
        struct kinfo_proc *p = &kp[i];
        int pid = p->kp_proc.p_pid;
        if (pid <= 0) continue;
        pinfo_t *q = &arr[m++];
        q->pid = pid;
        q->ppid = p->kp_eproc.e_ppid;
        strncpy(q->name, p->kp_proc.p_comm, sizeof(q->name) - 1);
        if (proc_pidpath(pid, q->path, sizeof(q->path)) <= 0) q->path[0] = 0;
        struct passwd *pw = getpwuid(p->kp_eproc.e_ucred.cr_uid);
        strncpy(q->owner, pw ? pw->pw_name : "root", sizeof(q->owner) - 1);

        struct jm_rusage_v6 ru;
        memset(&ru, 0, sizeof(ru));
        extern int proc_pid_rusage(int, int, void *);
        if (proc_pid_rusage(pid, 6, &ru) == 0) {
            q->cpu_ns = ru.ri_user_time + ru.ri_system_time;
            q->phys = ru.ri_phys_footprint;
            q->rss = ru.ri_resident_size;
            q->energy_ns = ru.ri_billed_energy + ru.ri_serviced_energy;
        }
    }
    free(kp);
    *out = arr;
    *count = m;
    return 0;
}

static int cmd_ps(void) {
    pinfo_t *arr = NULL; int n = 0;
    if (list_procs(&arr, &n) != 0) { printf("{\"ok\":false,\"error\":\"sysctl\"}\n"); return 1; }
    printf("{\"ok\":true,\"count\":%d,\"procs\":[", n);
    for (int i = 0; i < n; i++) {
        char nm[256], pa[PATH_MAX * 2], ow[80];
        json_escape(arr[i].name, nm, sizeof(nm));
        json_escape(arr[i].path, pa, sizeof(pa));
        json_escape(arr[i].owner, ow, sizeof(ow));
        printf("%s{\"pid\":%d,\"ppid\":%d,\"name\":\"%s\",\"path\":\"%s\",\"owner\":\"%s\","
               "\"cpuNs\":%llu,\"phys\":%llu,\"rss\":%llu,\"energyNs\":%llu}",
               i ? "," : "", arr[i].pid, arr[i].ppid, nm, pa, ow,
               arr[i].cpu_ns, arr[i].phys, arr[i].rss, arr[i].energy_ns);
    }
    printf("]}\n");
    free(arr);
    return 0;
}

/* ---------------- 杀进程 ---------------- */

/* 通过遍历 app 目录，把 bundle id → 可执行文件名映射起来 */
static int find_pids_for_bundle(const char *bundle, int *pids, int maxp) {
    static const char *roots[] = {
        "/var/containers/Bundle/Application",
        "/private/var/containers/Bundle/Application",
        "/var/jb/Applications",
        "/Applications",
        NULL
    };
    char exe[128] = {0};
    char apppath[PATH_MAX] = {0};
    for (int r = 0; roots[r]; r++) {
        DIR *d1 = opendir(roots[r]);
        if (!d1) continue;
        struct dirent *e1;
        while ((e1 = readdir(d1))) {
            if (e1->d_name[0] == '.') continue;
            char p1[PATH_MAX];
            snprintf(p1, sizeof(p1), "%s/%s", roots[r], e1->d_name);
            if (strstr(roots[r], "Bundle/Application")) {
                /* 一层 UUID 目录 */
                DIR *d2 = opendir(p1);
                if (!d2) continue;
                struct dirent *e2;
                while ((e2 = readdir(d2))) {
                    if (e2->d_name[0] == '.') continue;
                    char p2[PATH_MAX];
                    snprintf(p2, sizeof(p2), "%s/%s", p1, e2->d_name);
                    char ip[PATH_MAX];
                    snprintf(ip, sizeof(ip), "%s/Info.plist", p2);
                    FILE *f = fopen(ip, "rb");
                    if (!f) continue;
                    char buf[8192];
                    size_t rd = fread(buf, 1, sizeof(buf) - 1, f);
                    fclose(f);
                    buf[rd] = 0;
                    if (strstr(buf, bundle)) {
                        strncpy(apppath, p2, sizeof(apppath) - 1);
                        snprintf(apppath, sizeof(apppath), "%s", p2);
                        closedir(d2);
                        goto found;
                    }
                }
                closedir(d2);
            } else if (strstr(p1, ".app")) {
                char ip[PATH_MAX];
                snprintf(ip, sizeof(ip), "%s/Info.plist", p1);
                FILE *f = fopen(ip, "rb");
                if (!f) continue;
                char buf[8192];
                size_t rd = fread(buf, 1, sizeof(buf) - 1, f);
                fclose(f);
                buf[rd] = 0;
                if (strstr(buf, bundle)) {
                    snprintf(apppath, sizeof(apppath), "%s", p1);
                    closedir(d1);
                    goto found;
                }
            }
        }
        closedir(d1);
    }
    return 0;
found:;
    char *slash = strrchr(apppath, '/');
    if (slash) {
        strncpy(exe, slash + 1, sizeof(exe) - 1);
        char *dot = strstr(exe, ".app");
        if (dot) *dot = 0;
    }
    if (!exe[0]) return 0;
    pinfo_t *arr = NULL; int n = 0;
    if (list_procs(&arr, &n) != 0) return 0;
    int m = 0;
    for (int i = 0; i < n && m < maxp; i++) {
        char needle[160];
        snprintf(needle, sizeof(needle), "/%s.app/", exe);
        if (strstr(arr[i].path, needle)) pids[m++] = arr[i].pid;
    }
    free(arr);
    return m;
}

static int cmd_kill(int argc, char **argv) {
    int pid = 0;
    const char *bundle = NULL;
    for (int i = 2; i < argc; i++) {
        if (!strcmp(argv[i], "--pid") && i + 1 < argc) pid = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--bundle") && i + 1 < argc) bundle = argv[++i];
    }
    int killed = 0;
    if (pid > 1) {
        if (kill(pid, SIGKILL) == 0) killed = 1;
        else if (errno == EPERM) {
            if (kill(pid, SIGTERM) == 0) killed = 1;
        }
    }
    if (bundle) {
        int pids[64];
        int n = find_pids_for_bundle(bundle, pids, 64);
        for (int i = 0; i < n; i++) {
            if (kill(pids[i], SIGKILL) == 0) killed++;
        }
    }
    printf("{\"ok\":%s,\"killed\":%d}\n", killed ? "true" : "false", killed);
    return killed ? 0 : 2;
}

/* ---------------- 保护名单 / 守护 ---------------- */
#define PROTECT_LIST "/var/mobile/Library/Preferences/com.jibo.monitor.protect.sync"
#define PROTECT_PID  "/var/mobile/Library/Preferences/com.jibo.monitor.protect.pid"

static int read_list(char ids[][256], int max) {
    FILE *f = fopen(PROTECT_LIST, "r");
    if (!f) return 0;
    int n = 0;
    char line[300];
    while (fgets(line, sizeof(line), f) && n < max) {
        size_t l = strlen(line);
        while (l && (line[l - 1] == '\n' || line[l - 1] == '\r')) line[--l] = 0;
        if (l) { strncpy(ids[n], line, 255); ids[n][255] = 0; n++; }
    }
    fclose(f);
    return n;
}

static void launch_bundle(const char *bundle) {
    static const char *cands[] = { "/var/jb/usr/bin/open", "/usr/bin/open",
                                   "/var/jb/usr/bin/uiopen", "/usr/bin/uiopen", NULL };
    for (int i = 0; cands[i]; i++) {
        if (access(cands[i], X_OK) != 0) continue;
        pid_t pid = 0;
        char *argv[4];
        argv[0] = (char *)"open";
        argv[1] = (char *)"-b";
        argv[2] = (char *)bundle;
        argv[3] = NULL;
        posix_spawn_file_actions_t fa;
        posix_spawn_file_actions_init(&fa);
        posix_spawn_file_actions_addopen(&fa, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
        posix_spawn_file_actions_addopen(&fa, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
        int rc = posix_spawn(&pid, cands[i], &fa, NULL, argv, environ);
        posix_spawn_file_actions_destroy(&fa);
        if (rc == 0) return;
    }
}

static char g_self[PATH_MAX];

static int cmd_daemon(void) {
    int fd = open(PROTECT_PID, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    char pidbuf[32];
    snprintf(pidbuf, sizeof(pidbuf), "%d\n", getpid());
    if (fd >= 0) { write(fd, pidbuf, strlen(pidbuf)); close(fd); }

    char ids[128][256];
    int lastCount[128];
    memset(lastCount, 0, sizeof(lastCount));
    time_t started = time(NULL);

    while (1) {
        int n = read_list(ids, 128);
        for (int i = 0; i < n; i++) {
            int pids[8];
            int k = find_pids_for_bundle(ids[i], pids, 8);
            if (k == 0) {
                /* 已消失：拉起 */
                if (lastCount[i] > 0 && time(NULL) - started > 10) {
                    launch_bundle(ids[i]);
                }
                lastCount[i] = 0;
            } else {
                lastCount[i] = k;
            }
        }
        sleep(3);
        /* 名单变化时刷新 */
    }
    return 0;
}

static int cmd_protect_start(void) {
    /* 已在跑就不再起 */
    FILE *f = fopen(PROTECT_PID, "r");
    if (f) {
        int old = 0;
        if (fscanf(f, "%d", &old) == 1 && old > 0 && kill(old, 0) == 0) {
            fclose(f);
            printf("{\"ok\":true,\"pid\":%d,\"already\":true}\n", old);
            return 0;
        }
        fclose(f);
    }
    pid_t p = fork();
    if (p == 0) {
        setsid();
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) { dup2(devnull, 0); dup2(devnull, 1); dup2(devnull, 2); }
        if (g_self[0]) execl(g_self, "jmctl", "protect-daemon", (char *)NULL);
        execl("/var/jb/usr/bin/jibo-jmctl", "jmctl", "protect-daemon", (char *)NULL);
        execl("/usr/bin/jibo-jmctl", "jmctl", "protect-daemon", (char *)NULL);
        _exit(127);
    }
    usleep(400000);
    printf("{\"ok\":true,\"pid\":%d}\n", p);
    return 0;
}

static int cmd_protect_stop(void) {
    FILE *f = fopen(PROTECT_PID, "r");
    int pid = 0;
    if (f) { fscanf(f, "%d", &pid); fclose(f); }
    if (pid > 1) kill(pid, SIGKILL);
    unlink(PROTECT_PID);
    printf("{\"ok\":true,\"stopped\":%d}\n", pid);
    return 0;
}

/* ---------------- 主 ---------------- */
int main(int argc, char **argv) {
    g_self[0] = 0;
    if (argc > 0 && argv[0]) {
        if (realpath(argv[0], g_self) == NULL) {
            strncpy(g_self, argv[0], sizeof(g_self) - 1);
        }
    }
    if (geteuid() != 0) {
        /* 非 root 时仍允许只读命令 */
        if (argc < 2) { printf("{\"ok\":false,\"error\":\"need root\"}\n"); return 1; }
    }
    if (argc < 2) {
        printf("{\"ok\":false,\"error\":\"usage: jmctl ps|kill|protect-start|protect-stop|protect-daemon|whoami\"}\n");
        return 1;
    }
    if (!strcmp(argv[1], "ps")) return cmd_ps();
    if (!strcmp(argv[1], "kill")) return cmd_kill(argc, argv);
    if (!strcmp(argv[1], "protect-start")) return cmd_protect_start();
    if (!strcmp(argv[1], "protect-stop")) return cmd_protect_stop();
    if (!strcmp(argv[1], "protect-daemon")) return cmd_daemon();
    if (!strcmp(argv[1], "whoami")) {
        printf("{\"ok\":true,\"uid\":%d,\"euid\":%d}\n", getuid(), geteuid());
        return 0;
    }
    printf("{\"ok\":false,\"error\":\"unknown\"}\n");
    return 1;
}