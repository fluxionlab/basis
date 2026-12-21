#if !defined(_XOPEN_SOURCE)
#define _XOPEN_SOURCE 700
#endif
#if defined(__APPLE__) && !defined(_DARWIN_C_SOURCE)
#define _DARWIN_C_SOURCE 1
#endif

#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <limits.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "moonbit.h"

#define WEB_MAX_CLIENTS 128
#define WEB_MAX_REQ_BYTES 16384U

enum {
  WEB_CLIENT_UNUSED = 0,
  WEB_CLIENT_READING_REQ = 1,
  WEB_CLIENT_WRITING_RESP = 2,
  WEB_CLIENT_SSE = 3
};

typedef struct {
  int fd;
  int state;
  char req_buf[WEB_MAX_REQ_BYTES + 1U];
  size_t req_len;
  uint8_t *out_buf;
  size_t out_len;
  size_t out_cap;
  size_t out_sent;
} web_client_t;

static volatile sig_atomic_t g_web_stop_requested = 0;

static struct {
  int initialized;
  int listen_fd;
  int bound_port;
  char web_ui_root[PATH_MAX];
  char assets_root[PATH_MAX];
  int has_assets_root;
  uint8_t *bundle_bytes;
  size_t bundle_len;
  int32_t generation;
  char *build_error_json;
  web_client_t clients[WEB_MAX_CLIENTS];
} g_srv;

static struct {
  pid_t pid;
  int pipe_fd;
  uint8_t *out_buf;
  size_t out_len;
  size_t out_cap;
  int finished;
  int exit_code;
} g_proc = { -1, -1, NULL, 0U, 0U, 0, 0 };

static void web_handle_stop_signal(int sig) {
  (void)sig;
  g_web_stop_requested = 1;
}

static char *web_bytes_to_cstr(moonbit_bytes_t b) {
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

static moonbit_bytes_t web_make_bytes(const void *data, size_t n) {
  if (n > (size_t)INT32_MAX) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)n, 0);
  if (n > 0U && data != NULL) {
    memcpy(out, data, n);
  }
  return out;
}

static int set_nonblock_cloexec(int fd) {
  int fd_flags = fcntl(fd, F_GETFD, 0);
  if (fd_flags < 0 || fcntl(fd, F_SETFD, fd_flags | FD_CLOEXEC) < 0) {
    return -1;
  }
  int fl_flags = fcntl(fd, F_GETFL, 0);
  if (fl_flags < 0 || fcntl(fd, F_SETFL, fl_flags | O_NONBLOCK) < 0) {
    return -1;
  }
  return 0;
}

static void web_client_close(web_client_t *c) {
  if (c->fd >= 0) {
    close(c->fd);
    c->fd = -1;
  }
  free(c->out_buf);
  c->out_buf = NULL;
  c->out_len = 0U;
  c->out_cap = 0U;
  c->out_sent = 0U;
  c->req_len = 0U;
  c->state = WEB_CLIENT_UNUSED;
}

static int web_client_append(web_client_t *c, const void *data, size_t len) {
  if (len == 0U) {
    return 0;
  }
  if (c->out_sent > 0U && c->out_sent == c->out_len) {
    c->out_sent = 0U;
    c->out_len = 0U;
  } else if (c->out_sent >= 65536U && c->out_sent < c->out_len) {
    size_t rem = c->out_len - c->out_sent;
    memmove(c->out_buf, c->out_buf + c->out_sent, rem);
    c->out_len = rem;
    c->out_sent = 0U;
  }
  if (c->out_len + len > c->out_cap) {
    size_t next_cap = c->out_cap == 0U ? 4096U : c->out_cap;
    while (next_cap < c->out_len + len) {
      next_cap *= 2U;
    }
    uint8_t *next = (uint8_t *)realloc(c->out_buf, next_cap);
    if (next == NULL) {
      return -1;
    }
    c->out_buf = next;
    c->out_cap = next_cap;
  }
  memcpy(c->out_buf + c->out_len, data, len);
  c->out_len += len;
  return 0;
}

static int ascii_casecmp(const char *a, const char *b) {
  while (*a != '\0' && *b != '\0') {
    int ca = tolower((unsigned char)*a);
    int cb = tolower((unsigned char)*b);
    if (ca != cb) {
      return ca - cb;
    }
    a++;
    b++;
  }
  return tolower((unsigned char)*a) - tolower((unsigned char)*b);
}

static int hex_val(char ch) {
  if (ch >= '0' && ch <= '9') {
    return ch - '0';
  }
  if (ch >= 'a' && ch <= 'f') {
    return 10 + (ch - 'a');
  }
  if (ch >= 'A' && ch <= 'F') {
    return 10 + (ch - 'A');
  }
  return -1;
}

/*
 * Strictly decodes %XX escapes in a relative URI path.
 * Rejects invalid %, %00, and control characters (< 0x20 or 0x7f).
 * Returns 0 on success, -1 on forbidden/invalid encoding.
 */
static int percent_decode_strict(const char *raw, size_t raw_len, char *out, size_t out_cap, size_t *out_len) {
  size_t w = 0U;
  for (size_t i = 0U; i < raw_len; i++) {
    unsigned char ch = (unsigned char)raw[i];
    if (ch == '%') {
      if (i + 2U >= raw_len) {
        return -1;
      }
      int hi = hex_val(raw[i + 1U]);
      int lo = hex_val(raw[i + 2U]);
      if (hi < 0 || lo < 0) {
        return -1;
      }
      unsigned char decoded = (unsigned char)((hi << 4) | lo);
      if (decoded == 0U || decoded < 0x20U || decoded == 0x7fU) {
        return -1;
      }
      if (w + 1U >= out_cap) {
        return -1;
      }
      out[w++] = (char)decoded;
      i += 2U;
    } else {
      if (ch < 0x20U || ch == 0x7fU) {
        return -1;
      }
      if (w + 1U >= out_cap) {
        return -1;
      }
      out[w++] = (char)ch;
    }
  }
  out[w] = '\0';
  *out_len = w;
  return 0;
}

