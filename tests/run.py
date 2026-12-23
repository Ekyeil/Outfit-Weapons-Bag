"""Runs the tests outside the game.  python tests/run.py [path of a Lua 5.3 dll] [--drawn file]"""
import ctypes as C, pathlib, sys
here = pathlib.Path(__file__).resolve().parent
args = sys.argv[1:]
drawn = args.pop(args.index("--drawn") + 1) if "--drawn" in args else None
if drawn: args.remove("--drawn")
L = C.CDLL(args[0] if args else r"C:\Program Files\Cheat Engine\lua53-64.dll")
P, S_ = C.c_void_p, C.c_char_p
L.luaL_newstate.restype = P
L.lua_tolstring.restype = S_
L.lua_tolstring.argtypes = [P, C.c_int, P]
L.luaL_openlibs.argtypes = [P]
L.lua_pushstring.argtypes = [P, S_]
L.lua_setglobal.argtypes = L.lua_getglobal.argtypes = [P, S_]
L.luaL_loadbufferx.argtypes = [P, S_, C.c_size_t, S_, S_]
L.lua_pcallk.argtypes = [P, C.c_int, C.c_int, C.c_int, C.c_ssize_t, P]
S = L.luaL_newstate()
L.luaL_openlibs(S)
def get(name):
    L.lua_getglobal(S, name)
    return (L.lua_tolstring(S, -1, None) or b"").decode("utf-8", "replace")
L.lua_pushstring(S, (here.parent / "scripts/outfit_bag.luau").read_bytes())
L.lua_setglobal(S, b"SOURCE")
t = (here / "fake_game.lua").read_bytes()
if L.luaL_loadbufferx(S, t, len(t), b"=fake_game", None) or L.lua_pcallk(S, 0, 0, 0, 0, None):
    why = L.lua_tolstring(S, -1, None).decode("utf-8", "replace")
    print(get(b"RESULT"))
    sys.exit(why)
r = get(b"RESULT")
print(r)
if drawn: pathlib.Path(drawn).write_text(get(b"DRAWN"), encoding="utf-8")
sys.exit(0 if r.endswith(" 0 failed") else 1)
