---
name: xr-documentation-caching
description: This skill provides the reusable mechanics for caching official AVEVA XR Documentation when an XR agent needs to inspect, build, update, verify, or reuse the shared documentation cache.
maintainer: niccolo.mangiarotti@aveva.com
metadata:
  personas: "developer, documentation-content"
  topics: "XR, documentation"
---

# XR Documentation Caching

This skill owns the reusable mechanics for caching official AVEVA XR Documentation. It does not decide whether an agent must cache documentation, when to prompt a user, or how frequently to check for updates.

## Rule Precedence

When rules conflict, apply this priority order:

1. The shared-cache contract in this skill: one cache root resolved and passed explicitly by the caller via `-CacheRoot`, exclusive writer lock, `cache/`-only incompatibility cleanup, and `lifecycle/` summaries.
2. The consuming agent's current policy for user consent, prompting, freshness intervals, mandatory versus optional caching, online fallback, reporting, and agent-specific runtime artifacts.
3. The detailed fallback and compatibility rules below.

## Shared Cache Location

Resolve this location relative to the current user's home directory, not relative to this `SKILL.md` or to the installed plugin bundle. Marketplace plugin installations can be read-only or replaced during updates, so the shared cache must live in a user-writable per-user location. The shared cache root is:

```text
<user-home>/.aveva-xr/xr-documentation-cache/
```

Use the current user's home directory exactly once per request, append `.aveva-xr/xr-documentation-cache`, and pass that resolved path explicitly. Do not derive this location from this skill's own file path, from an installed `.agent.md` path, or from the plugin bundle layout. If uncertain, verify the result by listing that directory.

Pass this resolved path explicitly as `-CacheRoot` on every invocation of the scripts below. Neither script derives a default from its own file location; each requires an explicit `-CacheRoot` and fails fast if it is omitted.

Required layout:

```text
xr-documentation-cache/
  .cache-update.lock
  cache/
    manifest.json
    pages/*.md
  lifecycle/
```

- Every consuming agent resolves and passes this location itself; no script silently derives it.
- The cache root is shared; agent runtime files must remain in agent-specific runtime folders.
- On an incompatible cache, remove only `cache/`, never the shared cache root, lock, or `lifecycle/` directory.

## Scripts

- [Bootstrap-XrDocumentationCache.ps1](scripts/Bootstrap-XrDocumentationCache.ps1): discovers XR pages from the official sitemap, builds or incrementally updates the Markdown cache, and performs live completeness verification with `-VerifyOnly`.
- [Get-XrDocumentationCacheState.ps1](scripts/Get-XrDocumentationCacheState.ps1): classifies the local cache without contacting the sitemap or writing any artifacts. It dot-sources `Bootstrap-XrDocumentationCache.ps1` to reuse its manifest and compatibility logic rather than duplicating it.

## Local Cache State Inspection Procedure

Apply this procedure locally without contacting the sitemap or downloading content. It is the canonical state inspection behavior for all consuming agents.

1. Resolve the production shared cache root using the Shared Cache Location formula above (the `xr-documentation-cache` subdirectory under `<user-home>/.aveva-xr`). Compute this path once per request and pass it explicitly on every invocation below.
2. Run the shared script synchronously:

   ```powershell
   pwsh -NoProfile -ExecutionPolicy Bypass -File "<skill-root>/scripts/Get-XrDocumentationCacheState.ps1" -CacheRoot "<resolved shared cache root>"
   ```

3. Consume the script's terminal `STATUS`, `IS_USABLE`, `SHARED_ROOT`, `CACHE_DIRECTORY`, `MANIFEST`, `GENERATED_UTC`, `DISCOVERY_MODE`, `CACHE_TOTAL`, `CACHE_FAILED`, and `MISSING_ARTIFACTS` outputs.

The script's `STATUS` is one of:

- `missing`: manifest or page directory is absent.
- `invalid`: manifest is malformed, incompatible, or lacks required fields.
- `partial`: failed pages or missing Markdown artifacts exist.
- `healthy`: at least one valid page is present and all listed page artifacts are healthy.
- `locked`: another process holds the cache update lock.

The shared script performs the deterministic classification in code. For a compatible manifest it requires a well-formed ISO-8601 UTC `generatedUtc`, `format=markdown`, source sitemap `https://docs.aveva.com/sitemap.xml`, scope `bundle/xr/page-html`, counters, unique XR documentation page URLs, and at least one page. Read `manifest.json` in its entirety before classifying the cache: for the full XR Documentation corpus this file can span many thousands of lines, and a partial or truncated read undercounts entries and misreports most or all cached pages as missing, regardless of whether the read agent frames the mismatch as missing files or missing manifest entries. Cross-check the number of parsed `pages` entries against `counters.cacheTotal`; do not compare it with the total file count in `pagesDirectory`, because incremental updates can leave unreferenced files and failed entries can have no `markdownPath`. Resolve each page's `markdownPath` by joining it with `cacheDirectory` (a bare relative value such as `pages/<file>.md` resolves to `cacheDirectory/pages/<file>.md`); treat a page as a missing artifact only when that resolved file does not exist. Count failed page statuses and missing Markdown artifacts this way. `healthy` requires zero failures and zero missing artifacts; otherwise return `partial`. On parsing or compatibility failure return `invalid`.

This procedure does not establish freshness against the live site. Agents choose if and when to request `-VerifyOnly` or an update.

## Bootstrap Operations