/*
 * Validates a decoded relative path (no leading '/', no trailing '/', no '\',
 * no empty segment, no '.' or '..').
 * Also checks build-ios-ui.sh hidden/metadata rules when check_asset_meta != 0:
 *   - '.' leading segment -> 404
 *   - '_' leading directory segment -> 404
 *   - case-insensitive Thumbs.db / picasa.ini -> 404
 *   - '*~' backup file -> 404
 * Returns:
 *   200: structurally valid relative path
 *   403: traversal / malformed path violation
 *   404: hidden / metadata ignored path
 */
static int validate_rel_path(const char *rel, size_t len, int check_asset_meta, int is_dir) {
  if (len == 0U) {
    return 403;
  }
  if (rel[0] == '/' || rel[len - 1U] == '/') {
    return 403;
  }
  for (size_t i = 0U; i < len; i++) {
    if (rel[i] == '\\') {
      return 403;
    }
  }

  /* First pass: reject ANY empty, '.', or '..' segment with 403 before metadata 404 checks. */
  size_t seg_start = 0U;
  for (size_t i = 0U; i <= len; i++) {
    if (i == len || rel[i] == '/') {
      size_t seg_len = i - seg_start;
      if (seg_len == 0U) {
        return 403;
      }
      if ((seg_len == 1U && rel[seg_start] == '.') ||
          (seg_len == 2U && rel[seg_start] == '.' && rel[seg_start + 1U] == '.')) {
        return 403;
      }
      seg_start = i + 1U;
    }
  }

  /* Second pass: check hidden/metadata filters (404). */
  seg_start = 0U;
  for (size_t i = 0U; i <= len; i++) {
    if (i == len || rel[i] == '/') {
      size_t seg_len = i - seg_start;
      int is_last = (i == len);
      char seg[NAME_MAX + 1];
      if (seg_len > NAME_MAX) {
        return 404;
      }
      memcpy(seg, rel + seg_start, seg_len);
      seg[seg_len] = '\0';

      if (seg[0] == '.') {
        return 404;
      }
      if (check_asset_meta) {
        if (is_dir || !is_last) {
          if (seg[0] == '_') {
            return 404;
          }
        }
        if (!is_dir && is_last) {
          if (ascii_casecmp(seg, "thumbs.db") == 0 ||
              ascii_casecmp(seg, "picasa.ini") == 0 ||
              (seg_len > 0U && seg[seg_len - 1U] == '~')) {
            return 404;
          }
        }
      }
      seg_start = i + 1U;
    }
  }
  return 200;
}

static int path_is_strictly_inside_root(const char *resolved, const char *root) {
  size_t root_len = strlen(root);
  if (root_len == 1U && root[0] == '/') {
    return resolved[0] == '/' && resolved[1] != '\0';
  }
  return strncmp(resolved, root, root_len) == 0 && resolved[root_len] == '/' &&
         resolved[root_len + 1U] != '\0';
}

static const char *guess_mime_type(const char *path) {
  const char *dot = strrchr(path, '.');
  if (dot == NULL) {
    return "application/octet-stream";
  }
  if (ascii_casecmp(dot, ".html") == 0 || ascii_casecmp(dot, ".htm") == 0) {
    return "text/html; charset=utf-8";
  }
  if (ascii_casecmp(dot, ".css") == 0) {
    return "text/css; charset=utf-8";
  }
  if (ascii_casecmp(dot, ".js") == 0 || ascii_casecmp(dot, ".mjs") == 0) {
    return "text/javascript; charset=utf-8";
  }
  if (ascii_casecmp(dot, ".json") == 0) {
    return "application/json; charset=utf-8";
  }
  if (ascii_casecmp(dot, ".png") == 0) {
    return "image/png";
  }
  if (ascii_casecmp(dot, ".jpg") == 0 || ascii_casecmp(dot, ".jpeg") == 0) {
    return "image/jpeg";
  }
  if (ascii_casecmp(dot, ".gif") == 0) {
    return "image/gif";
  }
  if (ascii_casecmp(dot, ".svg") == 0) {
    return "image/svg+xml";
  }
  if (ascii_casecmp(dot, ".webp") == 0) {
    return "image/webp";
  }
  if (ascii_casecmp(dot, ".ico") == 0) {
    return "image/x-icon";
  }
  if (ascii_casecmp(dot, ".wasm") == 0) {
    return "application/wasm";
  }
  if (ascii_casecmp(dot, ".txt") == 0) {
    return "text/plain; charset=utf-8";
  }
  return "application/octet-stream";
}

static void send_http_response(
    web_client_t *c,
    int status,
    const char *status_text,
    const char *content_type,
    const void *body,
    size_t body_len,
    int is_head) {
  char hdr[512];
  int n = snprintf(
      hdr,
      sizeof(hdr),
      "HTTP/1.1 %d %s\r\n"
      "Content-Type: %s\r\n"
      "Content-Length: %zu\r\n"
      "Cache-Control: no-store\r\n"
      "Connection: close\r\n"
      "\r\n",
      status,
      status_text,
      content_type,
      body_len);
  if (n <= 0 || (size_t)n >= sizeof(hdr)) {
    web_client_close(c);
    return;
  }
  if (web_client_append(c, hdr, (size_t)n) != 0) {
    web_client_close(c);
    return;
  }
  if (!is_head && body_len > 0U && body != NULL) {
    if (web_client_append(c, body, body_len) != 0) {
      web_client_close(c);
      return;
    }
  }
  c->state = WEB_CLIENT_WRITING_RESP;
}

static void send_http_text(web_client_t *c, int status, const char *status_text, const char *msg, int is_head) {
  send_http_response(c, status, status_text, "text/plain; charset=utf-8", msg, strlen(msg), is_head);
}

