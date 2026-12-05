/*
 * Portable POSIX filesystem, symlink-resolving realpath, directory walk,
 * and temp-dir helper stub for hoskinson/agentic_knowledge graphify_cmd CLI.
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#if defined(__APPLE__)
/* Darwin: mkdtemp and friends are declared under _DARWIN_C_SOURCE. */
#define _DARWIN_C_SOURCE 1
#endif

#include <moonbit.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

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

MOONBIT_FFI_EXPORT
int32_t know_proc_mkdtemp(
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
int32_t know_proc_rm_rf(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    if (!path[0] || strcmp(path, "/") == 0) return -1;
    return rm_rf_impl(path) == 0 ? 0 : -1;
}

MOONBIT_FFI_EXPORT
int32_t know_proc_realpath(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap
) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    char resolved[PATH_MAX];
    if (!realpath(path, resolved)) return -1;
    int32_t rlen = (int32_t)strlen(resolved);
    if (rlen > out_cap) return -1;
    memcpy(out_buf, resolved, (size_t)rlen);
    return rlen;
}

MOONBIT_FFI_EXPORT
int32_t know_proc_mkdir_p(const uint8_t *path_buf, int32_t path_len) {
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

MOONBIT_FFI_EXPORT
int32_t know_proc_symlink(
    const uint8_t *target_buf, int32_t target_len,
    const uint8_t *link_buf, int32_t link_len
) {
    char target[PATH_MAX];
    char linkp[PATH_MAX];
    copy_cstr(target_buf, target_len, target, sizeof(target));
    copy_cstr(link_buf, link_len, linkp, sizeof(linkp));
    return symlink(target, linkp) == 0 ? 0 : -1;
}

static void walk_files_impl(const char *root, const char *rel, FILE *fp) {
    char full[PATH_MAX];
    if (rel[0]) {
        if (snprintf(full, sizeof(full), "%s/%s", root, rel) >= (int)sizeof(full)) return;
    } else {
        if (snprintf(full, sizeof(full), "%s", root) >= (int)sizeof(full)) return;
    }
    DIR *dir = opendir(full);
    if (!dir) return;
    struct dirent *ent;
    char child_rel[PATH_MAX];
    char child_full[PATH_MAX];
    while ((ent = readdir(dir)) != NULL) {
        if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
        if (strcmp(ent->d_name, ".git") == 0 ||
            strcmp(ent->d_name, "_build") == 0 ||
            strcmp(ent->d_name, ".mooncakes") == 0 ||
            strcmp(ent->d_name, "target") == 0) {
            continue;
        }
        if (rel[0]) {
            if (snprintf(child_rel, sizeof(child_rel), "%s/%s", rel, ent->d_name) >= (int)sizeof(child_rel)) continue;
        } else {
            if (snprintf(child_rel, sizeof(child_rel), "%s", ent->d_name) >= (int)sizeof(child_rel)) continue;
        }
        if (snprintf(child_full, sizeof(child_full), "%s/%s", root, child_rel) >= (int)sizeof(child_full)) continue;
        struct stat st;
        /* Use stat so symlinks to regular files are also inspected and caught by realpath gate! */
        if (stat(child_full, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            walk_files_impl(root, child_rel, fp);
        } else if (S_ISREG(st.st_mode)) {
            fputs(child_rel, fp);
            fputc('\n', fp);
        }
    }
    closedir(dir);
}

MOONBIT_FFI_EXPORT
int32_t know_proc_walk_files(
    const uint8_t *root_buf, int32_t root_len,
    const uint8_t *out_buf, int32_t out_len
) {
    char root[PATH_MAX];
    char out_path[PATH_MAX];
    copy_cstr(root_buf, root_len, root, sizeof(root));
    copy_cstr(out_buf, out_len, out_path, sizeof(out_path));
    FILE *fp = fopen(out_path, "wb");
    if (!fp) return -1;
    walk_files_impl(root, "", fp);
    fclose(fp);
    return 0;
}

MOONBIT_FFI_EXPORT
int32_t know_proc_is_file(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISREG(st.st_mode) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t know_proc_is_dir(const uint8_t *path_buf, int32_t path_len) {
    char path[PATH_MAX];
    copy_cstr(path_buf, path_len, path, sizeof(path));
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISDIR(st.st_mode) ? 1 : 0;
}
