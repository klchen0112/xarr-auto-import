# xarr-auto-import

结合 Nix Flake 环境与 5 个互补的 `*arr` / Jellyfin MCP Server 的项目工作区，方便在 Antigravity、Claude Code、Cursor 等客户端中直接调用 Sonarr / Radarr / Lidarr / Prowlarr / Bazarr / Seerr 及 Jellyfin 等媒体服务器 API，为后续构建自动化匹配与导入流程打基础。

## 1. 环境初始化（Nix + direnv）

> 说明：`flake.nix` 使用官方 `https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst` channel 镜像，避免依赖 GitHub API token（即使本机 Nix 配置里有失效的 `github.com` `access-tokens` 也不会报错）。

进入开发环境（二选一）：

```bash
# 推荐：使用 direnv 自动激活
direnv allow

# 或手动进入 devShell
nix develop
```

`devShell` 提供：`python3.12`（MCP 依赖环境）、`uv`、`nodejs_22`、`ffmpeg`（含 `ffprobe`）、`jq`、`curl`、`git`。首次进入时会静默生成 `.mcp/nix-env.sh`，供 MCP wrapper 在非交互环境下直接复用 Nix 路径。

## 2. 安装 / 更新 `*arr` 与 Jellyfin MCP Server

```bash
./scripts/init-mcps.sh
```

脚本会在项目本地安装以下 5 个 MCP（不污染全局环境，且均被 `.gitignore` 忽略）：

- `mcp/node/`：`mcp-arr-server`、`@dinglebear/yarr`
- `.mcp/venvs/knuckles-arr-mcp/`：`arr-mcp`（PyPI `Knuckles-Team/arr-mcp`）
- `.mcp/venvs/sandraschi-arr-mcp/`：`arr-mcp`（GitHub `sandraschi/arr-mcp` `master` 归档包）
- `.mcp/bin/jellyfin-mcp`：`jaredtrent/jellyfin-mcp`（Go 官方 Release 静态二进制）

## 3. 配置统一凭证（`.env`）

如尚未创建 `.env`，先从模板复制：

```bash
cp -n .env.example .env
```

按需填入你的各服务 URL 和 API Key / Token。`.env` 已被 `.gitignore` 忽略；未填完整（URL 或 Key 任一为空）的服务在启动各 MCP 时会自动跳过/禁用，不会报错。

## 4. 已配置的 5 个 MCP Server

| MCP 名称 | 来源 | 覆盖范围与定位 |
| :--- | :--- | :--- |
| `mcp-arr` | `aplaceforallmystuff/mcp-arr` (`mcp-arr-server`) | Sonarr / Radarr / Lidarr / Prowlarr，含带安全校验的 Radarr 手动导入工具，支持 `ARR_READ_ONLY=true` |
| `yarr` | `dinglebear-ai/yarr` (`@dinglebear/yarr@2.2.2`) | Rust CLI + MCP；覆盖 Sonarr / Radarr / Prowlarr / Bazarr / Overseerr / qBittorrent / SABnzbd / Plex / Jellyfin / Tautulli，默认 `codemode` 节省上下文 |
| `knuckles-arr-mcp` | `Knuckles-Team/arr-mcp` (`arr-mcp==3.1.4`) | 完整类型化 REST API 封装（Sonarr / Radarr / Lidarr / Prowlarr / Bazarr / Seerr / Chaptarr），覆盖底层 `manualimport` 与 `command` |
| `sandraschi-arr-mcp` | `sandraschi/arr-mcp` (`arr-mcp==1.0.0`) | FastMCP 编排层，覆盖 `*arr` + Overseerr + Jellyfin/Plex/Emby 桥接 |
| `jellyfin-mcp` | `jaredtrent/jellyfin-mcp` (`v2026.1217.1`) | 独立 Jellyfin MCP（搜库、元数据修正、扫库与计划任务、播控、转码诊断；支持 `JELLYFIN_MCP_TOOLSETS` / `JELLYFIN_MCP_READ_ONLY` / `JELLYFIN_MCP_DISABLE_DESTRUCTIVE`） |

## 5. 客户端配置文件

- **Antigravity 项目级插件**：`.agents/plugins/xarr-mcp/plugin.json` 与 `.agents/plugins/xarr-mcp/mcp_config.json`
- **通用 MCP 配置（Claude Code / Cursor 等）**：`.mcp.json`
- **统一启动包装脚本**：`scripts/mcp/*.sh`（负责加载 Nix 运行时、读取 `.env`、映射各服务专用环境变量，且保证 `stdout` 零污染）

