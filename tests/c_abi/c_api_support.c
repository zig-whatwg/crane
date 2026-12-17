/*
 * What the C API suite's cases share (c_api.h): the runner, the checks'
 * failure text, Browsers and recorders the case owns, a local HTTP server, an
 * HTTP client and temporary directories. Plain C11 and POSIX: what an
 * embedder's own C has.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define MAX_OWNED 8

struct crane_c_test {
    char *why;
    size_t why_len;
    crane_browser_t *browsers[MAX_OWNED];
    size_t browser_count;
    crane_c_events *recorders[MAX_OWNED];
    size_t recorder_count;
    crane_c_server *servers[MAX_OWNED];
    size_t server_count;
    char *dirs[MAX_OWNED];
    size_t dir_count;
};

static void end_server(crane_c_server *server);
static void remove_tree(const char *path);
static void end_recorder(crane_c_events *events);

/* ---- Cases ------------------------------------------------------------- */

int crane_c_run(crane_c_case_fn fn, char *why, size_t why_len, bool start_process) {
    crane_c_test t;
    memset(&t, 0, sizeof t);
    t.why = why;
    t.why_len = why_len;
    if (why_len > 0) why[0] = '\0';
    int result = 0;
    if (start_process) {
        crane_process_options_t options = {.struct_size = sizeof options};
        crane_status started = crane_process_init(&options);
        if (started != CRANE_OK)
            result = crane_c_fail(&t, __FILE__, __LINE__, "crane_process_init: %s", crane_c_status_name(started));
    }
    if (result == 0) result = fn(&t);
    /* Browsers first: their threads call the recorders. */
    for (size_t i = t.browser_count; i > 0; i--) crane_browser_destroy(t.browsers[i - 1]);
    for (size_t i = 0; i < t.server_count; i++) end_server(t.servers[i]);
    for (size_t i = 0; i < t.recorder_count; i++) end_recorder(t.recorders[i]);
    for (size_t i = 0; i < t.dir_count; i++) {
        remove_tree(t.dirs[i]);
        free(t.dirs[i]);
    }
    return result;
}

int crane_c_fail(crane_c_test *t, const char *file, int line, const char *format, ...) {
    if (t->why_len == 0) return 1;
    const char *base = strrchr(file, '/');
    int n = snprintf(t->why, t->why_len, "%s:%d: ", base ? base + 1 : file, line);
    if (n < 0) n = 0;
    if ((size_t)n < t->why_len) {
        va_list args;
        va_start(args, format);
        vsnprintf(t->why + n, t->why_len - (size_t)n, format, args);
        va_end(args);
    }
    return 1;
}

const char *crane_c_status_name(crane_status status) {
    switch (status) {
    case CRANE_OK: return "CRANE_OK";
    case CRANE_ERR_INVALID_ARGUMENT: return "CRANE_ERR_INVALID_ARGUMENT";
    case CRANE_ERR_NO_SUCH_TAB: return "CRANE_ERR_NO_SUCH_TAB";
    case CRANE_ERR_UNSUPPORTED: return "CRANE_ERR_UNSUPPORTED";
    case CRANE_ERR_PROFILE_IN_USE: return "CRANE_ERR_PROFILE_IN_USE";
    case CRANE_ERR_OUT_OF_MEMORY: return "CRANE_ERR_OUT_OF_MEMORY";
    case CRANE_ERR_NAVIGATION_FAILED: return "CRANE_ERR_NAVIGATION_FAILED";
    case CRANE_ERR_WRONG_THREAD: return "CRANE_ERR_WRONG_THREAD";
    case CRANE_ERR_PROCESS_NOT_STARTED: return "CRANE_ERR_PROCESS_NOT_STARTED";
    case CRANE_ERR_TIMEOUT: return "CRANE_ERR_TIMEOUT";
    case CRANE_ERR_INTERNAL: return "CRANE_ERR_INTERNAL";
    case CRANE_ERR_NO_SUCH_DIALOG: return "CRANE_ERR_NO_SUCH_DIALOG";
    case CRANE_ERR_USER_PROMPT_OPEN: return "CRANE_ERR_USER_PROMPT_OPEN";
    case CRANE_ERR_CLOSE_CANCELED: return "CRANE_ERR_CLOSE_CANCELED";
    }
    return "(an unknown status)";
}

/* ---- Browsers ---------------------------------------------------------- */

