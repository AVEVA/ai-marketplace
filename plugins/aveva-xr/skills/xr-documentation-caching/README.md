# xr-documentation-caching skill

This skill provides the reusable mechanics for the shared local cache of official AVEVA XR Documentation.

## Contents

- `SKILL.md`: cache lifecycle, source, artifact, lock, and fallback contracts.
- `scripts/Bootstrap-XrDocumentationCache.ps1`: builds, incrementally updates, and live-verifies the cache.
- `scripts/Get-XrDocumentationCacheState.ps1`: classifies the local cache read-only, without contacting the sitemap.
- `SKILL.md` defines when consumers must call the state classifier, build/update, and `-VerifyOnly` modes.

## Shared Cache

Each consuming agent resolves this location itself, using the Shared Cache Location formula in [SKILL.md](SKILL.md): the `xr-documentation-cache` directory under `<user-home>/.aveva-xr`. This skill does not own or hardcode that path.

The directory is not part of the distributed plugin bundle; it is created locally the first time an agent builds or updates the cache. Agents always resolve and pass this location explicitly as `-CacheRoot`, and tests do the same to isolate fixtures.

The skill does not decide user prompts, agent freshness intervals, or agent runtime artifact locations.