#define _POSIX_C_SOURCE 200809L
#define _DARWIN_C_SOURCE 1
#include "../include/JMInventoryWalk.h"
#include <assert.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/types.h>
#include <unistd.h>

static void putfile(const char *p, const char *s) { int fd=open(p,O_CREAT|O_WRONLY,0600); assert(fd>=0); assert(write(fd,s,strlen(s))==(ssize_t)strlen(s));close(fd); }
static JMWalkResult scan(const char *p, uint64_t nodes, unsigned depth, uint64_t ms) {
    struct stat st; assert(lstat(p,&st)==0 && S_ISDIR(st.st_mode));
    JMWalkResult r={0};r.complete=1;r.max_nodes=nodes;r.max_depth=depth;r.root_dev=st.st_dev;
    r.deadline_ns=ms?jm_walk_now_ns()+ms*1000000ULL:0;jm_walk_dir(p,0,&r);return r;
}
int main(void) {
    char t[]="/tmp/jmwalk.XXXXXX";char *root=mkdtemp(t);assert(root);
    char p[1024];snprintf(p,sizeof(p),"%s/a",root);assert(mkdir(p,0700)==0);
    char f[1024];snprintf(f,sizeof(f),"%s/a/one",root);putfile(f,"12345");
    snprintf(f,sizeof(f),"%s/two",root);putfile(f,"1234567");
    char linkp[1024];snprintf(linkp,sizeof(linkp),"%s/a/loop",root);assert(symlink(root,linkp)==0);
    JMWalkResult r=scan(root,100,12,0);assert(r.complete);assert(r.bytes==12); /* link not followed */
    r=scan(root,2,12,0);assert(!r.complete);assert(r.nodes<=2);
    r=scan(root,100,0,0);assert(!r.complete); /* nested directory omitted at depth boundary */
    r=scan(root,100,12,0);assert(r.complete && r.bytes==12);
    struct stat st;assert(lstat(root,&st)==0);r=(JMWalkResult){0};r.complete=1;r.max_nodes=100;r.max_depth=12;r.root_dev=st.st_dev;r.deadline_ns=jm_walk_now_ns()-1;jm_walk_dir(root,0,&r);assert(!r.complete && r.nodes==0);
    snprintf(f,sizeof(f),"%s/a/one",root);unlink(f);unlink(linkp);snprintf(f,sizeof(f),"%s/two",root);unlink(f);snprintf(f,sizeof(f),"%s/a",root);rmdir(f);rmdir(root);
    puts("inventory walk tests: PASS");return 0;
}
