# Bazarr, Chaptarr, Prowlarr & Seerr Matching

Use `knuckles-arr-mcp` typed tools for these companion `*arr` apps.

**Per-item isolation**: Parent only lists wanted subtitles or stuck book queue items; each individual movie/episode subtitle match or book `downloadId` runs inside its own isolated subagent (3–5 concurrent per wave) returning a compact proposal before approval and a 1-line `✓` / `!` / `✗` status after verification.

## Bazarr (Manual Subtitle Matching)

1. List missing subtitles:
   - Movies: `bazarr_get_movies_wanted`
   - Episodes: `bazarr_get_episodes_wanted`
2. Search provider candidates:
   - Movie: `bazarr_get_provider_movies(radarrid=<movieId>)`
   - Episode: `bazarr_get_provider_episodes(episodeid=<episodeId>)` (only `episodeid` is required for search)
3. Present subtitle candidates (provider, language, release match/score, HI/forced flags), mark recommendation `★`, and wait for user approval.
4. Download selected subtitle:
   - Movie: `bazarr_post_provider_movies(radarrid=..., provider=..., subtitle=..., hi="False", forced="False", original_format="False")`
   - Episode: `bazarr_post_provider_episodes(seriesid=..., episodeid=..., provider=..., subtitle=..., hi="False", forced="False", original_format="False")`
   - **Type note**: `hi`, `forced`, and `original_format` must be the exact strings `"True"` or `"False"` (not booleans). `bazarr_post_provider_episodes` requires both `seriesid` and `episodeid`.
5. Optional sync on request: `bazarr_patch_subtitles_sync`.
6. Verify via `bazarr_get_movies` / `bazarr_get_episodes`.

## Chaptarr (Book Manual Import)

1. Discover stuck items: `chaptarr_get_queue(page=1, pageSize=20, includeUnknownAuthorItems=true)`.
2. Inspect files: `chaptarr_get_manualimport(downloadId=<downloadId>, filterExistingFiles=true)` (or `folder=<path>`).
3. Resolve missing authors/books via `chaptarr_get_author_lookup` / `chaptarr_get_book_lookup`.
4. Confirm target mapping and submit `chaptarr_post_command(data={"name": "ManualImport", "files": [...], "importMode": "auto"})` (never `chaptarr_post_manualimport`).
5. Poll `chaptarr_get_command_id(id=<command_id>)` until terminal and report `✓` / `!` / `✗`.

## Prowlarr & Seerr (Upstream Search & Request Triage)

- **Prowlarr**: Use `prowlarr_search` to manually find better-matched replacement releases when a stuck download should be replaced (requires user approval before grabbing or removing the old queue item).
- **Seerr**: Use `seerr_get_request` and `seerr_get_search` to inspect open requests and reconcile missing items against Sonarr/Radarr.
