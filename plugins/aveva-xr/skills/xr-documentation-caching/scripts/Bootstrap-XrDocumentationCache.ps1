param(
    [Alias('OutputRoot')]
    [string]$CacheRoot,
    [switch]$UseCachedManifest,
    [switch]$WriteSummary,
    [switch]$VerifyOnly,
    [int]$MaxPages = 0,
    [ValidateRange(1, 2147483647)]
    [int]$MaxAttempts = 3,
    [int]$PageTimeoutSec = 135,
    [int]$SitemapTimeoutSec = 180,
    [int]$LockTimeoutSec = 60
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:ConfiguredCacheRoot = $CacheRoot
$script:UseCachedManifest = $UseCachedManifest
$script:WriteSummary = $WriteSummary
$script:VerifyOnly = $VerifyOnly
$script:MaxPages = $MaxPages
$script:MaxAttempts = $MaxAttempts
$script:PageTimeoutSec = $PageTimeoutSec
$script:SitemapTimeoutSec = $SitemapTimeoutSec
$script:LockTimeoutSec = $LockTimeoutSec
$script:SitemapUrl = 'https://docs.aveva.com/sitemap.xml'
$script:SourceScope = 'bundle/xr/page-html'

try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
}
catch {
}

function Resolve-XrDocumentationCacheRoot {
    param([string]$CacheRoot)

    if ([string]::IsNullOrWhiteSpace($CacheRoot)) {
        throw 'CacheRoot is required. This script does not derive a default from its own file location; the caller must resolve <user-home>/.aveva-xr/xr-documentation-cache and pass it explicitly.'
    }

    return [System.IO.Path]::GetFullPath($CacheRoot)
}

function Get-XrDocumentationCachePaths {
    param([string]$CacheRoot)

    $sharedRoot = Resolve-XrDocumentationCacheRoot -CacheRoot $CacheRoot
    $cacheDirectory = Join-Path $sharedRoot 'cache'
    return [pscustomobject]@{
        SharedRoot         = $sharedRoot
        CacheDirectory     = $cacheDirectory
        PagesDirectory     = Join-Path $cacheDirectory 'pages'
        ManifestPath       = Join-Path $cacheDirectory 'manifest.json'
        LifecycleDirectory = Join-Path $sharedRoot 'lifecycle'
        LockPath           = Join-Path $sharedRoot '.cache-update.lock'
    }
}

function Get-Sha256Hex([string]$s) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($s)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Norm([string]$s) {
    if ($null -eq $s) { return '' }
    return (($s -replace '\s+', ' ').Trim())
}

function HtmlDecode([string]$s) {
    if ($null -eq $s) { return '' }
    return [System.Net.WebUtility]::HtmlDecode($s)
}

function Get-Prop($obj, [string]$name, $default) {
    if ($null -eq $obj) { return $default }
    $p = $obj.PSObject.Properties[$name]
    if ($p -and $null -ne $p.Value) { return $p.Value }
    return $default
}

function Test-PropExists($obj, [string]$name) {
    if ($null -eq $obj) { return $false }
    return ($null -ne $obj.PSObject.Properties[$name])
}

function TryGet-NonNegativeIntProp($obj, [string]$name, [ref]$value) {
    if (-not (Test-PropExists $obj $name)) { return $false }
    $rawValue = $obj.PSObject.Properties[$name].Value
    if ($null -eq $rawValue) { return $false }
    try {
        $parsedValue = [int]$rawValue
    }
    catch {
        return $false
    }

    if ($parsedValue -lt 0) { return $false }
    $value.Value = $parsedValue
    return $true
}

function Test-Iso8601UtcTimestamp([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value) -or (-not $Value.EndsWith('Z', [System.StringComparison]::Ordinal))) {
        return $false
    }

    $parsedValue = [System.DateTimeOffset]::MinValue
    return [System.DateTimeOffset]::TryParse(
        $Value,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal,
        [ref]$parsedValue
    )
}

function Test-LastmodEqual($First, $Second) {
    $firstText = [string]$First
    $secondText = [string]$Second
    if ($firstText -eq $secondText) { return $true }

    $firstParsed = [System.DateTimeOffset]::MinValue
    $secondParsed = [System.DateTimeOffset]::MinValue
    $firstOk = [System.DateTimeOffset]::TryParse(
        $firstText,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal,
        [ref]$firstParsed
    )
    $secondOk = [System.DateTimeOffset]::TryParse(
        $secondText,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal,
        [ref]$secondParsed
    )

    return $firstOk -and $secondOk -and ($firstParsed -eq $secondParsed)
}

function Test-XrDocumentationPageUrl([string]$Url) {
    return (-not [string]::IsNullOrWhiteSpace($Url)) -and
        ($Url -match '^https://docs\.aveva\.com/bundle/xr(?:[^/]+)?/page/\d+\.html$')
}

