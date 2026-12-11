#Requires -Version 7.0
<#
.SYNOPSIS
Apply Windows host dotfiles via chezmoi without clobbering unrelated files or local edits.
Supports dry-run, folded Junction unfolding, legacy symlink detachment, atomic backup, and restore.
#>
[CmdletBinding()]
param(
    [ValidateSet("ava", "kyolim")]
    [string]$HostName,

    [switch]$DryRun,

    [string]$Restore,

    [string]$HomeDir,

    [string]$ConfigFile,

    [string]$PersistentState,

    [string]$CacheDir,

    [string]$ChezmoiBin = "chezmoi"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$HomePath = if ($HomeDir) { [System.IO.Path]::GetFullPath($HomeDir) } else { [System.IO.Path]::GetFullPath($env:USERPROFILE) }

if (-not $HostName -and -not $Restore) {
    # A machine whose hostname differs from its host name is mapped in
    # chezmoi/.chezmoitemplates/host-aliases.json, the same file windows/install.ps1 and
    # chezmoi/.chezmoi.toml.tmpl read.
    $detected = if ($env:TEST_HOST) {
        $env:TEST_HOST.ToLowerInvariant()
    } else {
        ([System.Net.Dns]::GetHostName()).ToLowerInvariant()
    }
    $hostAliasesPath = Join-Path $Root "chezmoi\.chezmoitemplates\host-aliases.json"
    if (Test-Path -LiteralPath $hostAliasesPath) {
        $hostAliases = Get-Content -LiteralPath $hostAliasesPath -Raw | ConvertFrom-Json -AsHashtable
        if ($hostAliases.Contains($detected)) { $detected = $hostAliases[$detected] }
    }
    if ($detected -notin @("ava", "kyolim")) {
        throw "Unsupported Windows host '$detected'. Pass -HostName ava or kyolim."
    }
    $HostName = $detected
}

$LocalPreserved = @{
    ava    = @(".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json")
    kyolim = @(".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json")
}

$StowIgnoredNames = [System.Collections.Generic.HashSet[string]]::new(
    [string[]]@(".stow-local-ignore", "README.md", "DEPENDENCIES.md"),
    [System.StringComparer]::OrdinalIgnoreCase
)

$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

function Normalize-Path([string]$Path) {
    if (-not $Path) { return "" }
    $p = $Path
    if ($p.StartsWith("\\?\")) { $p = $p.Substring(4) }
    $full = [System.IO.Path]::GetFullPath($p)
    return $full.TrimEnd('\', '/')
}

function Normalize-Rel([string]$Rel) {
    return ($Rel -replace '\\', '/').TrimStart('/')
}

function Get-Sha256Hex([byte[]]$Bytes) {
    $hash = [System.Security.Cryptography.SHA256]::HashData($Bytes)
    return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
}

function Test-IsReparsePoint([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $false }
    # Every entry in a OneDrive-synced folder (Known Folder redirect) carries the ReparsePoint bit as a
    # cloud file, so the bit alone cannot tell it from a symlink or Junction. Only a non-empty LinkType is a link.
    return ((($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) -and [bool]$item.LinkType)
}

function Get-RawLinkTarget([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.LinkTarget) { return [string]$item.LinkTarget }
    if ($item.Target) {
        if ($item.Target -is [array]) { return [string]$item.Target[0] }
        return [string]$item.Target
    }
    return $null
}

function Resolve-LinkTargetPath([string]$Path) {
    $raw = Get-RawLinkTarget $Path
    if (-not $raw) { return Normalize-Path $Path }
    $clean = if ($raw.StartsWith("\\?\")) { $raw.Substring(4) } else { $raw }
    if ([System.IO.Path]::IsPathRooted($clean)) {
        return Normalize-Path $clean
    }
    $parent = Split-Path -Parent $Path
    return Normalize-Path (Join-Path $parent $clean)
}

function Invoke-ProcessBytes([string]$FileName, [string[]]$ArgumentList) {
    $cmd = Get-Command $FileName -ErrorAction Stop
    $exe = $cmd.Source
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    if ($exe -match '\.ps1$') {
        $psi.FileName = (Get-Command pwsh).Source
        $psi.ArgumentList.Add("-NoProfile")
        $psi.ArgumentList.Add("-File")
        $psi.ArgumentList.Add($exe)
    } elseif ($exe -match '\.(cmd|bat)$') {
        $psi.FileName = "cmd.exe"
        $psi.ArgumentList.Add("/c")
        $psi.ArgumentList.Add($exe)
    } else {
        $psi.FileName = $exe
    }
    foreach ($a in $ArgumentList) {
        $psi.ArgumentList.Add($a)
    }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $ms = [System.IO.MemoryStream]::new()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $proc.StandardOutput.BaseStream.CopyTo($ms)
    $proc.WaitForExit()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    return [pscustomobject]@{
        ExitCode = $proc.ExitCode
        Bytes    = $ms.ToArray()
        Stderr   = $stderr
    }
}

function Get-ChezmoiBaseArgs([string]$TargetHost, [bool]$IsDryRun) {
    $a = [System.Collections.Generic.List[string]]::new()
    $a.Add("-S"); $a.Add((Join-Path $Root "chezmoi"))
    $a.Add("-D"); $a.Add($HomePath)
    if ($ConfigFile) { $a.Add("-c"); $a.Add($ConfigFile) }
    if ($PersistentState) { $a.Add("--persistent-state"); $a.Add($PersistentState) }
    if ($CacheDir) { $a.Add("--cache"); $a.Add($CacheDir) }
    $a.Add("--override-data"); $a.Add((@{ host = $TargetHost } | ConvertTo-Json -Compress))
    if ($IsDryRun) { $a.Add("--dry-run") }
    return ,$a.ToArray()
}

function Invoke-ChezmoiBytes([string[]]$BaseArgs, [string[]]$ExtraArgs) {
    $all = @($BaseArgs) + @($ExtraArgs)
    $res = Invoke-ProcessBytes -FileName $ChezmoiBin -ArgumentList $all
    if ($res.ExitCode -ne 0) {
        throw "chezmoi failed (exit $($res.ExitCode)): $($res.Stderr.Trim())"
    }
    return $res.Bytes
}

function Invoke-ChezmoiText([string[]]$BaseArgs, [string[]]$ExtraArgs) {
    $bytes = Invoke-ChezmoiBytes -BaseArgs $BaseArgs -ExtraArgs $ExtraArgs
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

function Get-AllowedFoldedTargets([string]$RelDir) {
    $norm = Normalize-Rel $RelDir
    $candidates = switch ($norm.ToLowerInvariant()) {
        "appdata/local/nvim" { @("windows\.config\nvim", "base\.config\nvim") }
        ".claude/rules"      { @("windows\.claude\rules", "base\.claude\rules") }
        ".codex/rules"       { @("windows\.codex\rules", "base\.codex\rules") }
        ".gemini/rules"      { @("windows\.gemini\rules", "base\.gemini\rules") }
        ".config/claude"     { @("base\.config\claude") }
        default              { @() }
    }
    return @($candidates | ForEach-Object { Normalize-Path (Join-Path $Root $_) })
}

function Get-AllowedLegacyFileTargets([string]$RelFile, [string[]]$Packages) {
    $norm = Normalize-Rel $RelFile
    $list = [System.Collections.Generic.List[string]]::new()
    if ($norm -imatch '^AppData/Local/nvim/(.+)$') {
        $sub = $Matches[1] -replace '/', '\'
        foreach ($pkg in @("windows", "base")) {
            $list.Add((Normalize-Path (Join-Path $Root "$pkg\.config\nvim\$sub")))
        }
    } else {
        $winRel = $norm -replace '/', '\'
        foreach ($pkg in $Packages) {
            $list.Add((Normalize-Path (Join-Path $Root "$pkg\$winRel")))
        }
    }
    return ,$list.ToArray()
}

function Find-FoldedDir([string]$FullPath) {
    $rel = Normalize-Rel ([System.IO.Path]::GetRelativePath($HomePath, $FullPath))
    $parts = $rel.Split('/')
    $folded = $null
    for ($i = 1; $i -lt $parts.Length; $i++) {
        $relAnc = ($parts[0..($i - 1)] -join '/')
        $anc = Join-Path $HomePath ($relAnc -replace '/', '\')
        if (Test-IsReparsePoint $anc) {
            if ($null -ne $folded) {
                throw "Linked parent directory: $anc"
            }
            $resolved = Resolve-LinkTargetPath $anc
            $allowed = Get-AllowedFoldedTargets $relAnc
            if ($allowed -and ($allowed | Where-Object { $_ -ieq $resolved })) {
                $folded = $relAnc
            } else {
                throw "Linked parent directory: $anc"
            }
        }
    }
    return $folded
}

function Test-BytesEqual([byte[]]$A, [byte[]]$B) {
    if ($A.Length -ne $B.Length) { return $false }
    for ($i = 0; $i -lt $A.Length; $i++) {
        if ($A[$i] -ne $B[$i]) { return $false }
    }
    return $true
}

function ConvertTo-LfBytes([byte[]]$Bytes) {
    $ms = [System.IO.MemoryStream]::new($Bytes.Length)
    for ($i = 0; $i -lt $Bytes.Length; $i++) {
        if ($Bytes[$i] -eq 13 -and ($i + 1) -lt $Bytes.Length -and $Bytes[$i + 1] -eq 10) {
            continue
        }
        $ms.WriteByte($Bytes[$i])
    }
    return $ms.ToArray()
}

function Test-CleanLegacyRepoFile([string]$ResolvedTarget, [byte[]]$CurrentBytes) {
    $normRoot = Normalize-Path $Root
    $normTgt = Normalize-Path $ResolvedTarget
    if (-not $normTgt.StartsWith($normRoot + "\", [System.StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }
    $relSource = Normalize-Rel ($normTgt.Substring($normRoot.Length + 1))
    $gitRes = Invoke-ProcessBytes -FileName "git" -ArgumentList @("-C", $Root, "show", "HEAD:$relSource")
    if ($gitRes.ExitCode -ne 0) { return $false }
    if (Test-BytesEqual $CurrentBytes $gitRes.Bytes) { return $true }
    if (Test-BytesEqual (ConvertTo-LfBytes $CurrentBytes) (ConvertTo-LfBytes $gitRes.Bytes)) {
        $diffRes = Invoke-ProcessBytes -FileName "git" -ArgumentList @("-C", $Root, "diff", "--quiet", "HEAD", "--", $relSource)
        return ($diffRes.ExitCode -eq 0)
    }
    return $false
}

function Remove-ReparsePointSafe([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer) {
        [System.IO.Directory]::Delete($Path, $false)
    } else {
        [System.IO.File]::Delete($Path)
    }
}

function Copy-FileAtomic([string]$SourceFile, [string]$DestFile) {
    $parent = Split-Path -Parent $DestFile
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $tmp = Join-Path $parent (".tmp-" + [guid]::NewGuid().ToString("N"))
    try {
        [System.IO.File]::Copy($SourceFile, $tmp, $true)
        if (Test-Path -LiteralPath $DestFile) {
            if (Test-IsReparsePoint $DestFile) {
                Remove-ReparsePointSafe $DestFile
            }
        }
        [System.IO.File]::Move($tmp, $DestFile, $true)
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            [System.IO.File]::Delete($tmp)
        }
    }
}

function Invoke-Apply([bool]$IsDryRun, [string]$TargetHost) {
    $baseArgs = Get-ChezmoiBaseArgs -TargetHost $TargetHost -IsDryRun $IsDryRun
    $packages = @($TargetHost, "windows", "base")

    $managedText = Invoke-ChezmoiText -BaseArgs $baseArgs -ExtraArgs @("managed", "--include=files")
    $targets = @($managedText -split "`r?`n" | Where-Object { $_ -ne "" } | ForEach-Object { Normalize-Rel $_ })

    $stateText = Invoke-ChezmoiText -BaseArgs $baseArgs -ExtraArgs @("state", "data")
    $stateObj = if ($stateText.Trim()) { $stateText | ConvertFrom-Json } else { $null }
    $entryState = @{}
    if ($stateObj -and ($stateObj.PSObject.Properties.Name -contains "entryState") -and $stateObj.entryState) {
        foreach ($prop in $stateObj.entryState.PSObject.Properties) {
            $entryState[$prop.Name.ToLowerInvariant()] = ($prop.Value | ConvertFrom-Json)
        }
    }

    $changes = [System.Collections.Generic.List[object]]::new()
    $preserved = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $foldedDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $renderedCache = @{}

    # 1. Check locally preserved paths
    foreach ($name in $LocalPreserved[$TargetHost]) {
        $normName = Normalize-Rel $name
        $path = Join-Path $HomePath ($normName -replace '/', '\')
        $folded = Find-FoldedDir $path
        if ($null -ne $folded) {
            throw "Linked parent directory: $(Split-Path -Parent $path)"
        }
        if ((Test-Path -LiteralPath $path -PathType Leaf) -and -not (Test-IsReparsePoint $path)) {
            $inTargets = $targets -contains $normName
            $differs = $true
            if ($inTargets) {
                $catBytes = Invoke-ChezmoiBytes -BaseArgs $baseArgs -ExtraArgs @("cat", $path)
                $renderedCache[$normName] = $catBytes
                $curBytes = [System.IO.File]::ReadAllBytes($path)
                $differs = -not (Test-BytesEqual $curBytes $catBytes)
            }
            if ($differs) {
                [void]$preserved.Add($normName)
                Write-Output "Preserve local file: $normName"
            }
        }
    }

    # 2. Check all chezmoi-managed targets
    foreach ($name in $targets) {
        if ($preserved.Contains($name)) { continue }
        $path = Join-Path $HomePath ($name -replace '/', '\')
        $folded = Find-FoldedDir $path
        if ($null -ne $folded) { [void]$foldedDirs.Add($folded) }

        $isSym = Test-IsReparsePoint $path
        if ($isSym) {
            $resolved = Resolve-LinkTargetPath $path
            $allowed = Get-AllowedLegacyFileTargets -RelFile $name -Packages $packages
            if (-not ($allowed | Where-Object { $_ -ieq $resolved })) {
                throw "Unexpected link: $name"
            }
        }

        $exists = Test-Path -LiteralPath $path
        if ($exists -and -not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Unexpected file type: $name"
        }

        $catBytes = if ($renderedCache.ContainsKey($name)) {
            $renderedCache[$name]
        } else {
            $b = Invoke-ChezmoiBytes -BaseArgs $baseArgs -ExtraArgs @("cat", $path)
            $renderedCache[$name] = $b
            $b
        }

        $isLegacyLink = $isSym -or ($null -ne $folded)
        $bytesDiffer = $false
        if ($exists) {
            $curBytes = [System.IO.File]::ReadAllBytes($path)
            $bytesDiffer = -not (Test-BytesEqual $curBytes $catBytes)
            if ($bytesDiffer) {
                $cleanLegacy = $false
                if ($isLegacyLink) {
                    $resolvedTarget = if ($isSym) {
                        Resolve-LinkTargetPath $path
                    } else {
                        $fTarget = Resolve-LinkTargetPath (Join-Path $HomePath ($folded -replace '/', '\'))
                        $subRel = $name.Substring($folded.Length + 1) -replace '/', '\'
                        Normalize-Path (Join-Path $fTarget $subRel)
                    }
                    $cleanLegacy = Test-CleanLegacyRepoFile -ResolvedTarget $resolvedTarget -CurrentBytes $curBytes
                }
                $stateKey = ((Normalize-Path $path) -replace '\\', '/').ToLowerInvariant()
                $recorded = if ($entryState.ContainsKey($stateKey)) { $entryState[$stateKey] } else { $null }
                $unchangedSinceApply = (-not $isLegacyLink) -and ($null -ne $recorded) -and ((Get-Sha256Hex $curBytes) -eq $recorded.contentsSHA256)
                if (-not ($cleanLegacy -or $unchangedSinceApply)) {
                    throw "Preserve local change; reconcile before applying: $name"
                }
            }
        }

        if ($isLegacyLink -or -not $exists -or $bytesDiffer) {
            $changes.Add([pscustomobject]@{ Name = $name; Managed = $true })
        }
    }

    # 3. Scan non-managed legacy repo junctions and tracked symlinks to detach cleanly
    $knownNames = [System.Collections.Generic.HashSet[string]]::new([string[]]$targets, [System.StringComparer]::OrdinalIgnoreCase)

    foreach ($knownDir in @("AppData/Local/nvim", ".claude/rules", ".codex/rules", ".gemini/rules", ".config/claude")) {
        $dirPath = Join-Path $HomePath ($knownDir -replace '/', '\')
        if (Test-IsReparsePoint $dirPath) {
            $resolved = Resolve-LinkTargetPath $dirPath
            $allowed = Get-AllowedFoldedTargets $knownDir
            if ($allowed | Where-Object { $_ -ieq $resolved }) {
                [void]$foldedDirs.Add($knownDir)
            }
        }
    }

    foreach ($pkg in $packages) {
        $origin = Join-Path $Root $pkg
        if (-not (Test-Path -LiteralPath $origin)) { continue }
        $gitFiles = Invoke-ProcessBytes -FileName "git" -ArgumentList @("-C", $Root, "ls-files", "-z", "--", $pkg)
        if ($gitFiles.ExitCode -ne 0) { continue }
        $rawList = [System.Text.Encoding]::UTF8.GetString($gitFiles.Bytes) -split "`0"
        foreach ($entry in $rawList) {
            if (-not $entry) { continue }
            $src = Normalize-Path (Join-Path $Root ($entry -replace '/', '\'))
            $relFromPkg = Normalize-Rel ([System.IO.Path]::GetRelativePath($origin, $src))
            $leaf = Split-Path -Leaf $src
            if ($StowIgnoredNames.Contains($leaf)) { continue }
            if ($knownNames.Contains($relFromPkg)) { continue }
            $dest = Join-Path $HomePath ($relFromPkg -replace '/', '\')
            if (Test-IsReparsePoint $dest) {
                $resolved = Resolve-LinkTargetPath $dest
                if ($resolved -ieq $src) {
                    $folded = Find-FoldedDir $dest
                    if ($null -ne $folded) { [void]$foldedDirs.Add($folded) }
                    $changes.Add([pscustomobject]@{ Name = $relFromPkg; Managed = $false })
                    [void]$knownNames.Add($relFromPkg)
                }
            }
        }
    }

    # Special legacy symlink created by old windows/install.ps1: ~/.claude/settings.json -> base/.claude/settings.json
    $claudeSettingsRel = ".claude/settings.json"
    $claudeSettingsPath = Join-Path $HomePath ".claude\settings.json"
    if ((-not $knownNames.Contains($claudeSettingsRel)) -and (Test-IsReparsePoint $claudeSettingsPath)) {
        $resolved = Resolve-LinkTargetPath $claudeSettingsPath
        $legacyBaseSettings = Normalize-Path (Join-Path $Root "base\.claude\settings.json")
        if ($resolved -ieq $legacyBaseSettings) {
            $changes.Add([pscustomobject]@{ Name = $claudeSettingsRel; Managed = $false })
            [void]$knownNames.Add($claudeSettingsRel)
        }
    }

    # Include any non-managed files inside unfolded Junctions so nothing is lost
    foreach ($relDir in ($foldedDirs | Sort-Object)) {
        $rootDir = Join-Path $HomePath ($relDir -replace '/', '\')
        Get-ChildItem -LiteralPath $rootDir -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
            if ($StowIgnoredNames.Contains($_.Name)) { return }
            $cname = Normalize-Rel ([System.IO.Path]::GetRelativePath($HomePath, $_.FullName))
            if (-not $knownNames.Contains($cname)) {
                $changes.Add([pscustomobject]@{ Name = $cname; Managed = $false })
                [void]$knownNames.Add($cname)
            }
        }
    }

    if ($changes.Count -eq 0 -and $foldedDirs.Count -eq 0) {
        Write-Output "$TargetHost dotfiles are up to date"
        return
    }

    Write-Output "$($changes.Count) paths to update"
    if ($IsDryRun) {
        foreach ($relDir in ($foldedDirs | Sort-Object)) {
            Write-Output "[unfold] $relDir"
        }
        foreach ($ch in $changes) {
            Write-Output $ch.Name
        }
        return
    }

    # 4. Create backup and manifest BEFORE modifying home
    $stateDir = Join-Path $HomePath ".local\state\dotfiles-backups"
    if ((Test-Path -LiteralPath $stateDir) -and (Test-IsReparsePoint $stateDir)) {
        throw "Linked backup directory: $stateDir"
    }
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
    $stamp = (Get-Date).ToString("yyyyMMddHHmmss")
    $rand = [guid]::NewGuid().ToString("N").Substring(0, 6)
    $backupDir = Join-Path $stateDir "$TargetHost-$stamp-$rand"
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

    $manifest = [ordered]@{}

    foreach ($name in $preserved) {
        $src = Join-Path $HomePath ($name -replace '/', '\')
        $saved = Join-Path $backupDir ("files\" + ($name -replace '/', '\'))
        New-Item -ItemType Directory -Path (Split-Path -Parent $saved) -Force | Out-Null
        [System.IO.File]::Copy($src, $saved, $true)
    }

    foreach ($relDir in ($foldedDirs | Sort-Object)) {
        $dirPath = Join-Path $HomePath ($relDir -replace '/', '\')
        $item = Get-Item -LiteralPath $dirPath -Force
        $manifest[$relDir] = [ordered]@{
            dir_link  = (Get-RawLinkTarget $dirPath)
            link_type = [string]$item.LinkType
        }
    }

    foreach ($ch in $changes) {
        $name = $ch.Name
        $path = Join-Path $HomePath ($name -replace '/', '\')
        $inFolded = $false
        foreach ($d in $foldedDirs) {
            if ($name.StartsWith($d + "/", [System.StringComparison]::OrdinalIgnoreCase)) {
                $inFolded = $true
                break
            }
        }
        $entry = [ordered]@{}
        if ($inFolded) {
            # Covered by parent dir_link
        } elseif (Test-IsReparsePoint $path) {
            $item = Get-Item -LiteralPath $path -Force
            $entry["link"] = Get-RawLinkTarget $path
            $entry["link_type"] = [string]$item.LinkType
        } elseif (Test-Path -LiteralPath $path -PathType Leaf) {
            $saved = Join-Path $backupDir ("files\" + ($name -replace '/', '\'))
            New-Item -ItemType Directory -Path (Split-Path -Parent $saved) -Force | Out-Null
            [System.IO.File]::Copy($path, $saved, $true)
            $entry["file"] = $true
        }

        if ($ch.Managed) {
            $data = $renderedCache[$name]
        } else {
            $snap = Join-Path $backupDir ("detached\" + ($name -replace '/', '\'))
            New-Item -ItemType Directory -Path (Split-Path -Parent $snap) -Force | Out-Null
            [System.IO.File]::Copy($path, $snap, $true)
            $data = [System.IO.File]::ReadAllBytes($snap)
        }
        $entry["applied_sha256"] = Get-Sha256Hex $data
        $manifest[$name] = $entry
    }

    $manifestJson = $manifest | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText((Join-Path $backupDir "manifest.json"), ($manifestJson -replace "`r`n", "`n") + "`n", $Utf8NoBom)
    Write-Output "Backup: $backupDir"

    # 5. Unfold Junctions into real directories
    foreach ($relDir in ($foldedDirs | Sort-Object)) {
        $dirPath = Join-Path $HomePath ($relDir -replace '/', '\')
        Remove-ReparsePointSafe $dirPath
        New-Item -ItemType Directory -Path $dirPath -Force | Out-Null
    }

    # 6. Place detached files atomically
    foreach ($ch in $changes) {
        if (-not $ch.Managed) {
            $snap = Join-Path $backupDir ("detached\" + ($ch.Name -replace '/', '\'))
            $dest = Join-Path $HomePath ($ch.Name -replace '/', '\')
            Copy-FileAtomic -SourceFile $snap -DestFile $dest
        }
    }

    # 7. Apply managed files individually via chezmoi
    foreach ($ch in $changes) {
        if ($ch.Managed) {
            $dest = Join-Path $HomePath ($ch.Name -replace '/', '\')
            $parent = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
            }
            [void](Invoke-ChezmoiBytes -BaseArgs $baseArgs -ExtraArgs @("--force", "apply", "--exclude=scripts", $dest))
        }
    }
}

function Invoke-Restore([string]$BackupPath) {
    $backupDir = Normalize-Path $BackupPath
    $manifestPath = Join-Path $backupDir "manifest.json"
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        throw "Backup manifest not found: $manifestPath"
    }
    $manifestObj = (Get-Content -LiteralPath $manifestPath -Raw) | ConvertFrom-Json
    $entries = @($manifestObj.PSObject.Properties)

    $dirLinks = @{}
    $restoredDirLinks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($prop in $entries) {
        if ($prop.Value.PSObject.Properties.Name -contains "dir_link") {
            $dirLinks[$prop.Name] = $prop.Value.dir_link
            $p = Join-Path $HomePath ($prop.Name -replace '/', '\')
            if ((Test-IsReparsePoint $p) -and ((Get-RawLinkTarget $p) -ieq $prop.Value.dir_link)) {
                [void]$restoredDirLinks.Add($prop.Name)
            }
        }
    }

    $pending = [System.Collections.Generic.List[object]]::new()
    for ($idx = $entries.Count - 1; $idx -ge 0; $idx--) {
        $name = $entries[$idx].Name
        $orig = $entries[$idx].Value
        $origProps = @($orig.PSObject.Properties.Name)

        if ([System.IO.Path]::IsPathRooted($name) -or ($name -split '[/\\]' -contains '..')) {
            throw "Invalid backup path: $name"
        }
        $insideRestored = $false
        foreach ($d in $restoredDirLinks) {
            if ($name.StartsWith($d + "/", [System.StringComparison]::OrdinalIgnoreCase)) {
                $insideRestored = $true
                break
            }
        }
        if ($insideRestored) { continue }

        $path = Join-Path $HomePath ($name -replace '/', '\')
        $relParent = Split-Path -Parent ($name -replace '/', '\')
        if ($relParent) {
            $parts = $relParent -split '\\'
            for ($i = 0; $i -lt $parts.Length; $i++) {
                $anc = Join-Path $HomePath ($parts[0..$i] -join '\')
                if (Test-IsReparsePoint $anc) {
                    throw "Invalid backup path: $name"
                }
            }
        }

        if ($origProps -contains "dir_link") {
            if ($restoredDirLinks.Contains($name)) { continue }
            if ((Test-Path -LiteralPath $path -PathType Container) -and -not (Test-IsReparsePoint $path)) {
                $allManifestNames = [System.Collections.Generic.HashSet[string]]::new(
                    [string[]]@($entries | ForEach-Object { $_.Name }),
                    [System.StringComparer]::OrdinalIgnoreCase
                )
                Get-ChildItem -LiteralPath $path -Recurse -Force | ForEach-Object {
                    if ((-not $_.PSIsContainer) -or (Test-IsReparsePoint $_.FullName)) {
                        $relChild = Normalize-Rel ([System.IO.Path]::GetRelativePath($HomePath, $_.FullName))
                        if (-not $allManifestNames.Contains($relChild)) {
                            throw "Preserve post-migration file in directory: $relChild"
                        }
                    }
                }
            } elseif (Test-Path -LiteralPath $path) {
                throw "Unexpected file type: $name"
            }
            $pending.Add([pscustomobject]@{ Path = $path; Original = $orig; Props = $origProps; Saved = $null })
            continue
        }

        $saved = Join-Path $backupDir ("files\" + ($name -replace '/', '\'))
        if (($origProps -contains "file") -and -not (Test-Path -LiteralPath $saved -PathType Leaf)) {
            throw "Missing backup file: $name"
        }
        if ((Test-IsReparsePoint $path) -and ($origProps -contains "link") -and ((Get-RawLinkTarget $path) -ieq $orig.link)) {
            continue
        }
        if ((Test-Path -LiteralPath $path -PathType Leaf) -and -not (Test-IsReparsePoint $path)) {
            $curBytes = [System.IO.File]::ReadAllBytes($path)
            if (($origProps -contains "file") -and (Test-BytesEqual $curBytes ([System.IO.File]::ReadAllBytes($saved)))) {
                continue
            }
            if ((Get-Sha256Hex $curBytes) -ne $orig.applied_sha256) {
                throw "Preserve post-migration edits: $name"
            }
        } elseif (Test-Path -LiteralPath $path) {
            throw "Unexpected file type: $name"
        }
        $pending.Add([pscustomobject]@{ Path = $path; Original = $orig; Props = $origProps; Saved = $saved })
    }

    foreach ($op in $pending) {
        $path = $op.Path
        $orig = $op.Original
        $props = $op.Props
        if ($props -contains "dir_link") {
            if ((Test-Path -LiteralPath $path -PathType Container) -and -not (Test-IsReparsePoint $path)) {
                Remove-Item -LiteralPath $path -Recurse -Force
            } elseif (Test-IsReparsePoint $path) {
                Remove-ReparsePointSafe $path
            }
            $linkType = if (($props -contains "link_type") -and $orig.link_type) { $orig.link_type } else { "Junction" }
            New-Item -ItemType $linkType -Path $path -Target $orig.dir_link -Force | Out-Null
        } elseif ($props -contains "file") {
            Copy-FileAtomic -SourceFile $op.Saved -DestFile $path
        } elseif ($props -contains "link") {
            if (Test-Path -LiteralPath $path) {
                if (Test-IsReparsePoint $path) { Remove-ReparsePointSafe $path } else { [System.IO.File]::Delete($path) }
            }
            $linkType = if (($props -contains "link_type") -and $orig.link_type) { $orig.link_type } else { "SymbolicLink" }
            New-Item -ItemType $linkType -Path $path -Target $orig.link -Force | Out-Null
        } else {
            if (Test-Path -LiteralPath $path) {
                if (Test-IsReparsePoint $path) { Remove-ReparsePointSafe $path } else { [System.IO.File]::Delete($path) }
            }
        }
    }
}

if ($Restore) {
    Invoke-Restore -BackupPath $Restore
} else {
    Invoke-Apply -IsDryRun ([bool]$DryRun) -TargetHost $HostName
}
