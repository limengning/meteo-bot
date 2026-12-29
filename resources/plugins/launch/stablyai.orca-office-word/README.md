# stablyai.orca-office-word

imeteo 内置插件：让 imeteo 启动的 agent 通过 MCP 工具编辑本地 Word（.docx）文件。
采用「草稿 + op 日志 + 保存时引擎重放 + sha256 冲突检测」模型，引擎为 PyInstaller 固化的 python-docx。

```
orca-plugin.json   execution: declarative；contributes.mcpServers 以相对路径暴露 office-word server
server/server.mjs  零依赖 MCP stdio server（Node ≥ 20.12，用到 import.meta.dirname；仓库标准为 node 24）：草稿状态、revision、冲突检测
server/engine.py   python-docx 引擎源码：单次 stdin/stdout 字节流 JSON（read / save）
server/engine-build/  引擎构建：word-engine.spec + build.sh（CI 各平台各跑一次）
```

引擎产物**不在插件树内**（插件树有 50MB 哈希预算且哈希须跨平台一致），在仓库级
`resources/office-engine/<win|mac|linux>/word-engine/`，gitignored，由 build.sh 产出，
electron-builder 按平台 filter 随安装包分发（每个安装包只带自己的 ~30MB）。

## 引擎解析顺序（server.mjs）

1. `ORCA_WORD_ENGINE` 环境变量（覆盖/调试）
2. `server/engine/<platform>/word-engine`（独立开发布局的构建产物，gitignored）
3. `<resources>/office-engine/<platform>/word-engine`（打包/仓库布局）
4. 系统 Python（`python3`/`python`）直接跑 engine.py

实测（Windows）：引擎冷启动 430ms、暖启动约 220ms，与系统 Python 持平。

## 构建

```bash
bash server/engine-build/build.sh   # 在目标平台上执行；win|mac|linux 自动识别
```

脚本在 OS 临时目录建 venv 装 python-docx + PyInstaller（默认 aliyun 镜像，`PIP_INDEX_URL` 可覆盖）。

## contentHash 维护

插件源码变动后必须更新 `resources/plugins/launch/bundled-plugins.json` 里本条目的
`contentHash`（树哈希，`hashPluginTree`，7 个源文件）。引擎产物在树外，重建引擎**不需要**更新哈希。

## 工具面

| 工具 | 说明 |
| --- | --- |
| `word_read_context` | 打开文件，返回 revision / 块数 / 待存编辑 / 可用样式；冲突后 `discardPendingEdits: true` 放弃草稿重开 |
| `word_read_blocks` | 按块读草稿（段落含样式与文本，表格只读摘要），每至多 100 块 |
| `word_apply_ops` | 原子批量编辑：`set_text` / `insert_paragraph` / `delete_block`；带 `expectedRevision` + `operationId` |
| `word_check` | 咨询性检查：待存 op、stale、只读表格、守护块 |
| `word_save` | 引擎重放 op 日志 → reopen 校验 → 原子替换；磁盘变动即 conflict |

语义要点：`insert_paragraph.afterIndex: -1` 插到最前；跨批次沿用演进索引；
含超链接/图片/域/脚注的段落拒绝改写删除（守护块）；`set_text` 保留原首 run 的字符格式。

## 已知边界（P1）

- 草稿在 server 进程内存中，进程重启即丢
- 仅本地路径（SSH/runtime 主机不支持）；表格只读
- mac/linux 引擎产物需 CI 矩阵构建（缺引擎时回退系统 Python）