function Read-CompatibleManifest([string]$ManifestPath) {
    if (-not (Test-Path -LiteralPath $ManifestPath)) { return $null }

    $manifestJson = ''
    try {
        $manifestJson = Get-Content -Raw -LiteralPath $ManifestPath
        $manifest = $manifestJson | ConvertFrom-Json
    }
    catch {
        return $null
    }

    $generatedUtcMatch = [regex]::Match($manifestJson, '"generatedUtc"\s*:\s*"(?<value>[^"]+)"')
    if (-not $generatedUtcMatch.Success) { return $null }
    $generatedUtc = $generatedUtcMatch.Groups['value'].Value
    if (-not (Test-Iso8601UtcTimestamp $generatedUtc)) { return $null }
    $manifest | Add-Member -NotePropertyName generatedUtc -NotePropertyValue $generatedUtc -Force

    $discoveryMode = [string](Get-Prop $manifest 'discoveryMode' '')
    if (@('live_sitemap', 'cached_manifest_explicit', 'cached_manifest_fallback') -notcontains $discoveryMode) {
        return $null
    }

    if ((Get-Prop $manifest 'format' '') -ne 'markdown') { return $null }

    $source = Get-Prop $manifest 'source' $null
    if ((Get-Prop $source 'sitemapUrl' '') -ne $script:SitemapUrl) { return $null }
    if ((Get-Prop $source 'scope' '') -ne $script:SourceScope) { return $null }

    $counters = Get-Prop $manifest 'counters' $null
    $cacheTotal = 0
    $cacheFailed = 0
    $placeholder = 0
    if (($null -eq $counters) -or
        (-not (TryGet-NonNegativeIntProp $counters 'cacheTotal' ([ref]$cacheTotal))) -or
        (-not (TryGet-NonNegativeIntProp $counters 'cacheUpdated' ([ref]$placeholder))) -or
        (-not (TryGet-NonNegativeIntProp $counters 'cacheReused' ([ref]$placeholder))) -or
        (-not (TryGet-NonNegativeIntProp $counters 'cacheFailed' ([ref]$cacheFailed)))) {
        return $null
    }

    $pages = @(Get-Prop $manifest 'pages' @())
    if ($pages.Count -eq 0) { return $null }

    $failedPageCount = 0
    $seenUrls = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($page in $pages) {
        foreach ($requiredField in @('url', 'title', 'lastmod', 'markdownPath', 'markdownSha256', 'hasRelevantImages', 'relevantImageCount', 'updatedUtc')) {
            if (-not (Test-PropExists $page $requiredField)) { return $null }
        }

        $url = [string](Get-Prop $page 'url' '')
        if (-not (Test-XrDocumentationPageUrl $url)) { return $null }
        if (-not $seenUrls.Add($url)) { return $null }
        $status = [string](Get-Prop $page 'status' 'ok')
        if (($status -ne 'ok') -and ($status -ne 'failed')) { return $null }
        $markdownPath = [string](Get-Prop $page 'markdownPath' '')
        if (($status -eq 'ok') -and [string]::IsNullOrWhiteSpace($markdownPath)) { return $null }
        if ($status -eq 'failed') { $failedPageCount++ }
    }

    if ($cacheTotal -ne $pages.Count) { return $null }
    if ($cacheFailed -ne $failedPageCount) { return $null }

    return [pscustomobject]@{
        Manifest = $manifest
        Pages    = $pages
    }
}

function Clear-IncompatibleSourceCache([string]$CacheRoot) {
    $manifestPath = Join-Path $CacheRoot 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { return }

    $isCompatible = ($null -ne (Read-CompatibleManifest -ManifestPath $manifestPath))

    if (-not $isCompatible) {
        Remove-Item -LiteralPath $CacheRoot -Recurse -Force
    }
}

function Resolve-PageFetchUrl([string]$Url) {
    return ($Url -replace '^https://docs\.aveva\.com/', 'https://docs-be.aveva.com/')
}

function Write-LifecycleSummary([string]$LifecycleRoot, [string]$Stamp, [string[]]$Lines) {
    New-Item -ItemType Directory -Force -Path $LifecycleRoot | Out-Null
    $summaryPath = Join-Path $LifecycleRoot ("cache_lifecycle_summary_{0}.txt" -f $Stamp)
    $Lines | Set-Content -Path $summaryPath -Encoding UTF8
    return $summaryPath
}

function Write-Utf8FileAtomically([string]$Path, [string]$Content) {
    $directory = Split-Path -Parent $Path
    New-Item -ItemType Directory -Force -Path $directory | Out-Null

    $tempPath = Join-Path $directory ([System.IO.Path]::GetRandomFileName())
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tempPath, $Content, $utf8NoBom)

    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            $backupPath = Join-Path $directory ([System.IO.Path]::GetRandomFileName())
            try {
                [System.IO.File]::Replace($tempPath, $Path, $backupPath, $false)
            }
            finally {
                if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
                    Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
                }
            }
        }
        else {
            [System.IO.File]::Move($tempPath, $Path)
        }
    }
    catch {
        if (Test-Path -LiteralPath $tempPath -PathType Leaf) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }

        throw
    }
}

function Clear-OldLifecycleSummaries([string]$LifecycleRoot, [int]$Keep = 3) {
    if (-not (Test-Path -LiteralPath $LifecycleRoot -PathType Container)) { return }

    $summaries = @(Get-ChildItem -LiteralPath $LifecycleRoot -File -Filter 'cache_lifecycle_summary_*.txt' |
        Sort-Object -Property LastWriteTimeUtc -Descending)
    foreach ($summary in ($summaries | Select-Object -Skip $Keep)) {
        Remove-Item -LiteralPath $summary.FullName -Force
    }
}