const crane_proxy_t crane_c_direct = {.kind = CRANE_PROXY_DIRECT};

crane_browser_options_t crane_c_options(void) {
    crane_browser_options_t options;
    memset(&options, 0, sizeof options);
    options.struct_size = sizeof options;
    options.proxy = &crane_c_direct;
    return options;
}

crane_status crane_c_browser(crane_c_test *t, const crane_browser_options_t *options, crane_browser_t **out) {
    if (t->browser_count == MAX_OWNED) return CRANE_ERR_OUT_OF_MEMORY;
    crane_status status = crane_browser_create(options, out);
    if (status == CRANE_OK) t->browsers[t->browser_count++] = *out;
    return status;
}

void crane_c_end_browser(crane_c_test *t, crane_browser_t *browser) {
    for (size_t i = 0; i < t->browser_count; i++) {
        if (t->browsers[i] != browser) continue;
        memmove(&t->browsers[i], &t->browsers[i + 1], (t->browser_count - i - 1) * sizeof t->browsers[0]);
        t->browser_count--;
        break;
    }
    crane_browser_destroy(browser);
}

crane_status crane_c_eval(crane_browser_t *b, crane_tab_id tab, const char *source, uint32_t flags, char *json,
                          size_t json_len) {
    crane_evaluate_result_t result;
    memset(&result, 0, sizeof result);
    if (json_len > 0) json[0] = '\0';
    crane_status status = crane_tab_evaluate(b, tab, source, strlen(source), flags, &result);
    if (status == CRANE_OK && json_len > 0)
        snprintf(json, json_len, "%s%s", result.exception ? "EXCEPTION " : "", result.json ? result.json : "(null)");
    crane_evaluate_result_free(&result);
    return status;
}

crane_status crane_c_open(crane_browser_t *b, const char *url, crane_tab_id *out) {
    crane_status status = crane_tab_create(b, NULL, false, out);
    if (status != CRANE_OK || url == NULL) return status;
    return crane_tab_navigate(b, *out, url, CRANE_READY_COMPLETE, NULL);
}

/* ---- Events ------------------------------------------------------------ */

#define MAX_EVENTS 1024

const char *const crane_c_probe_names[] = {
    "crane_tab_create",          "crane_tab_list",         "crane_tab_activate",
    "crane_tab_navigate",        "crane_tab_reload",       "crane_tab_traverse_history",
    "crane_tab_evaluate",        "crane_tab_evaluate_with_options", "crane_tab_close",
    "crane_browser_start_mcp",   "crane_browser_stop_mcp",  "crane_tab_answer_dialog", NULL,
};

struct crane_c_events {
    pthread_mutex_t mutex;
    pthread_cond_t changed;
    crane_c_event *items;
    size_t count;
    size_t dropped;
    crane_browser_t *browser;
    crane_c_answer answer;
    char answer_text[256];
    bool has_answer_text;
    uint32_t probe_kind;
    bool probed;
    crane_status probes[16];
    size_t probe_count;
};

crane_c_events *crane_c_recorder(crane_c_test *t) {
    if (t->recorder_count == MAX_OWNED) return NULL;
    crane_c_events *events = calloc(1, sizeof *events);
    if (events == NULL) return NULL;
    events->items = calloc(MAX_EVENTS, sizeof events->items[0]);
    if (events->items == NULL) {
        free(events);
        return NULL;
    }
    pthread_mutex_init(&events->mutex, NULL);
    pthread_cond_init(&events->changed, NULL);
    t->recorders[t->recorder_count++] = events;
    return events;
}

static void end_recorder(crane_c_events *events) {
    pthread_cond_destroy(&events->changed);
    pthread_mutex_destroy(&events->mutex);
    free(events->items);
    free(events);
}

crane_browser_options_t crane_c_recorded_options(crane_c_events *events) {
    crane_browser_options_t options = crane_c_options();
    options.on_event = crane_c_on_event;
    options.event_context = events;
    return options;
}

void crane_c_events_attach(crane_c_events *events, crane_browser_t *browser) {
    pthread_mutex_lock(&events->mutex);
    events->browser = browser;
    pthread_mutex_unlock(&events->mutex);
}

void crane_c_events_answer(crane_c_events *events, crane_c_answer answer, const char *text) {
    pthread_mutex_lock(&events->mutex);
    events->answer = answer;
    events->has_answer_text = text != NULL;
    snprintf(events->answer_text, sizeof events->answer_text, "%s", text ? text : "");
    pthread_mutex_unlock(&events->mutex);
}

