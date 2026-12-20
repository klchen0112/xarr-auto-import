# Media Server Item Deletion (Jellyfin & Plex)

## Jellyfin (`jellyfin-mcp`)

**Irreversible warning**: `jellyfin_library_manage(action="delete_item", item_id=...)` deletes **both** the indexed Jellyfin entry AND its files on disk (and is refused if `--disable-destructive` is enabled).

1. **Discover (Parent)**: List candidate items via `jellyfin_libraries` + `jellyfin_browse` or `jellyfin_search` (compact ID + title/type only). Dispatch **1 isolated subagent per item** (3–5 concurrent per wave).
2. **Inspect (Per-item subagent)**: Call `jellyfin_get_item(item_id=...)` and return a compact impact card (`name`, `type`, `file_path`, `media_sources` size, `provider_ids`, `★` recommendation).
3. **Per-batch user choice (Parent)**: Present the numbered batch table with the explicit warning that Jellyfin deletion removes files on disk; let the user choose which items to delete (all / subset / skip / stop).
4. **Two-step confirmation gate (Per-item subagent)**:
   - Call `jellyfin_library_manage(action="delete_item", item_id=<id>)` **without `confirm`** first to retrieve the `CONFIRMATION REQUIRED` preview.
   - Surface the preview to the Parent for final user approval, then invoke again with `confirm=true` only after approval arrives via `send_message`.
5. **Verify (Per-item subagent)**: Re-check via `jellyfin_get_item` or `jellyfin_search` to confirm absence and return a 1-line `✓` / `!` / `✗` status.

## Plex (`yarr` MCP)

1. **Prerequisite (Parent)**: Verify `"plex"` is in `Object.keys(api)` inside `yarr` `codemode`. If missing, tell the user to set `PLEX_URL` and `PLEX_TOKEN` in `/home/klchen/xarr-auto-import/.env` and restart `yarr`.
2. **Inspect (Per-item subagent)**: Read `/library/metadata/${rk}` (and children/file paths if needed) using `decodeXml` / `parseAttrs` (see `media-match/references/plex-match.md`) to return exact title, `ratingKey`, and on-disk `<Part file="..."/>` paths.
3. **Per-batch user choice (Parent)**: Warn that `api.plex.delete("/library/metadata/${rk}")` removes the item and **deletes files on disk if "Allow media deletion" is enabled in Plex**. Let the user pick which items to remove.
4. **Execute & verify (Per-item subagent)**:
   - Call `api.plex.delete("/library/metadata/${rk}")`. Because `yarr` `api_delete` requires MCP elicitation, clients without elicitation fail closed — report any refusal verbatim without retrying.
   - Re-read `/library/metadata/${rk}` to confirm 404/empty and return a 1-line `✓` / `!` / `✗` status.
