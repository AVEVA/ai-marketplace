#!/usr/bin/env pwsh
# Copyright (c) AVEVA.
# SPDX-License-Identifier: MIT
#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$ProjectRoot,
    [string[]]$ChangedPath = @(),
    [switch]$AllProjectFiles,
    [string]$XrBundleRoot,
    [switch]$SkipXrsCompilation,
    [string]$ReportPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Errors = [System.Collections.Generic.List[object]]::new()
$script:Warnings = [System.Collections.Generic.List[object]]::new()
$script:ValidationIsInconclusive = $false
$changedPathWasProvided = $PSBoundParameters.ContainsKey('ChangedPath')
$changedPaths = @($ChangedPath)

function Add-ValidationError {
    param(
        [string]$Path,
        [string]$Message
    )

    $script:Errors.Add([pscustomobject]@{
        Path    = $Path
        Message = $Message
    })
}

function Add-ValidationWarning {
    param(
        [string]$Path,
        [string]$Message
    )

    $script:Warnings.Add([pscustomobject]@{
        Path    = $Path
        Message = $Message
    })
}

function Add-InconclusiveValidationWarning {
    param(
        [string]$Path,
        [string]$Message
    )

    $script:ValidationIsInconclusive = $true
    Add-ValidationWarning -Path $Path -Message $Message
}

