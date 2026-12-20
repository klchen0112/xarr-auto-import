# *arr Download Queue Removal (`knuckles-arr-mcp`)

Covers Sonarr, Radarr, Lidarr, and Chaptarr queue cleanup. Prefer `knuckles-arr-mcp`'s `radarr_delete_queue_id` over `mcp-arr`'s `radarr_delete_queue_item` (`mcp-arr` defaults `removeFromClient=true` and omits `skipRedownload` and `changeCategory`).

## 1. Discover candidate queue items (Parent → compact list)

Paginate with `pageSize=20` and `includeUnknown*Items=true`:
- Sonarr: `sonarr_get_queue` (never call `sonarr_get_queue_details` without `seriesId`/`episodeIds` on large queues)
- Radarr: `radarr_get_queue`
- Lidarr: `lidarr_get_queue` (`yarr` does not support `lidarr`)
- Chaptarr: `chaptarr_get_queue`

For huge Sonarr/Radarr queues, filter inside `yarr` `codemode` before returning compact rows (`id`, `title`, `state`, `downloadId`, `outputPath`, short `messages`). Common removal triggers: `Not an upgrade`, duplicate/stale downloads, failed/unrecoverable jobs, or `importBlocked` items the user chose not to match.

Dispatch **1 isolated subagent per queue item** (3–5 concurrent per wave) for Step 2.

## 2. Inspect single queue item impact (Per-item subagent)

Inside the item's subagent:
1. Check `downloadId`, `outputPath`, `statusMessages`, and whether the target media item already has an imported file (`sonarr_get_episodefile` / `radarr_get_moviefile` / `lidarr_get_trackfile`).
2. Flag if removing it would leave the series/movie/album without any file, or if it is recoverable via `arr-match`.
3. Return only a compact 1–3 line impact card (queue `id`, title, state/reason, existing-copy status, and `★` recommendation: remove vs match vs keep).

## 3. Per-batch user choice (Parent)

Present the numbered wave table and explicitly let the user choose for this batch:
- **Items**: all / numbered subset / skip / stop
- **Flags** (apply to batch or override per item):
  - `removeFromClient` (`true` / `false`): remove torrent/job from download client vs leave it in client
  - `blocklist` (`true` / `false`): blocklist this release to prevent re-grabbing
  - `skipRedownload` (`true` / `false`): skip automatic re-search after blocklisting
  - `changeCategory` (`true` / `false`): move download to manual/post-import category instead of deleting from client
- **Optional follow-up search**: trigger `EpisodeSearch` / `MoviesSearch` / `AlbumSearch` via `sonarr_post_command` / `radarr_post_command` / `lidarr_post_command` only if the user explicitly requests it.

## 4. Execute & verify (Per-item subagent)

After batch approval, message each selected item's subagent via `send_message` (or launch a fresh single-item subagent if ended):
1. Call `sonarr_delete_queue_id` / `radarr_delete_queue_id` / `lidarr_delete_queue_id` / `chaptarr_delete_queue_id` with the exact user-selected flags and `confirm=true`.
2. Re-query the queue to confirm that `id` is no longer present.
3. Return only a 1-line status: `✓` (removed & verified absent), `!` (still present/pending), or `✗` (error/refusal).