function Enter-CacheUpdateLock([string]$LockPath, [int]$TimeoutSec) {
    $parent = Split-Path -Parent $LockPath
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    $deadline = (Get-Date).ToUniversalTime().AddSeconds($TimeoutSec)
    while ($true) {
        try {
            return [System.IO.File]::Open($LockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        }
        catch [System.IO.IOException] {
            if ((Get-Date).ToUniversalTime() -ge $deadline) { return $null }
            Start-Sleep -Milliseconds 500
        }
    }
}

function Test-CacheUpdateLocked([string]$LockPath) {
    if (-not (Test-Path -LiteralPath $LockPath -PathType Leaf)) {
        return $false
    }

    $lockStream = $null
    try {
        $lockStream = [System.IO.File]::Open($LockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        return $false
    }
    catch [System.IO.IOException] {
        return $true
    }
    finally {
        if ($null -ne $lockStream) {
            $lockStream.Dispose()
        }
    }
}

function Resolve-TextPath([string]$tp) {
    if ([string]::IsNullOrWhiteSpace($tp)) { return '' }

    $pagesRoot = if ([string]::IsNullOrWhiteSpace($script:pagesRoot)) {
        Join-Path $script:cacheRoot 'pages'
    }
    else {
        $script:pagesRoot
    }

    try {
        $resolvedPath = if ([System.IO.Path]::IsPathRooted($tp)) {
            [System.IO.Path]::GetFullPath($tp)
        }
        else {
            [System.IO.Path]::GetFullPath((Join-Path $script:cacheRoot $tp))
        }
        $canonicalPagesRoot = [System.IO.Path]::GetFullPath($pagesRoot)
    }
    catch {
        return ''
    }

    $pagesRootPrefix = $canonicalPagesRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    $comparisonType = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    if ($resolvedPath.StartsWith($pagesRootPrefix, $comparisonType)) {
        return $resolvedPath
    }

    return ''
}

function Invoke-DocFetch([string]$uri, [int]$timeoutSec) {
    if ($script:FetchContent) {
        return & $script:FetchContent $uri $timeoutSec
    }

    $lastErr = $null
    for ($attempt = 1; $attempt -le $script:MaxAttempts; $attempt++) {
        try {
            $iwrParams = @{ Uri = $uri; TimeoutSec = $timeoutSec }
            if ($PSVersionTable.PSVersion.Major -lt 6) { $iwrParams.UseBasicParsing = $true }
            return (Invoke-WebRequest @iwrParams).Content
        }
        catch {
            $lastErr = $_
            if ($attempt -lt $script:MaxAttempts) {
                $delayMs = [int]([math]::Pow(2, $attempt) * 1000) + (Get-Random -Minimum 0 -Maximum 1000)
                Start-Sleep -Milliseconds $delayMs
            }
        }
    }
    throw $lastErr
}

function Get-SitemapParts {
    $xml = Invoke-DocFetch -uri $script:SitemapUrl -timeoutSec $script:SitemapTimeoutSec
    $matchesFound = [regex]::Matches($xml, 'https://docs\.aveva\.com/sitemappart/\d+\.xml')
    $vals = @()
    foreach ($x in $matchesFound) { $vals += $x.Value }
    return $vals | Sort-Object -Unique
}

function Get-UrlMap([string[]]$parts) {
    $out = @{}
    $rx = [regex]'(?s)<url>\s*<loc>(?<loc>.*?)</loc>\s*(<lastmod>(?<last>.*?)</lastmod>)?'
    $partIdx = 0
    $hadFailures = $false
    foreach ($p in $parts) {
        $partIdx++
        try {
            $xml = Invoke-DocFetch -uri $p -timeoutSec $script:SitemapTimeoutSec
            foreach ($m in $rx.Matches($xml)) {
                $loc = $m.Groups['loc'].Value.Trim()
                if (-not (Test-XrDocumentationPageUrl $loc)) { continue }
                $last = $m.Groups['last'].Value.Trim()
                if (-not $out.ContainsKey($loc)) {
                    $out[$loc] = $last
                }
                elseif (-not [string]::IsNullOrWhiteSpace($last)) {
                    $out[$loc] = $last
                }
            }
        }
        catch {
            $hadFailures = $true
            Write-Warning "Sitemap read failed: $p"
        }
        Write-Host ("Sitemap discovery: parsed {0}/{1} parts, {2} XR pages found so far" -f $partIdx, $parts.Count, $out.Count)
    }
    if ($hadFailures) {
        throw 'Sitemap discovery incomplete: one or more sitemap parts could not be read.'
    }
    return $out
}

function ExtractTitle([string]$html) {
    $m = [regex]::Match($html, '(?is)<title>(.*?)</title>')
    if ($m.Success) { return Norm (HtmlDecode $m.Groups[1].Value) }
    $h = [regex]::Match($html, '(?is)<h1[^>]*>(.*?)</h1>')
    if ($h.Success) { return Norm (HtmlDecode ($h.Groups[1].Value -replace '<[^>]+>', ' ')) }
    return ''
}

function ExtractArticle([string]$html) {
    foreach ($p in @('(?is)<article\b[^>]*>(.*?)</article>', '(?is)<main\b[^>]*>(.*?)</main>')) {
        $m = [regex]::Match($html, $p)
        if ($m.Success) { return $m.Groups[1].Value }
    }
    return $html
}

function Convert-InlineHtml([string]$s) {
    if ($null -eq $s) { return '' }
    $s = [regex]::Replace($s, "(?is)<a\b[^>]*\bhref\s*=\s*[""''](?<h>[^""'']*)[""''][^>]*>(?<t>.*?)</a>", {
        param($m)
        $t = ((($m.Groups['t'].Value -replace '(?is)<[^>]+>', ' ') -replace '\s+', ' ').Trim())
        $t = [System.Net.WebUtility]::HtmlDecode($t)
        $href = $m.Groups['h'].Value.Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { return $href }
        if ([string]::IsNullOrWhiteSpace($href)) { return $t }
        return '[' + $t + '](' + $href + ')'
    })
    $s = [regex]::Replace($s, '(?is)<img\b[^>]*>', {
        param($m)
        $tag = $m.Value
        $src = ''
        $sm = [regex]::Match($tag, "(?is)\bsrc\s*=\s*[""''](?<v>[^""'']*)[""'']")
        if ($sm.Success) { $src = $sm.Groups['v'].Value.Trim() }
        if ([string]::IsNullOrWhiteSpace($src)) {
            $dm = [regex]::Match($tag, "(?is)\bdata-src\s*=\s*[""''](?<v>[^""'']*)[""'']")
            if ($dm.Success) { $src = $dm.Groups['v'].Value.Trim() }
        }
        $alt = ''
        $am = [regex]::Match($tag, "(?is)\balt\s*=\s*[""''](?<v>[^""'']*)[""'']")
        if ($am.Success) { $alt = (([System.Net.WebUtility]::HtmlDecode($am.Groups['v'].Value)) -replace '\s+', ' ').Trim() }
        if ([string]::IsNullOrWhiteSpace($src)) { return '' }
        return '![' + $alt + '](' + $src + ')'
    })
    $s = [regex]::Replace($s, '(?is)<(?:strong|b)\b[^>]*>(?<t>.*?)</(?:strong|b)>', {
        param($m)
        $t = (([System.Net.WebUtility]::HtmlDecode(($m.Groups['t'].Value -replace '(?is)<[^>]+>', ' '))) -replace '\s+', ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { return '' }
        return '**' + $t + '**'
    })
    $s = [regex]::Replace($s, '(?is)<(?:em|i)\b[^>]*>(?<t>.*?)</(?:em|i)>', {
        param($m)
        $t = (([System.Net.WebUtility]::HtmlDecode(($m.Groups['t'].Value -replace '(?is)<[^>]+>', ' '))) -replace '\s+', ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { return '' }
        return '*' + $t + '*'
    })
    $s = [regex]::Replace($s, '(?is)<(?:del|s)\b[^>]*>(?<t>.*?)</(?:del|s)>', {
        param($m)
        $t = (([System.Net.WebUtility]::HtmlDecode(($m.Groups['t'].Value -replace '(?is)<[^>]+>', ' '))) -replace '\s+', ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { return '' }
        return '~~' + $t + '~~'
    })
    return $s
}

function Convert-HtmlTable([string]$tableHtml) {
    $lines = New-Object System.Collections.Generic.List[string]
    $headerDone = $false
    foreach ($rm in [regex]::Matches($tableHtml, '(?is)<tr\b[^>]*>(?<r>.*?)</tr>')) {
        $r = $rm.Groups['r'].Value
        $cells = [regex]::Matches($r, '(?is)<(?:th|td)\b[^>]*>(?<c>.*?)</(?:th|td)>')
        if ($cells.Count -eq 0) { continue }
        $vals = @()
        foreach ($cm in $cells) {
            $cell = Convert-InlineHtml $cm.Groups['c'].Value
            $cell = ($cell -replace '(?is)<[^>]+>', ' ')
            $cell = [System.Net.WebUtility]::HtmlDecode($cell)
            $cell = ($cell -replace '\s+', ' ').Trim()
            $cell = $cell.Replace('|', '\|')
            $vals += $cell
        }
        $lines.Add('| ' + ($vals -join ' | ') + ' |')
        if (-not $headerDone) {
            $sep = @()
            foreach ($v in $vals) { $sep += '---' }
            $lines.Add('| ' + ($sep -join ' | ') + ' |')
            $headerDone = $true
        }
    }
    if ($lines.Count -eq 0) { return '' }
    return "`n`n" + ($lines -join "`n") + "`n`n"
}

function ConvertTo-Markdown([string]$ArticleHtml) {
    if ($null -eq $ArticleHtml) { return '' }
    $ph0 = [string][char]0xE000
    $ph1 = [string][char]0xE001
    $h = $ArticleHtml

    $h = $h -replace '(?is)<script\b[^>]*>.*?</script>', ' '
    $h = $h -replace '(?is)<style\b[^>]*>.*?</style>', ' '
    $h = $h -replace '(?is)<noscript\b[^>]*>.*?</noscript>', ' '
    $h = $h -replace '(?is)<!--.*?-->', ' '

    $codeBlocks = New-Object System.Collections.Generic.List[string]
    $h = [regex]::Replace($h, '(?is)<pre\b[^>]*>(?<c>.*?)</pre>', {
        param($m)
        $raw = $m.Groups['c'].Value
        $lang = ''
        $lm = [regex]::Match($raw, "(?is)class\s*=\s*[""''][^""'']*(?:language|lang)-(?<l>[a-z0-9#+.-]+)")
        if ($lm.Success) { $lang = $lm.Groups['l'].Value.ToLowerInvariant() }
        $inner = $raw -replace '(?is)<[^>]+>', ''
        $inner = [System.Net.WebUtility]::HtmlDecode($inner)
        $inner = $inner -replace "`r`n", "`n"
        $inner = $inner -replace "`r", "`n"
        $inner = $inner.Trim("`n")
        $fenced = '```' + $lang + "`n" + $inner + "`n" + '```'
        $idx = $codeBlocks.Count
        [void]$codeBlocks.Add($fenced)
        return "`n`n" + $ph0 + 'CB' + $idx + $ph0 + "`n`n"
    })

    $inlineCodes = New-Object System.Collections.Generic.List[string]
    $h = [regex]::Replace($h, '(?is)<code\b[^>]*>(?<c>.*?)</code>', {
        param($m)
        $inner = $m.Groups['c'].Value -replace '(?is)<[^>]+>', ''
        $inner = [System.Net.WebUtility]::HtmlDecode($inner)
        $inner = ($inner -replace '\s+', ' ').Trim()
        $idx = $inlineCodes.Count
        [void]$inlineCodes.Add('`' + $inner + '`')
        return $ph1 + 'IC' + $idx + $ph1
    })

    $h = [regex]::Replace($h, '(?is)<table\b[^>]*>.*?</table>', { param($m) Convert-HtmlTable $m.Value })

    for ($n = 6; $n -ge 1; $n--) {
        $hd = '#' * $n
        $h = [regex]::Replace($h, "(?is)<h$n\b[^>]*>(?<t>.*?)</h$n>", {
            param($m)
            "`n`n" + $hd + ' ' + $m.Groups['t'].Value + "`n`n"
        })
    }

    $h = [regex]::Replace($h, '(?is)<blockquote\b[^>]*>(?<t>.*?)</blockquote>', {
        param($m) "`n`n> " + $m.Groups['t'].Value + "`n`n"
    })

    $guard = 0
    while (($h -match '(?is)<(?:ul|ol)\b') -and ($guard -lt 50)) {
        $guard++
        $h = [regex]::Replace($h, '(?is)<(?<tag>ul|ol)\b[^>]*>(?<body>(?:(?!<(?:ul|ol)\b).)*?)</\k<tag>>', {
            param($m)
            $tag = $m.Groups['tag'].Value.ToLowerInvariant()
            $body = $m.Groups['body'].Value
            $out = "`n"
            $n = 0
            foreach ($it in [regex]::Matches($body, '(?is)<li\b[^>]*>(?<c>.*?)</li>')) {
                $n++
                $c = ($it.Groups['c'].Value).Trim()
                $prefix = if ($tag -eq 'ol') { "$n. " } else { '- ' }
                $out += $prefix + $c + "`n"
            }
            return "`n" + $out + "`n"
        })
    }

    $h = [regex]::Replace($h, '(?is)<p\b[^>]*>(?<t>.*?)</p>', { param($m) "`n`n" + $m.Groups['t'].Value + "`n`n" })
    $h = $h -replace '(?is)<br\s*/?>', "`n"
    $h = $h -replace '(?is)<hr\b[^>]*>', "`n`n---`n`n"

    $h = Convert-InlineHtml $h

    $h = $h -replace '(?is)<[^>]+>', ''
    $h = [System.Net.WebUtility]::HtmlDecode($h)

    $h = $h -replace "`r`n", "`n"
    $h = $h -replace "`r", "`n"
    $h = [regex]::Replace($h, '[^\S\n]+', ' ')
    $h = [regex]::Replace($h, ' *\n *', "`n")
    $h = [regex]::Replace($h, '\n{3,}', "`n`n")

    for ($k = 0; $k -lt $inlineCodes.Count; $k++) {
        $h = $h.Replace($ph1 + 'IC' + $k + $ph1, $inlineCodes[$k])
    }
    for ($k = 0; $k -lt $codeBlocks.Count; $k++) {
        $h = $h.Replace($ph0 + 'CB' + $k + $ph0, $codeBlocks[$k])
    }

    return $h.Trim()
}

function Build-Markdown([string]$Url, [string]$Title, [string]$ArticleHtml) {
    $body = ConvertTo-Markdown $ArticleHtml
    if (-not [string]::IsNullOrWhiteSpace($Title)) {
        $escaped = [regex]::Escape($Title.Trim())
        $body = [regex]::Replace($body, '(?i)^\s*#\s+' + $escaped + '\s*(?:\n|$)', '')
        $body = $body.TrimStart("`n", ' ', "`t")
    }
    $sb = New-Object System.Text.StringBuilder
    if (-not [string]::IsNullOrWhiteSpace($Title)) {
        [void]$sb.Append('# ' + $Title.Trim() + "`n`n")
    }
    [void]$sb.Append('> Source: ' + $Url + "`n`n")
    [void]$sb.Append($body)
    return ($sb.ToString().TrimEnd() + "`n")
}

function RelevantImageCount([string]$ArticleHtml) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($m in [regex]::Matches($ArticleHtml, '(?is)<img\b[^>]*>')) {
        $tag = $m.Value
        foreach ($a in @('src', 'data-src', 'data-original', 'data-image')) {
            $am = [regex]::Match($tag, '(?is)\b' + [regex]::Escape($a) + "\s*=\s*[""''](?<v>[^""'']+)[""'']")
            if ($am.Success) { [void]$set.Add($am.Groups['v'].Value.Trim()) }
        }
        $sm = [regex]::Match($tag, "(?is)\bsrcset\s*=\s*[""''](?<v>[^""'']+)[""'']")
        if ($sm.Success) {
            foreach ($entry in ($sm.Groups['v'].Value -split ',')) {
                $u = ($entry.Trim() -split '\s+')[0]
                if ($u) { [void]$set.Add($u) }
            }
        }
    }

    foreach ($m in [regex]::Matches($ArticleHtml, "(?is)<source\b[^>]*srcset\s*=\s*[""''](?<v>[^""'']+)[""''][^>]*>")) {
        foreach ($entry in ($m.Groups['v'].Value -split ',')) {
            $u = ($entry.Trim() -split '\s+')[0]
            if ($u) { [void]$set.Add($u) }
        }
    }

    $cnt = 0
    foreach ($u0 in $set) {
        $u = $u0.Trim()
        if ([string]::IsNullOrWhiteSpace($u)) { continue }
        if ($u -match '^data:') { continue }
        if ($u -match '(?i)\.(svg)(\?|$)') { continue }
        if ($u -match '(?i)(icon|logo|sprite|favicon|avatar|thumb|thumbnail|button|chevron|arrow|breadcrumb|navbar|header|footer)') { continue }
        if ($u -notmatch '(?i)\.(png|jpe?g|webp|gif)(\?|$)') { continue }
        $cnt++
    }
    return $cnt
}

function New-PageEntry {
    param(
        [string]$Url,
        [string]$Title,
        [string]$Lastmod,
        [string]$MarkdownPathRel,
        [string]$MarkdownSha256,
        [bool]$HasImages,
        [int]$ImageCount,
        [string]$Status
    )
    return [pscustomobject]@{
        url                = $Url
        title              = $Title
        lastmod            = $Lastmod
        markdownPath       = $MarkdownPathRel
        markdownSha256     = $MarkdownSha256
        hasRelevantImages  = $HasImages
        relevantImageCount = $ImageCount
        status             = $Status
        updatedUtc         = (Get-Date).ToUniversalTime().ToString('o')
    }
}

function LoadManifest {
    if (-not (Test-Path $script:manifestPath)) { return @{} }

    $manifestRecord = Read-CompatibleManifest -ManifestPath $script:manifestPath
    if ($null -eq $manifestRecord) { return @{} }

    $map = @{}
    $pages = $manifestRecord.Pages
    foreach ($p in $pages) {
        $Url = Get-Prop $p 'url' ''
        if ($Url) { $map[$Url] = $p }
    }
    return $map
}

function Get-ManifestGeneratedUtc {
    if (-not (Test-Path $script:manifestPath)) { return '' }

    $manifestRecord = Read-CompatibleManifest -ManifestPath $script:manifestPath
    if ($null -eq $manifestRecord) { return '' }

    return [string](Get-Prop $manifestRecord.Manifest 'generatedUtc' '')
}

function Get-CacheInspectionResult {
    param(
        [string]$SharedRoot,
        [string]$CacheDirectory,
        [string]$PagesDirectory,
        [string]$ManifestPath,
        [string]$LockPath
    )

    if (Test-CacheUpdateLocked -LockPath $LockPath) {
        return [pscustomobject]@{
            Status           = 'locked'
            IsUsable         = $false
            SharedRoot       = $SharedRoot
            CacheDirectory   = $CacheDirectory
            ManifestPath     = $ManifestPath
            GeneratedUtc     = ''
            DiscoveryMode    = ''
            CacheTotal       = 0
            CacheFailed      = 0
            MissingArtifacts = 0
        }
    }

    if ((-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) -or
        (-not (Test-Path -LiteralPath $PagesDirectory -PathType Container))) {
        return [pscustomobject]@{
            Status           = 'missing'
            IsUsable         = $false
            SharedRoot       = $SharedRoot
            CacheDirectory   = $CacheDirectory
            ManifestPath     = $ManifestPath
            GeneratedUtc     = ''
            DiscoveryMode    = ''
            CacheTotal       = 0
            CacheFailed      = 0
            MissingArtifacts = 0
        }
    }

    $manifestRecord = Read-CompatibleManifest -ManifestPath $ManifestPath
    if ($null -eq $manifestRecord) {
        return [pscustomobject]@{
            Status           = 'invalid'
            IsUsable         = $false
            SharedRoot       = $SharedRoot
            CacheDirectory   = $CacheDirectory
            ManifestPath     = $ManifestPath
            GeneratedUtc     = ''
            DiscoveryMode    = ''
            CacheTotal       = 0
            CacheFailed      = 0
            MissingArtifacts = 0
        }
    }

    $pages = $manifestRecord.Pages
    $missingArtifacts = 0
    $failedPages = 0
    foreach ($page in $pages) {
        $status = [string](Get-Prop $page 'status' 'ok')
        $markdownPath = [string](Get-Prop $page 'markdownPath' '')
        if ($status -eq 'failed') {
            $failedPages++
        }

        if ([string]::IsNullOrWhiteSpace($markdownPath)) {
            if ($status -eq 'ok') {
                $missingArtifacts++
            }
            continue
        }

        $resolvedPath = Resolve-TextPath $markdownPath
        if ([string]::IsNullOrWhiteSpace($resolvedPath) -or
            (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf))) {
            $missingArtifacts++
        }
    }

    $status = if (($failedPages -gt 0) -or ($missingArtifacts -gt 0)) { 'partial' } else { 'healthy' }
    return [pscustomobject]@{
        Status           = $status
        IsUsable         = ($status -eq 'healthy')
        SharedRoot       = $SharedRoot
        CacheDirectory   = $CacheDirectory
        ManifestPath     = $ManifestPath
        GeneratedUtc     = [string](Get-Prop $manifestRecord.Manifest 'generatedUtc' '')
        DiscoveryMode    = [string](Get-Prop $manifestRecord.Manifest 'discoveryMode' '')
        CacheTotal       = $pages.Count
        CacheFailed      = $failedPages
        MissingArtifacts = $missingArtifacts
    }
}

function SaveManifest([hashtable]$map, [int]$updated, [int]$reused, [string]$discoveryMode, [string]$generatedUtc) {
    $pages = @()
    foreach ($k in ($map.Keys | Sort-Object)) { $pages += $map[$k] }
    $total = $pages.Count
    $failedCount = 0
    foreach ($p in $pages) {
        if ((Get-Prop $p 'status' 'ok') -eq 'failed') { $failedCount++ }
    }
    $doc = [pscustomobject]@{
        generatedUtc = $generatedUtc
        discoveryMode = $discoveryMode
        format       = 'markdown'
        source       = [pscustomobject]@{
            sitemapUrl = $script:SitemapUrl
            scope      = $script:SourceScope
        }
        counters     = [pscustomobject]@{
            cacheTotal   = $total
            cacheUpdated = $updated
            cacheReused  = $reused
            cacheFailed  = $failedCount
        }
        pages        = $pages
    }
    $manifestJson = $doc | ConvertTo-Json -Depth 20
    Write-Utf8FileAtomically -Path $script:manifestPath -Content $manifestJson
    return $failedCount
}

function Get-PageSlug([string]$Title, [string]$Url) {
    $s = $Title
    if ([string]::IsNullOrWhiteSpace($s)) {
        $bm = [regex]::Match($Url, '/bundle/(?<b>[^/]+)/page/(?<p>\d+)\.html')
        if ($bm.Success) { $s = $bm.Groups['b'].Value + '-' + $bm.Groups['p'].Value }
    }
    $s = ([string]$s).ToLowerInvariant()
    $s = $s -replace '[^a-z0-9]+', '-'
    $s = $s -replace '-+', '-'
    $s = $s.Trim('-')
    if ($s.Length -gt 40) { $s = $s.Substring(0, 40).Trim('-') }
    if ([string]::IsNullOrWhiteSpace($s)) { $s = 'page' }
    return $s
}

function Get-PageFileName([string]$Title, [string]$Url) {
    $slug = Get-PageSlug $Title $Url
    $sha = (Get-Sha256Hex $Url).Substring(0, 16)
    return ($slug + '-' + $sha + '.md')
}

function Get-DocumentationPage([string]$u, [string]$Lastmod) {
    $fetchUrl = Resolve-PageFetchUrl $u
    $html = Invoke-DocFetch -uri $fetchUrl -timeoutSec $script:PageTimeoutSec
    $Title = ExtractTitle $html
    $article = ExtractArticle $html
    $md = Build-Markdown -Url $u -Title $Title -ArticleHtml $article
    $imgCount = RelevantImageCount $article

    $fileName = Get-PageFileName $Title $u
    $rel = 'pages/' + $fileName
    $mdPath = Join-Path $script:pagesRoot $fileName
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($mdPath, $md, $utf8NoBom)

    return New-PageEntry -Url $u -Title $Title -Lastmod $Lastmod `
        -MarkdownPathRel $rel -MarkdownSha256 (Get-Sha256Hex $md) `
        -HasImages ($imgCount -gt 0) -ImageCount $imgCount -Status 'ok'
}

function Invoke-DocsCacheBootstrap {
    param(
        [scriptblock]$FetchContent
    )

    $script:FetchContent = $FetchContent
    $scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
    $paths = Get-XrDocumentationCachePaths -CacheRoot $script:ConfiguredCacheRoot
    $script:OutputRoot = $paths.SharedRoot
    $script:cacheRoot = $paths.CacheDirectory
    $script:pagesRoot = $paths.PagesDirectory
    $script:lifecycleRoot = $paths.LifecycleDirectory
    $script:manifestPath = $paths.ManifestPath

    $lockStream = Enter-CacheUpdateLock -LockPath $paths.LockPath -TimeoutSec $script:LockTimeoutSec
    if ($null -eq $lockStream) {
        Write-Host 'STATUS=locked'
        return 6
    }

    try {
        if (-not $script:VerifyOnly) {
            Clear-IncompatibleSourceCache -CacheRoot $script:cacheRoot
            New-Item -ItemType Directory -Force -Path $script:cacheRoot, $script:pagesRoot, $script:lifecycleRoot | Out-Null
        }

    Write-Host '[1/3] Discovering docs pages from sitemap'
    Write-Host ("CACHE_ROOT={0}" -f $script:OutputRoot)
    Write-Host ("SCRIPT_ROOT={0}" -f $scriptRoot)

$current = LoadManifest
$previousGeneratedUtc = Get-ManifestGeneratedUtc
$urlMap = @{}
$discoveryMode = 'live_sitemap'
$manifestGeneratedUtc = $previousGeneratedUtc

if ($script:UseCachedManifest) {
    $discoveryMode = 'cached_manifest_explicit'
    if (-not [string]::IsNullOrWhiteSpace($previousGeneratedUtc)) {
        $manifestGeneratedUtc = $previousGeneratedUtc
    }
    foreach ($k in $current.Keys) {
        $urlMap[$k] = [string](Get-Prop $current[$k] 'lastmod' '')
    }
    Write-Host ("Using cached manifest URLs: {0}" -f $urlMap.Count)
}
else {
    try {
        $parts = @(Get-SitemapParts)
        Write-Host ("Sitemap parts discovered: {0}" -f $parts.Count)
        $urlMap = Get-UrlMap $parts
    }
    catch {
        Write-Warning ("Sitemap discovery failed: {0}" -f $_.Exception.Message)
        if ($current.Count -gt 0) {
            $discoveryMode = 'cached_manifest_fallback'
            if (-not [string]::IsNullOrWhiteSpace($previousGeneratedUtc)) {
                $manifestGeneratedUtc = $previousGeneratedUtc
            }
            Write-Host 'Sitemap fetch failed; falling back to cached manifest URLs'
            foreach ($k in $current.Keys) {
                $urlMap[$k] = [string](Get-Prop $current[$k] 'lastmod' '')
            }
        }
        else {
            Write-Host 'STATUS=hard_failure (discovery failed, no cached URLs)'
            return 1
        }
    }
}

$urls = @($urlMap.Keys | Sort-Object)

if ($script:VerifyOnly) {
    $liveCount = $urls.Count
    $cachedOk = 0
    $cachedFailed = 0
    $missing = 0
    foreach ($u in $urls) {
        if ($current.ContainsKey($u)) {
            $prev = $current[$u]
            $st = Get-Prop $prev 'status' 'ok'
            $mp = Get-Prop $prev 'markdownPath' ''
            $res = Resolve-TextPath $mp
            if (($st -eq 'ok') -and $mp -and (Test-Path $res)) { $cachedOk++ }
            elseif ($st -eq 'failed') { $cachedFailed++; $missing++ }
            else { $missing++ }
        }
        else { $missing++ }
    }
    $complete = ($discoveryMode -eq 'live_sitemap') -and (($missing -eq 0) -and ($cachedFailed -eq 0) -and ($cachedOk -eq $liveCount) -and ($liveCount -gt 0))
    Write-Host ("VERIFY_LIVE_COUNT={0}" -f $liveCount)
    Write-Host ("VERIFY_CACHED_TOTAL={0}" -f $current.Count)
    Write-Host ("VERIFY_CACHED_OK={0}" -f $cachedOk)
    Write-Host ("VERIFY_CACHED_FAILED={0}" -f $cachedFailed)
    Write-Host ("VERIFY_MISSING={0}" -f $missing)
    Write-Host ("VERIFY_COMPLETE={0}" -f $(if ($complete) { 'true' } else { 'false' }))
    Write-Host ("MANIFEST={0}" -f $script:manifestPath)
    if ($discoveryMode -ne 'live_sitemap') { Write-Host 'STATUS=degraded'; return 5 }
    if ($complete) { Write-Host 'STATUS=complete'; return 0 }
    Write-Host 'STATUS=incomplete'
    return 4
}

if ($script:MaxPages -gt 0 -and $urls.Count -gt $script:MaxPages) {
    $urls = $urls[0..($script:MaxPages - 1)]
    Write-Host ("MaxPages limit applied: {0}" -f $script:MaxPages)
}
Write-Host ("XR pages discovered: {0}" -f $urls.Count)

if ($urls.Count -eq 0) {
    Write-Host 'STATUS=hard_failure (no XR page URLs discovered)'
    return 1
}

Write-Host '[2/3] Cache update (incremental)'
$new = @{}
$updated = 0
$reused = 0
$failed = 0
$i = 0

foreach ($u in $urls) {
    $i++
    $Lastmod = $urlMap[$u]
    $need = $true

    if ($current.ContainsKey($u)) {
        $prev = $current[$u]
        $prevStatus = Get-Prop $prev 'status' 'ok'
        $prevLast = Get-Prop $prev 'lastmod' ''
        $prevMdPath = Get-Prop $prev 'markdownPath' ''
        $resolved = Resolve-TextPath $prevMdPath
        if (($prevStatus -eq 'ok') -and (Test-LastmodEqual $prevLast $Lastmod) -and $prevMdPath -and (Test-Path $resolved)) {
            $name = Split-Path -Leaf $resolved
            $rel = 'pages/' + $name
            $new[$u] = New-PageEntry -Url $u `
                -Title (Get-Prop $prev 'title' '') -Lastmod $Lastmod -MarkdownPathRel $rel `
                -MarkdownSha256 (Get-Prop $prev 'markdownSha256' '') `
                -HasImages ([bool](Get-Prop $prev 'hasRelevantImages' $false)) `
                -ImageCount ([int](Get-Prop $prev 'relevantImageCount' 0)) -Status 'ok'
            $reused++
            $need = $false
        }
    }

    if ($need) {
        try {
            $new[$u] = Get-DocumentationPage $u $Lastmod
            $updated++
        }
        catch {
            $failed++
            $previousPage = if ($current.ContainsKey($u)) { $current[$u] } else { $null }
            $previousMarkdownPath = Get-Prop $previousPage 'markdownPath' ''
            if ($previousMarkdownPath -and (Test-Path (Resolve-TextPath $previousMarkdownPath))) {
                $new[$u] = New-PageEntry -Url $u -Title (Get-Prop $previousPage 'title' '') `
                    -Lastmod (Get-Prop $previousPage 'lastmod' '') -MarkdownPathRel $previousMarkdownPath `
                    -MarkdownSha256 (Get-Prop $previousPage 'markdownSha256' '') `
                    -HasImages ([bool](Get-Prop $previousPage 'hasRelevantImages' $false)) `
                    -ImageCount ([int](Get-Prop $previousPage 'relevantImageCount' 0)) -Status 'failed'
            }
            else {
                $new[$u] = New-PageEntry -Url $u -Title '' -Lastmod $Lastmod `
                    -MarkdownPathRel '' -MarkdownSha256 '' -HasImages $false -ImageCount 0 -Status 'failed'
            }
        }
    }

    if (($i % 100) -eq 0) {
        [void](SaveManifest $new $updated $reused $discoveryMode $manifestGeneratedUtc)
        Write-Host ("Progress {0}/{1} (updated={2}, reused={3}, failed={4})" -f $i, $urls.Count, $updated, $reused, $failed)
    }
}

Write-Host '[3/3] Reconciliation pass over failed pages'
$failedUrls = @()
foreach ($k in $new.Keys) {
    if ((Get-Prop $new[$k] 'status' 'ok') -eq 'failed') { $failedUrls += $k }
}
$recovered = 0
foreach ($u in $failedUrls) {
    try {
        $new[$u] = Get-DocumentationPage $u $urlMap[$u]
        $updated++
        $failed--
        $recovered++
    }
    catch {
    }
}
if ($failedUrls.Count -gt 0) {
    Write-Host ("Reconciliation recovered {0}/{1} previously failed pages" -f $recovered, $failedUrls.Count)
}

$pendingFailed = @($new.Keys | Where-Object { (Get-Prop $new[$_] 'status' 'ok') -eq 'failed' }).Count
if (($pendingFailed -eq 0) -and ($discoveryMode -eq 'live_sitemap')) {
    $manifestGeneratedUtc = (Get-Date).ToUniversalTime().ToString('o')
}
$finalFailed = SaveManifest $new $updated $reused $discoveryMode $manifestGeneratedUtc

Write-Host ("CACHE_TOTAL={0}" -f $urls.Count)
Write-Host ("CACHE_UPDATED={0}" -f $updated)
Write-Host ("CACHE_REUSED={0}" -f $reused)
Write-Host ("CACHE_FAILED={0}" -f $finalFailed)

$summaryPath = ''
if ($script:WriteSummary) {
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMdd_HHmmss')
    $summaryPath = Write-LifecycleSummary -LifecycleRoot $script:lifecycleRoot -Stamp $stamp -Lines @(
        "CACHE_TOTAL=$($urls.Count)",
        "CACHE_UPDATED=$updated",
        "CACHE_REUSED=$reused",
        "CACHE_FAILED=$finalFailed",
        "DISCOVERY_MODE=$discoveryMode",
        "GENERATED_UTC=$manifestGeneratedUtc",
        "MANIFEST=$script:manifestPath"
    )
    if ($finalFailed -eq 0) {
        Clear-OldLifecycleSummaries -LifecycleRoot $script:lifecycleRoot
    }
}

Write-Host 'DONE'
if ($script:WriteSummary) {
    Write-Host ("SUMMARY={0}" -f $summaryPath)
}
else {
    Write-Host 'SUMMARY=(not written)'
}
Write-Host ("MANIFEST={0}" -f $script:manifestPath)

if ($finalFailed -gt 0) {
    Write-Host 'STATUS=partial'
    return 3
}
if ($discoveryMode -ne 'live_sitemap') {
    Write-Host 'STATUS=success_degraded'
    return 0
}
Write-Host 'STATUS=success'
return 0
    }
    finally {
        if ($lockStream) { $lockStream.Dispose() }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    exit (Invoke-DocsCacheBootstrap)
}
