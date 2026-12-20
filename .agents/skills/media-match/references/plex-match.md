# Plex Music Fix Match & Library Refresh (`yarr` MCP)

Replaces `/home/klchen/my/plex/src/plex/plex.py`, `matcher.py`, and `main.py` using `yarr` MCP `codemode` against the `plex` service.

## 0. Prerequisite check (Parent)

Inside `yarr` `codemode`, verify `"plex"` is configured:

```js
async () => ({ apiKeys: Object.keys(api) })
```

If `"plex"` is missing, stop and tell the user to set `PLEX_URL` and `PLEX_TOKEN` in `/home/klchen/xarr-auto-import/.env` and restart the `yarr` MCP server.

## 1. XML parsing helpers (reuse inside `yarr` codemode)

`api.plex.get(...)` returns raw Plex XML containing numeric character entities (e.g. `&#38899;&#20048;`), not JSON. Parse and filter inside `yarr` codemode so only compact JSON returns to context:

```js
const decodeXml = (s) => String(s || "")
  .replace(/&#x([0-9a-fA-F]+);/g, (_, h) => String.fromCodePoint(parseInt(h, 16)))
  .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(parseInt(d, 10)))
  .replace(/&quot;/g, '"')
  .replace(/&apos;/g, "'")
  .replace(/&lt;/g, "<")
  .replace(/&gt;/g, ">")
  .replace(/&amp;/g, "&");

const parseAttrs = (tag) => {
  const out = {};
  for (const m of tag.matchAll(/(\w+)="([^"]*)"/g)) {
    out[m[1]] = decodeXml(m[2]);
  }
  return out;
};
```

## 2. List libraries & refresh (Parent)

- **List libraries**:
  ```js
  async () => {
    // ...include decodeXml & parseAttrs...
    const xml = await api.plex.get("/library/sections");
    const libraries = [...xml.matchAll(/<Directory\b([^>]*?)>/g)].map((m) => {
      const a = parseAttrs(m[1]);
      return { key: a.key, title: a.title, type: a.type };
    });
    return { libraries };
  }
  ```
- **Refresh a library** (only after user confirms the target library key):
  ```js
  async () => await api.plex.get(`/library/sections/${key}/refresh`)
  ```

## 3. Music Fix Match workflow (`album` default, or `artist`)

### Step 1 — Paginated fetch & unmatched filter (Parent → compact ID slice)

Use `type=9` for albums (includes singles/EPs). Omit `type=9` for artists. Paginate inside `yarr` codemode and return a compact slice of candidate IDs (plus total unmatched count); then dispatch **1 isolated subagent per `ratingKey`** (3–5 concurrent per wave) for Steps 2–6:

```js
async () => {
  // ...include decodeXml & parseAttrs...
  const key = "3";           // target library key
  const matchOn = "album";   // "album" | "artist"
  const includeAll = false;  // set true to include already-matched items
  const batchStart = 0;      // offset into filtered list
  const batchSize = 20;
  const pageSize = 500;
  const typeParam = matchOn === "album" ? "type=9&" : "";

  const matched = [];
  let offset = 0;
  while (true) {
    const xml = await api.plex.get(
      `/library/sections/${key}/all?${typeParam}X-Plex-Container-Start=${offset}&X-Plex-Container-Size=${pageSize}`
    );
    const mc = xml.match(/<MediaContainer\b([^>]*?)>/);
    const mcAttrs = mc ? parseAttrs(mc[1]) : {};
    const totalSize = Number(mcAttrs.totalSize || 0);
    const nodes = [...xml.matchAll(/<Directory\b([^>]*?)>/g)].map((m) => {
      const a = parseAttrs(m[1]);
      return {
        ratingKey: a.ratingKey,
        title: a.title || "",
        type: a.type || "",
        guid: a.guid || "",
        parentTitle: a.parentTitle || "",
        year: a.year ? Number(a.year) : null,
      };
    });
    if (nodes.length === 0) break;
    for (const it of nodes) {
      const isUnmatched = !it.guid || it.guid.startsWith("local://");
      if (includeAll || isUnmatched) matched.push(it);
    }
    offset += nodes.length;
    if (totalSize > 0 ? offset >= totalSize : nodes.length < pageSize) break;
  }

  return {
    totalFiltered: matched.length,
    batchStart,
    items: matched.slice(batchStart, batchStart + batchSize),
  };
}
```

### Step 2 — Enrich track & file context (Per-item subagent)

Run for the single assigned `ratingKey` inside its subagent:

- **For albums** (especially unmatched or placeholder titles such as `[Unknown Album]`, `Unknown Album`, `Untitled`), fetch `/library/metadata/${rk}/children` inside `yarr` codemode to extract track titles, index, and `<Part file="..." key="..."/>`.
- **For artists** (during confirmation), fetch `/library/metadata/${rk}/children` (albums), then each album's `/library/metadata/${albumRk}/children` (tracks and file paths).

