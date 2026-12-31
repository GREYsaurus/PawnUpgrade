"""Offline tests. Needs lupa (pip install lupa); runs the game's Lua version, 5.1.

    python tests/run.py                          the addon against small stand-ins
    python tests/run.py --live <AddOns folder>   also against the installed Pawn's weights (read only)
"""
import pathlib
import sys

import lupa.lua51 as lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "PawnUpgrade"


def run(name: str, *args) -> int:
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().slurp = lambda p: pathlib.Path(p).read_bytes().decode("utf-8-sig")
    lua.execute((ROOT / "tests" / "mock.lua").read_text(encoding="utf-8"))
    chunk = lua.eval("function(s, n) return assert(loadstring(s, n)) end")(
        (ROOT / "tests" / name).read_text(encoding="utf-8"), "@" + name)
    return int(chunk(ADDON.as_posix(), *args) or 0)


def main() -> int:
    failures = run("test_addon.lua") + run("test_auction.lua")
    if "--live" in sys.argv:
        failures += run("test_live.lua", pathlib.Path(sys.argv[sys.argv.index("--live") + 1]).as_posix())
    print("OK" if failures == 0 else f"{failures} FAILED")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