### 快速验证（JSON 与 MCP `initialize` 握手）

```bash
jq empty .mcp.json .agents/plugins/xarr-mcp/plugin.json .agents/plugins/xarr-mcp/mcp_config.json mcp/node/package.json
```

向任意 `scripts/mcp/<name>.sh` 发送 MCP stdio `initialize` 请求即可验证其是否正常响应 JSON-RPC 2.0。

## 6. Agent Skills：通过 MCP 匹配、导入与移除媒体

项目内提供三个互补的 Agent Skill，直接由 AI Agent 调用已加载的 MCP 工具完成匹配、手动导入、移除清理与刷新（不再依赖外部 OpenAI 兼容 LLM API）：

### `media-match`（Jellyfin / Plex 元数据匹配与库刷新）

由 `/home/klchen/my/plex` 的匹配与刷新流程迁移而来：

- **Skill 入口**：[`.agents/skills/media-match/SKILL.md`](.agents/skills/media-match/SKILL.md)
- **Jellyfin 简体中文匹配与刷新**（`jellyfin-mcp`）：[`.agents/skills/media-match/references/jellyfin-match.md`](.agents/skills/media-match/references/jellyfin-match.md)
- **Plex 音乐 Fix Match 与库刷新**（`yarr` MCP）：[`.agents/skills/media-match/references/plex-match.md`](.agents/skills/media-match/references/plex-match.md)

### `arr-match`（Sonarr / Radarr / Lidarr / Bazarr / Chaptarr 手动匹配与导入）

用于排查卡住的下载队列、修复版本/元数据不匹配并执行安全手动导入：

- **Skill 入口**：[`.agents/skills/arr-match/SKILL.md`](.agents/skills/arr-match/SKILL.md)
- **Sonarr**（剧集/动画手动导入与大队列过滤）：[`.agents/skills/arr-match/references/sonarr-match.md`](.agents/skills/arr-match/references/sonarr-match.md)
- **Radarr**（电影手动导入，`mcp-arr` 安全路径与 `knuckles-arr-mcp` 覆盖路径）：[`.agents/skills/arr-match/references/radarr-match.md`](.agents/skills/arr-match/references/radarr-match.md)
- **Lidarr**（音乐专辑/发行版切换与音轨手动导入）：[`.agents/skills/arr-match/references/lidarr-match.md`](.agents/skills/arr-match/references/lidarr-match.md)
- **Bazarr / Chaptarr / Prowlarr / Seerr**（字幕匹配、书籍导入、上游检索与求片核对）：[`.agents/skills/arr-match/references/other-arr-match.md`](.agents/skills/arr-match/references/other-arr-match.md)

### `media-remove`（队列、媒体库、字幕、请求与下载任务移除）

按批由用户选择移除项与删除策略（如 `removeFromClient`、`blocklist`、`deleteFiles`、`delete_files` 等）：

- **Skill 入口**：[`.agents/skills/media-remove/SKILL.md`](.agents/skills/media-remove/SKILL.md)
- **`*arr` 下载队列移除**（Sonarr / Radarr / Lidarr / Chaptarr）：[`.agents/skills/media-remove/references/arr-queue-remove.md`](.agents/skills/media-remove/references/arr-queue-remove.md)
- **`*arr` 媒体库条目、文件、Bazarr 字幕与 Seerr 请求移除**：[`.agents/skills/media-remove/references/arr-library-remove.md`](.agents/skills/media-remove/references/arr-library-remove.md)
- **Jellyfin / Plex 媒体服务器条目删除**：[`.agents/skills/media-remove/references/media-server-remove.md`](.agents/skills/media-remove/references/media-server-remove.md)
- **qBittorrent / SABnzbd 下载任务清理**（`yarr` MCP）：[`.agents/skills/media-remove/references/download-client-remove.md`](.agents/skills/media-remove/references/download-client-remove.md)

使用前提：在 `.env` 中填好各服务对应的 URL 与 API Key / Token，并重启相关 MCP server（`knuckles-arr-mcp`、`mcp-arr`、`yarr`、`jellyfin-mcp`）使其加载最新环境变量。

- **执行约束（防上下文污染）**：`media-match`、`arr-match` 与 `media-remove` 均强制为**每个待处理条目单独派发一个隔离的 MCP subagent**（每波建议并发 3–5 个），主对话仅负责发现紧凑 ID 列表、收集精简影响/提案卡片、向用户按批确认以及汇总 `✓` / `!` / `✗` 结果。