void crane_c_events_probe_at(crane_c_events *events, uint32_t kind) {
    pthread_mutex_lock(&events->mutex);
    events->probe_kind = kind;
    events->probed = false;
    events->probe_count = 0;
    pthread_mutex_unlock(&events->mutex);
}

size_t crane_c_probed(crane_c_events *events, crane_status *out, size_t max) {
    pthread_mutex_lock(&events->mutex);
    size_t n = events->probe_count < max ? events->probe_count : max;
    memcpy(out, events->probes, n * sizeof out[0]);
    pthread_mutex_unlock(&events->mutex);
    return n;
}

static void copy_text(char *into, size_t len, bool *has, const char *text) {
    *has = text != NULL;
    snprintf(into, len, "%s", text ? text : "");
}

/* On the Browser's thread: every call an embedder's callback could make,
 * each answered without waiting for the thread it runs on. */
static size_t probe(crane_browser_t *b, crane_tab_id tab, crane_status *out) {
    size_t n = 0;
    crane_tab_id made = 0;
    out[n++] = crane_tab_create(b, NULL, false, &made);
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    out[n++] = crane_tab_list(b, &infos, &count);
    crane_tab_info_free(infos, count);
    out[n++] = crane_tab_activate(b, tab);
    out[n++] = crane_tab_navigate(b, tab, "about:blank", CRANE_READY_NONE, NULL);
    out[n++] = crane_tab_reload(b, tab, CRANE_READY_NONE, NULL);
    out[n++] = crane_tab_traverse_history(b, tab, -1);
    crane_evaluate_result_t result;
    memset(&result, 0, sizeof result);
    out[n++] = crane_tab_evaluate(b, tab, "1", 1, 0, &result);
    crane_evaluate_result_free(&result);
    out[n++] = crane_tab_evaluate_with_options(b, tab, "1", 1, NULL, &result);
    crane_evaluate_result_free(&result);
    out[n++] = crane_tab_close(b, tab, false);
    crane_mcp_info_t info;
    memset(&info, 0, sizeof info);
    out[n++] = crane_browser_start_mcp(b, NULL, &info);
    crane_mcp_info_free(&info);
    out[n++] = crane_browser_stop_mcp(b);
    /* Allowed from the callback: no dialog is open. */
    out[n++] = crane_tab_answer_dialog(b, tab, true, NULL);
    /* Not from the Browser's own thread: returns, the Browser lives on. */
    crane_browser_destroy(b);
    return n;
}

void crane_c_on_event(void *context, const crane_event_t *event) {
    crane_c_events *events = context;
    crane_c_event copy;
    memset(&copy, 0, sizeof copy);
    copy.struct_size = event->struct_size;
    copy.kind = event->kind;
    copy.tab = event->tab;
    copy.related = event->related;
    copy.created_by_web_content = event->created_by_web_content;
    copy.context = context;
    copy_text(copy.url, sizeof copy.url, &copy.has_url, event->url);
    /* The newer fields, only as far as the library's struct_size covers them. */
    if (event->struct_size >= offsetof(crane_event_t, flag) + sizeof event->flag) {
        copy.navigation_id = event->navigation_id;
        copy.detail = event->detail;
        copy.http_status = event->http_status;
        copy.flag = event->flag;
        copy_text(copy.message, sizeof copy.message, &copy.has_message, event->message);
        copy_text(copy.extra, sizeof copy.extra, &copy.has_extra, event->extra);
    }

    pthread_mutex_lock(&events->mutex);
    if (events->count < MAX_EVENTS) events->items[events->count++] = copy;
    else events->dropped++;
    crane_browser_t *browser = events->browser;
    bool do_probe = browser != NULL && events->probe_kind != 0 && !events->probed && event->kind == events->probe_kind;
    if (do_probe) events->probed = true;
    crane_c_answer answer = event->kind == CRANE_EVENT_DIALOG_OPENING ? events->answer : CRANE_C_ANSWER_NONE;
    char text[256];
    memcpy(text, events->answer_text, sizeof text);
    bool has_text = events->has_answer_text;
    pthread_cond_broadcast(&events->changed);
    pthread_mutex_unlock(&events->mutex);

    /* Outside the lock: a call that wrongly went ahead could deliver an event
     * to this callback again, on this thread. */
    if (do_probe) {
        crane_status results[16];
        size_t n = probe(browser, event->tab, results);
        pthread_mutex_lock(&events->mutex);
        memcpy(events->probes, results, n * sizeof results[0]);
        events->probe_count = n;
        pthread_cond_broadcast(&events->changed);
        pthread_mutex_unlock(&events->mutex);
    }
    if (answer != CRANE_C_ANSWER_NONE && browser != NULL)
        crane_tab_answer_dialog(browser, event->tab, answer == CRANE_C_ANSWER_ACCEPT, has_text ? text : NULL);
}

