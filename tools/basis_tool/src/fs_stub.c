#if defined(__linux__) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#include "moonbit.h"

static int32_t g_last_errno = 0;

static char *bytes_to_cstr(moonbit_bytes_t b) {
  int32_t n = Moonbit_array_length(b);
  char *s = (char *)malloc((size_t)n + 1U);
  if (s == NULL) {
    return NULL;
  }
  if (n > 0) {
    memcpy(s, b, (size_t)n);
  }
  s[n] = '\0';
  return s;
}

static moonbit_bytes_t make_bytes_copy(const void *data, size_t n) {
  if (n > (size_t)INT32_MAX) {
    g_last_errno = EOVERFLOW;
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)n, 0);
  if (n > 0 && data != NULL) {
    memcpy(out, data, n);
  }
  return out;
}

int32_t basis_tool_last_errno(void) {
  return g_last_errno;
}

moonbit_bytes_t basis_tool_read_file(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  FILE *fp = fopen(path, "rb");
  free(path);
  if (fp == NULL) {
    g_last_errno = errno ? errno : EIO;
    return moonbit_make_bytes(0, 0);
  }
  size_t cap = 4096U;
  size_t len = 0U;
  uint8_t *buf = (uint8_t *)malloc(cap);
  if (buf == NULL) {
    fclose(fp);
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  for (;;) {
    if (len == cap) {
      size_t next_cap = cap * 2U;
      uint8_t *next = (uint8_t *)realloc(buf, next_cap);
      if (next == NULL) {
        free(buf);
        fclose(fp);
        g_last_errno = ENOMEM;
        return moonbit_make_bytes(0, 0);
      }
      buf = next;
      cap = next_cap;
    }
    size_t got = fread(buf + len, 1U, cap - len, fp);
    len += got;
    if (got == 0U) {
      if (ferror(fp)) {
        g_last_errno = errno ? errno : EIO;
        free(buf);
        fclose(fp);
        return moonbit_make_bytes(0, 0);
      }
      break;
    }
  }
  fclose(fp);
  moonbit_bytes_t out = make_bytes_copy(buf, len);
  free(buf);
  return out;
}

moonbit_bytes_t basis_tool_read_stdin(void) {
  g_last_errno = 0;
  size_t cap = 4096U;
  size_t len = 0U;
  uint8_t *buf = (uint8_t *)malloc(cap);
  if (buf == NULL) {
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  for (;;) {
    if (len == cap) {
      size_t next_cap = cap * 2U;
      uint8_t *next = (uint8_t *)realloc(buf, next_cap);
      if (next == NULL) {
        free(buf);
        g_last_errno = ENOMEM;
        return moonbit_make_bytes(0, 0);
      }
      buf = next;
      cap = next_cap;
    }
    size_t got = fread(buf + len, 1U, cap - len, stdin);
    len += got;
    if (got == 0U) {
      if (ferror(stdin)) {
        g_last_errno = errno ? errno : EIO;
        free(buf);
        return moonbit_make_bytes(0, 0);
      }
      break;
    }
  }
  moonbit_bytes_t out = make_bytes_copy(buf, len);
  free(buf);
  return out;
}

int32_t basis_tool_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return -1;
  }
  FILE *fp = fopen(path, "wb");
  free(path);
  if (fp == NULL) {
    g_last_errno = errno ? errno : EIO;
    return -1;
  }
  int32_t n = Moonbit_array_length(data_b);
  if (n > 0) {
    size_t written = fwrite(data_b, 1U, (size_t)n, fp);
    if (written != (size_t)n) {
      g_last_errno = errno ? errno : EIO;
      fclose(fp);
      return -1;
    }
  }
  if (fclose(fp) != 0) {
    g_last_errno = errno ? errno : EIO;
    return -1;
  }
  return 0;
}

int32_t basis_tool_path_kind(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return 0;
  }
  struct stat st;
  int rc = stat(path, &st);
  free(path);
  if (rc != 0) {
    return 0;
  }
  if (S_ISREG(st.st_mode)) {
    return 1;
  }
  if (S_ISDIR(st.st_mode)) {
    return 2;
  }
  return 3;
}

