# *arr Library Items, Files, Subtitles & Seerr Removal (`knuckles-arr-mcp`)

Covers permanent removal of library entries, media files, Bazarr subtitles, and Seerr requests/media.

## 1. Parent discovery → Per-item subagent inspection

- **Parent** lists only compact candidate IDs and titles.
- Dispatch **1 isolated subagent per item** (3–5 concurrent per wave) to inspect full details, on-disk file paths/counts/sizes, and external IDs (TVDB / TMDB / MusicBrainz), returning a compact 1–3 line impact card + `★` recommendation.

## 2. Per-batch user choice (Parent)

Present the numbered batch table and require explicit user choice of **which items** and **which exact flags** apply to this batch:

### Library entries (series / movie / artist / album / author / book)

- `deleteFiles` (`true` = **permanently delete files on disk** vs `false` = remove from `*arr` DB only and keep files)
- Exclusion flag (**note exact schema difference**):
  - `sonarr_delete_series_id`, `lidarr_delete_artist_id`, `lidarr_delete_album_id`, `chaptarr_delete_author_id`, `chaptarr_delete_book_id` → **`addImportListExclusion`** (`true` / `false`)
  - `radarr_delete_movie_id` → **`addImportExclusion`** (`true` / `false`, no `List`)

### Individual media files (immediate disk deletion)

Warn clearly that deleting a media file removes the file on disk immediately:
- Sonarr episode file: `sonarr_delete_episodefile_id`
- Radarr movie file: `radarr_delete_moviefile_id`
- Lidarr track file: `lidarr_delete_trackfile_id`
- Chaptarr book file: `chaptarr_delete_bookfile_id`

### Bazarr subtitles

- Movie subtitle: `bazarr_delete_movies_subtitles(radarrid, language, forced, hi, path, confirm=true)`
- Episode subtitle: `bazarr_delete_episodes_subtitles(seriesid, episodeid, language, forced, hi, path, confirm=true)`
- **Type note**: `forced` and `hi` must be exact lowercase strings `"true"` or `"false"` (not booleans).

### Seerr requests / media

- Request: `seerr_delete_request_id(request_id="<str>", confirm=true)`
- Media record: `seerr_delete_media_id(media_id="<str>", confirm=true)`
- **Type note**: `request_id` and `media_id` must be **strings**, not integers.

## 3. Execute & verify (Per-item subagent)

After batch approval, send the approved call and exact flags to each selected item's subagent (with `confirm=true`):
1. Execute the corresponding `*_delete_*` tool.
2. Re-read the resource to verify absence:
   - Library entries: `sonarr_get_series_id` / `radarr_get_movie_id` / `lidarr_get_artist_id` / `lidarr_get_album_id` / `chaptarr_get_author_id` / `chaptarr_get_book_id` (expect 404/not found)
   - Files: `sonarr_get_episodefile` / `radarr_get_moviefile` / `lidarr_get_trackfile`
   - Subtitles: `bazarr_get_movies` / `bazarr_get_episodes`
   - Seerr: `seerr_get_request`
3. Return only a 1-line status: `✓` (verified deleted), `!` (still present/pending), or `✗` (error/refusal).