```js
const extractTracks = (xml) => {
  const tracks = [];
  for (const m of xml.matchAll(/<Track\b([\s\S]*?)<\/Track>/g)) {
    const head = m[1].match(/^([^>]*?)>/);
    const a = head ? parseAttrs(head[1]) : {};
    const partMatch = m[1].match(/<Part\b([^>]*?)>/);
    const p = partMatch ? parseAttrs(partMatch[1]) : {};
    tracks.push({
      index: a.index ? Number(a.index) : null,
      title: a.title || "",
      file: p.file || "",
      path: p.path || p.key || "",
    });
  }
  return tracks;
};
```

### Step 3 — Agent query planning (Per-item subagent)

For the single assigned item:
- Keep items that correspond to real released music works; skip personal recordings or unidentifiable AI covers.
- Produce a clean `title` (album title alone for albums — never `artist + album`; artist name for artists).
- Produce an optional `artist` for albums (omit `"Various Artists"`).
- Infer real album/artist names from track titles only when confident for placeholder/mojibake titles.

### Step 4 — Remote Fix Match search (Per-item subagent)

**Critical pitfall**: Plex album `/matches` XML nests `<SearchResult type="track" ...>` inside `<SearchResult type="album" ...>`. Strictly filter out `type === "track"` (keep only entries matching the target `type`, excluding empty/`local://` guids and `currentGuid`), deduplicate by `guid` keeping the highest `score`, and cap at 15 candidates. If searching with `artist` yields no candidates, retry without `artist`.

```js
async () => {
  // ...include decodeXml & parseAttrs...
  const fetchCandidates = async (rk, title, artist, currentGuid, expectedType, limit = 15) => {
    const runQuery = async (withArtist) => {
      let qs = `manual=1&title=${encodeURIComponent(title)}`;
      if (withArtist && artist && artist.toLowerCase() !== "various artists") {
        qs += `&artist=${encodeURIComponent(artist)}`;
      }
      const xml = await api.plex.get(`/library/metadata/${rk}/matches?${qs}`);
      const byGuid = new Map();
      for (const m of xml.matchAll(/<SearchResult\b([^>]*?)>/g)) {
        const a = parseAttrs(m[1]);
        const type = a.type || "";
        if (type === "track") continue;
        if (expectedType && type && type !== expectedType) continue;
        const guid = (a.guid || "").trim();
        if (!guid || guid.startsWith("local://") || guid === currentGuid) continue;
        const score = a.score !== undefined ? Number(a.score) : null;
        const prev = byGuid.get(guid);
        if (prev && (prev.score || 0) >= (score || 0)) continue;
        byGuid.set(guid, {
          title: (a.name || "").trim(),
          parentTitle: (a.parentName || "").trim(),
          year: a.year ? Number(a.year) : null,
          score,
          type,
          guid,
        });
      }
      return [...byGuid.values()].slice(0, limit);
    };

    let cands = await runQuery(true);
    if (cands.length === 0 && artist) {
      cands = await runQuery(false);
    }
    return cands.map((c, idx) => ({ num: idx + 1, ...c }));
  };
  // call fetchCandidates(rk, title, artist, currentGuid, matchOn)
}
```

### Step 5 — Confirm and pick (Parent approval)

Subagent returns only a compact summary (item `ratingKey`, `title`, `parentTitle`, current `guid`, key track/file evidence, and top 3–5 numbered candidates with `★` recommendation). Parent presents the compact summary to the user and waits for a candidate number, `★` acceptance, skip, or stop (unless the user explicitly approved auto-apply for the wave).

### Step 6 — Write-back and verify (Per-item subagent)

After approval, parent sends the chosen `guid` and `name` to that item's subagent via `send_message` (or launches a fresh single-item subagent if ended). Apply the match via `PUT` and immediately re-read `/library/metadata/${rk}` (if `guid` has not updated yet, re-read in up to 2 follow-up `yarr` calls, since `setTimeout` is unavailable in the `yarr` JS sandbox), returning a 1-line status to the parent:

```js
async () => {
  // ...include decodeXml & parseAttrs...
  const applyAndCheck = async (rk, expectedGuid, name) => {
    let qs = `guid=${encodeURIComponent(expectedGuid)}`;
    if (name) qs += `&name=${encodeURIComponent(name)}`;
    await api.plex.put(`/library/metadata/${rk}/match?${qs}`, {});

    const xml = await api.plex.get(`/library/metadata/${rk}`);
    const m = xml.match(/<(?:Directory|Album|Artist|Metadata)\b([^>]*?)>/);
    const a = m ? parseAttrs(m[1]) : {};
    const currentGuid = (a.guid || "").trim();
    const currentTitle = a.title || "";
    const verified =
      currentGuid === expectedGuid ||
      (Boolean(currentGuid) && !currentGuid.startsWith("local://"));
    return {
      status: verified ? "verified" : "unverified",
      ratingKey: rk,
      title: currentTitle,
      guid: currentGuid,
    };
  };
  // call applyAndCheck(rk, guid, name)
}
```

Classify and report exact counts for every applied item:
- **`✓` verified**: `guid === expectedGuid` or non-empty non-`local://` `guid`.
- **`!` unverified**: Write returned without error, but `guid` has not updated yet after up to 3 total reads.
- **`✗` failed**: `api.plex.put` threw an error.
