# rime-auto-en

[English](./README_EN.md) | 简体中文

面向 Rime 输入法（`librime-lua`）的零部署动态英文自学习与前缀联想插件，默认适配[雾凇拼音 (rime-ice)](https://github.com/iDvel/rime-ice)，支持 Fcitx5 / IBus / Squirrel / Weasel。

## 痛点

在中文输入模式下经常需要穿插输入项目名、框架名、缩写或专有名词（如 `FastAPI`、`PyTorch`、`kubectx`）。传统 Rime 的做法是手动往 `en_custom.dict.yaml` / `custom_phrase.txt` 里追加词条，再点击「重新部署」——非常打断输入心流。

## 特性

- 零部署自学习：中文状态下直接敲任意新英文词，按 `Enter` 回车上屏即自动记入 `auto_en_user.tsv`，下一秒输入前 3 个字母就能联想出来，无需改词库或重新部署。
- 保留大小写：专有名词（如 `FastAPI`、`PyTorch`）保留原大小写；全小写词条自动适配首字母大写/全大写输入。
- 越选越靠前：从候选栏选中任意合法英文词上屏时，自动累加个人使用频次并提升排序。
- 中英不打架：智能判断中文首词是否完整覆盖输入码，避免英文联想抢占中文常用词的空格键。
- 一键忘词：高亮误记的英文词后按 `Ctrl+Delete`（或 `Ctrl+k`），立即从个人词库中删除并刷新候选。
- 原子持久化：词频数据保存在 Rime 用户目录的 `auto_en_user.tsv`，通过 `.tmp` + `os.rename` 原子写入，防止文件损坏。

## 中英排序策略

| 场景 | 示例输入 | 第 1 候选 | 第 2 候选 |
| --- | --- | --- | --- |
| 中文无完整整词 | `fastap`、`kubec` | 已学英文（`FastAPI`、`kubectx`） | 其余候选 |
| 中文有完整整词，英文为前缀匹配 | `shang`（对应「上」）、`fas`（对应「发生」） | 中文首词 | 已学英文 |
| 中文有完整整词，英文完整匹配且频次 >= 2 | 常用自造英文词 | 已学英文 | 中文首词 |

## 快速安装

### 方式一：脚本安装

```bash
git clone https://github.com/Zxx-0510/rime-auto-en.git
cd rime-auto-en
bash scripts/install.sh
```

脚本会自动检测常见的 Rime 用户目录（也可手动传入路径，如 `bash scripts/install.sh ~/.local/share/fcitx5/rime`），将 `lua/auto_en_*.lua` 复制进去。

### 方式二：手动安装

1. 将本仓库 `lua/` 目录下的 4 个 `auto_en_*.lua` 文件复制到你的 Rime 用户目录 `lua/` 下。
2. 将以下补丁合并到对应方案的 `*.custom.yaml`（以雾凇拼音 `rime_ice.custom.yaml` 为例，完整模板见 [examples/rime_ice.custom.yaml](./examples/rime_ice.custom.yaml)）：

```yaml
patch:
  "engine/processors/@before 0": lua_processor@*auto_en_processor
  "engine/translators/@before 6": lua_translator@*auto_en_translator
  "engine/filters/@before last": lua_filter@*auto_en_filter
```

3. 执行一次「重新部署」(Deploy) 即可生效。此后学习或删除英文词都不再需要重新部署。

> 依赖说明：需要 Rime 包含 `librime-lua` 插件（如 Ubuntu 上安装 `fcitx5-rime` 与 `librime-plugin-lua`）。

## 可选配置

在 `*.custom.yaml` 的 `patch:` 下可按需覆盖默认参数：

```yaml
  auto_en:
    data_file: auto_en_user.tsv        # 持久化文件名（位于 Rime 用户目录）
    min_word_len: 3                    # 收录英文词最小长度
    max_word_len: 40                   # 收录英文词最大长度
    max_candidates: 3                  # 每次最多返回的联想候选数量
    short_prefix_min_count: 3          # 2 字母极短前缀联想的最低词频门槛
    promote_exact_min_count: 2         # 与中文整词冲突时，完整匹配英文置顶所需的最低词频
    forget_keys:
      - Control+Delete
      - Control+KP_Delete
      - Control+k
```

## 端到端验证

在 Linux 环境下可通过 `ctypes` 直接调用 `librime.so.1` 做无 GUI 的端到端测试（运行前请先停止 `fcitx5` 避免 `userdb` 锁冲突，测试脚本会自动备份并还原现有的 `auto_en_user.tsv`）：

```bash
python3 tests/verify_librime.py
```

## License

[MIT](./LICENSE)
