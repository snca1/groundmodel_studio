"""Run the mod's isolated LuaJIT tests with a standard JSON codec and mocked game APIs.

Install lupa into .test-deps (or the active Python environment) before running.
No BeamNG installation or game files are modified by this test runner.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".test-deps"))

from lupa.luajit21 import LuaRuntime  # noqa: E402


def runtime() -> LuaRuntime:
    lua = LuaRuntime(unpack_returned_tuples=True)

    def to_lua(value):
        if isinstance(value, dict):
            return lua.table_from({key: to_lua(item) for key, item in value.items()})
        if isinstance(value, list):
            return lua.table_from([to_lua(item) for item in value])
        return value

    def to_python(value):
        if hasattr(value, "items"):
            entries = dict(value.items())
            if entries and set(entries) == set(range(1, len(entries) + 1)):
                return [to_python(entries[index]) for index in range(1, len(entries) + 1)]
            return {key: to_python(item) for key, item in entries.items()}
        return value

    lua.globals().jsonDecode = lambda text, *_: to_lua(json.loads(text))
    lua.globals().jsonEncode = lambda value: json.dumps(to_python(value), ensure_ascii=False, allow_nan=False)
    return lua


def main() -> int:
    os.chdir(ROOT)
    compiler = runtime()
    compile_file = compiler.eval("function(path) local f, err = loadfile(path); return f ~= nil, err end")
    sources = sorted((ROOT / "lua").rglob("*.lua"))
    for source in sources:
        ok, error = compile_file(source.as_posix())
        if not ok:
            raise RuntimeError(f"Lua syntax error in {source.relative_to(ROOT)}: {error}")
    print(f"Compiled {len(sources)} Lua source files under LuaJIT 2.1.", flush=True)

    suites = [ROOT / "tests" / name for name in ("model_spec.lua", "storage_spec.lua", "ui_spec.lua")]
    for suite in suites:
        if not suite.exists():
            print(f"SKIP {suite.name}: not created yet", flush=True)
            continue
        print(f"Running {suite.name}...", flush=True)
        lua = runtime()
        lua.execute(suite.read_text(encoding="utf-8"), name=suite.name)
    print("All available suites passed.", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
