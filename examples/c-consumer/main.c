/*
 * A C program that embeds Crane through its C ABI (include/crane.h) and the
 * one static library a libcrane release ships, lib/libcrane.a (GitHub #116).
 * It links nothing of Crane's but that archive; the rest of the link line is
 * the system's, as lib/crane-link.txt gives it:
 *
 *   cc main.c -I<release>/include <release>/lib/libcrane.a $(cat <release>/lib/crane-link.txt) -o consumer
 *
 * It states libcrane's version (crane_version(), on stderr), loads a page,
 * evaluates "ran " + 6*7 there and prints the answer: "ran 42". The nightly
 * builds and runs it against every libcrane asset before it publishes one
 * (tools/release/main.zig, build-target).
 */
#include <stdio.h>
#include <string.h>

#include "crane.h"

int main(void) {
    /* The library's version, build.zig.zon's: the shipped header's version
     * call links and answers (GitHub #492). To stderr: stdout is the answer. */
    const char *version = crane_version();
    if (version == NULL || version[0] == '\0') {
        fprintf(stderr, "crane_version() gave no version\n");
        return 1;
    }
    fprintf(stderr, "libcrane %s\n", version);

    crane_process_options_t proc_opts;
    memset(&proc_opts, 0, sizeof proc_opts);
    proc_opts.struct_size = sizeof proc_opts;
    /* snapshot_path NULL: the snapshot built into libcrane.a. */
    if (crane_process_init(&proc_opts) != CRANE_OK) {
        fprintf(stderr, "crane_process_init failed\n");
        return 1;
    }

    crane_browser_options_t browser_opts;
    memset(&browser_opts, 0, sizeof browser_opts);
    browser_opts.struct_size = sizeof browser_opts;
    crane_browser_t *browser = NULL;
    if (crane_browser_create(&browser_opts, &browser) != CRANE_OK) {
        fprintf(stderr, "crane_browser_create failed\n");
        return 1;
    }

    int rc = 1;
    crane_tab_id tab = 0;
    crane_navigate_result_t nav;
    memset(&nav, 0, sizeof nav);
    crane_evaluate_result_t eval;
    memset(&eval, 0, sizeof eval);
    const char *expr = "\"ran \" + (6 * 7)";
    if (crane_tab_create(browser, NULL, false, &tab) != CRANE_OK) {
        fprintf(stderr, "crane_tab_create failed\n");
    } else if (crane_tab_navigate(browser, tab, "data:text/html,<title>C consumer</title>", CRANE_READY_COMPLETE, &nav) != CRANE_OK) {
        fprintf(stderr, "crane_tab_navigate failed\n");
    } else if (crane_tab_evaluate(browser, tab, expr, strlen(expr), 0, &eval) != CRANE_OK) {
        fprintf(stderr, "crane_tab_evaluate failed\n");
    } else if (eval.exception || eval.json == NULL) {
        fprintf(stderr, "the evaluation threw\n");
    } else {
        /* eval.json is {"type":"string","value":"ran 42"}: print the value. */
        const char *key = "\"value\":\"";
        const char *at = strstr(eval.json, key);
        if (at != NULL) {
            at += strlen(key);
            const char *end = strchr(at, '"');
            if (end != NULL) {
                printf("%.*s\n", (int)(end - at), at);
                rc = 0;
            }
        }
        if (rc != 0) fprintf(stderr, "unexpected result: %s\n", eval.json);
    }
    crane_evaluate_result_free(&eval);
    crane_navigate_result_free(&nav);
    crane_browser_destroy(browser);
    crane_process_shutdown();
    return rc;
}