function Test-PathWithinRoot {
    param(
        [string]$Path,
        [string]$Root
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $rootWithSeparator = $fullRoot + [System.IO.Path]::DirectorySeparatorChar
    $comparisonType = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    return $fullPath.Equals($fullRoot, $comparisonType) -or
        $fullPath.StartsWith($rootWithSeparator, $comparisonType)
}

function Test-ExactCasePath {
    param(
        [string]$Path,
        [string]$Root
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $rootWithSeparator = $fullRoot + [System.IO.Path]::DirectorySeparatorChar
    $comparisonType = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    if (-not ($fullPath.Equals($fullRoot, $comparisonType) -or $fullPath.StartsWith($rootWithSeparator, $comparisonType))) {
        return $false
    }

    $relativePath = $fullPath.Substring($fullRoot.Length).Trim([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    if ([string]::IsNullOrWhiteSpace($relativePath)) {
        return $true
    }

    $currentDirectory = $fullRoot
    foreach ($segment in $relativePath.Split([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)) {
        $actualNames = [System.IO.Directory]::EnumerateFileSystemEntries($currentDirectory) | ForEach-Object { [System.IO.Path]::GetFileName($_) }
        if (-not ($actualNames -ccontains $segment)) {
            return $false
        }

        $currentDirectory = Join-Path $currentDirectory $segment
    }

    return $true
}

function Get-XmlDocument {
    param([string]$Path)

    $settings = [System.Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $document = [System.Xml.XmlDocument]::new()
    $document.XmlResolver = $null
    $reader = $null

    try {
        $reader = [System.Xml.XmlReader]::Create($Path, $settings)
        $document.Load($reader)
        return $document
    }
    finally {
        if ($null -ne $reader) {
            $reader.Dispose()
        }
    }
}

function Normalize-RelativeProjectPath {
    param([string]$Path)

    return $Path.Replace('\', [string][System.IO.Path]::DirectorySeparatorChar).Replace('/', [string][System.IO.Path]::DirectorySeparatorChar)
}

function Resolve-CliPath([string]$Path) {
    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $PWD.Path $Path))
}

function Write-ValidationReport {
    param(
        [object]$Report,
        [string]$Path
    )

    $resolvedReportPath = Resolve-CliPath $Path
    $reportDirectory = Split-Path -Parent $resolvedReportPath
    if (-not [string]::IsNullOrWhiteSpace($reportDirectory)) {
        New-Item -ItemType Directory -Force -Path $reportDirectory | Out-Null
    }

    $Report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $resolvedReportPath -Encoding UTF8
    return $resolvedReportPath
}

function New-ValidationResult {
    param(
        [string]$Status,
        [string]$ResolvedProjectRoot,
        [string]$FrameworkVersion,
        [bool]$ValidateAll,
        [object[]]$XmlCheckedPaths,
        [object[]]$XrsPaths,
        [string]$XrsValidationState,
        [string]$CompilerAssemblyPath
    )

    return [ordered]@{
        status             = $Status
        projectRoot        = $ResolvedProjectRoot
        frameworkVersion   = $FrameworkVersion
        scope              = if ($ValidateAll) { 'all-project-source-files' } else { 'changed-files' }
        xmlChecked         = $XmlCheckedPaths.Count
        xrsChecked         = $XrsPaths.Count
        xrsValidation      = $XrsValidationState
        compilerAssembly   = $CompilerAssemblyPath
        errors             = @($script:Errors)
        warnings           = @($script:Warnings)
    }
}

function Resolve-ChangedPath {
    param([string]$Path)

    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    return Resolve-CliPath (Normalize-RelativeProjectPath -Path $Path)
}

function Resolve-ProjectPath {
    param(
        [string]$Path,
        [string]$BasePath,
        [string]$Root
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return ''
    }

    try {
        $resolvedPath = if ([System.IO.Path]::IsPathRooted($Path)) {
            [System.IO.Path]::GetFullPath($Path)
        }
        else {
            $normalizedPath = Normalize-RelativeProjectPath -Path $Path
            [System.IO.Path]::GetFullPath((Join-Path $BasePath $normalizedPath))
        }
    }
    catch {
        return ''
    }

    if (-not (Test-PathWithinRoot -Path $resolvedPath -Root $Root)) {
        return ''
    }

    return $resolvedPath
}

function Add-FileToSet {
    param(
        [System.Collections.Generic.HashSet[string]]$FileSet,
        [string]$Path,
        [string]$Root
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Add-ValidationError -Path $Path -Message 'The changed project file does not exist.'
        return
    }

    if (-not (Test-PathWithinRoot -Path $Path -Root $Root)) {
        Add-ValidationError -Path $Path -Message 'The changed project file is outside the project root.'
        return
    }

    $extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    $fileName = [System.IO.Path]::GetFileName($Path)
    if ($extension -in @('.xml', '.xrs') -or $fileName -in @('project.manifest', 'project.mwprj')) {
        [void]$FileSet.Add([System.IO.Path]::GetFullPath($Path))
    }
}

function Get-XrBundleRoots {
    param([string]$ConfiguredRoot)

    $roots = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($ConfiguredRoot)) {
        $configuredPath = Resolve-CliPath $ConfiguredRoot
        if (Test-BundleRuntimePathExists -BundleRoot $configuredPath) { return @($configuredPath) }
        return @()
    }
    if (-not [string]::IsNullOrWhiteSpace($env:XR_BUNDLE_ROOT)) {
        $roots.Add((Resolve-CliPath $env:XR_BUNDLE_ROOT))
    }

    if ($IsWindows) {
        $roots.Add((Join-Path 'C:\' 'AVEVA' 'XR' 'Bundle'))
    }
    foreach ($drive in Get-PSDrive -PSProvider FileSystem) {
        $roots.Add((Join-Path (Join-Path (Join-Path $drive.Root 'AVEVA') 'XR') 'Bundle'))
    }

    return @($roots | Where-Object { Test-BundleRuntimePathExists -BundleRoot $_ } | Select-Object -Unique)
}

function Test-BundleRuntimePathExists {
    param([string]$BundleRoot)

    try {
        return Test-Path -LiteralPath (Join-Path $BundleRoot 'Runtime') -PathType Container
    }
    catch {
        return $false
    }
}

function Resolve-XrsCompilerAssembly {
    param(
        [string]$FrameworkVersion,
        [string]$ConfiguredRoot
    )

    if ($FrameworkVersion -notmatch '^\d+\.\d+\.\d+\.\d+$') {
        return $null
    }

    foreach ($bundleRoot in Get-XrBundleRoots -ConfiguredRoot $ConfiguredRoot) {
        $runtimeRoot = Join-Path $bundleRoot 'Runtime'
        $candidate = [System.IO.Path]::GetFullPath((Join-Path (Join-Path (Join-Path (Join-Path $runtimeRoot "XR_$FrameworkVersion") 'Apps') 'xrviewer') 'FTSceneManager.dll'))
        if (-not (Test-PathWithinRoot -Path $candidate -Root $runtimeRoot)) {
            continue
        }

        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $candidate
        }
    }

    return $null
}

function Get-LogicRoot {
    param(
        [string]$SourcePath,
        [string]$Root
    )

    $currentDirectory = Split-Path -Parent $SourcePath
    while (-not [string]::IsNullOrWhiteSpace($currentDirectory) -and (Test-PathWithinRoot -Path $currentDirectory -Root $Root)) {
        if ([System.IO.Path]::GetFileName($currentDirectory).Equals('Logic', [System.StringComparison]::Ordinal)) {
            return $currentDirectory
        }

        $parentDirectory = Split-Path -Parent $currentDirectory
        if ($parentDirectory.Equals($currentDirectory, [System.StringComparison]::Ordinal)) {
            break
        }
        $currentDirectory = $parentDirectory
    }

    return $null
}

function Get-XmlNodeValue {
    param(
        [System.Xml.XmlNode]$Node,
        [string]$Name
    )

    if ($null -eq $Node -or [string]::IsNullOrWhiteSpace($Name)) {
        return ''
    }

    $attribute = $Node.Attributes[$Name]
    if ($null -ne $attribute -and -not [string]::IsNullOrWhiteSpace($attribute.Value)) {
        return $attribute.Value
    }

    $directChild = $Node.SelectSingleNode("*[local-name()='$Name']")
    if ($null -ne $directChild) {
        $directChildValueAttribute = $directChild.Attributes['value']
        if ($null -ne $directChildValueAttribute -and -not [string]::IsNullOrWhiteSpace($directChildValueAttribute.Value)) {
            return $directChildValueAttribute.Value
        }

        if (-not [string]::IsNullOrWhiteSpace($directChild.InnerText)) {
            return $directChild.InnerText
        }
    }

    $itemChild = $Node.SelectSingleNode("*[local-name()='item'][@name='$Name']")
    if ($null -ne $itemChild) {
        $itemValueAttribute = $itemChild.Attributes['value']
        if ($null -ne $itemValueAttribute -and -not [string]::IsNullOrWhiteSpace($itemValueAttribute.Value)) {
            return $itemValueAttribute.Value
        }

        if (-not [string]::IsNullOrWhiteSpace($itemChild.InnerText)) {
            return $itemChild.InnerText
        }
    }

    return ''
}

function Get-ConfigStructItemValue {
    param(
        [System.Xml.XmlDocument]$Document,
        [string]$StructName,
        [string]$ItemName
    )

    if ($null -eq $Document) {
        return ''
    }

    $structNode = $Document.SelectSingleNode("/*[local-name()='config']/*[local-name()='struct'][@name='$StructName']")
    if ($null -eq $structNode) {
        return ''
    }

    return Get-XmlNodeValue -Node $structNode -Name $ItemName
}

function Test-IsFtXmlDocument {
    param([System.Xml.XmlDocument]$Document)

    return ($null -ne $Document) -and
        ($null -ne $Document.DocumentElement) -and
        $Document.DocumentElement.LocalName.Equals('ft', [System.StringComparison]::Ordinal)
}

function Test-RequiredResolvedFile {
    param(
        [string]$Value,
        [string]$BasePath,
        [string]$Root,
        [string]$SourcePath,
        [string]$PropertyName
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        Add-ValidationError -Path $SourcePath -Message "The required $PropertyName value is missing."
        return ''
    }

    $resolvedPath = Resolve-ProjectPath -Path $Value -BasePath $BasePath -Root $Root
    if ([string]::IsNullOrWhiteSpace($resolvedPath)) {
        Add-ValidationError -Path $SourcePath -Message "The required $PropertyName path '$Value' must resolve within the project root."
        return ''
    }

    if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf)) {
        Add-ValidationError -Path $SourcePath -Message "The required $PropertyName path '$Value' does not resolve to a file."
        return ''
    }

    return $resolvedPath
}

function Get-LocalIncludeTargets {
    param(
        [System.Xml.XmlDocument]$Document,
        [string]$SourcePath,
        [string]$Root
    )

    $includeTargets = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-IsFtXmlDocument -Document $Document)) {
        return @($includeTargets)
    }

    $includeNodes = $Document.SelectNodes('//*[local-name()="include"][@name]')
    foreach ($includeNode in $includeNodes) {
        $includeName = $includeNode.GetAttribute('name')
        if ([string]::IsNullOrWhiteSpace($includeName)) {
            continue
        }

        if ($includeName.Contains('[') -or $includeName.Contains('@')) {
            Add-InconclusiveValidationWarning -Path $SourcePath -Message "Local include '$includeName' uses runtime expression syntax and could not be statically resolved."
            continue
        }

        if ([System.IO.Path]::IsPathRooted($includeName)) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' must be a path relative to the logic root."
            continue
        }

        $extension = [System.IO.Path]::GetExtension($includeName).ToLowerInvariant()
        if ($extension -notin @('.xml', '.xrs')) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' must reference a .xml or .xrs file."
            continue
        }

        $logicRoot = Get-LogicRoot -SourcePath $SourcePath -Root $Root
        if ([string]::IsNullOrWhiteSpace($logicRoot)) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' could not be validated because the runtime logic root was not found."
            continue
        }

        $resolvedIncludePath = [System.IO.Path]::GetFullPath((Join-Path $logicRoot (Normalize-RelativeProjectPath -Path $includeName)))
        if (-not (Test-PathWithinRoot -Path $resolvedIncludePath -Root $logicRoot)) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' must resolve beneath the runtime logic root."
            continue
        }

        if (-not (Test-PathWithinRoot -Path $resolvedIncludePath -Root $Root)) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' must resolve within the project root."
            continue
        }

        if (-not (Test-Path -LiteralPath $resolvedIncludePath -PathType Leaf)) {
            if ($includeNode.GetAttribute('mandatory') -ieq 'false') {
                continue
            }
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' does not resolve to a file."
            continue
        }

        if (-not (Test-ExactCasePath -Path $resolvedIncludePath -Root $logicRoot)) {
            Add-ValidationError -Path $SourcePath -Message "Local include '$includeName' does not match the on-disk file name casing exactly; case-sensitive runtime targets will fail to resolve it."
            continue
        }

        $includeTargets.Add($resolvedIncludePath)
    }

    return @($includeTargets)
}

