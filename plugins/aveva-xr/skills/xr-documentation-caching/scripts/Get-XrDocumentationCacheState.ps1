param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [Alias('OutputRoot')]
    [string]$CacheRoot
)

# XR Documentation shared cache state classifier (prebaked, shipped with the XR Documentation Caching SKILL).
#
# Purpose:
#   Classify the shared XR Documentation cache locally: no network access, no
#   cache writes. This is the read-only counterpart to
#   Bootstrap-XrDocumentationCache.ps1's network build/update/verify path.
#   It dot-sources that script to reuse its manifest and compatibility logic
#   rather than duplicating it; Bootstrap-XrDocumentationCache.ps1 guards its
#   own network build path so dot-sourcing it here only defines functions.
#
# Output:
#   Prints SHARED_ROOT / CACHE_DIRECTORY / MANIFEST / GENERATED_UTC / DISCOVERY_MODE /
#   CACHE_TOTAL / CACHE_FAILED / MISSING_ARTIFACTS / IS_USABLE and STATUS=healthy,
#   STATUS=partial, STATUS=missing, STATUS=invalid, or STATUS=locked.
#
# Exit codes:
#   0  a classification was produced; consult STATUS for the actual cache state
#   6  another process holds the shared update lock

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:RequestedCacheRoot = $CacheRoot

. (Join-Path $PSScriptRoot 'Bootstrap-XrDocumentationCache.ps1')

$paths = Get-XrDocumentationCachePaths -CacheRoot $script:RequestedCacheRoot
$script:cacheRoot = $paths.CacheDirectory
$script:pagesRoot = $paths.PagesDirectory

$inspectionResult = Get-CacheInspectionResult `
    -SharedRoot $paths.SharedRoot `
    -CacheDirectory $paths.CacheDirectory `
    -PagesDirectory $paths.PagesDirectory `
    -ManifestPath $paths.ManifestPath `
    -LockPath $paths.LockPath

Write-Host ("SHARED_ROOT={0}" -f $inspectionResult.SharedRoot)
Write-Host ("CACHE_DIRECTORY={0}" -f $inspectionResult.CacheDirectory)
Write-Host ("MANIFEST={0}" -f $inspectionResult.ManifestPath)
Write-Host ("GENERATED_UTC={0}" -f $inspectionResult.GeneratedUtc)
Write-Host ("DISCOVERY_MODE={0}" -f $inspectionResult.DiscoveryMode)
Write-Host ("CACHE_TOTAL={0}" -f $inspectionResult.CacheTotal)
Write-Host ("CACHE_FAILED={0}" -f $inspectionResult.CacheFailed)
Write-Host ("MISSING_ARTIFACTS={0}" -f $inspectionResult.MissingArtifacts)
Write-Host ("IS_USABLE={0}" -f $(if ($inspectionResult.IsUsable) { 'true' } else { 'false' }))
Write-Host ("STATUS={0}" -f $inspectionResult.Status)

function Get-XrDocumentationCacheStateExitCode([string]$Status) {
    if ($Status -eq 'locked') { return 6 }
    return 0
}

if ($MyInvocation.InvocationName -ne '.') {
    exit (Get-XrDocumentationCacheStateExitCode $inspectionResult.Status)
}