size_t crane_c_event_count(crane_c_events *events) {
    pthread_mutex_lock(&events->mutex);
    size_t n = events->count;
    pthread_mutex_unlock(&events->mutex);
    return n;
}

crane_c_event crane_c_event_at(crane_c_events *events, size_t index) {
    crane_c_event copy;
    memset(&copy, 0, sizeof copy);
    pthread_mutex_lock(&events->mutex);
    if (index < events->count) copy = events->items[index];
    pthread_mutex_unlock(&events->mutex);
    return copy;
}

static long find_locked(crane_c_events *events, uint32_t kind, uint64_t tab, bool by_detail, uint32_t detail,
                        size_t from) {
    for (size_t i = from; i < events->count; i++) {
        const crane_c_event *e = &events->items[i];
        if (e->kind != kind) continue;
        if (tab != 0 && e->tab != tab) continue;
        if (by_detail && e->detail != detail) continue;
        return (long)i;
    }
    return -1;
}

static long wait_for(crane_c_events *events, uint32_t kind, uint64_t tab, bool by_detail, uint32_t detail,
                     size_t from, bool wait) {
    /* The give-up limit: a hang becomes a failure that names what it
     * waited for, never a claim about how long anything takes. */
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME, &deadline);
    deadline.tv_sec += 60;
    pthread_mutex_lock(&events->mutex);
    long found = find_locked(events, kind, tab, by_detail, detail, from);
    while (found < 0 && wait) {
        if (pthread_cond_timedwait(&events->changed, &events->mutex, &deadline) == ETIMEDOUT) {
            found = find_locked(events, kind, tab, by_detail, detail, from);
            break;
        }
        found = find_locked(events, kind, tab, by_detail, detail, from);
    }
    pthread_mutex_unlock(&events->mutex);
    return found;
}

long crane_c_find(crane_c_events *events, uint32_t kind, uint64_t tab, size_t from) {
    return wait_for(events, kind, tab, false, 0, from, false);
}

long crane_c_wait(crane_c_events *events, uint32_t kind, uint64_t tab, size_t from) {
    return wait_for(events, kind, tab, false, 0, from, true);
}

long crane_c_find_detail(crane_c_events *events, uint32_t kind, uint64_t tab, uint32_t detail, size_t from) {
    return wait_for(events, kind, tab, true, detail, from, false);
}

long crane_c_wait_detail(crane_c_events *events, uint32_t kind, uint64_t tab, uint32_t detail, size_t from) {
    return wait_for(events, kind, tab, true, detail, from, true);
}

const char *crane_c_event_name(uint32_t kind) {
    switch ((crane_event_kind)kind) {
    case CRANE_EVENT_TAB_CREATED: return "TAB_CREATED";
    case CRANE_EVENT_TAB_DESTROYED: return "TAB_DESTROYED";
    case CRANE_EVENT_FRAME_CREATED: return "FRAME_CREATED";
    case CRANE_EVENT_FRAME_DESTROYED: return "FRAME_DESTROYED";
    case CRANE_EVENT_NAVIGATION_STARTED: return "NAVIGATION_STARTED";
    case CRANE_EVENT_NAVIGATION_READY: return "NAVIGATION_READY";
    case CRANE_EVENT_NAVIGATION_COMMITTED: return "NAVIGATION_COMMITTED";
    case CRANE_EVENT_NAVIGATION_SAME_DOCUMENT: return "NAVIGATION_SAME_DOCUMENT";
    case CRANE_EVENT_NAVIGATION_ABORTED: return "NAVIGATION_ABORTED";
    case CRANE_EVENT_DOM_CONTENT_LOADED: return "DOM_CONTENT_LOADED";
    case CRANE_EVENT_LOAD: return "LOAD";
    case CRANE_EVENT_STOPPED_LOADING: return "STOPPED_LOADING";
    case CRANE_EVENT_DOCUMENT_START: return "DOCUMENT_START";
    case CRANE_EVENT_DIALOG_OPENING: return "DIALOG_OPENING";
    case CRANE_EVENT_DIALOG_CLOSED: return "DIALOG_CLOSED";
    case CRANE_EVENT_WINDOW_OPEN: return "WINDOW_OPEN";
    case CRANE_EVENT_DOCUMENT_OPENED: return "DOCUMENT_OPENED";
    case CRANE_EVENT_CRASHED: return "CRASHED";
    case CRANE_EVENT_NETWORK_ALMOST_IDLE: return "NETWORK_ALMOST_IDLE";
    case CRANE_EVENT_NETWORK_IDLE: return "NETWORK_IDLE";
    }
    return "(an unknown event)";
}