function Invoke-PendingXmlValidation {
    param(
        [System.Collections.Generic.Queue[string]]$PendingXmlPaths,
        [hashtable]$XmlDocuments,
        [System.Collections.Generic.HashSet[string]]$FilesToValidate,
        [System.Collections.Generic.HashSet[string]]$QueuedXmlPaths,
        [hashtable]$IncludeGraph,
        [string]$Root
    )

    while ($PendingXmlPaths.Count -gt 0) {
        $xmlPath = $PendingXmlPaths.Dequeue()
        try {
            $XmlDocuments[$xmlPath] = Get-XmlDocument -Path $xmlPath
            $includeTargets = @(Get-LocalIncludeTargets -Document $XmlDocuments[$xmlPath] -SourcePath $xmlPath -Root $Root)
            if (Test-IsFtXmlDocument -Document $XmlDocuments[$xmlPath]) {
                $IncludeGraph[$xmlPath] = @($includeTargets | Where-Object { [System.IO.Path]::GetExtension($_).ToLowerInvariant() -eq '.xml' })
            }
            foreach ($includePath in $includeTargets) {
                Add-FileToSet -FileSet $FilesToValidate -Path $includePath -Root $Root
                if ([System.IO.Path]::GetExtension($includePath).ToLowerInvariant() -eq '.xml' -and $QueuedXmlPaths.Add($includePath)) {
                    $PendingXmlPaths.Enqueue($includePath)
                }
            }
        }
        catch [System.Xml.XmlException] {
            Add-ValidationError -Path $xmlPath -Message ("XML parse error at line {0}, position {1}: {2}" -f $_.Exception.LineNumber, $_.Exception.LinePosition, $_.Exception.Message)
        }
        catch {
            Add-ValidationError -Path $xmlPath -Message ("XML validation error: {0}" -f $_.Exception.Message)
        }
    }
}

