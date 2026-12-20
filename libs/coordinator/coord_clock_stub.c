/*
 * Thin POSIX C11 host clock and git repository tree resolver stub for
 * hoskinson/selune_coordinator (`Q08-24`, `Q08-25`, `Q08-27`).
 * Zero shell invocation (no system/popen); uses POSIX time/pipe/posix_spawnp.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include <moonbit.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int copy_cstr_checked(
    const uint8_t *src, int32_t len, char *dst, size_t cap) {
  if (len <= 0 || (size_t)len >= cap) {
    return -1;
  }
  if (memchr(src, 0, (size_t)len) != NULL) {
    return -1;
  }
  memcpy(dst, src, (size_t)len);
  dst[len] = '\0';
  return 0;
}

static int run_git_capture(char *const argv[], char *out, size_t cap) {
  int pipefd[2];
  if (pipe(pipefd) != 0) {
    return -1;
  }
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
  return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? (int)total : -1;
}

static int32_t copy_trimmed_oid(
    const char *tmp, int n, uint8_t *out_buf, int32_t out_cap) {
  if (n <= 0 || out_cap <= 0) {
    return -1;
  }
  while (n > 0 && (tmp[n - 1] == '\n' || tmp[n - 1] == '\r' || tmp[n - 1] == ' ')) {
    n--;
  }
  if (n < 40 || n > 64 || n > out_cap) {
    return -1;
  }
  memcpy(out_buf, tmp, (size_t)n);
  return (int32_t)n;
}

MOONBIT_FFI_EXPORT
int64_t selune_coord_unix_epoch_sec(void) {
  time_t now = time(NULL);
  if (now < 0) {
    return -1;
  }
  return (int64_t)now;
}

MOONBIT_FFI_EXPORT
int32_t selune_coord_resolve_repo_tree(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  char root[PATH_MAX];
  if (copy_cstr_checked(root_buf, root_len, root, sizeof(root)) != 0) {
    return -1;
  }
  char tmp[128];
  char *argv[] = {
    "git", "-C", root, "rev-parse", "--verify", "--quiet", "HEAD^{tree}", NULL
  };
  int n = run_git_capture(argv, tmp, sizeof(tmp));
  return copy_trimmed_oid(tmp, n, out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t selune_coord_resolve_repo_head(
    const uint8_t *root_buf, int32_t root_len,
    uint8_t *out_buf, int32_t out_cap) {
  char root[PATH_MAX];
  if (copy_cstr_checked(root_buf, root_len, root, sizeof(root)) != 0) {
    return -1;
  }
  char tmp[128];
  char *argv[] = {
    "git", "-C", root, "rev-parse", "--verify", "--quiet", "HEAD", NULL
  };
  int n = run_git_capture(argv, tmp, sizeof(tmp));
  return copy_trimmed_oid(tmp, n, out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t selune_coord_resolve_repo_rev_tree(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *rev_buf, int32_t rev_len,
    uint8_t *out_buf, int32_t out_cap) {
  char root[PATH_MAX];
  if (copy_cstr_checked(root_buf, root_len, root, sizeof(root)) != 0) {
    return -1;
  }
  char rev[80];
  if (copy_cstr_checked(rev_buf, rev_len, rev, 65) != 0) {
    return -1;
  }
  if (strcmp(rev, "HEAD") != 0) {
    if (rev_len < 4 || rev_len > 64) {
      return -1;
    }
    for (int32_t i = 0; i < rev_len; i++) {
      unsigned char c = (unsigned char)rev[i];
      int ok = (c >= '0' && c <= '9') ||
               (c >= 'a' && c <= 'f') ||
               (c >= 'A' && c <= 'F');
      if (!ok) {
        return -1;
      }
    }
  }
  char rev_tree[96];
  size_t rlen = strlen(rev);
  memcpy(rev_tree, rev, rlen);
  memcpy(rev_tree + rlen, "^{tree}", 8);
  char tmp[128];
  char *argv[] = {
    "git", "-C", root, "rev-parse", "--verify", "--quiet", rev_tree, NULL
  };
  int n = run_git_capture(argv, tmp, sizeof(tmp));
  return copy_trimmed_oid(tmp, n, out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t selune_coord_resolve_repo_dirty_count(
    const uint8_t *root_buf, int32_t root_len) {
  char root[PATH_MAX];
  if (copy_cstr_checked(root_buf, root_len, root, sizeof(root)) != 0) {
    return -1;
  }
  int pipefd[2];
  if (pipe(pipefd) != 0) {
    return -1;
  }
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
  char *argv[] = {
    "git", "-C", root, "status", "--porcelain", NULL
  };
  pid_t pid = 0;
  int rc = posix_spawnp(&pid, "git", &fa, NULL, argv, environ);
  posix_spawn_file_actions_destroy(&fa);
  close(pipefd[1]);
  if (rc != 0) {
    close(pipefd[0]);
    return -1;
  }
  int32_t lines = 0;
  int in_line = 0;
  char chunk[4096];
  for (;;) {
    ssize_t r = read(pipefd[0], chunk, sizeof(chunk));
    if (r < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (r == 0) break;
    for (ssize_t i = 0; i < r; i++) {
      if (chunk[i] == '\n') {
        if (in_line) {
          lines++;
          in_line = 0;
        }
      } else {
        in_line = 1;
      }
    }
  }
  if (in_line) {
    lines++;
  }
  close(pipefd[0]);
  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
  return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? lines : -1;
}

MOONBIT_FFI_EXPORT
int64_t selune_coord_monotonic_ns(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return -1;
  }
  if (ts.tv_sec < 0 || ts.tv_nsec < 0) {
    return -1;
  }
  return ((int64_t)ts.tv_sec) * 1000000000LL + (int64_t)ts.tv_nsec;
}

MOONBIT_FFI_EXPORT
int64_t selune_coord_file_size(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  if (copy_cstr_checked(path_buf, path_len, path, sizeof(path)) != 0) {
    return -1;
  }
  struct stat st;
  if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) {
    return -1;
  }
  if (st.st_size < 0 || st.st_size > 16 * 1024 * 1024) {
    return -1;
  }
  return (int64_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t selune_coord_read_file(
    const uint8_t *path_buf, int32_t path_len, uint8_t *out_buf, int32_t out_cap) {
  char path[PATH_MAX];
  if (out_cap < 0 || copy_cstr_checked(path_buf, path_len, path, sizeof(path)) != 0) {
    return -1;
  }
  int fd = open(path, O_RDONLY);
  if (fd < 0) {
    return -1;
  }
  int32_t total = 0;
  while (total < out_cap) {
    ssize_t r = read(fd, out_buf + total, (size_t)(out_cap - total));
    if (r < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    if (r == 0) break;
    total += (int32_t)r;
  }
  uint8_t extra = 0;
  ssize_t more = read(fd, &extra, 1);
  close(fd);
  if (more > 0) {
    return -2;
  }
  return total;
}
