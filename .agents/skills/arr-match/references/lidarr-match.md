# Lidarr Music Matching & Release Fixes

Primary tools: `knuckles-arr-mcp` (`lidarr_*`). Note: `yarr` does not support `lidarr`.

## 1. Discover stuck queue items (Parent → compact list)

Call `lidarr_get_queue(page=1, pageSize=20, includeArtist=true, includeAlbum=true, includeUnknownArtistItems=true)`. Dispatch **1 isolated subagent per `downloadId`/album** (3–5 concurrent per wave) for Steps 2–4.

Inspect:
- `artistId`, `albumId`, `downloadId`, `outputPath`
- `trackedDownloadState` (`importFailed`, `importBlocked`, `importPending`)
- `statusMessages` — Lidarr commonly fails with `< 80%` match scores, e.g.:
  `"Album match is not close enough: 44.6 % vs 80 % [artist, album, country, tracks]"`
  or `"Has unmatched tracks"`.

## 2. Inspect album releases, tracks, and files (Per-item subagent)

1. Call `lidarr_get_album_id(id=<albumId>)` (integer `id`) to list `releases[]` (`id`, `title`, `trackCount`, `format`, `country`, `monitored`).
2. Call `lidarr_get_track(albumId=<albumId>)` or `lidarr_get_track(albumReleaseId=<releaseId>)` to inspect expected tracks and track numbers.
3. Optionally inspect candidate files with `lidarr_get_manualimport(downloadId=<downloadId>, filterExistingFiles=true)` (or `folder=<outputPath>`) or `lidarr_get_filesystem(path=<outputPath>, includeFiles=true)`.

**Critical pitfall**: `lidarr_get_manualimport` (and `lidarr_get_filesystem` on slow mounts or special Unicode paths like `24⁄48`) can time out (>20–30s) because Lidarr runs synchronous audio-tag and MusicBrainz matching. Scope strictly to one `downloadId` or `folder`. If it times out, do not stall — use the filenames listed in queue `statusMessages`, `outputPath`, `lidarr_get_album_id`, and `lidarr_get_track(albumReleaseId=...)` to build the track mapping.

If the artist or album is missing from Lidarr:
- Resolve via `lidarr_get_artist_lookup(term=...)` / `lidarr_get_album_lookup(term=...)` (identify by **MusicBrainz foreign ID**).
- Confirm `rootFolderPath` (`lidarr_get_rootfolder`), `qualityProfileId` (`lidarr_get_qualityprofile`), and `metadataProfileId` (`lidarr_get_metadataprofile`) before calling `lidarr_post_artist` or `lidarr_post_album`.

## 3. Fix release mismatch or submit `ManualImport` (Parent approval → per-item subagent write)

Subagent returns a compact proposal (downloaded filenames, `outputPath`, available `releases[]` with format/country/track count/monitored status, track-to-file mapping, and recommended option `★`). Parent presents it and waits for explicit user approval before messaging the subagent via `send_message` (or launching a fresh single-item subagent) to write.

### Option A — Switch monitored release (preferred for edition mismatches)

Use when another release edition already exists on the album (e.g., `7" Vinyl` with 2 tracks vs `CD` with 3 tracks) and matches the downloaded release:

1. Toggle `monitored` on the full album object's `releases[]` array so the matching release is `true` (and mismatched ones `false`).
2. Save via `lidarr_put_album_id(id="<albumId>", data=<updated_album>)`.
   - **Type note**: `lidarr_get_album_id` takes integer `id`, whereas `lidarr_put_album_id` requires **string** `id`.
3. Trigger import scan via `lidarr_post_command`:
   ```json
   {
     "name": "DownloadedAlbumsScan",
     "path": "/media/torrents/Music/...",
     "downloadClientId": "<downloadId>"
   }
   ```
   (Or follow up with Option B if Lidarr still requires explicit track pinning.)

### Option B — Direct `ManualImport` with pinned release

Submit via `lidarr_post_command` with `disableReleaseSwitching: true`:

```json
{
  "name": "ManualImport",
  "importMode": "auto",
  "files": [
    {
      "path": "/media/torrents/Music/.../01.flac",
      "artistId": 1028,
      "albumId": 41505,
      "albumReleaseId": 94201,
      "trackIds": [12345],
      "quality": { ... },
      "releaseGroup": "...",
      "downloadId": "...",
      "disableReleaseSwitching": true
    }
  ]
}
```

## 4. Verify (Per-item subagent)

1. Poll `lidarr_get_command_id(id=<command_id>)` until `completed` or `failed`.
2. Confirm imported tracks via `lidarr_get_trackfile(albumId=<albumId>)` and re-check the queue item.
3. Return only a 1-line status classified as `✓` (verified track files imported), `!` (pending or still unmatched), or `✗` (command failed).
4. Optional on request: inspect tag/rename suggestions with `lidarr_get_retag` and `lidarr_get_rename`.