function Test-XmlIncludeCycles {
    param([hashtable]$IncludeGraph)

    $visitedPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $activePathIndex = @{}
    $activePathStack = [System.Collections.Generic.List[string]]::new()
    $reportedCycles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

    function Visit-XmlIncludePath {
        param([string]$Path)

        [void]$visitedPaths.Add($Path)
        $activePathIndex[$Path] = $activePathStack.Count
        $activePathStack.Add($Path)

        foreach ($includePath in @($IncludeGraph[$Path])) {
            if (-not $IncludeGraph.ContainsKey($includePath)) {
                continue
            }

            if ($activePathIndex.ContainsKey($includePath)) {
                $cycleStartIndex = [int]$activePathIndex[$includePath]
                $cyclePath = [System.Collections.Generic.List[string]]::new()
                for ($index = $cycleStartIndex; $index -lt $activePathStack.Count; $index++) {
                    $cyclePath.Add($activePathStack[$index])
                }
                $cyclePath.Add($includePath)

                $cycleKey = $cyclePath -join '|'
                if ($reportedCycles.Add($cycleKey)) {
                    $cycleDescription = ($cyclePath | ForEach-Object { [System.IO.Path]::GetFileName($_) }) -join ' -> '
                    Add-ValidationError -Path $Path -Message "Local include cycle detected: $cycleDescription."
                }

                continue
            }

            if (-not $visitedPaths.Contains($includePath)) {
                Visit-XmlIncludePath -Path $includePath
            }
        }

        $activePathStack.RemoveAt($activePathStack.Count - 1)
        $activePathIndex.Remove($Path) | Out-Null
    }

    foreach ($xmlPath in @($IncludeGraph.Keys | Sort-Object)) {
        if (-not $visitedPaths.Contains($xmlPath)) {
            Visit-XmlIncludePath -Path $xmlPath
        }
    }
}