Default invocation builds or incrementally updates the shared cache:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File "<skill-root>/scripts/Bootstrap-XrDocumentationCache.ps1" -CacheRoot "<resolved shared cache root>" -WriteSummary
```

`-VerifyOnly` performs live sitemap discovery without downloading pages. It prints `VERIFY_LIVE_COUNT`, `VERIFY_CACHED_OK`, `VERIFY_CACHED_FAILED`, `VERIFY_MISSING`, and `VERIFY_COMPLETE`.

Interpret exit codes and `STATUS` output as follows:

| Status | Exit code | Meaning |
|---|---:|---|
| `success` | 0 | Live-sitemap build/update completed with no failed pages. |
| `success_degraded` | 0 | Cache processing completed using cached manifest URLs; do not treat the cache as freshly verified. |
| `partial` | 3 | A manifest was written but pages still failed after reconciliation. |
| `complete` | 0 | `-VerifyOnly` confirmed the cache has no failed or missing artifacts relative to the live sitemap. |
| `incomplete` | 4 | `-VerifyOnly` found failed or missing artifacts relative to the live sitemap. |
| `degraded` | 5 | `-VerifyOnly` could not reach the live sitemap. |
| `locked` | 6 | Another process holds the shared update lock after the bounded wait. |
| `hard_failure` | 1 | No usable cache outcome was produced. |

Build/update and `-VerifyOnly` both acquire the shared cache update lock before reading or modifying page artifacts and `manifest.json`. If another process still holds that lock after the bounded wait, the script returns `locked`.

### Cache Build/Update Execution Contract

Whenever a caller's policy has decided that a cache build or incremental update is required, use the bootstrap script first. It is deterministic and token-free.

- Run the bootstrap script synchronously and wait for its terminal `STATUS` and exit code in the same turn.
- While the script runs, relay its `Sitemap discovery: parsed X/Y parts, Z XR pages found so far` heartbeats and `Progress i/total (updated=.., reused=.., failed=..)` messages exactly as produced. Suppress per-page output and unrelated task progress.
- Until a terminal outcome is available, do not inspect or use cache artifacts, load task documentation, scan bundles or project files, generate task output, or begin the requested work.
- After each completed bootstrap attempt, re-apply the Local Cache State Inspection Procedure before the consuming agent applies its cache policy.
- `success`: live-sitemap build/update completed; return its counters and re-checked local state.
- `success_degraded`: processing completed using cached manifest URLs; retain the previous `generatedUtc`, return its counters and re-checked local state, and do not treat the cache as freshly verified.
- `partial`: re-run the bootstrap script exactly once to allow its reconciliation pass to recover the remainder. Return the final counters and re-checked local state.
- `degraded`: `-VerifyOnly` could not reach the live sitemap; return the degraded outcome without using it to satisfy a completeness check.
- `hard_failure`, interpreter failure, missing terminal `STATUS`, or a non-success outcome after the allowed retry: return the failure outcome to the consuming agent.
- `locked`: return the lock outcome after the bounded wait. The consuming agent decides whether to wait, block, or use its online fallback.

Do not treat a sitemap phase as stalled while its current request remains within the configured request timeout and retry budget. Under default limits, one slow sitemap part can legitimately take about 600 seconds before all retries fail.

### Verify-Only Execution Discipline

Apply the same execution discipline to a `-VerifyOnly` completeness check.

- Run it synchronously and wait for its terminal `VERIFY_COMPLETE` output and exit code in the same turn.
- It acquires the same bounded shared cache update lock used by build/update before reading cache artifacts; if that wait expires, treat the outcome as `locked`.
- Relay its `Sitemap discovery: parsed X/Y parts, Z XR pages found so far` heartbeats exactly as produced. Suppress unrelated task progress.
- Until a terminal outcome is available, do not inspect or use cache artifacts, load task documentation, scan bundles or project files, generate task output, or begin the requested work.
- After the terminal outcome, apply the Local Cache State Inspection Procedure and the caller's freshness policy using the reported `VERIFY_LIVE_COUNT`, `VERIFY_CACHED_OK`, `VERIFY_CACHED_FAILED`, and `VERIFY_MISSING` counters.
- If the live sitemap could not be reached, treat the outcome as `degraded` and do not use it to satisfy a completeness check.

## Cache Format Contract

Required layout:

```text
<shared-cache-root>/
  cache/
    manifest.json
    pages/*.md
  lifecycle/
```

`manifest.json` requires:

- `generatedUtc`: ISO-8601 UTC timestamp of the latest successful live-sitemap build or update.
- `discoveryMode`: `live_sitemap`, `cached_manifest_explicit`, or `cached_manifest_fallback`.
- `format`: `markdown`.
- `source.sitemapUrl`: `https://docs.aveva.com/sitemap.xml`.
- `source.scope`: `bundle/xr/page-html`.
- `counters.cacheTotal`, `cacheUpdated`, `cacheReused`, and `cacheFailed`.
- `pages`: unique URL entries with `url`, `title`, `lastmod`, `markdownPath`, `markdownSha256`, `hasRelevantImages`, `relevantImageCount`, `status`, and `updatedUtc`.

`markdownPath` must resolve beneath `cache/pages`. Readers accept relative paths and absolute paths that remain under that directory. A cache is reusable only when `format`, source, scope, counters, page status, and page artifacts are compatible.

Additional manifest rules:

- A top-level `format` other than `markdown`, a malformed manifest, a mismatched source/scope, or missing required fields makes the cache incompatible for reuse.
- `markdownPath` must reference UTF-8 Markdown files beneath `cache/pages`.
- If page `status` is absent, treat it as `ok`.
- `url` is unique across `pages`.
- `cacheTotal` equals `count(pages)` and `cacheFailed` equals the number of pages whose status is `failed`.
- Unknown extra fields are allowed and readers must ignore them.
- A `cached_manifest_fallback` discovery mode retains the previous `generatedUtc`; only a successful live-sitemap build/update refreshes it.

## Markdown Conversion Contract

The bootstrap script is the reference implementation. Both the bootstrap path and the Abstract Fallback must use this deterministic procedure so identical input HTML produces identical Markdown.

### Per-Page Assembly

- First line is `# <title>` when title is non-empty; omit it otherwise.
- Then add a blank line, `> Source: <absolute public documentation URL>`, another blank line, and the converted body.
- If the converted body begins with an H1 identical to the title after case-insensitive trimming, drop the duplicate H1.
- End with exactly one trailing newline. Write UTF-8 without BOM using LF line endings.

### Pre-Processing

- Extract from `<article>`, then `<main>`, then full HTML.
- Remove `<script>`, `<style>`, `<noscript>`, and HTML comments.

### Protected Content

Extract protected content before other transforms and restore it verbatim at the end so it is never whitespace-collapsed:

- `<pre>` optionally wrapping `<code>` becomes a fenced triple-backtick block. Derive an optional lowercased language hint from a `language-xxx` or `lang-xxx` class. Strip inner tags, decode entities, normalize CRLF to LF, and trim surrounding blank lines.
- Inline `<code>` becomes backtick-delimited text after stripping inner tags, decoding entities, and collapsing whitespace.

### Block Elements

- `<table>` becomes a GitHub-style table. The first row is the header followed by a separator row of `---` per column; escape `|` inside cells as `\|`.
- `<h1>` through `<h6>` become `#` through `######` headings.
- `<blockquote>` becomes a `>` block.
- Process innermost `<ul>` and `<ol>` lists first; emit `-` or sequential `1.`, `2.`, ... items.
- `<p>` becomes a blank-line-separated paragraph, `<br>` becomes a newline, and `<hr>` becomes `---`.

### Inline Elements and Finalization

- `<a href="U">T</a>` becomes `[T](U)`; preserve `href`; use `U` when `T` is empty and `T` when `U` is empty.
- `<img src="U" alt="A">` becomes `![A](U)`; fall back to `data-src`; skip images with no source.
- `<strong>`/`<b>`, `<em>`/`<i>`, and `<del>`/`<s>` become `**text**`, `*text*`, and `~~text~~`.
- Strip remaining tags and HTML-decode entities.
- Outside protected content, collapse non-newline whitespace to one space, trim spaces around newlines, and collapse three or more newlines to one blank line.
- Restore inline/fenced protected content and trim leading/trailing whitespace.

### Parity

- `markdownSha256` is the SHA-256 of the assembled Markdown UTF-8 bytes without BOM.
- The fallback must produce identical Markdown files and manifest entries for identical input HTML; when exact identity is not achievable, it must remain structurally compatible with the same layout, fields, and hash semantics.
- Known limitation: code samples not wrapped in `<pre>` or `<code>` are emitted as plain text rather than fenced code blocks.

## Lifecycle Summary Retention

When `-WriteSummary` is used, write summary files under `lifecycle/`. After a successful build or update, retain only the newest three `cache_lifecycle_summary_*.txt` files. Do not remove the shared root, lock file, or page cache during summary cleanup.

## Detailed Abstract Fallback Protocol (Normative)

Use this protocol only after the bootstrap script fails after its allowed retry. The active fallback path owns the manifest write. Do not interleave bootstrap and fallback writes, and acquire the shared writer lock before modifying `cache/`.

### Source Discovery Defaults

- Root sitemap URL: `https://docs.aveva.com/sitemap.xml`.
- Sitemap part URL pattern: `^https://docs\.aveva\.com/sitemappart/\d+\.xml$`.
- Parse `loc` and optional `lastmod` from each `<url>` entry.
- Include only `loc` values satisfying both `^https://docs\.aveva\.com/bundle/xr` and `/page/\d+\.html`.
- Deduplicate and sort URLs before processing.
- Treat a failure to read any sitemap part as a live discovery failure. Continue processing the remaining parts for progress reporting, then use cached-manifest discovery only through the documented degraded fallback.
- Cached-manifest discovery is allowed only when explicitly requested by the caller or when live sitemap discovery fails and usable manifest URLs exist.

### Retrieval Defaults

- Fetch backend content by replacing `https://docs.aveva.com/` with `https://docs-be.aveva.com/`; preserve the public URL in manifest and Markdown source lines.
- Sitemap and sitemap-part requests use a 180-second timeout; page-content requests use 135 seconds.
- Each request has three attempts with bounded exponential backoff.
- If live discovery fails and cached manifest URLs exist, use them with `discoveryMode=cached_manifest_fallback`, retain prior `generatedUtc`, and return `success_degraded` when the remaining work succeeds.
- If live discovery fails and no cached URLs exist, fail the lifecycle.

### Content and Image Extraction

- Title extraction order: `<title>`, first `<h1>`, then empty string.
- Main-content extraction order: `<article>`, `<main>`, then full HTML.
- Persist each converted page as UTF-8 Markdown without BOM and with LF line endings.
- Collect image candidates from `img` attributes `src`, `data-src`, `data-original`, `data-image`; `img srcset`; and `source srcset`.
- Exclude data URLs, `.svg` assets, and UI-noise keywords: `icon`, `logo`, `sprite`, `favicon`, `avatar`, `thumb`, `thumbnail`, `button`, `chevron`, `arrow`, `breadcrumb`, `navbar`, `header`, `footer`.
- Count only `.png`, `.jpg`, `.jpeg`, `.webp`, or `.gif` URLs as relevant images. Set `hasRelevantImages` when the count is greater than zero.

### Incremental Update Defaults

- Reuse a page only when manifest format is `markdown`, URL exists, previous `lastmod` and discovered `lastmod` represent the same point in time, and the referenced Markdown artifact exists.
  - Compare `lastmod` values as parsed timestamps whenever both sides parse as a timestamp, not as raw strings; a JSON parser that silently converts a stored ISO-8601 value into a native date/time type must not cause a false mismatch against the freshly discovered string.
  - When either value does not parse as a timestamp, compare as exact strings, including when both values are empty.
- Refresh a page whenever any reuse condition fails.
- Name artifacts `<title-slug>-<sha256(url)[0:16]>.md` under `cache/pages`.
  - `title-slug` is lowercased; replace non-alphanumeric runs with `-`, collapse them, trim leading/trailing `-`, and truncate to 40 characters while re-trimming a trailing `-`.
  - With no title, fall back to `<bundle>-<pageId>` from `/bundle/<bundle>/page/<pageId>.html`, then `page`.
  - The 16-character lowercase SHA-256 suffix guarantees stable uniqueness.
- On a page failure, increment `CACHE_FAILED`, preserve the previous page entry/artifact when available, and continue.
- Save the manifest with deterministic URL ordering.
- Emit a discovery heartbeat after each sitemap part and a compact progress heartbeat every 100 pages with updated/reused/failed counters.
- Reconcile failed pages once before finalizing; preserve the final failed status when reconciliation cannot recover a page.

### Mechanical Cache Classification

These rules classify cache artifacts only; consuming agents retain all prompting, freshness, and mandatory/optional-cache decisions.

- Treat a cache as missing when the manifest is absent or the pages directory is absent.
- Treat a cache as invalid when the manifest is malformed, incompatible, lacks required fields, or top-level `format` is not `markdown`.
- Treat a cache as partial when the manifest is compatible but failed pages or missing Markdown artifacts exist; an existing but empty pages directory falls into this bucket rather than `missing`.
- Treat a cache as present only when the manifest is compatible, `format` is `markdown`, and at least one page artifact exists.
- A healthy cache requires `cacheTotal > 0`, `cacheFailed = 0`, an existing manifest, and no missing Markdown artifacts.

### Resilience and Failure Handling

- Use bounded timeouts and retries for transient network failures.
- Continue remaining pages when a single page fails; do not abort the lifecycle on first page error.
- Prefer temporary run-scoped scripts over long inline commands when a caller needs non-trivial fallback work.
- If command truncation or a continuation prompt is detected, reset the command context and rerun the affected phase.
- Persist intermediate artifacts often enough to resume without a full rebuild.
- On repeated transient failure, return a degraded or failed outcome with explicit warning and remediation guidance.

Agents retain responsibility for user consent, cache freshness policy, reporting policy, agent runtime artifacts, and workflow decisions after receiving these outcomes.