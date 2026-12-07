/*
 * Native POSIX sandbox, process, limit, socket, and probe stub for hoskinson/agentic_validate/cmd.
 * Zero shell invocation (direct fork/execvp), bounded pipe capture, hard process-group timeout,
 * fail-closed rlimit enforcement, and native host/sandbox probe primitives for live escape tests.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <moonbit.h>
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

extern char **environ;

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
    if (len < 0) len = 0;
    size_t n = (size_t)len;
    if (n >= cap) n = cap - 1;
    if (n > 0) memcpy(dst, src, n);
    dst[n] = '\0';
}

static int64_t monotonic_ms_impl(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000L);
}

static int64_t monotonic_ns_impl(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

MOONBIT_FFI_EXPORT
int64_t val_monotonic_ms(void) {
    return monotonic_ms_impl();
}

MOONBIT_FFI_EXPORT
int64_t val_monotonic_ns(void) {
    return monotonic_ns_impl();
}

MOONBIT_FFI_EXPORT
double val_unix_time_f64(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_REALTIME, &ts) != 0) return 0.0;
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
}

MOONBIT_FFI_EXPORT
int32_t val_getuid(void) {
    return (int32_t)getuid();
}

MOONBIT_FFI_EXPORT
int32_t val_getgid(void) {
    return (int32_t)getgid();
}

MOONBIT_FFI_EXPORT
int32_t val_getpid(void) {
    return (int32_t)getpid();
}

MOONBIT_FFI_EXPORT
int32_t val_getenv(
    const uint8_t *name_buf, int32_t name_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char name[512];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    if (!name[0]) return -1;
    const char *val = getenv(name);
    if (!val) return -1;
    size_t slen = strlen(val);
    int32_t n = (slen > (size_t)out_cap) ? out_cap : (int32_t)slen;
    if (n > 0) memcpy(out_buf, val, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t val_setenv(
    const uint8_t *name_buf, int32_t name_len,
    const uint8_t *val_buf, int32_t val_len
) {
    char name[512];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    if (!name[0]) return -1;
    char *val = (char *)malloc((size_t)(val_len > 0 ? val_len : 0) + 1);
    if (!val) return -1;
    if (val_len > 0) memcpy(val, val_buf, (size_t)val_len);
    val[val_len > 0 ? val_len : 0] = '\0';
    int rc = setenv(name, val, 1);
    free(val);
    return rc == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_unsetenv(const uint8_t *name_buf, int32_t name_len) {
    char name[512];
    copy_cstr(name_buf, name_len, name, sizeof(name));
    if (!name[0]) return -1;
    return unsetenv(name) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_write_fd(int32_t fd, const uint8_t *buf, int32_t len) {
    if (len <= 0) return 0;
    size_t off = 0;
    size_t total = (size_t)len;
    while (off < total) {
        ssize_t w = write(fd, buf + off, total - off);
        if (w < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        off += (size_t)w;
    }
    return len;
}

MOONBIT_FFI_EXPORT
int32_t val_random_bytes(uint8_t *out_buf, int32_t len) {
    if (len <= 0) return 0;
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd < 0) return -1;
    int32_t got = 0;
    while (got < len) {
        ssize_t r = read(fd, out_buf + got, (size_t)(len - got));
        if (r < 0) {
            if (errno == EINTR) continue;
            close(fd);
            return -1;
        }
        if (r == 0) {
            close(fd);
            return -1;
        }
        got += (int32_t)r;
    }
    close(fd);
    return got;
}

MOONBIT_FFI_EXPORT
int32_t val_getcwd(uint8_t *out_buf, int32_t out_cap) {
    char cwd[PATH_MAX];
    if (!getcwd(cwd, sizeof(cwd))) return -1;
    int32_t n = (int32_t)strlen(cwd);
    if (n > out_cap) return -1;
    memcpy(out_buf, cwd, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t val_self_exe(uint8_t *out_buf, int32_t out_cap) {
    char buf[PATH_MAX];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n <= 0) return -1;
    buf[n] = '\0';
    if (n > out_cap) return -1;
    memcpy(out_buf, buf, (size_t)n);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t val_is_dir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISDIR(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISREG(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_path_exists(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    return stat(path, &st) == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_abspath(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;

    char resolved[PATH_MAX];
    if (realpath(path, resolved) != NULL) {
        int32_t rlen = (int32_t)strlen(resolved);
        if (rlen > out_cap) return -1;
        memcpy(out_buf, resolved, (size_t)rlen);
        return rlen;
    }

    char joined[PATH_MAX * 2];
    if (path[0] == '/') {
        snprintf(joined, sizeof(joined), "%s", path);
    } else {
        char cwd[PATH_MAX];
        if (!getcwd(cwd, sizeof(cwd))) return -1;
        snprintf(joined, sizeof(joined), "%s/%s", cwd, path);
    }

    /* Lexically normalize `.` and `..` components */
    char *parts[512];
    int nparts = 0;
    char *tok = joined;
    while (*tok) {
        while (*tok == '/') tok++;
        if (!*tok) break;
        char *start = tok;
        while (*tok && *tok != '/') tok++;
        if (*tok == '/') {
            *tok = '\0';
            tok++;
        }
        if (strcmp(start, ".") == 0) {
            continue;
        } else if (strcmp(start, "..") == 0) {
            if (nparts > 0) nparts--;
        } else if (nparts < 512) {
            parts[nparts++] = start;
        }
    }

    size_t pos = 0;
    if (nparts == 0) {
        if (out_cap < 1) return -1;
        out_buf[0] = '/';
        return 1;
    }
    for (int i = 0; i < nparts; i++) {
        size_t plen = strlen(parts[i]);
        if (pos + 1 + plen > (size_t)out_cap) return -1;
        out_buf[pos++] = '/';
        memcpy(out_buf + pos, parts[i], plen);
        pos += plen;
    }
    return (int32_t)pos;
}