static int read_regular_file_bytes(const char *path, uint8_t **out_data, size_t *out_len) {
  struct stat st;
  if (stat(path, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size < 0) {
    return -1;
  }
  FILE *fp = fopen(path, "rb");
  if (fp == NULL) {
    return -1;
  }
  size_t sz = (size_t)st.st_size;
  uint8_t *buf = (uint8_t *)malloc(sz == 0U ? 1U : sz);
  if (buf == NULL) {
    fclose(fp);
    return -1;
  }
  size_t got = sz > 0U ? fread(buf, 1U, sz, fp) : 0U;
  int err = ferror(fp);
  fclose(fp);
  if (err || got != sz) {
    free(buf);
    return -1;
  }
  *out_data = buf;
  *out_len = sz;
  return 0;
}

static int sse_enqueue_event(web_client_t *c, const char *event_name, const char *json_data) {
  if (web_client_append(c, "event: ", 7U) != 0 ||
      web_client_append(c, event_name, strlen(event_name)) != 0 ||
      web_client_append(c, "\ndata: ", 7U) != 0 ||
      web_client_append(c, json_data, strlen(json_data)) != 0 ||
      web_client_append(c, "\n\n", 2U) != 0) {
    return -1;
  }
  return 0;
}

static void sse_broadcast(const char *event_name, const char *json_data) {
  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    web_client_t *c = &g_srv.clients[i];
    if (c->state == WEB_CLIENT_SSE) {
      if (sse_enqueue_event(c, event_name, json_data) != 0) {
        web_client_close(c);
      }
    }
  }
}

static void serve_file_under_root(
    web_client_t *c,
    const char *root_dir,
    int has_root,
    const char *raw_rel,
    size_t raw_rel_len,
    int check_asset_meta,
    int is_head) {
  char decoded[PATH_MAX];
  size_t decoded_len = 0U;
  if (percent_decode_strict(raw_rel, raw_rel_len, decoded, sizeof(decoded), &decoded_len) != 0) {
    send_http_text(c, 403, "Forbidden", "403 Forbidden\n", is_head);
    return;
  }
  int vrc = validate_rel_path(decoded, decoded_len, check_asset_meta, 0);
  if (vrc == 403) {
    send_http_text(c, 403, "Forbidden", "403 Forbidden\n", is_head);
    return;
  }
  if (vrc != 200 || !has_root) {
    send_http_text(c, 404, "Not Found", "404 Not Found\n", is_head);
    return;
  }

  char joined[PATH_MAX];
  int n = snprintf(joined, sizeof(joined), "%s/%s", root_dir, decoded);
  if (n <= 0 || (size_t)n >= sizeof(joined)) {
    send_http_text(c, 404, "Not Found", "404 Not Found\n", is_head);
    return;
  }

  char resolved[PATH_MAX];
  if (realpath(joined, resolved) == NULL) {
    send_http_text(c, 404, "Not Found", "404 Not Found\n", is_head);
    return;
  }
  if (!path_is_strictly_inside_root(resolved, root_dir)) {
    send_http_text(c, 403, "Forbidden", "403 Forbidden\n", is_head);
    return;
  }

  const char *resolved_rel = resolved + (strlen(root_dir) == 1U ? 1U : strlen(root_dir) + 1U);
  int rvrc = validate_rel_path(resolved_rel, strlen(resolved_rel), check_asset_meta, 0);
  if (rvrc == 403) {
    send_http_text(c, 403, "Forbidden", "403 Forbidden\n", is_head);
    return;
  }
  if (rvrc != 200) {
    send_http_text(c, 404, "Not Found", "404 Not Found\n", is_head);
    return;
  }

  uint8_t *file_bytes = NULL;
  size_t file_len = 0U;
  if (read_regular_file_bytes(resolved, &file_bytes, &file_len) != 0) {
    send_http_text(c, 404, "Not Found", "404 Not Found\n", is_head);
    return;
  }
  send_http_response(c, 200, "OK", guess_mime_type(resolved), file_bytes, file_len, is_head);
  free(file_bytes);
}

static void handle_http_request(web_client_t *c) {
  c->req_buf[c->req_len] = '\0';
  char *line_end = strstr(c->req_buf, "\r\n");
  if (line_end == NULL) {
    send_http_text(c, 400, "Bad Request", "400 Bad Request\n", 0);
    return;
  }
  *line_end = '\0';

  char *sp1 = strchr(c->req_buf, ' ');
  if (sp1 == NULL) {
    send_http_text(c, 400, "Bad Request", "400 Bad Request\n", 0);
    return;
  }
  *sp1 = '\0';
  const char *method = c->req_buf;
  char *target = sp1 + 1;
  char *sp2 = strchr(target, ' ');
  if (sp2 == NULL) {
    send_http_text(c, 400, "Bad Request", "400 Bad Request\n", 0);
    return;
  }
  *sp2 = '\0';

  int is_get = (strcmp(method, "GET") == 0);
  int is_head = (strcmp(method, "HEAD") == 0);
  if (!is_get && !is_head) {
    send_http_text(c, 405, "Method Not Allowed", "405 Method Not Allowed\n", 0);
    return;
  }

  /* Strip query string and fragment before routing. */
  char *qmark = strchr(target, '?');
  if (qmark != NULL) {
    *qmark = '\0';
  }
  char *hash = strchr(target, '#');
  if (hash != NULL) {
    *hash = '\0';
  }

  if (target[0] != '/') {
    send_http_text(c, 400, "Bad Request", "400 Bad Request\n", is_head);
    return;
  }

  if (strcmp(target, "/__events") == 0) {
    const char *sse_hdr =
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: text/event-stream; charset=utf-8\r\n"
        "Cache-Control: no-cache, no-store\r\n"
        "Connection: keep-alive\r\n"
        "X-Accel-Buffering: no\r\n"
        "\r\n";
    if (web_client_append(c, sse_hdr, strlen(sse_hdr)) != 0) {
      web_client_close(c);
      return;
    }
    if (is_head) {
      c->state = WEB_CLIENT_WRITING_RESP;
      return;
    }
    char conn_json[64];
    (void)snprintf(conn_json, sizeof(conn_json), "{\"gen\":%" PRId32 "}", g_srv.generation);
    if (sse_enqueue_event(c, "connected", conn_json) != 0) {
      web_client_close(c);
      return;
    }
    if (g_srv.build_error_json != NULL) {
      if (sse_enqueue_event(c, "build_error", g_srv.build_error_json) != 0) {
        web_client_close(c);
        return;
      }
    }
    c->state = WEB_CLIENT_SSE;
    return;
  }

  if (strcmp(target, "/__bundle.js") == 0 || strcmp(target, "/bundle.js") == 0) {
    send_http_response(
        c,
        200,
        "OK",
        "text/javascript; charset=utf-8",
        g_srv.bundle_bytes,
        g_srv.bundle_len,
        is_head);
    return;
  }

  if (strcmp(target, "/__status") == 0) {
    char status_json[128];
    int n = snprintf(
        status_json,
        sizeof(status_json),
        "{\"ok\":%s,\"gen\":%" PRId32 "}",
        g_srv.build_error_json == NULL ? "true" : "false",
        g_srv.generation);
    send_http_response(
        c,
        200,
        "OK",
        "application/json; charset=utf-8",
        status_json,
        n > 0 ? (size_t)n : 0U,
        is_head);
    return;
  }

  if (strcmp(target, "/__assets") == 0) {
    send_http_text(c, 403, "Forbidden", "403 Forbidden\n", is_head);
    return;
  }

  if (strncmp(target, "/__assets/", 10U) == 0) {
    const char *raw_rel = target + 10U;
    serve_file_under_root(
        c,
        g_srv.assets_root,
        g_srv.has_assets_root,
        raw_rel,
        strlen(raw_rel),
        1,
        is_head);
    return;
  }

  if (strcmp(target, "/") == 0) {
    serve_file_under_root(c, g_srv.web_ui_root, 1, "index.html", 10U, 0, is_head);
    return;
  }

  const char *static_rel = target + 1U;
  serve_file_under_root(c, g_srv.web_ui_root, 1, static_rel, strlen(static_rel), 0, is_head);
}

