# Testing: A descriptor's identity names one file only while you hold it, and some kinds have none

**Date**: 2026-12-15
**Lesson**: When a test compares descriptors by identity across reads, check that the identity names exactly one file. Count only the kind of descriptor you are after, read each one's identity in one pass, and hold the files you compare open with a duplicate until the last read.

**Why**: The identities a test can read are weaker than they look:
- **macOS.** fstat gives every TCP socket and every kqueue device 0 and inode 0 (XNU soo_stat, kqueue_stat). A pipe's inode is a hash of its kernel address, which "may be recycled relatively quickly" (XNU bsd/kern/sys_pipe.c pipe_stat). No back-to-back reuse showed in 1,000 tries, but a lasting reuse is possible.
- **Linux.** Every eventfd's /proc link is the same, and the next eventfd takes a closed one's number AND its `eventfd-id` at once. The kernel's ida gives out its lowest free id; 1,000 of 1,000 back-to-back in a probe.
- **Two-step reads.** A read that scans with fcntl and fstats later has a gap between the steps. A descriptor that closes in that gap reads as "open, no identity". If that is stored as zeros, it equals every other unknown.
- **Shared processes.** The launcher runs tests in shared processes. Threads a previous test left, or the system's, open and close descriptors while a test reads.

**What Happened**: GH #502. tests/fetch/dns1_resolver_test.zig's abandoned-lookup test failed once on a macOS gate with `AbandonedLookupKeptItsDescriptors` and passed when re-run. The test found the held lookup's descriptors as those that opened between two reads, and checked them closed in a third read. GH #278 had already moved the test from numbers to identities.
- **The engine was ruled out.** curl's resolver thread closes its wakeup pipe in its last addr_ctx_unlink, before the thread ends (lib/asyn-thrdd.c).
- **Pipe reuse was ruled out.** A probe found no back-to-back pipe identity reuse on macOS.
- **Stress never reproduced it.** About 6,200 runs on each OS failed 0 times: alone, the gate's batch replayed, the whole suite, heavy load, and starvation.
- **That left an identity naming two files.** A new test of the check's own reads proved it. It opened a socket and a wakeup-kind file between the reads, then replaced both: dup2 for the socket, close-then-open for the wakeup. On main the test failed on macOS through the socket's zero identity, and on Linux through the recycled eventfd-id. It failed alone every time on both OSes.

**Fix**:
1. Count only the kind the subject holds. curl's lookup holds one wakeup, from lib/socketpair.h wakeup_create: an eventfd on Linux, a pipe on macOS. A macOS FIFO with inode 0 is a kqueue; skip it.
2. Read each descriptor's identity directly: readlink and fdinfo on Linux, fstat on macOS. Failure means closed. No separate open-scan.
3. Hold what you compare. Duplicate (`F_DUPFD_CLOEXEC`) every wakeup-kind descriptor open at the first read, and the subject's at the second. Check that each duplicate still has the identity the read found. Skip the duplicates in later reads, and close them at the end. No new file can take a held file's identity, so "same identity" means "same file".

**Takeaway**: **An identity check is only as strong as the identity. Before comparing descriptors across reads, prove that each identity names one file: exclude kinds the OS gives no identity to (macOS sockets and kqueues), never store "could not read" as a value, and hold the compared files open with a duplicate, because the kernel hands out identities again as readily as numbers (Linux eventfd-id).**