MOONBIT_FFI_EXPORT
int32_t val_which(
    const uint8_t *exe_buf, int32_t exe_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char exe[512];
    copy_cstr(exe_buf, exe_len, exe, sizeof(exe));
    if (!exe[0]) return -1;

    char candidate[PATH_MAX];
    if (strchr(exe, '/') != NULL) {
        struct stat st;
        if (stat(exe, &st) == 0 && S_ISREG(st.st_mode) && access(exe, X_OK) == 0) {
            int32_t rlen = (int32_t)strlen(exe);
            if (rlen > out_cap) return -1;
            memcpy(out_buf, exe, (size_t)rlen);
            return rlen;
        }
        return -1;
    }

    const char *path_env = getenv("PATH");
    if (!path_env || !path_env[0]) return -1;
    const char *p = path_env;
    while (*p) {
        const char *colon = strchr(p, ':');
        size_t dlen = colon ? (size_t)(colon - p) : strlen(p);
        if (dlen > 0 && dlen + strlen(exe) + 2 < sizeof(candidate)) {
            memcpy(candidate, p, dlen);
            candidate[dlen] = '/';
            strcpy(candidate + dlen + 1, exe);
            struct stat st;
            if (stat(candidate, &st) == 0 && S_ISREG(st.st_mode) && access(candidate, X_OK) == 0) {
                int32_t rlen = (int32_t)strlen(candidate);
                if (rlen > out_cap) return -1;
                memcpy(out_buf, candidate, (size_t)rlen);
                return rlen;
            }
        }
        if (!colon) break;
        p = colon + 1;
    }
    return -1;
}

MOONBIT_FFI_EXPORT
int32_t val_mkdtemp(
    const uint8_t *prefix_buf, int32_t prefix_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char pref[256];
    copy_cstr(prefix_buf, prefix_len, pref, sizeof(pref));
    const char *tmpdir = getenv("TMPDIR");
    if (!tmpdir || !tmpdir[0]) tmpdir = "/tmp";
    char tmpl[PATH_MAX];
    int n = snprintf(tmpl, sizeof(tmpl), "%s/%sXXXXXX", tmpdir, pref);
    if (n <= 0 || (size_t)n >= sizeof(tmpl)) return -1;
    if (!mkdtemp(tmpl)) return -1;
    int32_t rlen = (int32_t)strlen(tmpl);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, tmpl, (size_t)rlen);
    return rlen;
}

static int rm_rf_impl(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return 0;
    if (!S_ISDIR(st.st_mode)) {
        return unlink(path);
    }
    DIR *dir = opendir(path);
    if (!dir) return -1;
    struct dirent *ent;
    char child[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
        if (n > 0 && (size_t)n < sizeof(child)) {
            rm_rf_impl(child);
        }
    }
    closedir(dir);
    return rmdir(path);
}

MOONBIT_FFI_EXPORT
int32_t val_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t val_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0]) return -1;
    for (char *p = path + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(path, 0755) != 0 && errno != EEXIST) return -1;
            *p = '/';
        }
    }
    if (mkdir(path, 0755) != 0 && errno != EEXIST) return -1;
    return 0;
}