static void flush_client_writes(web_client_t *c) {
  while (c->out_sent < c->out_len) {
    ssize_t n = send(c->fd, c->out_buf + c->out_sent, c->out_len - c->out_sent, 0);
    if (n > 0) {
      c->out_sent += (size_t)n;
      continue;
    }
    if (n < 0 && errno == EINTR) {
      continue;
    }
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      return;
    }
    web_client_close(c);
    return;
  }
  if (c->out_sent == c->out_len) {
    c->out_sent = 0U;
    c->out_len = 0U;
    if (c->state == WEB_CLIENT_WRITING_RESP) {
      web_client_close(c);
    }
  }
}

int32_t basis_tool_web_server_init(
    int32_t port,
    moonbit_bytes_t web_ui_dir_b,
    moonbit_bytes_t assets_dir_b,
    moonbit_bytes_t initial_bundle_b) {
  if (port < 0 || port > 65535) {
    return -1;
  }
  g_web_stop_requested = 0;
  signal(SIGPIPE, SIG_IGN);

  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = web_handle_stop_signal;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = 0;
  (void)sigaction(SIGINT, &sa, NULL);
  (void)sigaction(SIGTERM, &sa, NULL);

  memset(&g_srv, 0, sizeof(g_srv));
  g_srv.listen_fd = -1;
  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    g_srv.clients[i].fd = -1;
    g_srv.clients[i].state = WEB_CLIENT_UNUSED;
  }

  char *web_ui_raw = web_bytes_to_cstr(web_ui_dir_b);
  char *assets_raw = web_bytes_to_cstr(assets_dir_b);
  if (web_ui_raw == NULL || assets_raw == NULL) {
    free(web_ui_raw);
    free(assets_raw);
    return -1;
  }
  if (realpath(web_ui_raw, g_srv.web_ui_root) == NULL) {
    free(web_ui_raw);
    free(assets_raw);
    return -1;
  }
  free(web_ui_raw);

  if (assets_raw[0] != '\0' && realpath(assets_raw, g_srv.assets_root) != NULL) {
    struct stat st;
    if (stat(g_srv.assets_root, &st) == 0 && S_ISDIR(st.st_mode)) {
      g_srv.has_assets_root = 1;
    }
  }
  free(assets_raw);

  int32_t blen = Moonbit_array_length(initial_bundle_b);
  g_srv.bundle_len = blen > 0 ? (size_t)blen : 0U;
  g_srv.bundle_bytes = (uint8_t *)malloc(g_srv.bundle_len == 0U ? 1U : g_srv.bundle_len);
  if (g_srv.bundle_bytes == NULL) {
    return -1;
  }
  if (g_srv.bundle_len > 0U) {
    memcpy(g_srv.bundle_bytes, initial_bundle_b, g_srv.bundle_len);
  }
  g_srv.generation = 1;

  int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) {
    free(g_srv.bundle_bytes);
    g_srv.bundle_bytes = NULL;
    return -1;
  }
  int one = 1;
  (void)setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
  if (set_nonblock_cloexec(fd) != 0) {
    close(fd);
    free(g_srv.bundle_bytes);
    g_srv.bundle_bytes = NULL;
    return -1;
  }

  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  addr.sin_port = htons((uint16_t)port);
  if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(fd, 64) != 0) {
    close(fd);
    free(g_srv.bundle_bytes);
    g_srv.bundle_bytes = NULL;
    return -1;
  }

  struct sockaddr_in bound;
  socklen_t bound_len = sizeof(bound);
  if (getsockname(fd, (struct sockaddr *)&bound, &bound_len) != 0) {
    close(fd);
    free(g_srv.bundle_bytes);
    g_srv.bundle_bytes = NULL;
    return -1;
  }

  g_srv.listen_fd = fd;
  g_srv.bound_port = (int)ntohs(bound.sin_port);
  g_srv.initialized = 1;
  return (int32_t)g_srv.bound_port;
}

int32_t basis_tool_web_server_is_running(void) {
  return (g_srv.initialized && !g_web_stop_requested) ? 1 : 0;
}

