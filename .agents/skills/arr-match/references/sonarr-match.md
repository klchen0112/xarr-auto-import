# Sonarr Series & Episode Matching (TV / Anime)

Primary tools: `knuckles-arr-mcp` (`sonarr_*`). Optional bulk queue filtering: `yarr` (`codemode`, `api.sonarr`).

## 1. Discover stuck queue items (Parent → compact list)

Call `sonarr_get_queue(page=1, pageSize=20, includeSeries=true, includeEpisode=true, includeUnknownSeriesItems=true, status=["warning", "completed"])`. Return only compact rows (`id`, `title`, `state`, `downloadId`, `seriesId`, `outputPath`), then dispatch **1 isolated subagent per `downloadId`/folder** (3–5 concurrent per wave) for Steps 2–5.

**Critical pitfall**: Do not call `sonarr_get_queue_details` without `seriesId` or `episodeIds` on large queues — it is unpaginated and returns multi-MB responses that time out.

For queues with thousands of items, filter inside `yarr` `codemode` so only compact JSON returns to context:

```js
async () => {
  const wanted = new Set(["importBlocked", "importPending", "importFailed"]);
  const pageSize = 200;
  const maxPages = 10; // adjust or pass pageStart for later slices
  const hits = [];
  let totalRecords = 0;

  for (let page = 1; page <= maxPages; page++) {
    const res = await api.sonarr.get(
      `/api/v3/queue?page=${page}&pageSize=${pageSize}&includeSeries=true&includeEpisode=true&includeUnknownSeriesItems=true`
    );
    const data = typeof res === "string" ? JSON.parse(res) : res;
    totalRecords = data.totalRecords || 0;
    const rows = data.records || [];
    if (rows.length === 0) break;

    for (const r of rows) {
      if (!wanted.has(r.trackedDownloadState)) continue;
      hits.push({
        id: r.id,
        title: r.title,
        state: r.trackedDownloadState,
        downloadId: r.downloadId,
        seriesId: r.seriesId || null,
        outputPath: r.outputPath || null,
        messages: (r.statusMessages || []).flatMap((m) => m.messages || []).slice(0, 3),
      });
    }
    if (page * pageSize >= totalRecords || hits.length >= 20) break;
  }

  return { totalRecords, returned: hits.length, items: hits.slice(0, 20) };
}
```

## 2. Inspect candidate files (Per-item subagent)

Call `sonarr_get_manualimport(downloadId=<downloadId>, filterExistingFiles=true)` (or `folder=<path>` for an unlinked folder on disk).

**Critical pitfalls**:
- **Omit `seriesId` when passing `downloadId`**: Passing both `seriesId` and `downloadId` causes Sonarr to scan the series' library folder instead of the download directory.
- **Unknown-series single-file downloads**: If `sonarr_get_manualimport(downloadId=...)` returns `[]` for an unknown-series single file, inspect its parent directory with `sonarr_get_filesystem(path=<parent_dir>, includeFiles=true)` and confirm the exact file path against the queue item's `outputPath`.

## 3. Resolve series and episodes (Per-item subagent)

1. Match against the existing library using `sonarr_get_series` and `sonarr_get_parse(title=<release_or_filename>)`.
2. If the series is missing from Sonarr, search via `sonarr_lookup_series(term=<title>)` and identify by **TVDB ID**. Before calling `sonarr_add_series`, confirm `rootFolderPath` (`sonarr_get_rootfolder`) and `qualityProfileId` (`sonarr_get_qualityprofile`) with the user.
3. Fetch target episodes via `sonarr_get_episode(seriesId=<id>, seasonNumber=<season>)`.
   - For anime/fansub releases (e.g. `[字幕组] ... S2E9` or absolute episode numbers), verify `seriesType` and `absoluteEpisodeNumber`.

## 4. Confirm and submit `ManualImport` (Parent approval → per-item subagent write)

Subagent returns a compact proposal (source path, size, parsed quality, languages, release group, target `seriesId`/`episodeIds` with TVDB ID, `rejections` flagging quality downgrades or multi-episode file overlaps explicitly, and `★` recommendation). Parent presents it for user approval, then sends the approved action via `send_message` to that item's subagent (or launches a fresh single-item subagent) to submit via `sonarr_post_command`:

```json
{
  "name": "ManualImport",
  "importMode": "auto",
  "files": [
    {
      "path": "/media/torrents/tv/...",
      "seriesId": 123,
      "episodeIds": [456],
      "quality": { "quality": { "id": 9, "name": "HDTV-1080p" }, "revision": { "version": 1, "real": 0, "isRepack": false } },
      "languages": [{ "id": 10, "name": "Chinese" }],
      "releaseGroup": "...",
      "downloadId": "..."
    }
  ]
}
```

Use `importMode: "copy"` when preserving seeding files is required, `"move"` to remove source, or `"auto"` to follow Sonarr's download-client rule.

## 5. Verify (Per-item subagent)

Inside the item's subagent:

1. Poll `sonarr_get_command_id(id=<command_id>)` until `status` is `completed` or `failed`.
2. Confirm imported files via `sonarr_get_episodefile(seriesId=<id>)` and re-check the queue item.
3. Return only a 1-line status classified as `✓` (verified on disk / queue cleared), `!` (still queued or unverified), or `✗` (command failed).
4. Optional on request: preview renames with `sonarr_get_rename` and apply via `sonarr_post_command(data={"name": "RenameFiles", "seriesId": <id>, "files": [...]})`.

If a queue item should instead be discarded and re-grabbed, ask approval before calling `sonarr_delete_queue_id` (`removeFromClient`, `blocklist`).
