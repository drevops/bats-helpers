"""
Drives a command through a pseudo-terminal.

Usage: tui.py REPORT TIMEOUT COUNT [KIND VALUE]... COMMAND [ARG]...

COUNT is the number of KIND and VALUE pairs. A 'wait' pair holds a prompt to
wait for, ignoring case, a 'send' pair holds the bytes to type, and a 'key' pair
holds the bytes of a key to press.

STDOUT receives what the command printed, with the line endings of the terminal
converted to LF. The exit status is the status of the command, or 128 plus the
signal number when a signal ended it.

REPORT receives 4 lines: 'finished' or 'expired', the number of prompts that
appeared, the number of prompts that were answered in full, and the elapsed
whole seconds. It is not written when the terminal
could not be used.
"""

import contextlib
import fcntl
import os
import pty
import re
import select
import signal
import struct
import sys
import termios
import time

ROWS = 24
COLUMNS = 80

# Seconds between checks on the command.
POLL = 0.05

# Seconds between a prompt and its answer, and between 2 keys. A command can
# print its prompt before it changes the terminal mode, and the change can
# discard or echo input that is already waiting.
SETTLE = 0.1

# Seconds the command is given to stop after SIGTERM.
GRACE = 1

CURSOR_KEY = re.compile(rb"\x1b\[([ABCDHF])")


def start_command(command):
    """Replaces the child process with the command."""
    size = struct.pack("HHHH", ROWS, COLUMNS, 0, 0)
    fcntl.ioctl(0, termios.TIOCSWINSZ, size)

    # Python ignores SIGPIPE, and a non-interactive shell starts background
    # commands with SIGINT and SIGQUIT ignored. The command would inherit both.
    for number in (signal.SIGINT, signal.SIGQUIT, signal.SIGPIPE):
        signal.signal(number, signal.SIG_DFL)

    # BATS waits for every copy of its own descriptors to close.
    os.closerange(3, 256)

    os.execv(command[0], command)


class Terminal:
    """The controlling side of the pseudo-terminal."""

    def __init__(self, descriptor):
        self.descriptor = descriptor
        self.output = b""
        self.pending = b""
        self.is_open = True
        os.set_blocking(descriptor, False)

    def read(self, timeout):
        """Reads what is available, and returns whether there was anything."""
        if not self.is_open:
            time.sleep(timeout)
            return False

        if not select.select([self.descriptor], [], [], timeout)[0]:
            return False

        try:
            chunk = os.read(self.descriptor, 65536)
        except BlockingIOError:
            return False
        except OSError:
            # Linux reports a closed terminal as an error, and macOS as an
            # empty read.
            chunk = b""

        self.is_open = chunk != b""
        self.output += chunk

        return self.is_open

    def press(self, value):
        """Queues a key press for the command."""
        # A command can switch the cursor keys to their application form.
        if self.output.rfind(b"\x1b[?1h") > self.output.rfind(b"\x1b[?1l"):
            value = CURSOR_KEY.sub(b"\x1bO\\1", value)

        self.send(value)

    def send(self, value):
        """Queues input for the command."""
        self.pending += value

    def flush(self):
        """Writes as much of the queued input as the terminal accepts."""
        if not self.pending:
            return

        try:
            written = os.write(self.descriptor, self.pending)
        except OSError:
            # The terminal is full, or the command has closed it.
            return

        self.pending = self.pending[written:]

    def contents(self):
        """Returns the output with LF line endings."""
        return self.output.replace(b"\r\n", b"\n")


class Script:
    """The prompts to wait for and the input to send, in order."""

    def __init__(self, steps):
        self.steps = steps
        self.index = 0
        self.position = 0
        self.matched = 0
        self.ready_at = 0

    def advance(self, terminal):
        """Runs the steps that are due."""
        while self.index < len(self.steps):
            kind, value = self.steps[self.index]

            if kind == "wait":
                if terminal.pending or not self.match(terminal, value):
                    return
            elif terminal.pending or time.monotonic() < self.ready_at:
                return
            else:
                if kind == "key":
                    terminal.press(value)
                else:
                    terminal.send(value)

                terminal.flush()

            self.index += 1
            self.ready_at = time.monotonic() + SETTLE

    def answered(self, terminal):
        """Returns the number of prompts whose input was all written."""
        remaining = self.steps[self.index :]

        if terminal.pending or (remaining and remaining[0][0] != "wait"):
            return self.matched - 1

        return self.matched

    def match(self, terminal, prompt):
        """Looks for a prompt after the one that matched before it."""
        text = terminal.contents().decode("utf-8", "replace").lower()
        needle = prompt.decode("utf-8", "replace").lower()
        start = text.find(needle, self.position)

        if start < 0:
            return False

        self.position = start + len(needle)
        self.matched += 1

        return True


def signal_group(pid, number):
    """Signals the process group of the command."""
    try:
        os.killpg(pid, number)
    except OSError:
        # Every process of the group has exited.
        pass


def terminate(pid, terminal):
    """Stops the command and the processes it started."""
    signal_group(pid, signal.SIGTERM)

    # The command is not reaped before the last signal, so the system cannot
    # reuse its process group.
    end = time.monotonic() + GRACE
    while terminal.is_open and time.monotonic() < end:
        terminal.read(POLL)

    signal_group(pid, signal.SIGKILL)


def drain(terminal):
    """Reads what the command printed just before it exited."""
    # A process left in the background can keep the terminal open.
    end = time.monotonic() + GRACE
    while time.monotonic() < end and terminal.read(SETTLE):
        pass


def main(arguments):
    report, timeout, count = arguments[0], int(arguments[1]), int(arguments[2])
    pairs = arguments[3 : 3 + count * 2]
    command = arguments[3 + count * 2 :]
    script = Script(list(zip(pairs[::2], map(os.fsencode, pairs[1::2]))))

    start = time.monotonic()
    pid, descriptor = pty.fork()

    if pid == 0:
        start_command(command)

    terminal = Terminal(descriptor)
    state = "finished"
    exited = 0

    while not exited:
        if time.monotonic() - start >= timeout:
            state = "expired"
            break

        terminal.read(POLL)
        script.advance(terminal)
        terminal.flush()
        exited, status = os.waitpid(pid, os.WNOHANG)

    elapsed = int(time.monotonic() - start)

    if exited:
        drain(terminal)
    else:
        terminate(pid, terminal)

    # macOS holds an exiting process until its output is read or the terminal
    # is closed.
    os.close(descriptor)

    if not exited:
        status = os.waitpid(pid, 0)[1]

    sys.stdout.buffer.write(terminal.contents())
    sys.stdout.buffer.flush()

    # The script can create a file or a symlink at the path of the report.
    with contextlib.suppress(FileNotFoundError):
        os.unlink(report)

    with open(report, "x") as file:
        answered = script.answered(terminal)
        values = (state, script.matched, answered, elapsed)
        file.write("%s\n%d\n%d\n%d\n" % values)

    if os.WIFSIGNALED(status):
        return 128 + os.WTERMSIG(status)

    return os.WEXITSTATUS(status)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