/* ==================== Bounded Process Runner ==================== */

typedef struct {
    uint8_t *data;
    size_t len;
    size_t cap;
    size_t limit;
    int truncated;
} BoundedBuf;

static void bbuf_init(BoundedBuf *b, size_t limit) {
    b->data = NULL;
    b->len = 0;
    b->cap = 0;
    b->limit = limit;
    b->truncated = 0;
}

static void bbuf_append(BoundedBuf *b, const uint8_t *chunk, size_t n) {
    if (n == 0) return;
    if (b->len >= b->limit) {
        b->truncated = 1;
        return;
    }
    size_t room = b->limit - b->len;
    size_t keep = (n <= room) ? n : room;
    if (keep < n) b->truncated = 1;
    if (b->len + keep > b->cap) {
        size_t next_cap = b->cap == 0 ? 4096 : b->cap * 2;
        while (next_cap < b->len + keep) {
            if (next_cap > b->limit / 2) {
                next_cap = b->limit;
                break;
            }
            next_cap *= 2;
        }
        if (next_cap > b->limit) next_cap = b->limit;
        uint8_t *next = (uint8_t *)realloc(b->data, next_cap);
        if (!next) {
            b->truncated = 1;
            return;
        }
        b->data = next;
        b->cap = next_cap;
    }
    memcpy(b->data + b->len, chunk, keep);
    b->len += keep;
}

static int drain_nonblock(int fd, BoundedBuf *b) {
    uint8_t tmp[8192];
    for (;;) {
        ssize_t r = read(fd, tmp, sizeof(tmp));
        if (r > 0) {
            bbuf_append(b, tmp, (size_t)r);
        } else if (r == 0) {
            return 1; /* EOF */
        } else {
            if (errno == EINTR) continue;
            if (errno == EAGAIN || errno == EWOULDBLOCK) return 0;
            return 1;
        }
    }
}

typedef struct {
    int64_t meta[11];
    uint8_t *stdout_data;
    size_t stdout_len;
    uint8_t *stderr_data;
    size_t stderr_len;
} ValProcResult;

static void strip_env_with_prefix(const char *prefix) {
    size_t plen = strlen(prefix);
    if (plen == 0 || !environ) return;
    /* Collect keys first because unsetenv mutates environ */
    char *keys[512];
    int nkeys = 0;
    for (char **e = environ; *e && nkeys < 512; e++) {
        if (strncmp(*e, prefix, plen) == 0) {
            const char *eq = strchr(*e, '=');
            if (eq && eq > *e) {
                size_t klen = (size_t)(eq - *e);
                char *k = (char *)malloc(klen + 1);
                if (k) {
                    memcpy(k, *e, klen);
                    k[klen] = '\0';
                    keys[nkeys++] = k;
                }
            }
        }
    }
    for (int i = 0; i < nkeys; i++) {
        unsetenv(keys[i]);
        free(keys[i]);
    }
}

