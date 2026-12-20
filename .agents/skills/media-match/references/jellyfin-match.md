# Jellyfin Simplified Chinese Matching (`jellyfin-mcp`)

Replaces `/home/klchen/my/plex/src/plex/jellyfin.py` using native `jellyfin-mcp` tools.

## 1. List and select library (Parent)

Call `jellyfin_libraries()` to get `item_id`, `name`, `collection_type`, and `paths`.

Note: For localized metadata on refresh, confirm that the target library's preferred metadata download language is set to Chinese (`zh-CN`) and country/region to China (`CN`) in Jellyfin settings.

## 2. Discover candidate items (Parent → compact IDs)

Supported item types: `Movie`, `Series`, `MusicAlbum`, `MusicArtist` (default to types matching the library's `collection_type`; for `mixed`, inspect applicable types).

- **Movies, Series, MusicAlbums**: Paginate `jellyfin_browse(parent_id=<library>, type=<type>, limit=200, start_index=...)`.
  - Flag items whose `name` fails the Simplified Chinese check: must contain at least one Han character (`[\u3400-\u9fff\U00020000-\U000323af]`) and contain **no** Japanese kana (`[\u3040-\u30fa\uff66-\uff9f]`).
  - For video libraries (`Movie`, `Series`) in unmatched-only mode, also run `jellyfin_browse(parent_id=<library>, type=<type>, has_tmdb_id=false, limit=200, start_index=...)` to catch Chinese-titled items missing provider IDs.
- **MusicArtists**: `jellyfin_browse` does not support `type="MusicArtist"`. Use `jellyfin_music(action="artists", parent_id=<library>, limit=200, start_index=...)` / `action="album_artists"`, or `jellyfin_search(type="MusicArtist", parent_id=<library>, limit=200, start_index=...)`.
- **Dispatch 1 subagent per suspect item**: Pass only `{item_id, name, type, parent_id}` to each isolated subagent (3–5 concurrent per wave). Never loop `jellyfin_get_item` in the parent context or across already-matched Chinese items.

## 3. Inspect item details & search remote providers (Per-item subagent)

Inside the item's dedicated subagent:

1. Call `jellyfin_get_item(item_id=...)` to inspect `original_title`, `file_path`, `provider_ids`, `premiere_date`/year, and album artist info.
2. **Unmatched-only filter** (default): If the item already has non-empty `provider_ids` AND a Simplified Chinese `name`, return `skip: already matched` immediately (unless the user explicitly requested all-items mode).
3. Infer the true work from `file_path` (filename), `original_title`, artist, and year. For `MusicAlbum`, use the album title alone (not `artist + album`).
4. Call `jellyfin_metadata(action="search", item_id=<id>, search_type=<type>, search_query=<query>, search_language="zh-CN", search_year=<year_if_known>)`.
5. If no suitable candidates return, retry in order: inferred Simplified Chinese/clean title → `original_title` → current `name`.
6. Filter to candidates that have at least one non-empty `provider_ids` value AND pass the Simplified Chinese title check (cap at 15). Return only a compact summary (source evidence + top 3–5 numbered candidates with `★` recommendation and IDs) to the parent.

**Caveat**: Han-only Japanese titles pass the regex check. Verify using year, overview, original title, artist, and filename that the candidate is genuinely the Simplified Chinese title of the exact same work.

## 4. Confirm and apply (Parent approval → per-item subagent write)

1. Parent presents each item's compact summary (`name`, `type`, `year`, `file_path`, current `provider_ids`) and numbered candidates (`name · year · search_provider_name · provider_ids`), marking the recommended pick with `★`.
2. User picks a candidate number, accepts `★`, skips, or stops (unless the user explicitly approved auto-selection for the wave).
3. Send the chosen candidate back to that item's subagent via `send_message` (or launch a fresh single-item subagent if ended). Respect `jellyfin-mcp`'s write-safety gate:
   - Subagent calls `jellyfin_metadata(action="apply", item_id=<id>, search_type=<type>, provider_name=<search_provider_name>, provider_ids=<provider_ids>, replace_all_images=false)` **without `confirm`** first to obtain the `CONFIRMATION REQUIRED` preview.
   - Always pass `replace_all_images=false` (the tool defaults it to `true`) unless the user explicitly wants images replaced.
   - Subagent returns the server preview to the parent for user approval, then invokes again with `confirm=true` only after approval arrives via `send_message`.

## 5. Verify every write-back (Per-item subagent)

Inside the same subagent, call `jellyfin_get_item(item_id=<id>)` for the applied item and return only a 1-line status to the parent:

- **`✓` verified**: At least one applied `provider_ids` entry matches the saved item AND the saved `name` passes the Simplified Chinese check.
- **`!` unverified**: Applied without error, but provider ID or Chinese title could not be confirmed. Report the current title and suggest checking Jellyfin's library metadata language/country settings.
- **`✗` failed**: Apply request failed or timed out without verification.

Parent aggregates and reports exact counts (`✓`, `!`, `✗`) at the end of each wave and the overall run.

## Library scan / refresh

With explicit user agreement before calling write tools:

- Scan a library: `jellyfin_library_manage(action="scan", item_id=<library_id_or_name>)`
- Refresh an item (filling missing metadata without replacing existing fields/images): `jellyfin_library_manage(action="refresh_item", item_id=<id>, metadata_refresh_mode="FullRefresh", image_refresh_mode="FullRefresh", replace_all_metadata=false, replace_all_images=false)`