static void drain_build_pipe_nonblocking(void) {
  if (g_proc.pipe_fd < 0) {
    return;
  }
  uint8_t tmp[4096];
  for (;;) {
    ssize_t n = read(g_proc.pipe_fd, tmp, sizeof(tmp));
    if (n > 0) {
      if (g_proc.out_len + (size_t)n > g_proc.out_cap) {
        size_t next_cap = g_proc.out_cap == 0U ? 4096U : g_proc.out_cap;
        while (next_cap < g_proc.out_len + (size_t)n) {
          next_cap *= 2U;
        }
        uint8_t *next = (uint8_t *)realloc(g_proc.out_buf, next_cap);
        if (next != NULL) {
          g_proc.out_buf = next;
          g_proc.out_cap = next_cap;
        }
      }
      if (g_proc.out_len + (size_t)n <= g_proc.out_cap) {
        memcpy(g_proc.out_buf + g_proc.out_len, tmp, (size_t)n);
        g_proc.out_len += (size_t)n;
      }
      continue;
    }
    if (n == 0) {
      close(g_proc.pipe_fd);
      g_proc.pipe_fd = -1;
      break;
    }
    if (errno == EINTR) {
      continue;
    }
    if (errno == EAGAIN || errno == EWOULDBLOCK) {
      return;
    }
    close(g_proc.pipe_fd);
    g_proc.pipe_fd = -1;
    break;
  }
}

void basis_tool_web_server_poll(int32_t timeout_ms) {
  if (!g_srv.initialized || g_web_stop_requested) {
    return;
  }

  struct pollfd pfds[2 + WEB_MAX_CLIENTS];
  int client_map[2 + WEB_MAX_CLIENTS];
  nfds_t nfds = 0U;

  pfds[nfds].fd = g_srv.listen_fd;
  pfds[nfds].events = POLLIN;
  pfds[nfds].revents = 0;
  client_map[nfds] = -1;
  nfds++;

  if (g_proc.pipe_fd >= 0) {
    pfds[nfds].fd = g_proc.pipe_fd;
    pfds[nfds].events = POLLIN;
    pfds[nfds].revents = 0;
    client_map[nfds] = -2;
    nfds++;
  }

  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    web_client_t *c = &g_srv.clients[i];
    if (c->state == WEB_CLIENT_UNUSED || c->fd < 0) {
      continue;
    }
    short ev = 0;
    if (c->state == WEB_CLIENT_READING_REQ || c->state == WEB_CLIENT_SSE) {
      ev |= POLLIN;
    }
    if (c->out_sent < c->out_len) {
      ev |= POLLOUT;
    }
    pfds[nfds].fd = c->fd;
    pfds[nfds].events = ev;
    pfds[nfds].revents = 0;
    client_map[nfds] = i;
    nfds++;
  }

  int rc = poll(pfds, nfds, (int)timeout_ms);
  if (rc < 0) {
    if (errno == EINTR) {
      return;
    }
    g_web_stop_requested = 1;
    return;
  }

  for (nfds_t idx = 0U; idx < nfds; idx++) {
    short rev = pfds[idx].revents;
    if (rev == 0) {
      continue;
    }
    int slot = client_map[idx];
    if (slot == -1) {
      for (;;) {
        int cfd = accept(g_srv.listen_fd, NULL, NULL);
        if (cfd < 0) {
          if (errno == EINTR) {
            continue;
          }
          break;
        }
        if (set_nonblock_cloexec(cfd) != 0) {
          close(cfd);
          continue;
        }
        int placed = 0;
        for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
          if (g_srv.clients[i].state == WEB_CLIENT_UNUSED) {
            web_client_t *c = &g_srv.clients[i];
            c->fd = cfd;
            c->state = WEB_CLIENT_READING_REQ;
            c->req_len = 0U;
            c->out_len = 0U;
            c->out_sent = 0U;
            placed = 1;
            break;
          }
        }
        if (!placed) {
          close(cfd);
        }
      }
      continue;
    }

    if (slot == -2) {
      drain_build_pipe_nonblocking();
      continue;
    }

    web_client_t *c = &g_srv.clients[slot];
    if (c->state == WEB_CLIENT_UNUSED) {
      continue;
    }

    if (c->state == WEB_CLIENT_READING_REQ && (rev & (POLLIN | POLLHUP | POLLERR))) {
      for (;;) {
        if (c->req_len >= WEB_MAX_REQ_BYTES) {
          send_http_text(c, 431, "Request Header Fields Too Large", "431 Header Too Large\n", 0);
          flush_client_writes(c);
          break;
        }
        ssize_t got = recv(c->fd, c->req_buf + c->req_len, WEB_MAX_REQ_BYTES - c->req_len, 0);
        if (got > 0) {
          c->req_len += (size_t)got;
          c->req_buf[c->req_len] = '\0';
          if (strstr(c->req_buf, "\r\n\r\n") != NULL) {
            handle_http_request(c);
            if (c->state != WEB_CLIENT_UNUSED && c->out_sent < c->out_len) {
              flush_client_writes(c);
            }
            break;
          }
          continue;
        }
        if (got == 0) {
          web_client_close(c);
          break;
        }
        if (errno == EINTR) {
          continue;
        }
        if (errno == EAGAIN || errno == EWOULDBLOCK) {
          break;
        }
        web_client_close(c);
        break;
      }
      continue;
    }

    if (c->state == WEB_CLIENT_SSE && (rev & (POLLIN | POLLHUP | POLLERR))) {
      char sink[256];
      ssize_t got = recv(c->fd, sink, sizeof(sink), 0);
      if (got == 0 || (got < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) {
        web_client_close(c);
        continue;
      }
    }

    if (c->state == WEB_CLIENT_WRITING_RESP && (rev & (POLLERR | POLLHUP)) && !(rev & POLLOUT)) {
      web_client_close(c);
      continue;
    }

    if (c->state != WEB_CLIENT_UNUSED && (rev & (POLLOUT | POLLERR | POLLHUP)) && c->out_sent < c->out_len) {
      flush_client_writes(c);
    }
  }
}