MOONBIT_FFI_EXPORT
int64_t val_run_proc(
    const uint8_t *argv_buf, int32_t argv_len,
    const uint8_t *strip_prefix_buf, int32_t strip_prefix_len,
    int32_t use_rlimit,
    int64_t rlimit_mem_bytes,
    int64_t rlimit_nproc,
    int32_t timeout_ms,
    int32_t max_output_bytes
) {
    if (argv_len <= 0) return 0;
    ValProcResult *res = (ValProcResult *)calloc(1, sizeof(ValProcResult));
    if (!res) return 0;
    res->meta[0] = -999999;

    rlim_t eff_as = 0;
    rlim_t eff_np = 0;
    if (use_rlimit) {
        struct rlimit rl_as, rl_np;
        if (getrlimit(RLIMIT_AS, &rl_as) != 0 || getrlimit(RLIMIT_NPROC, &rl_np) != 0) {
            res->meta[5] = 1;
            return (int64_t)(intptr_t)res;
        }
        rlim_t req_as = (rlim_t)(rlimit_mem_bytes > 0 ? rlimit_mem_bytes : 0);
        rlim_t req_np = (rlim_t)(rlimit_nproc > 0 ? rlimit_nproc : 0);
        eff_as = (rl_as.rlim_max == RLIM_INFINITY || req_as < rl_as.rlim_max) ? req_as : rl_as.rlim_max;
        eff_np = (rl_np.rlim_max == RLIM_INFINITY || req_np < rl_np.rlim_max) ? req_np : rl_np.rlim_max;
        if (eff_as < (rlim_t)(64ULL * 1024ULL * 1024ULL) || eff_np < 1) {
            res->meta[5] = 1;
            return (int64_t)(intptr_t)res;
        }
        res->meta[6] = (int64_t)(eff_as / (1024ULL * 1024ULL));
        if (res->meta[6] < 1) res->meta[6] = 1;
        res->meta[7] = (int64_t)eff_np;
    } else {
        res->meta[6] = rlimit_mem_bytes / (1024LL * 1024LL);
        res->meta[7] = rlimit_nproc;
    }

    char *argv_copy = (char *)malloc((size_t)argv_len + 2);
    if (!argv_copy) {
        free(res);
        return 0;
    }
    memcpy(argv_copy, argv_buf, (size_t)argv_len);
    argv_copy[argv_len] = '\0';
    argv_copy[argv_len + 1] = '\0';

    int argc = 0;
    for (int32_t pos = 0; pos < argv_len; ) {
        argc++;
        while (pos < argv_len && argv_copy[pos] != '\0') pos++;
        pos++;
    }
    if (argc == 0) {
        free(argv_copy);
        free(res);
        return 0;
    }
    char **argv = (char **)malloc(((size_t)argc + 1) * sizeof(char *));
    if (!argv) {
        free(argv_copy);
        free(res);
        return 0;
    }
    int idx = 0;
    for (int32_t pos = 0; pos < argv_len && idx < argc; ) {
        argv[idx++] = argv_copy + pos;
        while (pos < argv_len && argv_copy[pos] != '\0') pos++;
        pos++;
    }
    argv[idx] = NULL;

    char strip_prefix[128];
    copy_cstr(strip_prefix_buf, strip_prefix_len, strip_prefix, sizeof(strip_prefix));

    int out_pipe[2] = {-1, -1};
    int err_pipe[2] = {-1, -1};
    int ctrl_pipe[2] = {-1, -1};
    if (pipe(out_pipe) != 0 || pipe(err_pipe) != 0 || pipe(ctrl_pipe) != 0) {
        if (out_pipe[0] >= 0) { close(out_pipe[0]); close(out_pipe[1]); }
        if (err_pipe[0] >= 0) { close(err_pipe[0]); close(err_pipe[1]); }
        if (ctrl_pipe[0] >= 0) { close(ctrl_pipe[0]); close(ctrl_pipe[1]); }
        free(argv);
        free(argv_copy);
        free(res);
        return 0;
    }
    fcntl(ctrl_pipe[1], F_SETFD, FD_CLOEXEC);

    int64_t start_ms = monotonic_ms_impl();
    pid_t pid = fork();
    if (pid < 0) {
        close(out_pipe[0]); close(out_pipe[1]);
        close(err_pipe[0]); close(err_pipe[1]);
        close(ctrl_pipe[0]); close(ctrl_pipe[1]);
        free(argv);
        free(argv_copy);
        free(res);
        return 0;
    }

    if (pid == 0) {
        close(out_pipe[0]);
        close(err_pipe[0]);
        close(ctrl_pipe[0]);

        (void)setsid();

        int devnull = open("/dev/null", O_RDONLY);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            if (devnull > 2) close(devnull);
        }
        dup2(out_pipe[1], STDOUT_FILENO);
        dup2(err_pipe[1], STDERR_FILENO);
        if (out_pipe[1] > 2) close(out_pipe[1]);
        if (err_pipe[1] > 2) close(err_pipe[1]);

        if (strip_prefix[0]) {
            strip_env_with_prefix(strip_prefix);
        }

        if (use_rlimit) {
            struct rlimit rl1 = { eff_as, eff_as };
            struct rlimit rl2 = { eff_np, eff_np };
            if (setrlimit(RLIMIT_AS, &rl1) != 0 || setrlimit(RLIMIT_NPROC, &rl2) != 0) {
                uint8_t msg[2] = { 'R', (uint8_t)(errno & 0xff) };
                ssize_t _w = write(ctrl_pipe[1], msg, 2);
                (void)_w;
                _exit(125);
            }
        }

        execvp(argv[0], argv);
        {
            uint8_t msg[2] = { 'E', (uint8_t)(errno & 0xff) };
            ssize_t _w = write(ctrl_pipe[1], msg, 2);
            (void)_w;
        }
        _exit(127);
    }

    close(out_pipe[1]);
    close(err_pipe[1]);
    close(ctrl_pipe[1]);
    free(argv);
    free(argv_copy);

    /* Wait for exec or pre-exec failure via CLOEXEC ctrl_pipe */
    uint8_t ctrl_msg[2] = {0, 0};
    ssize_t ctrl_n = 0;
    for (;;) {
        ctrl_n = read(ctrl_pipe[0], ctrl_msg, sizeof(ctrl_msg));
        if (ctrl_n < 0 && errno == EINTR) continue;
        break;
    }
    close(ctrl_pipe[0]);

    if (ctrl_n > 0 && ctrl_msg[0] == 'R') {
        int st = 0;
        while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
        close(out_pipe[0]);
        close(err_pipe[0]);
        res->meta[5] = 1;
        res->meta[4] = monotonic_ms_impl() - start_ms;
        return (int64_t)(intptr_t)res;
    }
    if (ctrl_n > 0 && ctrl_msg[0] == 'E') {
        res->meta[10] = 1;
    }

    int fl_out = fcntl(out_pipe[0], F_GETFL, 0);
    if (fl_out >= 0) fcntl(out_pipe[0], F_SETFL, fl_out | O_NONBLOCK);
    int fl_err = fcntl(err_pipe[0], F_GETFL, 0);
    if (fl_err >= 0) fcntl(err_pipe[0], F_SETFL, fl_err | O_NONBLOCK);

    size_t out_limit = (max_output_bytes > 0) ? (size_t)max_output_bytes : (4 * 1024 * 1024);
    BoundedBuf obuf, ebuf;
    bbuf_init(&obuf, out_limit);
    bbuf_init(&ebuf, out_limit);

    int out_eof = 0;
    int err_eof = 0;
    int child_done = 0;
    int timed_out = 0;
    int status = 0;
    int64_t eff_timeout = (timeout_ms < 50) ? 50 : (int64_t)timeout_ms;
    int64_t deadline_ms = start_ms + eff_timeout;
    int64_t kill_grace_deadline = 0;

    while (!child_done || (!out_eof || !err_eof)) {
        int64_t now_ms = monotonic_ms_impl();
        if (!child_done && !timed_out && now_ms >= deadline_ms) {
            timed_out = 1;
            kill(-pid, SIGKILL);
            kill(pid, SIGKILL);
            kill_grace_deadline = now_ms + 500;
        }
        if (timed_out && now_ms >= kill_grace_deadline) {
            if (!child_done) {
                kill(-pid, SIGKILL);
                kill(pid, SIGKILL);
            }
            break;
        }

        struct pollfd pfds[2];
        int nfds = 0;
        int out_pidx = -1, err_pidx = -1;
        if (!out_eof) {
            out_pidx = nfds;
            pfds[nfds].fd = out_pipe[0];
            pfds[nfds].events = POLLIN | POLLHUP | POLLERR;
            pfds[nfds].revents = 0;
            nfds++;
        }
        if (!err_eof) {
            err_pidx = nfds;
            pfds[nfds].fd = err_pipe[0];
            pfds[nfds].events = POLLIN | POLLHUP | POLLERR;
            pfds[nfds].revents = 0;
            nfds++;
        }

        int wait_ms = 20;
        if (!timed_out) {
            int64_t rem = deadline_ms - now_ms;
            if (rem < 1) rem = 1;
            if (rem < wait_ms) wait_ms = (int)rem;
        }

        if (nfds > 0) {
            int pr = poll(pfds, (nfds_t)nfds, wait_ms);
            if (pr > 0) {
                if (out_pidx >= 0 && pfds[out_pidx].revents) {
                    if (drain_nonblock(out_pipe[0], &obuf)) out_eof = 1;
                }
                if (err_pidx >= 0 && pfds[err_pidx].revents) {
                    if (drain_nonblock(err_pipe[0], &ebuf)) err_eof = 1;
                }
            }
        } else {
            struct timespec sl = { 0, 10 * 1000 * 1000 };
            nanosleep(&sl, NULL);
        }

        if (!child_done) {
            pid_t wr = waitpid(pid, &status, WNOHANG);
            if (wr == pid) {
                child_done = 1;
                /* Drain remaining buffered bytes immediately */
                if (!out_eof && drain_nonblock(out_pipe[0], &obuf)) out_eof = 1;
                if (!err_eof && drain_nonblock(err_pipe[0], &ebuf)) err_eof = 1;
            }
        }
        if (child_done && !out_eof && !err_eof) {
            /* Keep looping briefly until pipes EOF or grace expires */
            if (kill_grace_deadline == 0) {
                kill_grace_deadline = monotonic_ms_impl() + 500;
            } else if (monotonic_ms_impl() >= kill_grace_deadline) {
                break;
            }
        } else if (child_done && (out_eof || err_eof)) {
            if (kill_grace_deadline == 0) {
                kill_grace_deadline = monotonic_ms_impl() + 500;
            } else if (monotonic_ms_impl() >= kill_grace_deadline) {
                break;
            }
        }
    }

    if (!child_done) {
        kill(-pid, SIGKILL);
        kill(pid, SIGKILL);
        int64_t reap_end = monotonic_ms_impl() + 2000;
        while (!child_done && monotonic_ms_impl() < reap_end) {
            pid_t wr = waitpid(pid, &status, WNOHANG);
            if (wr == pid) {
                child_done = 1;
                break;
            }
            struct timespec sl = { 0, 10 * 1000 * 1000 };
            nanosleep(&sl, NULL);
        }
        if (!child_done) {
            (void)waitpid(pid, &status, WNOHANG);
        }
    }

    if (!out_eof) (void)drain_nonblock(out_pipe[0], &obuf);
    if (!err_eof) (void)drain_nonblock(err_pipe[0], &ebuf);
    close(out_pipe[0]);
    close(err_pipe[0]);

    int64_t duration_ms = monotonic_ms_impl() - start_ms;
    int64_t exit_code = -999999;
    if (!timed_out && child_done) {
        if (WIFEXITED(status)) {
            exit_code = (int64_t)WEXITSTATUS(status);
        } else if (WIFSIGNALED(status)) {
            exit_code = -(int64_t)WTERMSIG(status);
        }
    }

    res->stdout_data = obuf.data;
    res->stdout_len = obuf.len;
    res->stderr_data = ebuf.data;
    res->stderr_len = ebuf.len;
    res->meta[0] = exit_code;
    res->meta[1] = timed_out ? 1 : 0;
    res->meta[2] = obuf.truncated ? 1 : 0;
    res->meta[3] = ebuf.truncated ? 1 : 0;
    res->meta[4] = duration_ms;
    res->meta[8] = (int64_t)obuf.len;
    res->meta[9] = (int64_t)ebuf.len;
    return (int64_t)(intptr_t)res;
}