const char *crane_c_describe(crane_c_events *events, size_t from, char *out, size_t len) {
    if (len == 0) return out;
    out[0] = '\0';
    size_t used = 0;
    pthread_mutex_lock(&events->mutex);
    for (size_t i = from; i < events->count && used + 1 < len; i++) {
        const crane_c_event *e = &events->items[i];
        int n = snprintf(out + used, len - used, "%s[%zu] %s tab %llu detail %u%s%s; ", used == 0 ? "" : "", i,
                         crane_c_event_name(e->kind), (unsigned long long)e->tab, e->detail, e->has_url ? " " : "",
                         e->has_url ? e->url : "");
        if (n < 0) break;
        used += (size_t)n;
    }
    pthread_mutex_unlock(&events->mutex);
    return out;
}

/* ---- A local HTTP server ---------------------------------------------- */

#define MAX_REQUESTS 64
#define MAX_HELD 16

typedef struct {
    char line[512];
    char host[256];
    char user_agent[256];
} request_record;

struct crane_c_server {
    int listen_fd;
    int wake[2];
    uint16_t port;
    pthread_t thread;
    pthread_mutex_t mutex;
    request_record requests[MAX_REQUESTS];
    size_t count;
    int held[MAX_HELD];
    size_t held_count;
};

static void no_sigpipe(int fd) {
#ifdef SO_NOSIGPIPE
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
#else
    (void)fd;
#endif
}

#ifdef MSG_NOSIGNAL
#define SEND_FLAGS MSG_NOSIGNAL
#else
#define SEND_FLAGS 0
#endif

static bool send_all(int fd, const char *data, size_t len) {
    while (len > 0) {
        ssize_t n = send(fd, data, len, SEND_FLAGS);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        data += n;
        len -= (size_t)n;
    }
    return true;
}

/* Wait for `fd` to be readable; false when `wake` is, or after `give_up_ms`. */
static bool readable(int fd, int wake, int give_up_ms) {
    for (;;) {
        struct pollfd fds[2] = {{.fd = fd, .events = POLLIN}, {.fd = wake, .events = POLLIN}};
        int n = poll(fds, wake >= 0 ? 2 : 1, give_up_ms);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        if (wake >= 0 && fds[1].revents != 0) return false;
        return true;
    }
}

static void header_value(const char *headers, const char *name, char *out, size_t len) {
    out[0] = '\0';
    size_t name_len = strlen(name);
    const char *line = strstr(headers, "\r\n");
    while (line != NULL) {
        line += 2;
        if (strncasecmp(line, name, name_len) == 0 && line[name_len] == ':') {
            const char *value = line + name_len + 1;
            while (*value == ' ') value++;
            const char *end = strstr(value, "\r\n");
            size_t n = end ? (size_t)(end - value) : strlen(value);
            if (n >= len) n = len - 1;
            memcpy(out, value, n);
            out[n] = '\0';
            return;
        }
        line = strstr(line, "\r\n");
    }
}

static void respond(int fd, const char *status, const char *extra_header, const char *type, const char *body) {
    char head[1024];
    size_t body_len = strlen(body);
    int n = snprintf(head, sizeof head, "HTTP/1.1 %s\r\n%s%s%s%s%sContent-Length: %zu\r\nConnection: close\r\n\r\n",
                     status, type ? "Content-Type: " : "", type ? type : "", type ? "\r\n" : "",
                     extra_header ? extra_header : "", extra_header ? "\r\n" : "", body_len);
    if (n < 0 || (size_t)n >= sizeof head) return;
    if (send_all(fd, head, (size_t)n)) send_all(fd, body, body_len);
}

