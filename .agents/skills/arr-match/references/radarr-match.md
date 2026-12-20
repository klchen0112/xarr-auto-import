# Radarr Movie Matching & Manual Import

Tools: `mcp-arr` (preferred safety-checked path when movie mapping is already right) and `knuckles-arr-mcp` (`radarr_*`, for unmatched or movie-override imports).

## 1. Discover stuck queue items (Parent → compact list)

Call `radarr_get_queue(page=1, pageSize=20, includeMovie=true, includeUnknownMovieItems=true)` (on `knuckles-arr-mcp`). Dispatch **1 isolated subagent per `downloadId`/folder** (3–5 concurrent per wave) for Steps 2–3.

Common states in `trackedDownloadState` / `statusMessages`:
- **`importBlocked`** (e.g. `"Found matching movie via grab history, but release was matched to movie by ID. Manual Import required."`): proceed to Step 2.
- **`importPending`** with `"Found archive file, might need to be extracted"`: report that the archive must be extracted first rather than forcing import.
- **Unknown movie (`movieId: null`)**: use Path B in Step 2.

## 2. Choose the import path (Per-item subagent; Parent approves before write)

### Path A — Movie already mapped correctly (prefer `mcp-arr`)

Use when the candidate's parsed `movie.id` matches the intended film and any rejections are preference-level (not substantive quality/language/edition mismatches):

1. Inspect candidates:
   `radarr_get_manual_import_candidates(downloadId=<downloadId>)` (or `folder=<path>`).
2. Present exact `path`, `size`, parsed `movie` (title, year, TMDB ID), `quality`, `languages`, and `rejections`. Mark recommendation `★` and wait for user approval.
3. Submit via `radarr_manual_import` (requires `confirmed=true` and exact `acknowledgedRejections` matching the current preference rejection strings):
   ```json
   {
     "downloadId": "...",
     "importMode": "auto",
     "confirmed": true,
     "files": [
       {
         "path": "/media/torrents/Movies/...",
         "movieId": 621,
         "expectedSizeBytes": 6813484908,
         "acknowledgedRejections": []
       }
     ]
   }
   ```
   Use `importMode`: `"auto"`, `"copy"` (preserve source), or `"move"`.
4. Verify by polling `radarr_get_command(commandId=<id>)` and confirming imported files via `radarr_get_movie_files(movieId=<id>)`.

### Path B — Unmatched or movie ID override (use `knuckles-arr-mcp`)

Use when `movie` is null/wrong or when `mcp-arr` refuses substantive rejections that the user explicitly wants to override:

1. Inspect files: `radarr_get_manualimport(downloadId=<downloadId>, filterExistingFiles=true)` (or `folder=<path>`).
2. Resolve the target movie using `radarr_get_movie`, `radarr_get_parse(title=<release_or_filename>)`, or `radarr_lookup_movie(term=<title>)` (identify by **TMDB ID**).
   - If the movie is missing from Radarr, confirm `rootFolderPath` (`radarr_get_rootfolder`) and `qualityProfileId` (`radarr_get_qualityprofile`) before calling `radarr_add_movie`.
3. Present exact `path`, `size`, current vs target movie (`movieId`, TMDB ID), `quality`, `languages`, and `rejections`. Wait for explicit approval.
4. Submit via `radarr_post_command`:
   ```json
   {
     "name": "ManualImport",
     "importMode": "auto",
     "files": [
       {
         "path": "/media/torrents/Movies/...",
         "folderName": "...",
         "movieId": 621,
         "quality": { ... },
         "languages": [ ... ],
         "releaseGroup": "...",
         "indexerFlags": 0,
         "downloadId": "..."
       }
     ]
   }
   ```
5. Verify by polling `radarr_get_command_id(id=<command_id>)` until terminal, then confirming via `radarr_get_moviefile(movieId=<id>)` and queue status.

## 3. Classification & cleanup (Per-item subagent → Parent tally)

Subagent returns a 1-line status classified as `✓` (command completed and movie file verified), `!` (pending archive extraction / still queued / unverified), or `✗` (command failed). Ask approval before calling `radarr_delete_queue_id` (`removeFromClient`, `blocklist`) to discard and re-grab a release.