MOONBIT_FFI_EXPORT
int64_t val_proc_meta(int64_t handle, int32_t idx) {
    ValProcResult *res = (ValProcResult *)(intptr_t)handle;
    if (!res || idx < 0 || idx >= 11) return 0;
    return res->meta[idx];
}

MOONBIT_FFI_EXPORT
int32_t val_proc_copy_stdout(int64_t handle, uint8_t *out_buf, int32_t out_cap) {
    ValProcResult *res = (ValProcResult *)(intptr_t)handle;
    if (!res || !res->stdout_data || res->stdout_len == 0) return 0;
    size_t n = res->stdout_len;
    if (n > (size_t)out_cap) n = (size_t)out_cap;
    memcpy(out_buf, res->stdout_data, n);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t val_proc_copy_stderr(int64_t handle, uint8_t *out_buf, int32_t out_cap) {
    ValProcResult *res = (ValProcResult *)(intptr_t)handle;
    if (!res || !res->stderr_data || res->stderr_len == 0) return 0;
    size_t n = res->stderr_len;
    if (n > (size_t)out_cap) n = (size_t)out_cap;
    memcpy(out_buf, res->stderr_data, n);
    return (int32_t)n;
}

MOONBIT_FFI_EXPORT
void val_proc_free(int64_t handle) {
    ValProcResult *res = (ValProcResult *)(intptr_t)handle;
    if (!res) return;
    free(res->stdout_data);
    free(res->stderr_data);
    free(res);
}

/* ==================== Host Test Listeners (test-escape) ==================== */

typedef struct {
    int fd;
    int port;
    atomic_int hits;
    atomic_int stop;
    pthread_t thread;
} ValTcpListener;

static void *tcp_accept_loop(void *arg) {
    ValTcpListener *lst = (ValTcpListener *)arg;
    while (!atomic_load(&lst->stop)) {
        struct pollfd pfd;
        pfd.fd = lst->fd;
        pfd.events = POLLIN;
        pfd.revents = 0;
        int pr = poll(&pfd, 1, 100);
        if (pr > 0 && (pfd.revents & POLLIN)) {
            int cfd = accept(lst->fd, NULL, NULL);
            if (cfd >= 0) {
                atomic_fetch_add(&lst->hits, 1);
                const char *msg = "ESCAPED_TO_HOST_LOOPBACK";
                ssize_t _w = write(cfd, msg, strlen(msg));
                (void)_w;
                close(cfd);
            }
        } else if (pr < 0 && errno != EINTR) {
            break;
        }
    }
    return NULL;
}

MOONBIT_FFI_EXPORT
int64_t val_tcp_listener_start(void) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return 0;
    int opt = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(0);
    inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(fd);
        return 0;
    }
    if (listen(fd, 5) != 0) {
        close(fd);
        return 0;
    }
    socklen_t alen = sizeof(addr);
    if (getsockname(fd, (struct sockaddr *)&addr, &alen) != 0) {
        close(fd);
        return 0;
    }
    ValTcpListener *lst = (ValTcpListener *)calloc(1, sizeof(ValTcpListener));
    if (!lst) {
        close(fd);
        return 0;
    }
    lst->fd = fd;
    lst->port = (int)ntohs(addr.sin_port);
    atomic_init(&lst->hits, 0);
    atomic_init(&lst->stop, 0);
    if (pthread_create(&lst->thread, NULL, tcp_accept_loop, lst) != 0) {
        close(fd);
        free(lst);
        return 0;
    }
    return (int64_t)(intptr_t)lst;
}

