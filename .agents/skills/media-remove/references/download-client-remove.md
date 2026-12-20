# Download Client Task Removal (`yarr` MCP)

Covers **qBittorrent** and **SABnzbd** task cleanup via `yarr`.

## 1. Prerequisite & discovery (Parent)

1. Confirm `qbittorrent` or `sabnzbd` is configured in `yarr` `codemode`. If absent, stop and tell the user to set `QBITTORRENT_URL` / `QBITTORRENT_USER` / `QBITTORRENT_PASS` or `SABNZBD_URL` / `SABNZBD_API_KEY` in `/home/klchen/xarr-auto-import/.env` and restart `yarr`.
2. List active/stalled jobs:
   ```js
   async () => await callTool("download_queue", { service: "qbittorrent" }) // or "sabnzbd"
   ```
3. Dispatch **1 isolated subagent per job** (`hash` or `id`, 3–5 concurrent per wave) for Step 2.

## 2. Check `*arr` references (Per-item subagent)

Before proposing removal of a torrent or NZB job:
- Check whether its `hash` / `id` (or title) is still referenced in active Sonarr, Radarr, or Lidarr queues so seeding or pending-import downloads are not orphaned accidentally.
- Return a compact 1–2 line impact card (job ID/hash, name, size, state, `*arr` reference warning, `★` recommendation).

## 3. Per-batch user choice (Parent)

Present the numbered batch table and explicitly let the user choose:
- **Items**: all / numbered subset / skip / stop
- **`delete_files`**: `true` (**deletes downloaded data on disk**) vs `false` (removes task only, preserves data)

## 4. Execute & verify (Per-item subagent)

After batch approval, run inside each selected item's subagent:
1. Call `callTool("download_remove", { service, hash: "<hash>", delete_files: <true|false> })` (use `id` instead of `hash` for `sabnzbd`).
   - Note: `download_remove` is destructive and elicitation-gated in `yarr`; if the client fails closed, report the refusal verbatim without retrying.
2. Re-query `download_queue` for that service to confirm the job is gone.
3. Return only a 1-line `✓` / `!` / `✗` status.