static void broadcast_reload_kind(const char *kind) {
  if (g_srv.build_error_json != NULL) {
    return;
  }
  if (g_srv.generation < INT32_MAX) {
    g_srv.generation += 1;
  }
  const char *safe_kind = "shell";
  if (kind != NULL) {
    if (strcmp(kind, "bundle") == 0) {
      safe_kind = "bundle";
    } else if (strcmp(kind, "assets") == 0) {
      safe_kind = "assets";
    } else if (strcmp(kind, "shell") == 0) {
      safe_kind = "shell";
    }
  }
  char reload_json[96];
  (void)snprintf(
      reload_json,
      sizeof(reload_json),
      "{\"gen\":%" PRId32 ",\"kind\":\"%s\"}",
      g_srv.generation,
      safe_kind);
  sse_broadcast("reload", reload_json);
  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    if (g_srv.clients[i].state == WEB_CLIENT_SSE && g_srv.clients[i].out_sent < g_srv.clients[i].out_len) {
      flush_client_writes(&g_srv.clients[i]);
    }
  }
}

void basis_tool_web_server_set_bundle_and_reload(moonbit_bytes_t bundle_b) {
  int32_t blen = Moonbit_array_length(bundle_b);
  size_t new_len = blen > 0 ? (size_t)blen : 0U;
  uint8_t *new_buf = (uint8_t *)malloc(new_len == 0U ? 1U : new_len);
  if (new_buf == NULL) {
    return;
  }
  if (new_len > 0U) {
    memcpy(new_buf, bundle_b, new_len);
  }
  free(g_srv.bundle_bytes);
  g_srv.bundle_bytes = new_buf;
  g_srv.bundle_len = new_len;

  free(g_srv.build_error_json);
  g_srv.build_error_json = NULL;

  broadcast_reload_kind("bundle");
}

void basis_tool_web_server_notify_reload_kind(moonbit_bytes_t kind_b) {
  char *kind = web_bytes_to_cstr(kind_b);
  broadcast_reload_kind(kind);
  free(kind);
}

void basis_tool_web_server_notify_reload(void) {
  broadcast_reload_kind("shell");
}

void basis_tool_web_server_set_build_error(moonbit_bytes_t err_json_b) {
  char *err_json = web_bytes_to_cstr(err_json_b);
  if (err_json == NULL) {
    return;
  }
  free(g_srv.build_error_json);
  g_srv.build_error_json = err_json;
  sse_broadcast("build_error", g_srv.build_error_json);
  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    if (g_srv.clients[i].state == WEB_CLIENT_SSE && g_srv.clients[i].out_sent < g_srv.clients[i].out_len) {
      flush_client_writes(&g_srv.clients[i]);
    }
  }
}

void basis_tool_web_server_shutdown(void) {
  if (g_proc.pid > 0) {
    (void)kill(g_proc.pid, SIGTERM);
    int st = 0;
    (void)waitpid(g_proc.pid, &st, 0);
    g_proc.pid = -1;
  }
  if (g_proc.pipe_fd >= 0) {
    close(g_proc.pipe_fd);
    g_proc.pipe_fd = -1;
  }
  free(g_proc.out_buf);
  g_proc.out_buf = NULL;
  g_proc.out_len = 0U;
  g_proc.out_cap = 0U;
  g_proc.finished = 0;

  for (int i = 0; i < WEB_MAX_CLIENTS; i++) {
    web_client_close(&g_srv.clients[i]);
  }
  if (g_srv.listen_fd >= 0) {
    close(g_srv.listen_fd);
    g_srv.listen_fd = -1;
  }
  free(g_srv.bundle_bytes);
  g_srv.bundle_bytes = NULL;
  g_srv.bundle_len = 0U;
  free(g_srv.build_error_json);
  g_srv.build_error_json = NULL;
  g_srv.initialized = 0;
}

void basis_tool_print_stdout_line(moonbit_bytes_t msg_b) {
  int32_t n = Moonbit_array_length(msg_b);
  if (n > 0) {
    (void)fwrite(msg_b, 1U, (size_t)n, stdout);
  }
  fputc('\n', stdout);
  fflush(stdout);
}

int64_t basis_tool_monotonic_ms(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
    return 0;
  }
  return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000L);
}

/*
 * Spawns `moon build --target js --release --deny-warn ./src/entry` inside
 * `wrapper_dir` using fork + execvp (zero shell string concatenation).
 */
int32_t basis_tool_spawn_moon_js_build(moonbit_bytes_t wrapper_dir_b) {
  if (g_proc.pid > 0) {
    return -1;
  }
  char *wrapper_dir = web_bytes_to_cstr(wrapper_dir_b);
  if (wrapper_dir == NULL) {
    return -1;
  }

  int pfd[2];
  if (pipe(pfd) != 0) {
    free(wrapper_dir);
    return -1;
  }
  (void)set_nonblock_cloexec(pfd[0]);
  int wflags = fcntl(pfd[1], F_GETFD, 0);
  if (wflags >= 0) {
    (void)fcntl(pfd[1], F_SETFD, wflags | FD_CLOEXEC);
  }

  g_proc.out_len = 0U;
  g_proc.finished = 0;
  g_proc.exit_code = -1;

  pid_t pid = fork();
  if (pid < 0) {
    close(pfd[0]);
    close(pfd[1]);
    free(wrapper_dir);
    return -1;
  }
  if (pid == 0) {
    signal(SIGPIPE, SIG_DFL);
    signal(SIGINT, SIG_DFL);
    signal(SIGTERM, SIG_DFL);
    close(pfd[0]);
    (void)dup2(pfd[1], STDOUT_FILENO);
    (void)dup2(pfd[1], STDERR_FILENO);
    if (pfd[1] != STDOUT_FILENO && pfd[1] != STDERR_FILENO) {
      close(pfd[1]);
    }
    if (chdir(wrapper_dir) != 0) {
      dprintf(STDERR_FILENO, "error: failed to chdir to %s\n", wrapper_dir);
      _exit(127);
    }
    (void)setenv("NO_COLOR", "1", 1);
    char *argv_moon[] = {
      "moon",
      "build",
      "--target",
      "js",
      "--release",
      "--deny-warn",
      "./src/entry",
      NULL
    };
    execvp("moon", argv_moon);
    const char *home = getenv("HOME");
    if (home != NULL && home[0] != '\0') {
      char fallback[PATH_MAX];
      int n = snprintf(fallback, sizeof(fallback), "%s/.moon/bin/moon", home);
      if (n > 0 && (size_t)n < sizeof(fallback)) {
        argv_moon[0] = fallback;
        execv(fallback, argv_moon);
      }
    }
    dprintf(STDERR_FILENO, "error: failed to exec moon: %s\n", strerror(errno));
    _exit(127);
  }

  free(wrapper_dir);
  close(pfd[1]);
  g_proc.pid = pid;
  g_proc.pipe_fd = pfd[0];
  return 0;
}