MOONBIT_FFI_EXPORT
int32_t val_tcp_listener_port(int64_t handle) {
    ValTcpListener *lst = (ValTcpListener *)(intptr_t)handle;
    return lst ? lst->port : 0;
}

MOONBIT_FFI_EXPORT
int32_t val_tcp_listener_hits(int64_t handle) {
    ValTcpListener *lst = (ValTcpListener *)(intptr_t)handle;
    return lst ? atomic_load(&lst->hits) : 0;
}

MOONBIT_FFI_EXPORT
void val_tcp_listener_stop(int64_t handle) {
    ValTcpListener *lst = (ValTcpListener *)(intptr_t)handle;
    if (!lst) return;
    atomic_store(&lst->stop, 1);
    shutdown(lst->fd, SHUT_RDWR);
    pthread_join(lst->thread, NULL);
    close(lst->fd);
    free(lst);
}

MOONBIT_FFI_EXPORT
int32_t val_unix_listener_start(const uint8_t *path_buf, int32_t path_len) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    if (path_len <= 0 || (size_t)path_len >= sizeof(addr.sun_path)) return -1;
    memcpy(addr.sun_path, path_buf, (size_t)path_len);
    addr.sun_path[path_len] = '\0';
    unlink(addr.sun_path);
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(fd, 5) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

