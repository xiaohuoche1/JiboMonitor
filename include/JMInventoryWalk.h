#ifndef JM_INVENTORY_WALK_H
#define JM_INVENTORY_WALK_H
/* Shared bounded, symlink-safe directory-size walker. */
#include <sys/types.h>
#include <sys/stat.h>
#include <dirent.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <limits.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <stdlib.h>

#ifndef JM_WALK_PATH_MAX
#define JM_WALK_PATH_MAX PATH_MAX
#endif

typedef struct {
    uint64_t bytes;
    uint64_t nodes;
    uint64_t max_nodes;
    uint64_t deadline_ns; /* absolute CLOCK_MONOTONIC deadline; zero disables */
    unsigned max_depth;
    int complete;
    dev_t root_dev;
} JMWalkResult;
static inline uint64_t jm_walk_now_ns(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) return UINT64_MAX;
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}
static inline int jm_walk_budget_ok(JMWalkResult *r) {
    if (r->nodes >= r->max_nodes || (r->deadline_ns && jm_walk_now_ns() >= r->deadline_ns)) {
        r->complete = 0; return 0;
    }
    r->nodes++; return 1;
}
/* fd-relative descent refuses symlinks even if entries change concurrently. */
static inline void jm_walk_fd(int fd, unsigned depth, JMWalkResult *r) {
    DIR *d = fdopendir(fd);
    if (!d) { close(fd); r->complete = 0; return; }
    while (r->complete) {
        if (!jm_walk_budget_ok(r)) break;
        errno = 0;
        struct dirent *e = readdir(d);
        if (!e) { if (errno) r->complete = 0; break; }
        if (e->d_name[0] == '.' && (!e->d_name[1] || (e->d_name[1] == '.' && !e->d_name[2]))) continue;
        struct stat st;
        if (fstatat(dirfd(d), e->d_name, &st, AT_SYMLINK_NOFOLLOW)) { r->complete = 0; break; }
        if (S_ISLNK(st.st_mode)) continue;
        if (st.st_dev != r->root_dev) { r->complete = 0; break; }
        if (S_ISDIR(st.st_mode)) {
            if (depth >= r->max_depth || !jm_walk_budget_ok(r)) { r->complete = 0; break; }
            int child = openat(dirfd(d), e->d_name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
            if (child < 0) { r->complete = 0; break; }
            struct stat opened;
            if (fstat(child, &opened) || opened.st_dev != st.st_dev || opened.st_ino != st.st_ino) {
                close(child); r->complete = 0; break;
            }
            jm_walk_fd(child, depth + 1, r);
        } else if (S_ISREG(st.st_mode) && st.st_size > 0) {
            if (UINT64_MAX - r->bytes < (uint64_t)st.st_size) { r->complete = 0; break; }
            r->bytes += (uint64_t)st.st_size;
        }
    }
    closedir(d);
}
static inline void jm_walk_dir(const char *path, unsigned depth, JMWalkResult *r) {
    if (!jm_walk_budget_ok(r)) return;
    if (!path || depth > r->max_depth) { r->complete = 0; return; }
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) { r->complete = 0; return; }
    struct stat st;
    if (fstat(fd, &st) || (r->root_dev && st.st_dev != r->root_dev)) { close(fd); r->complete = 0; return; }
    r->root_dev = st.st_dev;
    jm_walk_fd(fd, depth, r);
}
#endif