/*
 * Polls completion of the active background moon build child.
 * Returns:
 *   0: still running
 *   1: finished (exit code available via basis_tool_moon_js_build_exit_code,
 *                captured output via basis_tool_moon_js_build_output)
 */
int32_t basis_tool_poll_moon_js_build(void) {
  if (g_proc.pid <= 0) {
    return g_proc.finished ? 1 : 0;
  }
  drain_build_pipe_nonblocking();

  int status = 0;
  pid_t w = waitpid(g_proc.pid, &status, WNOHANG);
  if (w == 0) {
    return 0;
  }
  drain_build_pipe_nonblocking();
  if (g_proc.pipe_fd >= 0) {
    close(g_proc.pipe_fd);
    g_proc.pipe_fd = -1;
  }
  g_proc.pid = -1;
  g_proc.finished = 1;
  if (w < 0) {
    g_proc.exit_code = 1;
  } else if (WIFEXITED(status)) {
    g_proc.exit_code = WEXITSTATUS(status);
  } else if (WIFSIGNALED(status)) {
    g_proc.exit_code = 128 + WTERMSIG(status);
  } else {
    g_proc.exit_code = 1;
  }
  return 1;
}

int32_t basis_tool_run_moon_js_build_sync(moonbit_bytes_t wrapper_dir_b) {
  if (basis_tool_spawn_moon_js_build(wrapper_dir_b) != 0) {
    return -1;
  }
  while (basis_tool_poll_moon_js_build() == 0) {
    struct pollfd pfd;
    if (g_proc.pipe_fd >= 0) {
      pfd.fd = g_proc.pipe_fd;
      pfd.events = POLLIN;
      pfd.revents = 0;
      (void)poll(&pfd, 1U, 25);
    } else {
      struct timespec ts = { 0, 10000000L };
      (void)nanosleep(&ts, NULL);
    }
  }
  return (int32_t)g_proc.exit_code;
}

int32_t basis_tool_moon_js_build_exit_code(void) {
  return (int32_t)g_proc.exit_code;
}

moonbit_bytes_t basis_tool_moon_js_build_output(void) {
  return web_make_bytes(g_proc.out_buf, g_proc.out_len);
}

void basis_tool_open_url_best_effort(moonbit_bytes_t url_b) {
  char *url = web_bytes_to_cstr(url_b);
  if (url == NULL || url[0] == '\0') {
    free(url);
    return;
  }
  pid_t pid = fork();
  if (pid == 0) {
    pid_t inner = fork();
    if (inner != 0) {
      _exit(0);
    }
    int devnull = open("/dev/null", O_RDWR);
    if (devnull >= 0) {
      (void)dup2(devnull, STDIN_FILENO);
      (void)dup2(devnull, STDOUT_FILENO);
      (void)dup2(devnull, STDERR_FILENO);
      if (devnull > 2) {
        close(devnull);
      }
    }
    const char *custom_opener = getenv("BASIS_WEB_BROWSER_OPENER");
    if (custom_opener != NULL && custom_opener[0] != '\0') {
      char *argv_custom[] = { (char *)custom_opener, url, NULL };
      execvp(custom_opener, argv_custom);
      _exit(0);
    }
#if defined(__APPLE__)
    char *argv_open[] = { "/usr/bin/open", url, NULL };
    execv("/usr/bin/open", argv_open);
#else
    char *argv_open[] = { "xdg-open", url, NULL };
    execvp("xdg-open", argv_open);
#endif
    _exit(0);
  }
  free(url);
  if (pid > 0) {
    int st = 0;
    (void)waitpid(pid, &st, 0);
  }
}

