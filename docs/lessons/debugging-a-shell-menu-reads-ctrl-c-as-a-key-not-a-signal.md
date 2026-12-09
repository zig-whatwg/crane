# Debugging: A shell menu reads Ctrl-C as a key - as a signal it can land between the fork and the read

**Date**: 2026-12-08
**Lesson**: A POSIX-shell menu that reads keys with `dd` from /dev/tty should turn the terminal's signals off (`stty -icanon -echo -isig`) and treat byte 0x03 as Ctrl-C, with a read timeout (`min 0 time 5`) so an outside signal is still acted on; and a test that compares `stty -g` before and after on macOS must mask PENDIN.

**Why**: With ISIG on, Ctrl-C is SIGINT to the terminal's whole foreground process group. A shell with an INT trap runs it only after the command it is waiting for finishes. If the signal arrives after the shell has decided to run `$(dd bs=1 count=1 </dev/tty | od ...)` but before `dd` exists, nobody in the new pipeline receives it: the line discipline has consumed the 0x03 as a signal, so `dd` waits for a byte that will never come, and the shell waits for `dd`. Typed by a person a second later, Ctrl-C always found `dd` reading; typed by a test the moment the menu appeared, it hung.

Separately, macOS's kernel sets PENDIN (lflag 0x20000000, "retype pending input (state)" in sys/termios.h) whenever a terminal goes back from non-canonical to canonical mode, and clears it at the next read. `stty -g` right after the installer restores the terminal shows it, so a byte-for-byte before/after comparison fails though every setting was restored.

**What Happened**: Lane inst1 (GitHub #215, the installer's menu) drove the menu on a pseudo-terminal through script(1). Every test passed on the first pool run but "Ctrl-C restores the terminal": the screen showed the menu, the 0x03 was typed, and nothing happened for 30 s. The same keystroke typed three seconds after the menu appeared exited 130 with the terminal restored. A local pty driver that types 0x03 the moment the menu's last line appears hung the ISIG version 10 times in 10 and the -isig version 0 in 10. The before/after `stty -g` differed only in lflag 0x5cb vs 0x200005cb.

**Fix**:
1. `stty -icanon -echo -isig min 0 time 5 </dev/tty` while the menu reads; 0x03 is a key that restores the terminal and exits 130, as SIGINT would.
2. Each read returns after half a second without a key, so a HUP, INT or TERM sent from outside runs its trap within that; redraw only after a real key.
3. The EXIT trap restores the saved `stty -g`, shows the cursor and leaves the alternate screen; INT/TERM/HUP traps exit 130/143/129 through it.
4. In the test, compare `stty -g` field by field and mask PENDIN in lflag on Darwin only.

**Takeaway**: **In a shell TUI, a key that means "stop" is a byte to read, not a signal to trap: a trap runs only between commands, and the signal can arrive before the command that would have been interrupted exists.**
