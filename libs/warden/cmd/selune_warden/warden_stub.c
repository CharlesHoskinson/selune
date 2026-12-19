/*
 * Thin POSIX C11 helper stub for hoskinson/selune_warden native CLI.
 * Zero shell invocation (no system/popen); uses POSIX stat/statvfs/readdir/posix_spawn.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
  if (len < 0) len = 0;
  size_t n = (size_t)len;
  if (n >= cap) n = cap - 1;
  if (n > 0) memcpy(dst, src, n);
  dst[n] = '\0';
}

static int mkdir_parents(const char *file_path) {
  char tmp[PATH_MAX];
  size_t n = strlen(file_path);
  if (n >= sizeof(tmp)) return -1;
  memcpy(tmp, file_path, n + 1);
  char *slash = strrchr(tmp, '/');
  if (!slash || slash == tmp) return 0;
  *slash = '\0';
  for (char *p = tmp + 1; *p; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(tmp, 0755) != 0 && errno != EEXIST) return -1;
      *p = '/';
    }
  }
  if (mkdir(tmp, 0755) != 0 && errno != EEXIST) return -1;
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t warden_file_exists(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct stat st;
  return stat(path, &st) == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int64_t warden_file_mtime(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct stat st;
  if (stat(path, &st) != 0) return 0;
  return (int64_t)st.st_mtime;
}

static int32_t g_last_read_status = 0;
static int32_t g_last_walk_flags = 0;

MOONBIT_FFI_EXPORT
int64_t warden_file_size(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct stat st;
  if (stat(path, &st) != 0) return -1;
  return (int64_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t warden_last_read_status(void) {
  return g_last_read_status;
}

MOONBIT_FFI_EXPORT
int32_t warden_read_file(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap) {
  g_last_read_status = 0;
  if (out_cap < 0) {
    g_last_read_status = -1;
    return -1;
  }
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  int fd = open(path, O_RDONLY);
  if (fd < 0) {
    g_last_read_status = -1;
    return -1;
  }
  int32_t total = 0;
  while (total < out_cap) {
    ssize_t r = read(fd, out_buf + total, (size_t)(out_cap - total));
    if (r < 0) {
      if (errno == EINTR) continue;
      close(fd);
      g_last_read_status = -1;
      return -1;
    }
    if (r == 0) break;
    total += (int32_t)r;
  }
  if (total == out_cap) {
    uint8_t extra = 0;
    for (;;) {
      ssize_t r = read(fd, &extra, 1);
      if (r < 0) {
        if (errno == EINTR) continue;
        close(fd);
        g_last_read_status = -1;
        return -1;
      }
      if (r > 0) {
        g_last_read_status = 1;
      }
      break;
    }
  }
  close(fd);
  return total;
}

MOONBIT_FFI_EXPORT
int32_t warden_append_file(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len) {
  if (data_len < 0) return -1;
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  if (mkdir_parents(path) != 0) return -1;
  int fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
  if (fd < 0) return -1;
  int32_t off = 0;
  while (off < data_len) {
    ssize_t w = write(fd, data_buf + off, (size_t)(data_len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    off += (int32_t)w;
  }
  close(fd);
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t warden_write_file(
    const uint8_t *path_buf, int32_t path_len,
    const uint8_t *data_buf, int32_t data_len) {
  if (data_len < 0) return -1;
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  if (mkdir_parents(path) != 0) return -1;
  int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (fd < 0) return -1;
  int32_t off = 0;
  while (off < data_len) {
    ssize_t w = write(fd, data_buf + off, (size_t)(data_len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    off += (int32_t)w;
  }
  close(fd);
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t warden_utc_timestamp(uint8_t *out_buf, int32_t out_cap) {
  if (out_cap < 21) return -1;
  time_t now = time(NULL);
  struct tm utc_tm;
  if (!gmtime_r(&now, &utc_tm)) return -1;
  int n = snprintf((char *)out_buf, (size_t)out_cap,
                   "%04d-%02d-%02dT%02d:%02d:%02dZ",
                   utc_tm.tm_year + 1900, utc_tm.tm_mon + 1, utc_tm.tm_mday,
                   utc_tm.tm_hour, utc_tm.tm_min, utc_tm.tm_sec);
  return (n > 0 && n < out_cap) ? n : -1;
}

MOONBIT_FFI_EXPORT
int32_t warden_fs_used_pct(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct statvfs vfs;
  if (statvfs(path, &vfs) != 0 || vfs.f_blocks == 0) return -1;
  unsigned long long total = (unsigned long long)vfs.f_blocks;
  unsigned long long avail = (unsigned long long)vfs.f_bfree;
  if (avail >= total) return 0;
  unsigned long long used = total - avail;
  return (int32_t)((used * 100ULL) / total);
}

/* Writes "major:minor" of the device holding path; returns length, or -1. */
MOONBIT_FFI_EXPORT
int32_t warden_path_device(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct stat st;
  if (stat(path, &st) != 0) return -1;
  int n = snprintf((char *)out_buf, (size_t)out_cap, "%u:%u",
                   (unsigned)major(st.st_dev), (unsigned)minor(st.st_dev));
  if (n < 0 || n >= out_cap) return -1;
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t warden_fs_used_mib(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct statvfs vfs;
  if (statvfs(path, &vfs) != 0 || vfs.f_blocks == 0) return -1;
  unsigned long long total = (unsigned long long)vfs.f_blocks;
  unsigned long long avail = (unsigned long long)vfs.f_bfree;
  unsigned long long used_blocks = (avail < total) ? (total - avail) : 0ULL;
  unsigned long long frsize = vfs.f_frsize ? (unsigned long long)vfs.f_frsize
                                           : (unsigned long long)vfs.f_bsize;
  unsigned long long used_bytes = used_blocks * frsize;
  return (int32_t)(used_bytes / (1024ULL * 1024ULL));
}

static int skip_walk_dir(const char *name) {
  return strcmp(name, ".") == 0 ||
         strcmp(name, "..") == 0 ||
         strcmp(name, ".git") == 0 ||
         strcmp(name, "_build") == 0 ||
         strcmp(name, ".mooncakes") == 0 ||
         strcmp(name, ".lake") == 0 ||
         strcmp(name, "node_modules") == 0 ||
         strcmp(name, "target") == 0;
}

typedef struct {
  uint8_t *buf;
  int32_t cap;
  int32_t len;
  int32_t flags;
} walk_buf_t;

static void walk_append_line(walk_buf_t *wb, const char *rel) {
  size_t n = strlen(rel);
  if (wb->len + (int32_t)n + 1 >= wb->cap) {
    wb->flags |= 1;
    return;
  }
  memcpy(wb->buf + wb->len, rel, n);
  wb->len += (int32_t)n;
  wb->buf[wb->len++] = '\n';
}

static void walk_rec(const char *root, const char *rel, walk_buf_t *wb, int depth) {
  if (depth > 24) {
    wb->flags |= 2;
    return;
  }
  if (wb->len >= wb->cap - 256) {
    wb->flags |= 1;
    return;
  }
  char full[PATH_MAX];
  int fn = 0;
  if (rel[0] == '\0') {
    fn = snprintf(full, sizeof(full), "%s", root);
  } else {
    fn = snprintf(full, sizeof(full), "%s/%s", root, rel);
  }
  if (fn < 0 || (size_t)fn >= sizeof(full)) {
    wb->flags |= 1;
    return;
  }
  DIR *d = opendir(full);
  if (!d) {
    wb->flags |= 4;
    return;
  }
  struct dirent *ent;
  while ((ent = readdir(d)) != NULL) {
    if (skip_walk_dir(ent->d_name)) continue;
    char child_rel[PATH_MAX];
    char child_full[PATH_MAX];
    int rn = 0;
    if (rel[0] == '\0') {
      rn = snprintf(child_rel, sizeof(child_rel), "%s", ent->d_name);
    } else {
      rn = snprintf(child_rel, sizeof(child_rel), "%s/%s", rel, ent->d_name);
    }
    if (rn < 0 || (size_t)rn >= sizeof(child_rel)) {
      wb->flags |= 1;
      continue;
    }
    int cn = snprintf(child_full, sizeof(child_full), "%s/%s", root, child_rel);
    if (cn < 0 || (size_t)cn >= sizeof(child_full)) {
      wb->flags |= 1;
      continue;
    }
    struct stat st;
    if (lstat(child_full, &st) != 0) {
      wb->flags |= 4;
      continue;
    }
    if (S_ISDIR(st.st_mode)) {
      walk_rec(root, child_rel, wb, depth + 1);
    } else if (S_ISREG(st.st_mode)) {
      walk_append_line(wb, child_rel);
    }
  }
  closedir(d);
}

MOONBIT_FFI_EXPORT
int32_t warden_last_walk_status(void) {
  return g_last_walk_flags;
}

MOONBIT_FFI_EXPORT
int32_t warden_walk_files(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  g_last_walk_flags = 0;
  if (out_cap <= 0) {
    g_last_walk_flags = 1;
    return -1;
  }
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  walk_buf_t wb = { out_buf, out_cap, 0, 0 };
  walk_rec(root, "", &wb, 0);
  g_last_walk_flags = wb.flags;
  return wb.len;
}

static int run_git_capture(const char *root, char *const argv[], char *out, size_t cap) {
  int pipefd[2];
  if (pipe(pipefd) != 0) return -1;
  posix_spawn_file_actions_t fa;
  if (posix_spawn_file_actions_init(&fa) != 0) {
    close(pipefd[0]);
    close(pipefd[1]);
    return -1;
  }
  posix_spawn_file_actions_addclose(&fa, pipefd[0]);
  posix_spawn_file_actions_adddup2(&fa, pipefd[1], STDOUT_FILENO);
  posix_spawn_file_actions_addopen(&fa, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
  posix_spawn_file_actions_addclose(&fa, pipefd[1]);

  (void)setenv("GIT_NO_LAZY_FETCH", "1", 1);
  pid_t pid = 0;
  int rc = posix_spawnp(&pid, "git", &fa, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&fa);
  close(pipefd[1]);
  if (rc != 0) {
    close(pipefd[0]);
    return -1;
  }
  size_t total = 0;
  while (total + 1 < cap) {
    ssize_t r = read(pipefd[0], out + total, cap - 1 - total);
    if (r < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (r == 0) break;
    total += (size_t)r;
  }
  out[total] = '\0';
  close(pipefd[0]);
  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
  (void)root;
  return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? (int)total : -1;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_head(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char tmp[128];
  char *argv[] = { "git", "-C", root, "rev-parse", "--short", "HEAD", NULL };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  if (n <= 0) return 0;
  while (n > 0 && (tmp[n - 1] == '\n' || tmp[n - 1] == '\r' || tmp[n - 1] == ' ')) {
    n--;
  }
  if (n > out_cap) n = out_cap;
  memcpy(out_buf, tmp, (size_t)n);
  return n;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_worktree_count(const uint8_t *root_buf, int32_t root_len) {
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char tmp[8192];
  char *argv[] = { "git", "-C", root, "worktree", "list", "--porcelain", NULL };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  if (n <= 0) return 1;
  int count = 0;
  const char *p = tmp;
  while ((p = strstr(p, "worktree ")) != NULL) {
    if (p == tmp || *(p - 1) == '\n') count++;
    p += 9;
  }
  return count > 0 ? count : 1;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_dirty_count(const uint8_t *root_buf, int32_t root_len) {
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char *tmp = (char *)malloc(262144);
  if (!tmp) return 0;
  char *argv[] = { "git", "-C", root, "status", "--porcelain", NULL };
  int n = run_git_capture(root, argv, tmp, 262144);
  int lines = 0;
  if (n > 0) {
    for (int i = 0; i < n; i++) {
      if (tmp[i] == '\n') lines++;
    }
  }
  free(tmp);
  return lines;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_local_branches(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char *argv[] = {
    "git", "-C", root, "for-each-ref", "--format=%(refname:short)", "refs/heads", NULL
  };
  return (int32_t)run_git_capture(root, argv, (char *)out_buf, (size_t)out_cap);
}

MOONBIT_FFI_EXPORT
int32_t warden_git_worktrees_porcelain(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char *argv[] = {
    "git", "-C", root, "worktree", "list", "--porcelain", NULL
  };
  return (int32_t)run_git_capture(root, argv, (char *)out_buf, (size_t)out_cap);
}

MOONBIT_FFI_EXPORT
int32_t warden_git_ls_files(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *prefix_buf, int32_t prefix_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  char prefix[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(prefix_buf, prefix_len, prefix, sizeof(prefix));
  char *argv[] = {
    "git", "-C", root, "ls-files", "--", prefix, NULL
  };
  return (int32_t)run_git_capture(root, argv, (char *)out_buf, (size_t)out_cap);
}

MOONBIT_FFI_EXPORT
int32_t warden_git_check_ignore(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *rel_buf, int32_t rel_len) {
  char root[PATH_MAX];
  char rel[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(rel_buf, rel_len, rel, sizeof(rel));
  char tmp[64];
  char *argv[] = {
    "git", "-C", root, "check-ignore", "-q", "--", rel, NULL
  };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  return (n >= 0) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_structural_head(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return 0;
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  char tmp[128];
  char *argv[] = {
    "git", "-C", root, "log", "-1", "--format=%H", "--",
    "libs/", "proofs/", "spec/", "ffi/", "bindings/", NULL
  };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  if (n <= 0) return 0;
  while (n > 0 && (tmp[n - 1] == '\n' || tmp[n - 1] == '\r' || tmp[n - 1] == ' ')) {
    n--;
  }
  if (n > out_cap) n = out_cap;
  memcpy(out_buf, tmp, (size_t)n);
  return n;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_rev_parse(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *rev_buf, int32_t rev_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  char rev[256];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(rev_buf, rev_len, rev, sizeof(rev));
  if (rev[0] == '\0') return -1;
  char tmp[128];
  char *argv[] = {
    "git", "-C", root, "rev-parse", "--verify", "--quiet", rev, NULL
  };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  if (n <= 0) return -1;
  while (n > 0 && (tmp[n - 1] == '\n' || tmp[n - 1] == '\r' || tmp[n - 1] == ' ')) {
    n--;
  }
  if (n <= 0) return -1;
  if (n >= out_cap) n = out_cap - 1;
  memcpy(out_buf, tmp, (size_t)n);
  out_buf[n] = '\0';
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_default_base_ref(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *head_buf, int32_t head_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  char head[256];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(head_buf, head_len, head, sizeof(head));
  char head_parent[280];
  if (head[0] == '\0') {
    snprintf(head_parent, sizeof(head_parent), "%s", "HEAD^");
  } else {
    snprintf(head_parent, sizeof(head_parent), "%s^", head);
  }
  char base_ref[128];
  char *tag_argv[] = {
    "git", "-C", root, "describe", "--tags", "--abbrev=0", head_parent, NULL
  };
  int tn = run_git_capture(root, tag_argv, base_ref, sizeof(base_ref));
  while (tn > 0 && (base_ref[tn - 1] == '\n' || base_ref[tn - 1] == '\r' || base_ref[tn - 1] == ' ')) {
    tn--;
  }
  if (tn <= 0) {
    if (head[0] == '\0') {
      tn = snprintf(base_ref, sizeof(base_ref), "%s", "HEAD~1");
    } else {
      tn = snprintf(base_ref, sizeof(base_ref), "%s~1", head);
    }
  }
  if (tn <= 0) return -1;
  if (tn >= out_cap) tn = out_cap - 1;
  memcpy(out_buf, base_ref, (size_t)tn);
  out_buf[tn] = '\0';
  return (int32_t)tn;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_is_ancestor(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *anc_buf, int32_t anc_len,
    const uint8_t *desc_buf, int32_t desc_len) {
  char root[PATH_MAX];
  char anc[256];
  char desc[256];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(anc_buf, anc_len, anc, sizeof(anc));
  copy_cstr(desc_buf, desc_len, desc, sizeof(desc));
  if (anc[0] == '\0' || desc[0] == '\0') return 0;
  char tmp[64];
  char *argv[] = {
    "git", "-C", root, "merge-base", "--is-ancestor", anc, desc, NULL
  };
  int n = run_git_capture(root, argv, tmp, sizeof(tmp));
  return (n >= 0) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_diff_names_between(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *rev_a_buf, int32_t rev_a_len,
    const uint8_t *rev_b_buf, int32_t rev_b_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  char rev_a[256];
  char rev_b[256];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(rev_a_buf, rev_a_len, rev_a, sizeof(rev_a));
  copy_cstr(rev_b_buf, rev_b_len, rev_b, sizeof(rev_b));
  if (rev_a[0] == '\0' || rev_b[0] == '\0') return -1;
  char range_arg[544];
  snprintf(range_arg, sizeof(range_arg), "%s..%s", rev_a, rev_b);
  char *argv[] = {
    "git", "-C", root, "diff", "--no-renames", "--name-only", range_arg, NULL
  };
  int n = run_git_capture(root, argv, (char *)out_buf, (size_t)out_cap);
  if (n < 0 || n >= out_cap - 1) return -1;
  out_buf[n] = '\0';
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_changed_paths_range(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *base_buf, int32_t base_len,
    const uint8_t *head_buf, int32_t head_len,
    int32_t include_dirty,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  char base_ref[256];
  char head_ref[256];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  copy_cstr(base_buf, base_len, base_ref, sizeof(base_ref));
  copy_cstr(head_buf, head_len, head_ref, sizeof(head_ref));
  if (head_ref[0] == '\0') {
    snprintf(head_ref, sizeof(head_ref), "%s", "HEAD");
  }
  if (base_ref[0] == '\0') {
    char head_parent[280];
    snprintf(head_parent, sizeof(head_parent), "%s^", head_ref);
    char *tag_argv[] = {
      "git", "-C", root, "describe", "--tags", "--abbrev=0", head_parent, NULL
    };
    int tn = run_git_capture(root, tag_argv, base_ref, sizeof(base_ref));
    while (tn > 0 && (base_ref[tn - 1] == '\n' || base_ref[tn - 1] == '\r' || base_ref[tn - 1] == ' ')) {
      tn--;
    }
    if (tn <= 0) {
      snprintf(base_ref, sizeof(base_ref), "%s~1", head_ref);
    } else {
      base_ref[tn] = '\0';
    }
  }
  char range_arg[544];
  snprintf(range_arg, sizeof(range_arg), "%s..%s", base_ref, head_ref);
  char *diff1_argv[] = {
    "git", "-C", root, "diff", "-z", "--diff-filter=ACMR", "--name-only", range_arg, NULL
  };
  int n1 = run_git_capture(root, diff1_argv, (char *)out_buf, (size_t)out_cap);
  /* Output is NUL-delimited (-z), names verbatim with no C-style quoting.
   * -1 = unknown (unresolvable ref, diff error, truncation); 0 = proven empty. */
  if (n1 < 0 || n1 >= out_cap - 1) {
    out_buf[0] = '\0';
    return -1;
  }
  size_t pos = (size_t)n1;
  if (include_dirty != 0) {
    if (pos + 2 >= (size_t)out_cap) {
      out_buf[0] = '\0';
      return -1;
    }
    char *diff2_argv[] = {
      "git", "-C", root, "diff", "-z", "--diff-filter=ACMR", "--name-only", "HEAD", NULL
    };
    int n2 = run_git_capture(root, diff2_argv, (char *)(out_buf + pos), (size_t)out_cap - pos);
    if (n2 < 0 || pos + (size_t)n2 >= (size_t)out_cap - 1) {
      out_buf[0] = '\0';
      return -1;
    }
    pos += (size_t)n2;
  }
  if (pos >= (size_t)out_cap) pos = (size_t)out_cap - 1;
  out_buf[pos] = '\0';
  return (int32_t)pos;
}

MOONBIT_FFI_EXPORT
int32_t warden_git_changed_paths(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  const uint8_t empty[1] = { 0 };
  const uint8_t head_s[] = "HEAD";
  return warden_git_changed_paths_range(
    root_buf, root_len, empty, 0, head_s, 4, 0, out_buf, out_cap
  );
}

MOONBIT_FFI_EXPORT
int32_t warden_git_status_porcelain_scqa(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (!out_buf || out_cap <= 1) return -1;
  char root[PATH_MAX];
  copy_cstr(root_buf, root_len, root, sizeof(root));
  if (root[0] == '\0') return -1;
  char *argv[] = {
    "git", "-C", root, "status", "--porcelain", "--",
    "games/selunecraft", "site/play", "libs/jenevelle",
    "site/assets", "scripts/verify-web-v3.mjs", NULL
  };
  int n = run_git_capture(root, argv, (char *)out_buf, (size_t)out_cap);
  if (n < 0 || n >= out_cap - 1) return -1;
  out_buf[n] = '\0';
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int64_t warden_unix_epoch_sec(void) {
  return (int64_t)time(NULL);
}

MOONBIT_FFI_EXPORT
int32_t warden_stop_flag_present(void) {
  char path[PATH_MAX];
  const char *xdg = getenv("XDG_RUNTIME_DIR");
  int n = 0;
  if (xdg && xdg[0] != '\0') {
    n = snprintf(path, sizeof(path), "%s/disk-governor/STOP", xdg);
  } else {
    n = snprintf(path, sizeof(path), "/run/user/%u/disk-governor/STOP", (unsigned int)geteuid());
  }
  if (n <= 0 || (size_t)n >= sizeof(path)) return 0;
  struct stat st;
  return stat(path, &st) == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
void warden_exit(int32_t code) {
  exit(code);
}