/* One connection: its request read, recorded and answered - or, for /hang,
 * held unanswered until the server ends. */
static void serve_one(crane_c_server *s, int fd) {
    no_sigpipe(fd);
    char buffer[8192];
    size_t len = 0;
    while (len < sizeof buffer - 1) {
        if (!readable(fd, s->wake[0], 10000)) break;
        ssize_t n = recv(fd, buffer + len, sizeof buffer - 1 - len, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        len += (size_t)n;
        buffer[len] = '\0';
        if (strstr(buffer, "\r\n\r\n") != NULL) break;
    }
    buffer[len] = '\0';
    if (strstr(buffer, "\r\n\r\n") == NULL) {
        close(fd);
        return;
    }
    request_record record;
    memset(&record, 0, sizeof record);
    const char *line_end = strstr(buffer, "\r\n");
    size_t line_len = (size_t)(line_end - buffer);
    if (line_len >= sizeof record.line) line_len = sizeof record.line - 1;
    memcpy(record.line, buffer, line_len);
    header_value(buffer, "Host", record.host, sizeof record.host);
    header_value(buffer, "User-Agent", record.user_agent, sizeof record.user_agent);
    pthread_mutex_lock(&s->mutex);
    if (s->count < MAX_REQUESTS) s->requests[s->count++] = record;
    pthread_mutex_unlock(&s->mutex);

    /* The path: after the method; a proxy's absolute form loses its scheme
     * and authority. */
    char path[512] = "/";
    const char *target = strchr(record.line, ' ');
    if (target != NULL) {
        target++;
        if (strncmp(target, "http://", 7) == 0) {
            const char *slash = strchr(target + 7, '/');
            target = slash ? slash : "/";
        }
        size_t n = strcspn(target, " ?#");
        if (n >= sizeof path) n = sizeof path - 1;
        memcpy(path, target, n);
        path[n] = '\0';
    }

    if (strcmp(path, "/hang") == 0) {
        pthread_mutex_lock(&s->mutex);
        if (s->held_count < MAX_HELD) {
            s->held[s->held_count++] = fd;
            fd = -1;
        }
        pthread_mutex_unlock(&s->mutex);
        if (fd >= 0) close(fd);
        return;
    }
    if (strcmp(path, "/page") == 0 || strcmp(path, "/a") == 0 || strcmp(path, "/b") == 0 ||
        strcmp(path, "/c") == 0) {
        char body[256];
        snprintf(body, sizeof body, "<!doctype html><title>%s</title><p>%s</p>", path + 1, path + 1);
        respond(fd, "200 OK", NULL, "text/html", body);
    } else if (strcmp(path, "/204") == 0) {
        respond(fd, "204 No Content", NULL, NULL, "");
    } else if (strcmp(path, "/download") == 0) {
        respond(fd, "200 OK", "Content-Disposition: attachment; filename=\"crane.bin\"", "application/octet-stream",
                "crane");
    } else {
        respond(fd, "404 Not Found", NULL, "text/plain", "not found");
    }
    close(fd);
}

static void *server_main(void *context) {
    crane_c_server *s = context;
    for (;;) {
        struct pollfd fds[2] = {{.fd = s->listen_fd, .events = POLLIN}, {.fd = s->wake[0], .events = POLLIN}};
        int n = poll(fds, 2, -1);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0 || fds[1].revents != 0) break;
        if (fds[0].revents & POLLIN) {
            int fd = accept(s->listen_fd, NULL, NULL);
            if (fd >= 0) serve_one(s, fd);
        }
    }
    return NULL;
}

static int loopback_listener(uint16_t *port) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof addr);
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = 0;
    socklen_t addr_len = sizeof addr;
    if (bind(fd, (struct sockaddr *)&addr, sizeof addr) != 0 || listen(fd, 16) != 0 ||
        getsockname(fd, (struct sockaddr *)&addr, &addr_len) != 0) {
        close(fd);
        return -1;
    }
    *port = ntohs(addr.sin_port);
    return fd;
}