try {
    $resolvedProjectRoot = Resolve-CliPath $ProjectRoot
    if (-not (Test-Path -LiteralPath $resolvedProjectRoot -PathType Container)) {
        throw "Project root does not exist: $resolvedProjectRoot"
    }

    $requiredProjectFiles = @('project.manifest', 'project.mwprj')
    foreach ($requiredFile in $requiredProjectFiles) {
        $requiredPath = Join-Path $resolvedProjectRoot $requiredFile
        if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
            Add-ValidationError -Path $requiredPath -Message 'Required project file is missing.'
        }
    }

    $filesToValidate = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($requiredFile in $requiredProjectFiles) {
        Add-FileToSet -FileSet $filesToValidate -Path (Join-Path $resolvedProjectRoot $requiredFile) -Root $resolvedProjectRoot
    }

    $validateAll = $AllProjectFiles -or ((-not $changedPathWasProvided) -and $changedPaths.Count -eq 0)
    if ($validateAll) {
        foreach ($file in Get-ChildItem -LiteralPath $resolvedProjectRoot -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -in @('.xml', '.xrs') }) {
            [void]$filesToValidate.Add($file.FullName)
        }
    }
    else {
        foreach ($changed in $changedPaths) {
            $changedFullPath = Resolve-ChangedPath -Path $changed
            if (-not (Test-PathWithinRoot -Path $changedFullPath -Root $resolvedProjectRoot)) {
                Add-ValidationError -Path $changedFullPath -Message 'The changed project path is outside the project root.'
                continue
            }
            if (Test-Path -LiteralPath $changedFullPath -PathType Container) {
                foreach ($file in Get-ChildItem -LiteralPath $changedFullPath -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -in @('.xml', '.xrs') }) {
                    Add-FileToSet -FileSet $filesToValidate -Path $file.FullName -Root $resolvedProjectRoot
                }
            }
            else {
                Add-FileToSet -FileSet $filesToValidate -Path $changedFullPath -Root $resolvedProjectRoot
            }
        }
    }

    $xmlDocuments = @{}
    $queuedXmlPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $pendingXmlPaths = [System.Collections.Generic.Queue[string]]::new()
    $includeGraph = @{}
    $xmlPaths = @($filesToValidate | Where-Object {
            $extension = [System.IO.Path]::GetExtension($_).ToLowerInvariant()
            $fileName = [System.IO.Path]::GetFileName($_)
            $extension -eq '.xml' -or $fileName -in @('project.manifest', 'project.mwprj')
        } | Sort-Object)

    foreach ($xmlPath in $xmlPaths) {
        if ($queuedXmlPaths.Add($xmlPath)) {
            $pendingXmlPaths.Enqueue($xmlPath)
        }
    }

    Invoke-PendingXmlValidation -PendingXmlPaths $pendingXmlPaths -XmlDocuments $xmlDocuments -FilesToValidate $filesToValidate -QueuedXmlPaths $queuedXmlPaths -IncludeGraph $includeGraph -Root $resolvedProjectRoot

    $manifestPath = Join-Path $resolvedProjectRoot 'project.manifest'
    $frameworkVersion = $null
    if ($xmlDocuments.ContainsKey($manifestPath)) {
        $frameworkNode = $xmlDocuments[$manifestPath].SelectSingleNode('/Project/Framework')
        if ($null -eq $frameworkNode -or [string]::IsNullOrWhiteSpace($frameworkNode.GetAttribute('currentVersion'))) {
            Add-ValidationError -Path $manifestPath -Message 'The project manifest does not define Framework currentVersion.'
        }
        elseif ($frameworkNode.GetAttribute('currentVersion') -notmatch '^\d+\.\d+\.\d+\.\d+$') {
            Add-ValidationError -Path $manifestPath -Message "The project manifest Framework currentVersion '$($frameworkNode.GetAttribute('currentVersion'))' must be a four-part numeric version."
        }
        else {
            $frameworkVersion = $frameworkNode.GetAttribute('currentVersion')
        }
    }

    $mwprjPath = Join-Path $resolvedProjectRoot 'project.mwprj'
    $renderSetupPath = ''
    if ($xmlDocuments.ContainsKey($mwprjPath)) {
        $projectNode = $xmlDocuments[$mwprjPath].SelectSingleNode('/*[local-name()="project"]')
        $currentRunCfg = Get-XmlNodeValue -Node $projectNode -Name 'currentRunCfg'
        $runConfigNode = $null
        $engineConfigPath = ''
        $runConfigComparisonType = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }

        if ([string]::IsNullOrWhiteSpace($currentRunCfg)) {
            Add-ValidationError -Path $mwprjPath -Message 'The project metadata does not define currentRunCfg.'
        }
        else {
            $runConfigNode = @($xmlDocuments[$mwprjPath].SelectNodes('//*[local-name()="runcfg"][@name]') | Where-Object {
                    $_.GetAttribute('name').Equals($currentRunCfg, $runConfigComparisonType)
                })

            if ($runConfigNode.Count -eq 0) {
                Add-ValidationError -Path $mwprjPath -Message "The currentRunCfg '$currentRunCfg' does not resolve to a runcfg entry."
            }
            elseif ($runConfigNode.Count -gt 1) {
                Add-ValidationError -Path $mwprjPath -Message "The currentRunCfg '$currentRunCfg' resolves to multiple runcfg entries; each runcfg name must be unique."
            }
            else {
                $engineConfigPath = Test-RequiredResolvedFile -Value (Get-XmlNodeValue -Node $runConfigNode[0] -Name 'engineConfig') `
                    -BasePath (Split-Path -Parent $mwprjPath) `
                    -Root $resolvedProjectRoot `
                    -SourcePath $mwprjPath `
                    -PropertyName 'engineConfig'
            }
        }

        if (-not [string]::IsNullOrWhiteSpace($engineConfigPath)) {
            Add-FileToSet -FileSet $filesToValidate -Path $engineConfigPath -Root $resolvedProjectRoot
            try {
                $engineConfigDocument = Get-XmlDocument -Path $engineConfigPath
                $sceneLogicPath = Test-RequiredResolvedFile -Value (Get-ConfigStructItemValue -Document $engineConfigDocument -StructName 'Scene' -ItemName 'logic') `
                    -BasePath (Split-Path -Parent $engineConfigPath) `
                    -Root $resolvedProjectRoot `
                    -SourcePath $engineConfigPath `
                    -PropertyName 'Scene.logic'
                $renderSetupPath = Test-RequiredResolvedFile -Value (Get-ConfigStructItemValue -Document $engineConfigDocument -StructName 'Graphics' -ItemName 'renderSetupFilePath') `
                    -BasePath (Split-Path -Parent $engineConfigPath) `
                    -Root $resolvedProjectRoot `
                    -SourcePath $engineConfigPath `
                    -PropertyName 'Graphics.renderSetupFilePath'

                if (-not [string]::IsNullOrWhiteSpace($sceneLogicPath) -and -not $xmlDocuments.ContainsKey($sceneLogicPath)) {
                    Add-FileToSet -FileSet $filesToValidate -Path $sceneLogicPath -Root $resolvedProjectRoot
                    if ($queuedXmlPaths.Add($sceneLogicPath)) {
                        $pendingXmlPaths.Enqueue($sceneLogicPath)
                    }
                }

                if (-not [string]::IsNullOrWhiteSpace($renderSetupPath) -and -not $xmlDocuments.ContainsKey($renderSetupPath)) {
                    Add-FileToSet -FileSet $filesToValidate -Path $renderSetupPath -Root $resolvedProjectRoot
                    if ($queuedXmlPaths.Add($renderSetupPath)) {
                        $pendingXmlPaths.Enqueue($renderSetupPath)
                    }
                }
            }
            catch [System.Xml.XmlException] {
                Add-ValidationError -Path $engineConfigPath -Message ("XML parse error at line {0}, position {1}: {2}" -f $_.Exception.LineNumber, $_.Exception.LinePosition, $_.Exception.Message)
            }
            catch {
                Add-ValidationError -Path $engineConfigPath -Message ("XML validation error: {0}" -f $_.Exception.Message)
            }
        }
    }

    Invoke-PendingXmlValidation -PendingXmlPaths $pendingXmlPaths -XmlDocuments $xmlDocuments -FilesToValidate $filesToValidate -QueuedXmlPaths $queuedXmlPaths -IncludeGraph $includeGraph -Root $resolvedProjectRoot

    if (-not [string]::IsNullOrWhiteSpace($renderSetupPath) -and $xmlDocuments.ContainsKey($renderSetupPath)) {
        $renderSetupNode = $xmlDocuments[$renderSetupPath].SelectSingleNode('/*[local-name()="renderSetup"]')
        if ($null -eq $renderSetupNode) {
            Add-ValidationError -Path $renderSetupPath -Message 'The referenced render setup XML must use a renderSetup root element.'
        }
    }

    Test-XmlIncludeCycles -IncludeGraph $includeGraph

    $xmlCheckedPaths = @($filesToValidate | Where-Object {
            $extension = [System.IO.Path]::GetExtension($_).ToLowerInvariant()
            $fileName = [System.IO.Path]::GetFileName($_)
            $extension -eq '.xml' -or $fileName -in @('project.manifest', 'project.mwprj')
        } | Sort-Object)
    $xrsPaths = @($filesToValidate | Where-Object { [System.IO.Path]::GetExtension($_).ToLowerInvariant() -eq '.xrs' } | Sort-Object)
    $xrsValidationState = if ($SkipXrsCompilation) { 'skipped' } else { 'not-required' }
    $compilerAssemblyPath = $null
    if ($xrsPaths.Count -gt 0 -and -not $SkipXrsCompilation -and -not [string]::IsNullOrWhiteSpace($frameworkVersion)) {
        $compilerAssemblyPath = Resolve-XrsCompilerAssembly -FrameworkVersion $frameworkVersion -ConfiguredRoot $XrBundleRoot
        if ($null -eq $compilerAssemblyPath) {
            $xrsValidationState = 'unavailable'
            Add-ValidationWarning -Path $manifestPath -Message "The exact Framework runtime $frameworkVersion does not expose FTSceneManager.dll for XRS static validation."
        }
        else {
            try {
                $assembly = [System.Reflection.Assembly]::LoadFrom($compilerAssemblyPath)
                $runtimeType = $assembly.GetType('studioft.xrs.Runtime', $false)
                if ($null -eq $runtimeType) {
                    throw 'FTSceneManager.dll does not expose studioft.xrs.Runtime.'
                }

                $xrsCompileFailed = $false
                foreach ($xrsPath in $xrsPaths) {
                    $runtime = [System.Activator]::CreateInstance($runtimeType)
                    $stream = $null
                    try {
                        $stream = [System.IO.File]::OpenRead($xrsPath)
                        $runtime.AddMethodsFromStream($xrsPath, $stream)
                    }
                    catch {
                        $xrsCompileFailed = $true
                        Add-ValidationError -Path $xrsPath -Message ("XRS compile error: {0}" -f $_.Exception.Message)
                    }
                    finally {
                        if ($null -ne $stream) {
                            $stream.Dispose()
                        }
                    }
                }

                $xrsValidationState = if ($xrsCompileFailed) { 'failed' } else { 'completed' }
            }
            catch {
                $xrsValidationState = 'unavailable'
                Add-ValidationWarning -Path $compilerAssemblyPath -Message ("Unable to load the deployed XRS compiler: {0}" -f $_.Exception.Message)
            }
        }
    }

    $status = if ($script:Errors.Count -gt 0) { 'failed' } elseif (($xrsPaths.Count -gt 0 -and $xrsValidationState -eq 'skipped') -or $xrsValidationState -eq 'unavailable' -or $script:ValidationIsInconclusive) { 'inconclusive' } else { 'success' }
    $result = New-ValidationResult -Status $status `
        -ResolvedProjectRoot $resolvedProjectRoot `
        -FrameworkVersion $frameworkVersion `
        -ValidateAll $validateAll `
        -XmlCheckedPaths $xmlCheckedPaths `
        -XrsPaths $xrsPaths `
        -XrsValidationState $xrsValidationState `
        -CompilerAssemblyPath $compilerAssemblyPath

    if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
        try {
            $resolvedReportPath = Write-ValidationReport -Report $result -Path $ReportPath
            Write-Output "REPORT_PATH=$resolvedReportPath"
        }
        catch {
            Add-ValidationWarning -Path $ReportPath -Message ("Unable to write validation report: {0}" -f $_.Exception.Message)
            $result = New-ValidationResult -Status $status `
                -ResolvedProjectRoot $resolvedProjectRoot `
                -FrameworkVersion $frameworkVersion `
                -ValidateAll $validateAll `
                -XmlCheckedPaths $xmlCheckedPaths `
                -XrsPaths $xrsPaths `
                -XrsValidationState $xrsValidationState `
                -CompilerAssemblyPath $compilerAssemblyPath
        }
    }

    Write-Output "STATUS=$status"
    Write-Output "SCOPE=$($result.scope)"
    Write-Output "XML_CHECKED=$($result.xmlChecked)"
    Write-Output "XRS_CHECKED=$($result.xrsChecked)"
    Write-Output "XRS_VALIDATION=$($result.xrsValidation)"
    Write-Output "ERROR_COUNT=$($script:Errors.Count)"
    Write-Output "WARNING_COUNT=$($script:Warnings.Count)"

    foreach ($validationError in $script:Errors) {
        Write-Output "ERROR=$($validationError.Path): $($validationError.Message)"
    }
    foreach ($warning in $script:Warnings) {
        Write-Output "WARNING=$($warning.Path): $($warning.Message)"
    }

    if ($status -eq 'failed') {
        exit 1
    }
    if ($status -eq 'inconclusive') {
        exit 2
    }
}
catch {
    if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
        try {
            $resolvedReportPath = Write-ValidationReport -Report ([ordered]@{
                    status             = 'failed'
                    projectRoot        = $null
                    frameworkVersion   = $null
                    scope              = if ($AllProjectFiles) { 'all-project-source-files' } else { 'changed-files' }
                    xmlChecked         = 0
                    xrsChecked         = 0
                    xrsValidation      = 'skipped'
                    compilerAssembly   = $null
                    errors             = @([pscustomobject]@{
                            Path    = ''
                            Message = "Validation setup error: $($_.Exception.Message)"
                        })
                    warnings           = @($script:Warnings)
                }) -Path $ReportPath
            Write-Output "REPORT_PATH=$resolvedReportPath"
        }
        catch {
        }
    }

    Write-Output 'STATUS=failed'
    Write-Output "ERROR=Validation setup error: $($_.Exception.Message)"
    exit 1
}