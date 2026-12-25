#!/usr/bin/env python3
"""End-to-end verification script for rime-auto-en using librime C API via ctypes.

Backs up and restores any existing auto_en_user.tsv in the target Rime user directory
so real user data is never modified.
"""

import argparse
import ctypes
import glob
import os
import sys


def find_first(patterns):
    for p in patterns:
        matches = sorted(glob.glob(p))
        if matches:
            return matches[0]
    return None


def detect_defaults():
    librime = find_first([
        "/usr/lib/x86_64-linux-gnu/librime.so.1",
        "/usr/lib/aarch64-linux-gnu/librime.so.1",
        "/usr/lib/librime.so.1",
    ])
    lua_plugin = find_first([
        "/usr/lib/x86_64-linux-gnu/rime-plugins/librime-lua.so",
        "/usr/lib/aarch64-linux-gnu/rime-plugins/librime-lua.so",
        "/usr/lib/rime-plugins/librime-lua.so",
    ])
    home = os.path.expanduser("~")
    user_dir = None
    for d in [
        os.path.join(home, ".local/share/fcitx5/rime"),
        os.path.join(home, ".config/ibus/rime"),
        os.path.join(home, "Library/Rime"),
    ]:
        if os.path.isdir(d):
            user_dir = d
            break
    shared_dir = "/usr/share/rime-data" if os.path.isdir("/usr/share/rime-data") else None
    return librime, lua_plugin, user_dir, shared_dir