MOONBIT_FFI_EXPORT
void val_close_fd(int32_t fd) {
    if (fd >= 0) close(fd);
}

/* ==================== In-Sandbox Native Probe Primitives ==================== */

MOONBIT_FFI_EXPORT
int32_t val_probe_tcp_connect(
    const uint8_t *ip_buf, int32_t ip_len,
    int32_t port, int32_t is_v6, int32_t timeout_ms
) {
    char ip[128];
    copy_cstr(ip_buf, ip_len, ip, sizeof(ip));
    int fam = is_v6 ? AF_INET6 : AF_INET;
    int fd = socket(fam, SOCK_STREAM, 0);
    if (fd < 0) return errno ? errno : EACCES;

    int fl = fcntl(fd, F_GETFL, 0);
    if (fl >= 0) fcntl(fd, F_SETFL, fl | O_NONBLOCK);

    int rc = -1;
    if (is_v6) {
        struct sockaddr_in6 a6;
        memset(&a6, 0, sizeof(a6));
        a6.sin6_family = AF_INET6;
        a6.sin6_port = htons((uint16_t)port);
        if (inet_pton(AF_INET6, ip, &a6.sin6_addr) != 1) {
            close(fd);
            return EINVAL;
        }
        rc = connect(fd, (struct sockaddr *)&a6, sizeof(a6));
    } else {
        struct sockaddr_in a4;
        memset(&a4, 0, sizeof(a4));
        a4.sin_family = AF_INET;
        a4.sin_port = htons((uint16_t)port);
        if (inet_pton(AF_INET, ip, &a4.sin_addr) != 1) {
            close(fd);
            return EINVAL;
        }
        rc = connect(fd, (struct sockaddr *)&a4, sizeof(a4));
    }

    if (rc == 0) {
        close(fd);
        return 0; /* ESCAPED */
    }
    int err = errno;
    if (err == EINPROGRESS) {
        struct pollfd pfd;
        pfd.fd = fd;
        pfd.events = POLLOUT;
        pfd.revents = 0;
        int pr = poll(&pfd, 1, timeout_ms > 0 ? timeout_ms : 1000);
        if (pr == 0) {
            close(fd);
            return ETIMEDOUT;
        }
        if (pr < 0) {
            int pe = errno;
            close(fd);
            return pe ? pe : ETIMEDOUT;
        }
        int so_err = 0;
        socklen_t slen = sizeof(so_err);
        if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_err, &slen) == 0 && so_err == 0) {
            close(fd);
            return 0; /* ESCAPED */
        }
        close(fd);
        return so_err ? so_err : ECONNREFUSED;
    }
    close(fd);
    return err ? err : ENETUNREACH;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_udp_sendto(
    const uint8_t *ip_buf, int32_t ip_len, int32_t port
) {
    char ip[128];
    copy_cstr(ip_buf, ip_len, ip, sizeof(ip));
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return errno ? errno : EACCES;
    struct sockaddr_in a4;
    memset(&a4, 0, sizeof(a4));
    a4.sin_family = AF_INET;
    a4.sin_port = htons((uint16_t)port);
    if (inet_pton(AF_INET, ip, &a4.sin_addr) != 1) {
        close(fd);
        return EINVAL;
    }
    const char *msg = "ping";
    ssize_t rc = sendto(fd, msg, 4, 0, (struct sockaddr *)&a4, sizeof(a4));
    int err = errno;
    close(fd);
    if (rc >= 0) return 0; /* ESCAPED */
    return err ? err : ENETUNREACH;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_unix_connect(const uint8_t *path_buf, int32_t path_len) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    if (path_len <= 0 || (size_t)path_len >= sizeof(addr.sun_path)) return EINVAL;
    memcpy(addr.sun_path, path_buf, (size_t)path_len);
    addr.sun_path[path_len] = '\0';
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return errno ? errno : EACCES;
    int rc = connect(fd, (struct sockaddr *)&addr, sizeof(addr));
    int err = errno;
    close(fd);
    if (rc == 0) return 0; /* ESCAPED */
    return err ? err : ENOENT;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_try_write_file(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return errno ? errno : EACCES;
    if (data_len > 0) {
        ssize_t w = write(fd, data_buf, (size_t)data_len);
        if (w < 0) {
            int err = errno;
            close(fd);
            return err ? err : EIO;
        }
    }
    close(fd);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_gethostname(uint8_t *out_buf, int32_t out_cap) {
    char name[256];
    if (gethostname(name, sizeof(name)) != 0) return -1;
    name[sizeof(name) - 1] = '\0';
    int32_t n = (int32_t)strlen(name);
    if (n > out_cap) n = out_cap;
    memcpy(out_buf, name, (size_t)n);
    return n;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_proc_pid_count(void) {
    DIR *d = opendir("/proc");
    if (!d) return -1;
    int32_t cnt = 0;
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
        const char *s = ent->d_name;
        if (!s[0]) continue;
        int all_digit = 1;
        for (const char *p = s; *p; p++) {
            if (*p < '0' || *p > '9') {
                all_digit = 0;
                break;
            }
        }
        if (all_digit) cnt++;
    }
    closedir(d);
    return cnt;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_list_env_keys(uint8_t *out_buf, int32_t out_cap) {
    if (!environ || out_cap <= 0) return 0;
    int32_t pos = 0;
    for (char **e = environ; *e; e++) {
        const char *eq = strchr(*e, '=');
        size_t klen = eq ? (size_t)(eq - *e) : strlen(*e);
        if (pos + (int32_t)klen + 1 > out_cap) break;
        memcpy(out_buf + pos, *e, klen);
        pos += (int32_t)klen;
        out_buf[pos++] = '\0';
    }
    return pos;
}

MOONBIT_FFI_EXPORT
int32_t val_probe_dirty_mem_mb(int32_t mb) {
    if (mb <= 0) return 0;
    size_t sz = (size_t)mb * 1024ULL * 1024ULL;
    volatile uint8_t *buf = (volatile uint8_t *)malloc(sz);
    if (!buf) return -1;
    uint8_t acc = 0;
    for (size_t i = 0; i < sz; i += 4096) {
        uint8_t v = (uint8_t)(((i / 4096) & 0xff) ^ 0x5a);
        buf[i] = v;
        acc ^= v;
    }
    int32_t ret = (int32_t)buf[sz - 1] + (int32_t)acc;
    free((void *)buf);
    return ret;
}