moonbit_bytes_t basis_tool_list_dir(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  DIR *dp = opendir(path);
  free(path);
  if (dp == NULL) {
    g_last_errno = errno ? errno : EIO;
    return moonbit_make_bytes(0, 0);
  }
  size_t cap = 1024U;
  size_t len = 0U;
  uint8_t *buf = (uint8_t *)malloc(cap);
  if (buf == NULL) {
    closedir(dp);
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  struct dirent *ent;
  while ((ent = readdir(dp)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
      continue;
    }
    size_t nlen = strlen(ent->d_name);
    while (len + nlen + 1U > cap) {
      size_t next_cap = cap * 2U;
      uint8_t *next = (uint8_t *)realloc(buf, next_cap);
      if (next == NULL) {
        free(buf);
        closedir(dp);
        g_last_errno = ENOMEM;
        return moonbit_make_bytes(0, 0);
      }
      buf = next;
      cap = next_cap;
    }
    memcpy(buf + len, ent->d_name, nlen);
    len += nlen;
    buf[len++] = 0U;
  }
  closedir(dp);
  moonbit_bytes_t out = make_bytes_copy(buf, len);
  free(buf);
  return out;
}

int32_t basis_tool_mkdir_p(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return -1;
  }
  size_t len = strlen(path);
  if (len == 0U) {
    free(path);
    g_last_errno = EINVAL;
    return -1;
  }
  while (len > 1U && path[len - 1U] == '/') {
    path[--len] = '\0';
  }
  for (char *p = path + 1; *p != '\0'; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(path, 0755) != 0 && errno != EEXIST) {
        g_last_errno = errno ? errno : EIO;
        free(path);
        return -1;
      }
      *p = '/';
    }
  }
  if (mkdir(path, 0755) != 0 && errno != EEXIST) {
    g_last_errno = errno ? errno : EIO;
    free(path);
    return -1;
  }
  free(path);
  return 0;
}

moonbit_bytes_t basis_tool_realpath(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  char resolved[PATH_MAX];
  char *r = realpath(path, resolved);
  free(path);
  if (r == NULL) {
    g_last_errno = errno ? errno : EIO;
    return moonbit_make_bytes(0, 0);
  }
  return make_bytes_copy(r, strlen(r));
}

void basis_tool_print_stderr(moonbit_bytes_t msg_b) {
  int32_t n = Moonbit_array_length(msg_b);
  if (n > 0) {
    (void)fwrite(msg_b, 1U, (size_t)n, stderr);
  }
  fputc('\n', stderr);
  fflush(stderr);
}

int64_t basis_tool_now_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_REALTIME, &ts) != 0) {
    return 0;
  }
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000L);
}

moonbit_bytes_t basis_tool_stat_entry(moonbit_bytes_t path_b) {
  g_last_errno = 0;
  char *path = bytes_to_cstr(path_b);
  if (path == NULL) {
    g_last_errno = ENOMEM;
    return moonbit_make_bytes(0, 0);
  }
  struct stat st;
  int rc = lstat(path, &st);
  free(path);
  if (rc != 0) {
    g_last_errno = errno ? errno : ENOENT;
    return moonbit_make_bytes(0, 0);
  }
  int kind = 4;
  if (S_ISREG(st.st_mode)) {
    kind = 1;
  } else if (S_ISDIR(st.st_mode)) {
    kind = 2;
  } else if (S_ISLNK(st.st_mode)) {
    kind = 3;
  }
#if defined(__APPLE__)
  long long mtime_sec = (long long)st.st_mtimespec.tv_sec;
  long long mtime_nsec = (long long)st.st_mtimespec.tv_nsec;
#else
  long long mtime_sec = (long long)st.st_mtim.tv_sec;
  long long mtime_nsec = (long long)st.st_mtim.tv_nsec;
#endif
  char buf[160];
  int n = snprintf(
      buf,
      sizeof(buf),
      "%d %lld %lld %lld %llu",
      kind,
      (long long)st.st_size,
      mtime_sec,
      mtime_nsec,
      (unsigned long long)st.st_ino);
  if (n <= 0 || (size_t)n >= sizeof(buf)) {
    g_last_errno = EIO;
    return moonbit_make_bytes(0, 0);
  }
  return make_bytes_copy(buf, (size_t)n);
}
