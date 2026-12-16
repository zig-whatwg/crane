# Testing: std's reuse_address also shares the port across processes

**Date**: 2026-12-16

**Lesson**: In Zig's std networking, `reuse_address` sets `SO_REUSEPORT` as well as `SO_REUSEADDR`, so two test processes can listen on the same fixed port at once, and the kernel hands each one the other's connections.

**Why**: `SO_REUSEADDR` only lets a socket bind past a port's TIME_WAIT. `SO_REUSEPORT` lets several live sockets bind the same port, and the kernel spreads incoming connections across them. A test server on a fixed port that also connects to itself (a wake-up connection to stop its accept loop) can then wake another process's server instead of its own.

**What Happened**: GitHub #509. A test server holding port 59999, there so the "refused connection" test could prove it takes a port nobody answers on, bound with std's `reuse_address`. Under the test launcher's parallel processes, one server's wake-up connection landed on another server's accept, and its stop hung: 5 of 600 stress runs on Linux, 37 of 600 on macOS.

**Fix**: Bind with `SO_REUSEADDR` alone (set the socket option directly, not through `reuse_address`). After the change the same stress passed 600 of 600 on each OS.

**Takeaway**: **A test server on a fixed port never uses std's `reuse_address`: it sets `SO_REUSEPORT`, which lets parallel test processes share the port and steal each other's connections. Set `SO_REUSEADDR` alone.**
