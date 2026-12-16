"""Smoke-test the bundled Rust library against an isolated application database."""

import ctypes
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check(library):
    core = ctypes.CDLL(str(Path(library).resolve()))
    core.invoke.argtypes = [ctypes.c_char_p]
    core.invoke.restype = ctypes.c_void_p
    core.release.argtypes = [ctypes.c_void_p]
    core.release.restype = None
    pointer = core.invoke(b'{"op":"load"}')
    if not pointer:
        raise RuntimeError("Core returned a null pointer")
    try:
        state = json.loads(ctypes.string_at(pointer))
        if "error" in state or "settings" not in state:
            raise RuntimeError(state.get("error", "Invalid load response"))
    finally:
        core.release(pointer)


if __name__ == "__main__":
    if len(sys.argv) == 2:
        with tempfile.TemporaryDirectory() as root:
            env = dict(os.environ, HOME=root, XDG_DATA_HOME=root, LOCALAPPDATA=root)
            subprocess.run([sys.executable, __file__, sys.argv[1], "--child"],
                           check=True, env=env)
            if not list(Path(root).rglob("data.sqlite")):
                raise RuntimeError("Isolated database not created")
    elif sys.argv[2:] == ["--child"]:
        check(sys.argv[1])
    else:
        raise SystemExit("Usage: check_core.py <path-to-library>")