def main():
    def_rime, def_lua, def_user, def_shared = detect_defaults()
    parser = argparse.ArgumentParser(description="Verify rime-auto-en against a live librime engine.")
    parser.add_argument("--librime", default=def_rime, help="Path to librime.so.1")
    parser.add_argument("--lua-plugin", default=def_lua, help="Path to librime-lua.so")
    parser.add_argument("--user-dir", default=def_user, help="Path to Rime user data directory")
    parser.add_argument("--shared-dir", default=def_shared, help="Path to Rime shared data directory")
    args = parser.parse_args()

    for name, val in [
        ("librime", args.librime),
        ("lua-plugin", args.lua_plugin),
        ("user-dir", args.user_dir),
        ("shared-dir", args.shared_dir),
    ]:
        if not val or not os.path.exists(val):
            print(f"Missing required path for --{name}: {val}", file=sys.stderr)
            return 2

    tsv_path = os.path.join(args.user_dir, "auto_en_user.tsv")
    had_tsv = os.path.exists(tsv_path)
    tsv_backup = None
    if had_tsv:
        with open(tsv_path, "rb") as f:
            tsv_backup = f.read()

    # Seed clean test data
    with open(tsv_path, "w", encoding="utf-8") as f:
        f.write("kubectx\t2\t1700000000\n")

    rime = ctypes.CDLL(args.librime, mode=ctypes.RTLD_GLOBAL)
    ctypes.CDLL(args.lua_plugin, mode=ctypes.RTLD_GLOBAL)

    class RimeTraits(ctypes.Structure):
        _fields_ = [
            ("data_size", ctypes.c_int),
            ("shared_data_dir", ctypes.c_char_p),
            ("user_data_dir", ctypes.c_char_p),
            ("distribution_name", ctypes.c_char_p),
            ("distribution_code_name", ctypes.c_char_p),
            ("distribution_version", ctypes.c_char_p),
            ("app_name", ctypes.c_char_p),
            ("modules", ctypes.POINTER(ctypes.c_char_p)),
            ("min_log_level", ctypes.c_int),
            ("log_dir", ctypes.c_char_p),
            ("prebuilt_data_dir", ctypes.c_char_p),
            ("staging_dir", ctypes.c_char_p),
        ]

    class RimeCandidateListIterator(ctypes.Structure):
        _fields_ = [
            ("ptr", ctypes.c_void_p),
            ("index", ctypes.c_int),
            ("text", ctypes.c_char_p),
            ("comment", ctypes.c_char_p),
            ("reserved", ctypes.c_void_p),
        ]

    rime.RimeCreateSession.restype = ctypes.c_size_t
    rime.RimeSimulateKeySequence.argtypes = [ctypes.c_size_t, ctypes.c_char_p]
    rime.RimeSimulateKeySequence.restype = ctypes.c_int
    rime.RimeClearComposition.argtypes = [ctypes.c_size_t]
    rime.RimeCandidateListBegin.argtypes = [ctypes.c_size_t, ctypes.POINTER(RimeCandidateListIterator)]
    rime.RimeCandidateListBegin.restype = ctypes.c_int
    rime.RimeCandidateListNext.argtypes = [ctypes.POINTER(RimeCandidateListIterator)]
    rime.RimeCandidateListNext.restype = ctypes.c_int
    rime.RimeCandidateListEnd.argtypes = [ctypes.POINTER(RimeCandidateListIterator)]
    rime.RimeDestroySession.argtypes = [ctypes.c_size_t]

    build_dir = os.path.join(args.user_dir, "build")
    mods = (ctypes.c_char_p * 3)(b"default", b"lua", None)
    traits = RimeTraits()
    traits.data_size = ctypes.sizeof(RimeTraits) - ctypes.sizeof(ctypes.c_int)
    traits.shared_data_dir = args.shared_dir.encode()
    traits.user_data_dir = args.user_dir.encode()
    traits.distribution_name = b"Fcitx5"
    traits.distribution_code_name = b"fcitx-rime"
    traits.distribution_version = b"5.1.4"
    traits.app_name = b"rime.fcitx-rime"
    traits.modules = mods
    traits.min_log_level = 2
    traits.log_dir = b"/tmp"
    traits.prebuilt_data_dir = build_dir.encode()
    traits.staging_dir = build_dir.encode()

    sess = 0
    try:
        rime.RimeSetup(ctypes.byref(traits))
        rime.RimeInitialize(ctypes.byref(traits))
        sess = rime.RimeCreateSession()
        assert sess != 0, "Failed to create Rime session"

        def top_cands(seq, n=5):
            rime.RimeClearComposition(sess)
            rime.RimeSimulateKeySequence(sess, seq.encode())
            it = RimeCandidateListIterator()
            res = []
            if rime.RimeCandidateListBegin(sess, ctypes.byref(it)):
                while rime.RimeCandidateListNext(ctypes.byref(it)):
                    res.append(it.text.decode("utf-8", errors="replace") if it.text else "")
                    if len(res) >= n:
                        break
                rime.RimeCandidateListEnd(ctypes.byref(it))
            return res

        print("1) Preset word prefix & exact match ('kubectx'):")
        cands_kub = top_cands("kub")
        print(f"   'kub' (zh abbr '哭吧' exists) -> {cands_kub}")
        assert cands_kub[0] == "哭吧" and cands_kub[1] == "kubectx", f"Unexpected 'kub' order: {cands_kub}"
        for prefix in ["kube", "kubec", "kubectx"]:
            cands = top_cands(prefix)
            print(f"   {prefix!r} -> {cands}")
            assert cands and cands[0] == "kubectx", f"Expected kubectx at #1 for {prefix}, got {cands}"

        print("2) Zero-deploy auto-learn via Enter ('openclaw'):")
        rime.RimeClearComposition(sess)
        rime.RimeSimulateKeySequence(sess, b"openclaw{Return}")
        for prefix in ["ope", "openc", "openclaw"]:
            cands = top_cands(prefix)
            print(f"   {prefix!r} -> {cands}")
            assert cands and cands[0] == "openclaw", f"Expected openclaw at #1 for {prefix}, got {cands}"

        print("3) Case preservation ('FastAPI'):")
        rime.RimeClearComposition(sess)
        rime.RimeSimulateKeySequence(sess, b"FastAPI{Return}")
        cands_fas = top_cands("fas")
        cands_fastap = top_cands("fastap")
        print(f"   'fas' -> {cands_fas}")
        print(f"   'fastap' -> {cands_fastap}")
        assert cands_fas[0] == "发生" and cands_fas[1] == "FastAPI"
        assert cands_fastap[0] == "FastAPI"

        print("4) Frequency boost on candidate selection (Space):")
        rime.RimeClearComposition(sess)
        rime.RimeSimulateKeySequence(sess, b"openc ")
        with open(tsv_path, "r", encoding="utf-8") as f:
            tsv = f.read()
        assert "openclaw\t2\t" in tsv, f"Expected openclaw count=2, got:\n{tsv}"

        print("5) Chinese words undisturbed when prefix overlaps:")
        rime.RimeClearComposition(sess)
        rime.RimeSimulateKeySequence(sess, b"shanghaiTech{Return}")
        cands_shang = top_cands("shang")
        cands_shanghaite = top_cands("shanghaite")
        cands_nihao = top_cands("nihao")
        print(f"   'shang' -> {cands_shang}")
        print(f"   'shanghaite' -> {cands_shanghaite}")
        print(f"   'nihao' -> {cands_nihao}")
        assert cands_shang[0] == "上" and cands_shang[1] == "shanghaiTech"
        assert cands_shanghaite[0] == "shanghaiTech"
        assert cands_nihao[0] == "你好"

        print("6) One-key forget via Ctrl+Delete:")
        top_cands("openc")
        rime.RimeSimulateKeySequence(sess, b"{Control+Delete}")
        with open(tsv_path, "r", encoding="utf-8") as f:
            tsv_after = f.read()
        assert "openclaw" not in tsv_after, f"Expected openclaw removed, got:\n{tsv_after}"

        print("ALL_TESTS_PASSED")
        return 0
    finally:
        if sess:
            rime.RimeDestroySession(sess)
        rime.RimeFinalize()
        if had_tsv and tsv_backup is not None:
            with open(tsv_path, "wb") as f:
                f.write(tsv_backup)
        elif os.path.exists(tsv_path):
            os.remove(tsv_path)


if __name__ == "__main__":
    sys.exit(main())
