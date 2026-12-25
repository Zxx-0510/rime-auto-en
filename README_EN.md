# rime-auto-en

English | [简体中文](./README.md)

A zero-deploy dynamic English auto-learning and prefix completion plugin for Rime (`librime-lua`). Designed for [rime-ice](https://github.com/iDvel/rime-ice) and compatible with Fcitx5, IBus, Squirrel, and Weasel.

## Features

- Zero-deploy auto-learning: type any new English word in Chinese mode and press `Enter` to commit. It is immediately saved to `auto_en_user.tsv` and suggested on future prefixes without editing dictionaries or redeploying.
- Case preservation: mixed/upper-case proper nouns (e.g., `FastAPI`, `PyTorch`) keep their original casing; lowercase words adapt to your input capitalization.
- Frequency-based ranking: selecting any valid English candidate increments its frequency automatically.
- Balanced Chinese/English ordering: learned English words take #1 when there is no full Chinese word match (e.g., `fastap`, `kubec`), and sit at #2 behind exact Chinese words (e.g., `shang`, `fas`) so they don't hijack Space.
- One-key forget: highlight an unwanted candidate and press `Ctrl+Delete` (or `Ctrl+k`) to remove it immediately.
- Atomic persistence: writes via `.tmp` + `os.rename` into `<user_data_dir>/auto_en_user.tsv`.

## Quick Start

```bash
git clone https://github.com/Zxx-0510/rime-auto-en.git
cd rime-auto-en
bash scripts/install.sh
```

Add the patch to your schema custom file (e.g., `rime_ice.custom.yaml`; see [examples/rime_ice.custom.yaml](./examples/rime_ice.custom.yaml) for optional parameters):

```yaml
patch:
  "engine/processors/@before 0": lua_processor@*auto_en_processor
  "engine/translators/@before 6": lua_translator@*auto_en_translator
  "engine/filters/@before last": lua_filter@*auto_en_filter
```

Deploy once. After that, learning and forgetting English words works instantly without redeploying.

## Verification

On Linux with `librime` and `librime-plugin-lua` installed (stop `fcitx5` first to avoid `userdb` lock contention; your existing `auto_en_user.tsv` is automatically backed up and restored):

```bash
python3 tests/verify_librime.py
```

## License

[MIT](./LICENSE)