crane_c_server *crane_c_serve(crane_c_test *t) {
    if (t->server_count == MAX_OWNED) return NULL;
    crane_c_server *s = calloc(1, sizeof *s);
    if (s == NULL) return NULL;
    s->listen_fd = loopback_listener(&s->port);
    if (s->listen_fd < 0 || pipe(s->wake) != 0) {
        if (s->listen_fd >= 0) close(s->listen_fd);
        free(s);
        return NULL;
    }
    pthread_mutex_init(&s->mutex, NULL);
    if (pthread_create(&s->thread, NULL, server_main, s) != 0) {
        close(s->listen_fd);
        close(s->wake[0]);
        close(s->wake[1]);
        pthread_mutex_destroy(&s->mutex);
        free(s);
        return NULL;
    }
    t->servers[t->server_count++] = s;
    return s;
}

static void end_server(crane_c_server *s) {
    char byte = 1;
    while (write(s->wake[1], &byte, 1) < 0 && errno == EINTR) {
    }
    pthread_join(s->thread, NULL);
    for (size_t i = 0; i < s->held_count; i++) close(s->held[i]);
    close(s->listen_fd);
    close(s->wake[0]);
    close(s->wake[1]);
    pthread_mutex_destroy(&s->mutex);
    free(s);
}

uint16_t crane_c_server_port(crane_c_server *server) { return server->port; }

const char *crane_c_server_url(crane_c_server *server, const char *path, char *out, size_t len) {
    snprintf(out, len, "http://127.0.0.1:%u%s", (unsigned)server->port, path);
    return out;
}

size_t crane_c_server_requests(crane_c_server *server) {
    pthread_mutex_lock(&server->mutex);
    size_t n = server->count;
    pthread_mutex_unlock(&server->mutex);
    return n;
}

bool crane_c_server_request(crane_c_server *server, size_t index, char *line, size_t line_len, char *host,
                            size_t host_len, char *user_agent, size_t ua_len) {
    pthread_mutex_lock(&server->mutex);
    bool found = index < server->count;
    if (found) {
        const request_record *r = &server->requests[index];
        if (line) snprintf(line, line_len, "%s", r->line);
        if (host) snprintf(host, host_len, "%s", r->host);
        if (user_agent) snprintf(user_agent, ua_len, "%s", r->user_agent);
    }
    pthread_mutex_unlock(&server->mutex);
    return found;
}

uint16_t crane_c_closed_port(void) {
    uint16_t port = 0;
    int fd = loopback_listener(&port);
    if (fd < 0) return 0;
    close(fd);
    return port;
}

bool crane_c_http(uint16_t port, const char *request, char *out, size_t out_len) {
    if (out_len == 0) return false;
    out[0] = '\0';
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return false;
    no_sigpipe(fd);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof addr);
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(port);
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) != 0 || !send_all(fd, request, strlen(request))) {
        close(fd);
        return false;
    }
    size_t len = 0;
    /* Read to the server's close; give up after 60 s of silence. */
    while (len < out_len - 1 && readable(fd, -1, 60000)) {
        ssize_t n = recv(fd, out + len, out_len - 1 - len, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        len += (size_t)n;
    }
    out[len] = '\0';
    close(fd);
    return len > 0;
}

/* ---- Files ------------------------------------------------------------- */

const char *crane_c_temp_dir(crane_c_test *t) {
    if (t->dir_count == MAX_OWNED) return NULL;
    const char *base = getenv("TMPDIR");
    if (base == NULL || base[0] == '\0') base = "/tmp";
    char pattern[1024];
    snprintf(pattern, sizeof pattern, "%s%scrane-c-abi-XXXXXX", base, base[strlen(base) - 1] == '/' ? "" : "/");
    if (mkdtemp(pattern) == NULL) return NULL;
    /* Its real path: a file: URL names it as the page's document will. */
    char *real = realpath(pattern, NULL);
    if (real == NULL) {
        rmdir(pattern);
        return NULL;
    }
    t->dirs[t->dir_count++] = real;
    return real;
}

bool crane_c_write_file(const char *dir, const char *name, const char *contents) {
    char path[2048];
    snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *file = fopen(path, "wb");
    if (file == NULL) return false;
    size_t len = strlen(contents);
    bool ok = fwrite(contents, 1, len, file) == len;
    return fclose(file) == 0 && ok;
}

static void remove_tree(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return;
    if (S_ISDIR(st.st_mode)) {
        DIR *dir = opendir(path);
        if (dir != NULL) {
            struct dirent *entry;
            while ((entry = readdir(dir)) != NULL) {
                if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
                char child[4096];
                snprintf(child, sizeof child, "%s/%s", path, entry->d_name);
                remove_tree(child);
            }
            closedir(dir);
        }
        rmdir(path);
    } else {
        unlink(path);
    }
}