moonbit_bytes_t basis_tool_mkdtemp(moonbit_bytes_t prefix_b) {
  char *prefix = web_bytes_to_cstr(prefix_b);
  if (prefix == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  char tmpl[PATH_MAX];
  int n = snprintf(tmpl, sizeof(tmpl), "%s.XXXXXX", prefix);
  free(prefix);
  if (n <= 0 || (size_t)n >= sizeof(tmpl)) {
    return moonbit_make_bytes(0, 0);
  }
  char *res = mkdtemp(tmpl);
  if (res == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  return web_make_bytes(res, strlen(res));
}

static int rm_rf_recursive(const char *path, int depth) {
  if (depth > 64) {
    return -1;
  }
  struct stat st;
  if (lstat(path, &st) != 0) {
    return errno == ENOENT ? 0 : -1;
  }
  if (!S_ISDIR(st.st_mode)) {
    return unlink(path);
  }
  DIR *dp = opendir(path);
  if (dp == NULL) {
    return -1;
  }
  struct dirent *ent;
  int rc = 0;
  while ((ent = readdir(dp)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
      continue;
    }
    char child[PATH_MAX];
    int n = snprintf(child, sizeof(child), "%s/%s", path, ent->d_name);
    if (n <= 0 || (size_t)n >= sizeof(child)) {
      rc = -1;
      continue;
    }
    if (rm_rf_recursive(child, depth + 1) != 0) {
      rc = -1;
    }
  }
  closedir(dp);
  if (rmdir(path) != 0) {
    rc = -1;
  }
  return rc;
}

int32_t basis_tool_rm_rf(moonbit_bytes_t path_b) {
  char *path = web_bytes_to_cstr(path_b);
  if (path == NULL || path[0] == '\0' || strcmp(path, "/") == 0) {
    free(path);
    return -1;
  }
  int rc = rm_rf_recursive(path, 0);
  free(path);
  return rc == 0 ? 0 : -1;
}

/*
 * Portable nanosecond mtime + size + FNV-1a-64 content hash tree fingerprinter (R-03).
 * filter_kind:
 *   0 = source tree (skip _build, .mooncakes, .git, .deps, node_modules, target, hidden, *~)
 *   1 = assets tree (apply build-ios-ui.sh hidden/metadata filter)
 */
typedef struct {
  uint64_t xor_acc;
  uint64_t sum_acc;
  uint64_t count;
} tree_fp_t;

static uint64_t fnv1a_update(uint64_t h, const void *data, size_t len) {
  const uint8_t *p = (const uint8_t *)data;
  for (size_t i = 0U; i < len; i++) {
    h ^= (uint64_t)p[i];
    h *= 1099511628211ULL;
  }
  return h;
}

static uint64_t splitmix64(uint64_t x) {
  x ^= x >> 30;
  x *= 0xbf58476d1ce4e5b9ULL;
  x ^= x >> 27;
  x *= 0x94d049bb133111ebULL;
  x ^= x >> 31;
  return x;
}

static void stat_mtime_ns(const struct stat *st, int64_t *out_sec, int64_t *out_nsec) {
#if defined(__APPLE__)
  *out_sec = (int64_t)st->st_mtimespec.tv_sec;
  *out_nsec = (int64_t)st->st_mtimespec.tv_nsec;
#else
  *out_sec = (int64_t)st->st_mtim.tv_sec;
  *out_nsec = (int64_t)st->st_mtim.tv_nsec;
#endif
}

static void fp_record_file(tree_fp_t *acc, const char *full_path, const char *rel_key, const struct stat *st) {
  uint64_t h = 14695981039346656037ULL;
  h = fnv1a_update(h, rel_key, strlen(rel_key));
  uint8_t sep = 0xffU;
  h = fnv1a_update(h, &sep, 1U);

  int64_t sec = 0;
  int64_t nsec = 0;
  stat_mtime_ns(st, &sec, &nsec);
  int64_t sz = (int64_t)st->st_size;
  h = fnv1a_update(h, &sec, sizeof(sec));
  h = fnv1a_update(h, &nsec, sizeof(nsec));
  h = fnv1a_update(h, &sz, sizeof(sz));

  FILE *fp = fopen(full_path, "rb");
  if (fp != NULL) {
    uint8_t buf[8192];
    for (;;) {
      size_t got = fread(buf, 1U, sizeof(buf), fp);
      if (got == 0U) {
        break;
      }
      h = fnv1a_update(h, buf, got);
    }
    fclose(fp);
  }

  uint64_t mixed = splitmix64(h);
  acc->xor_acc ^= mixed;
  acc->sum_acc += splitmix64(mixed ^ 0x9e3779b97f4a7c15ULL);
  acc->count += 1ULL;
}

static int is_skipped_src_dir(const char *name) {
  return name[0] == '.' ||
         strcmp(name, "_build") == 0 ||
         strcmp(name, "node_modules") == 0 ||
         strcmp(name, "target") == 0 ||
         strcmp(name, "DerivedData") == 0 ||
         strcmp(name, "build") == 0;
}

static void fp_walk_dir(
    tree_fp_t *acc,
    const char *dir_path,
    const char *rel_prefix,
    int filter_kind,
    int depth) {
  if (depth > 32) {
    return;
  }
  DIR *dp = opendir(dir_path);
  if (dp == NULL) {
    return;
  }
  struct dirent *ent;
  while ((ent = readdir(dp)) != NULL) {
    const char *name = ent->d_name;
    if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) {
      continue;
    }
    size_t nlen = strlen(name);
    if (nlen == 0U) {
      continue;
    }

    char rel[PATH_MAX];
    if (rel_prefix[0] == '\0') {
      int n = snprintf(rel, sizeof(rel), "%s", name);
      if (n <= 0 || (size_t)n >= sizeof(rel)) {
        continue;
      }
    } else {
      int n = snprintf(rel, sizeof(rel), "%s/%s", rel_prefix, name);
      if (n <= 0 || (size_t)n >= sizeof(rel)) {
        continue;
      }
    }

    char child[PATH_MAX];
    int cn = snprintf(child, sizeof(child), "%s/%s", dir_path, name);
    if (cn <= 0 || (size_t)cn >= sizeof(child)) {
      continue;
    }

    struct stat st;
    if (stat(child, &st) != 0) {
      continue;
    }

    if (S_ISDIR(st.st_mode)) {
      if (filter_kind == 1) {
        if (validate_rel_path(rel, strlen(rel), 1, 1) != 200) {
          continue;
        }
      } else {
        if (is_skipped_src_dir(name)) {
          continue;
        }
      }
      fp_walk_dir(acc, child, rel, filter_kind, depth + 1);
    } else if (S_ISREG(st.st_mode)) {
      if (filter_kind == 1) {
        if (validate_rel_path(rel, strlen(rel), 1, 0) != 200) {
          continue;
        }
      } else {
        if (name[0] == '.' || name[nlen - 1U] == '~') {
          continue;
        }
      }
      fp_record_file(acc, child, rel, &st);
    }
  }
  closedir(dp);
}

moonbit_bytes_t basis_tool_fingerprint_path(moonbit_bytes_t path_b, int32_t filter_kind) {
  char *path = web_bytes_to_cstr(path_b);
  if (path == NULL || path[0] == '\0') {
    free(path);
    return web_make_bytes("none", 4U);
  }
  tree_fp_t acc = { 0ULL, 0ULL, 0ULL };
  struct stat st;
  if (stat(path, &st) == 0) {
    if (S_ISREG(st.st_mode)) {
      fp_record_file(&acc, path, path, &st);
    } else if (S_ISDIR(st.st_mode)) {
      fp_walk_dir(&acc, path, "", (int)filter_kind, 0);
    }
  }
  free(path);

  char out[64];
  int n = snprintf(
      out,
      sizeof(out),
      "%016" PRIx64 ":%016" PRIx64 ":%016" PRIx64,
      acc.xor_acc,
      acc.sum_acc,
      acc.count);
  if (n <= 0) {
    return web_make_bytes("err", 3U);
  }
  return web_make_bytes(out, (size_t)n);
}
