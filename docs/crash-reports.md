# Crash reports

When `crane` crashes it prints a banner to stderr and appends a short entry to its crash log, so a crash leaves a record even when nothing kept stderr (under `--mcp`, stderr belongs to the MCP client). Nothing leaves your machine unless you turn crash reports on.

## The banner

A release ships its debug information apart (`crane-<tag>-<target>-symbols.tar.gz`; [installing it](install.md#by-hand)). Unpacked beside the program, a crash prints a stack trace with source files and lines; without it, the trace names the program's build ID and each frame's offset in it. Either way the banner prints the build, the command line, and what to do with it - a block to paste into a [discussion](https://github.com/crane-casa/crane/discussions/categories/bugs), or to hand to an AI agent, which searches the existing discussions and issues first.

`crane --smoke-crash` makes a deliberate crash, so you can see the banner and the log entry.

## The crash log

| | release (`crane`) | nightly (`crane-nightly`) |
|---|---|---|
| macOS | `~/Library/Logs/Crane/crashes.log` | `~/Library/Logs/Crane Nightly/crashes.log` |
| Linux | `$XDG_STATE_HOME/crane/crashes.log` (default `~/.local/state/crane/crashes.log`) | `$XDG_STATE_HOME/crane-nightly/crashes.log` |

Each entry is one header line (the time in UTC, the process id, the binary, its version and commit, the build, OS and architecture, and the cause - a panic's message, or a signal and its address), then the stack trace, then a blank line. Only you can read the file. It keeps about the newest 512 KiB of entries: a start that finds it over 1 MiB drops the oldest ones. The stderr banner names the file (`Crash log:`). In a bug report, include the crash's entry. On macOS, Console.app also lists the file under Log Reports.

## Sending crash reports (opt-in, off by default)

The installer asks once, on your terminal: its menu's crash-reports row (unchecked, "not set", until you check it), or, when flags chose what to install, "Send crash reports to the Crane developers? [y/N]". Both say first that reports go to Sentry and what they hold, and `--help` names it beside `--crash-reports`. With no terminal it does not ask, and the answer is no; `--crash-reports=on|off` answers without asking. Once answered, each install names the saved choice instead of asking again.

| Command | |
|---|---|
| `crane crash-reports on` / `off` | change it |
| `crane crash-reports status` | say what applies |
| `crane crash-reports show` | print exactly what would be sent |
| `CRANE_CRASH_REPORTS=0` | off, whatever the settings say |

One setting covers every channel (release and nightly), in `~/Library/Application Support/Crane/settings` on macOS and `$XDG_CONFIG_HOME/crane/settings` (default `~/.config/crane/settings`) on Linux.

When it is on, a crash still writes its entry to the crash log first. Then a separate, short-lived process sends one report to the Crane developers' crash service (Sentry), with a short timeout, and the crashed process does not wait for it. That process inherits only what it needs from Crane's environment: the home and settings directories, `CRANE_CRASH_REPORTS`, and the proxy variables (`https_proxy`, `http_proxy`, `all_proxy`, `no_proxy`, in either case), so a report goes out wherever Crane itself can reach. A report that could not be sent (offline, say) is sent the next time Crane starts.

### What a report holds

Only:

- the binary, its version, commit, build, channel, OS and architecture;
- the kind of crash: a panic, or a signal's name and number;
- the stack frames, as offsets inside each module (the program, or a system library) plus that module's build ID and size: the names are resolved by the crash service from the debug files each release and nightly uploads, never an absolute memory address (a crash log entry from an older build sends its frames as function names with file and line numbers inside Crane's own source, or Zig's standard library);
- the message of a panic only when it is one of Zig's own safety checks (such as "integer overflow"), or the first line of one of Crane's own checks (such as "assertion failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry"), never any other message;
- how Crane was started (the CLI, MCP or CDP), the kind of thread that crashed (such as the browser's or the network's, never its own name), and how long Crane had run and how many tabs were open, each as a coarse range (such as "under an hour", "2-4 tabs");
- the hour it happened.

### What a report never holds

Your command line, environment variables, URLs, page content, cookies or storage, memory, absolute addresses, the process id, the exact time, your machine's name, the names of the libraries on your machine, any identifier of you or your machine, or where you are: the report carries an empty location, so the crash service does not look one up from the network address it sees the report arrive from.

The crash log on your disk is not filtered: only what leaves the machine is. A build made without a crash-report address (`-Dcrash-report-dsn`, given only to the published builds) never sends, and `crane crash-reports status` says so.
