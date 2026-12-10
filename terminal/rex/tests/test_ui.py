import errno
import fcntl
import json
import os
import pty
import select
import shlex
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time
import unittest
from pathlib import Path

WHM = Path(__file__).resolve().parents[1] / "whm"
sys.path.insert(0, str(WHM))
from picker_ui import Picker, match, rank
from ui import TextInput, clean, clip, wrap

PYTHON = sys.executable
PICKER = str(WHM / "picker.py")


class StateTests(unittest.TestCase):
    def test_ranking_and_identity(self):
        items = ["legacy-birbase", {"id": "a", "title": "birbase", "subtitle": "/repo/payments"}, "other"]
        self.assertEqual([row[0] for row in rank("bir", items)], [1, 0])
        self.assertEqual(rank("payments bir", items)[0][0], 1)
        self.assertEqual(match("bb", "birbase")[1], [0, 3])
        self.assertEqual(rank("impossible", items), [])

    def test_disabled_and_marked(self):
        picker = Picker({"items": [{"id": "unavailable", "disabled": True}, "first",
                                   {"id": "second", "selected": True}], "multiple": True}, str)
        self.assertEqual(picker.current(), 1)
        self.assertEqual(picker.indices(), [2])
        picker.input.value = "missing"
        picker.refilter()
        self.assertEqual(picker.indices(), [2])
        self.assertEqual(Picker({"items": [{"id": "disabled", "disabled": True}]}, str).indices(), [])

    def test_input_and_width(self):
        value = TextInput("hello world")
        value.edit("\x17")
        self.assertEqual(value.value, "hello ")
        value.edit("!")
        self.assertEqual(value.value, "hello !")
        self.assertEqual(clean("\x1b[31mabc\x1b[0m\x00"), "abc")
        self.assertEqual(clip("中文x", 4), "中文")
        self.assertEqual(wrap("中文x", 4), ["中文", "x"])


def terminal(command, keys, env=None, dimensions=(24, 90), ready=b"Test"):
    pid, fd = pty.fork()
    if pid == 0:
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", *dimensions, 0, 0))
        os.execve("/bin/sh", ["/bin/sh", "-c", command],
                  {**os.environ, "TERM": "xterm-256color", **(env or {})})
    output = b""
    deadline = time.monotonic() + 8

    def read():
        if not select.select([fd], [], [], 0.08)[0]:
            return None
        try:
            return os.read(fd, 65536)
        except OSError as error:
            if error.errno == errno.EIO:
                return b""
            raise

    try:
        while ready not in output and time.monotonic() < deadline:
            data = read()
            if data == b"":
                raise AssertionError(output)
            output += data or b""
        if ready not in output:
            raise AssertionError(output)
        for key in keys:
            if isinstance(key, tuple):
                fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", *key, 0, 0))
                os.kill(pid, signal.SIGWINCH)
            else:
                os.write(fd, key)
            time.sleep(0.08)
        while time.monotonic() < deadline:
            data = read()
            if data == b"":
                _, status = os.waitpid(pid, 0)
                pid = None
                return os.waitstatus_to_exitcode(status), output
            output += data or b""
        raise AssertionError("Terminal did not exit: " + repr(output))
    finally:
        os.close(fd)
        if pid is not None:
            os.kill(pid, signal.SIGKILL)
            os.waitpid(pid, 0)


class TerminalTests(unittest.TestCase):
    def test_shell_picker(self):
        with tempfile.TemporaryDirectory() as temp:
            source, result = Path(temp) / "input", Path(temp) / "result"
            source.write_text("alpha\nbeta\ngamma\n")
            command = f"{shlex.join([PYTHON, PICKER, 'pick', '--title', 'Test'])} < {source} > {result}"
            for keys, expected, status in [
                ([b"\r"], "alpha\n", 0), ([b"\n", b"\r"], "beta\n", 0),
                ([b"gam", b"\r"], "gamma\n", 0), ([b"\x1b"], "", 130),
                ([b"\x03"], "", 130), ([(12, 40), b"be", b"\r"], "beta\n", 0),
            ]:
                with self.subTest(keys=keys):
                    code, _ = terminal(command, keys)
                    self.assertEqual(code, status)
                    self.assertEqual(result.read_text(), expected)

    def test_json_multi_selection(self):
        with tempfile.TemporaryDirectory() as temp:
            source, result = Path(temp) / "input", Path(temp) / "result"
            source.write_text(json.dumps([{"id": "bad", "disabled": True}, {"id": "one", "title": "First"},
                                          {"id": "two", "title": "Second"}]))
            cmd = shlex.join([PYTHON, PICKER, "pick", "--title", "Test", "--json", "--multi"])
            code, _ = terminal(f"{cmd} < {source} > {result}", [b"\t", b"\t", b"\r"])
            self.assertEqual(code, 0)
            self.assertEqual(result.read_text(), "one\ntwo\n")

    def test_preview_and_filtered_marks(self):
        with tempfile.TemporaryDirectory() as temp:
            source, result = Path(temp) / "input", Path(temp) / "result"
            source.write_text(json.dumps([{"id": "1", "title": "alpha", "preview": "Preview body"},
                                          {"id": "2", "title": "beta"}]))
            cmd = shlex.join([PYTHON, PICKER, "pick", "--title", "Test", "--json", "--multi", "--preview"])
            code, output = terminal(f"{cmd} < {source} > {result}", [b"\t", b"beta", b"\t", b"\r"],
                                    ready=b"Preview body")
            self.assertEqual(code, 0)
            self.assertIn(b"Preview body", output)
            self.assertEqual(result.read_text(), "1\n2\n")

    def test_rex_completion(self):
        with tempfile.TemporaryDirectory() as temp:
            callback = Path(temp) / "callback"
            rex = Path(temp) / "rex"
            rex.write_text('#!/bin/sh\ncat > "$CALLBACK_FILE"\n')
            rex.chmod(0o700)
            env = {"REX_BIN_DIR": temp, "CALLBACK_FILE": str(callback)}
            base = {"title": "Test", "items": ["a", "b", "c"], "layout": "compact",
                    "session": "session", "block": "origin", "appearance": "dark"}
            for extra, keys, expected in [
                ({}, [b"b", b"\r"], {"indices": "2"}),
                ({"back": True}, [b"\x1b"], {"indices": "", "key": "esc"}),
                ({"secondary": "Edit"}, [b"\x1b\r"], {"indices": "1", "key": "alt-enter"}),
                ({"alternative": "Actions"}, [b"\x0f"], {"indices": "1", "key": "ctrl-o"}),
                ({"menu": True, "items": [{"id": "a", "key": "x"}, {"id": "b", "key": "y"}]},
                 [b"y"], {"indices": "2"}),
                ({"multiple": True, "prompt": {"title": "Query", "back": True}},
                 [b"\t", b"\r", b"\x1b", b"\t", b"\r", b"abc", b"\r"],
                 {"indices": "1,2", "text": "abc"}),
            ]:
                with self.subTest(extra=extra):
                    staged = json.loads(subprocess.check_output([PYTHON, PICKER, "stage"],
                                        input=json.dumps(base | extra).encode()))
                    path = Path(staged["path"])
                    try:
                        code, _ = terminal(shlex.join([PYTHON, PICKER, "show", str(path)]), keys, env)
                        self.assertEqual(code, 0)
                        self.assertEqual(json.loads(callback.read_text()), expected | {"token": staged["token"]})
                        self.assertFalse(path.exists())
                    finally:
                        if path.exists():
                            subprocess.run([PYTHON, PICKER, "discard"], input=str(path).encode(), check=True)


if __name__ == "__main__":
    unittest.main()
