/*
 * An embedder that asks for a Browser before it started the process
 * (GitHub #521): a program of its own, linked as the suite is, because the
 * suite's own process has always been started by then. crane.h says
 * crane_process_init comes first, in main, before any thread that will run
 * Crane; a Browser asked for before it is CRANE_ERR_PROCESS_NOT_STARTED -
 * the library does not start the process itself, which would skip what
 * crane_process_init does before the first thread. Then the same program
 * starts the process and gets its Browser.
 *
 * Exits 0 when every step answered what crane.h says; otherwise prints the
 * step and what it got, and exits with the step's number.
 * tests/c_abi/errors_test.zig runs it.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include <stdio.h>

#include "crane.h"

static int expect(int step, const char *what, crane_status got, crane_status want) {
    if (got == want) return 0;
    printf("step %d, %s: status %d, expected %d\n", step, what, (int)got, (int)want);
    return step;
}

int main(void) {
    crane_browser_t *browser = (crane_browser_t *)&browser;
    int failed = expect(1, "crane_browser_create before crane_process_init", crane_browser_create(NULL, &browser),
                        CRANE_ERR_PROCESS_NOT_STARTED);
    if (failed) return failed;
    if (browser != NULL) {
        printf("step 2: crane_browser_create left a Browser in out\n");
        return 2;
    }
    failed = expect(3, "crane_process_init", crane_process_init(NULL), CRANE_OK);
    if (failed) return failed;
    failed = expect(4, "crane_browser_create after crane_process_init", crane_browser_create(NULL, &browser), CRANE_OK);
    if (failed) return failed;
    crane_tab_id tab = 0;
    failed = expect(5, "crane_tab_create", crane_tab_create(browser, NULL, false, &tab), CRANE_OK);
    crane_browser_destroy(browser);
    crane_process_shutdown();
    if (failed) return failed;
    printf("ok\n");
    return 0;
}
