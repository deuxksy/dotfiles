#Requires -Version 7.0
<#
.SYNOPSIS
Isolated regression test suite for Windows chezmoi migration (ava, kyolim) and non-regression for POSIX hosts.
#>
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Worker = Join-Path $Repo "scripts\windows-dotfiles.ps1"
$Install = Join-Path $Repo "windows\install.ps1"
$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$Sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ("chezmoi-win-test-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $Sandbox -Force | Out-Null

function Assert-True([bool]$Cond, [string]$Msg) {
    if (-not $Cond) { throw "ASSERT FAILED: $Msg" }
}

function Assert-BytesEqual([string]$FileA, [string]$FileB, [string]$Msg) {
    $a = [System.IO.File]::ReadAllBytes($FileA)
    $b = [System.IO.File]::ReadAllBytes($FileB)
    if ($a.Length -ne $b.Length) {
        throw "ASSERT FAILED ($Msg): length $($a.Length) != $($b.Length)"
    }
    for ($i = 0; $i -lt $a.Length; $i++) {
        if ($a[$i] -ne $b[$i]) {
            throw "ASSERT FAILED ($Msg): byte mismatch at $i"
        }
    }
}

function Get-ChezmoiCatBytes([string]$HomeDir, [string]$CfgDir, [string]$HostName, [string]$RelPath) {
    $dest = Join-Path $HomeDir ($RelPath -replace '/', '\')
    $psi = [System.Diagnostics.ProcessStartInfo]::new((Get-Command chezmoi).Source)
    foreach ($a in @(
        "-S", (Join-Path $Repo "chezmoi"),
        "-D", $HomeDir,
        "-c", (Join-Path $CfgDir "chezmoi.toml"),
        "--persistent-state", (Join-Path $CfgDir "state.boltdb"),
        "--cache", (Join-Path $CfgDir "cache"),
        "--override-data", (@{ host = $HostName } | ConvertTo-Json -Compress),
        "cat", $dest
    )) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $ms = [System.IO.MemoryStream]::new()
    $errTask = $proc.StandardError.ReadToEndAsync()
    $proc.StandardOutput.BaseStream.CopyTo($ms)
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) { throw "chezmoi cat failed: $($errTask.GetAwaiter().GetResult())" }
    return $ms.ToArray()
}

function Test-IsReparse([string]$Path) {
    $it = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $it) { return $false }
    return (($it.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
}

function Invoke-ExpectError([scriptblock]$Block, [string]$ExpectedPattern, [string]$Label) {
    $failed = $false
    $msg = ""
    try {
        & $Block | Out-Null
    } catch {
        $failed = $true
        $msg = $_.Exception.Message
    }
    Assert-True $failed "$Label should have failed"
    Assert-True ($msg -match $ExpectedPattern) "$Label error '$msg' did not match '$ExpectedPattern'"
}

try {
    # =========================================================================
    # 1. Rendering and exclusion checks (ava, kyolim, uppercase, POSIX non-regression)
    # =========================================================================
    $renderHome = Join-Path $Sandbox "render-home"
    $renderCfg = Join-Path $Sandbox "render-cfg"
    New-Item -ItemType Directory -Path $renderHome, $renderCfg -Force | Out-Null

    foreach ($h in @("ava", "AVA", "kyolim", "KYOLIM")) {
        $managed = @(chezmoi -S "$Repo\chezmoi" -D $renderHome -c "$renderCfg\chezmoi.toml" --persistent-state "$renderCfg\state.boltdb" --cache "$renderCfg\cache" --override-data "{`"host`":`"$h`"}" managed --include=files)
        $scripts = @(chezmoi -S "$Repo\chezmoi" -D $renderHome -c "$renderCfg\chezmoi.toml" --persistent-state "$renderCfg\state.boltdb" --cache "$renderCfg\cache" --override-data "{`"host`":`"$h`"}" managed --include=scripts)
        Assert-True ($scripts.Count -eq 0) "$h should have 0 managed scripts"
        foreach ($req in @(
            ".apm/apm.yml", ".apm/apm.lock.yaml",
            ".key",
            ".claude/CLAUDE.md", ".claude/rules/00-profile.md", ".claude/settings.local.json",
            ".codex/AGENTS.md",
            ".gemini/GEMINI.md", ".gemini/rules/00-profile.md", ".gemini/antigravity-cli/settings.json",
            ".gitconfig", ".wezterm.lua",
            "AppData/Local/nvim/init.lua", "AppData/Local/nvim/lua/plugins/lsp.lua",
            "AppData/Local/nvim/.claude/settings.local.json",
            "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1",
            "OneDrive/Documents/PowerShell/profile.ps1",
            "OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1"
        )) {
            Assert-True ($managed -contains $req) "$h missing $req"
        }
        foreach ($excl in @(
            ".zshrc", ".zshenv", ".alias", ".function", ".path", ".tmux.conf",
            ".ssh/config", ".wakatime.cfg", ".codex/rules/default.rules",
            ".config/nvim/init.lua", "Brewfile", "Brewfile-sudo", "CLAUDE.md"
        )) {
            Assert-True ($managed -notcontains $excl) "$h must exclude $excl"
        }
    }

    # Byte-for-byte rendering checks
    $renderPairs = @(
        @("ava", ".gitconfig", "$Repo\windows\.gitconfig"),
        @("kyolim", ".gitconfig", "$Repo\windows\.gitconfig"),
        @("ava", ".wezterm.lua", "$Repo\chezmoi\dot_wezterm.lua"),
        @("ava", ".claude/settings.local.json", "$Repo\windows\.claude\settings.local.json"),
        @("ava", ".gemini/antigravity-cli/settings.json", "$Repo\kyolim\.gemini\antigravity-cli\settings.json"),
        @("ava", "AppData/Local/nvim/init.lua", "$Repo\chezmoi\dot_config\nvim\init.lua"),
        @("ava", "AppData/Local/nvim/lua/plugins/lsp.lua", "$Repo\chezmoi\dot_config\nvim\lua\plugins\lsp.lua"),
        @("eve", ".gitconfig", "$Repo\chezmoi\.chezmoitemplates\common\.gitconfig"),
        @("axiom", ".gitconfig", "$Repo\chezmoi\.chezmoitemplates\common\.gitconfig"),
        @("girl", ".gitconfig", "$Repo\chezmoi\.chezmoitemplates\common\.gitconfig"),
        @("eve", ".gemini/antigravity-cli/settings.json", "$Repo\chezmoi\.chezmoitemplates\common\.gemini\antigravity-cli\settings.json"),
        @("kyolim", ".key", "$Repo\chezmoi\.chezmoitemplates\windows\.key"),
        @("KYOLIM", ".key", "$Repo\chezmoi\.chezmoitemplates\windows\.key"),
        @("eve", ".key", "$Repo\chezmoi\.chezmoitemplates\eve\.key"),
        @("kyolim", "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"),
        @("kyolim", "OneDrive/Documents/PowerShell/profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\profile.ps1"),
        @("kyolim", "OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1")
    )
    foreach ($p in $renderPairs) {
        $actual = Get-ChezmoiCatBytes -HomeDir $renderHome -CfgDir $renderCfg -HostName $p[0] -RelPath $p[1]
        $expected = [System.IO.File]::ReadAllBytes($p[2])
        Assert-True ($actual.Length -eq $expected.Length) "Render length mismatch $($p[0])/$($p[1])"
        for ($i = 0; $i -lt $actual.Length; $i++) {
            Assert-True ($actual[$i] -eq $expected[$i]) "Render byte mismatch $($p[0])/$($p[1]) at $i"
        }
    }

    # Rendered profile.ps1 must not assign secrets, and must parse ~/.key instead of executing it
    $profilePs1 = [System.Text.Encoding]::UTF8.GetString((Get-ChezmoiCatBytes -HomeDir $renderHome -CfgDir $renderCfg -HostName "kyolim" -RelPath "OneDrive/Documents/PowerShell/profile.ps1"))
    $secretNames = "OPENAI_API_KEY|ZAI_API_KEY|Z_AI_API_KEY|CONTEXT7_API_KEY|BRAVE_API_KEY|ANTHROPIC_API_KEY|WAKATIME_API_KEY|GEMINI_API_KEY|FIGMA_PAT"
    Assert-True (-not [bool]($profilePs1 -split "`n" | Where-Object { $_ -match ('^\$env:(' + $secretNames + ')\s*=') })) "profile.ps1 must not assign secrets"
    Assert-True (-not [bool]($profilePs1 -split "`n" | Where-Object { $_ -match 'sops' -and $_ -match 'Invoke-Expression' })) "secret block must not use Invoke-Expression"

    # The decrypt block itself: run it in a child pwsh with a stub sops and a temp ~/.key
    $blockLines = $profilePs1 -split "`n"
    $blockStart = -1
    for ($i = 0; $i -lt $blockLines.Length; $i++) {
        if ($blockLines[$i].StartsWith("if (-not `$env:SOPS_AGE_KEY_FILE)")) { $blockStart = $i; break }
    }
    Assert-True ($blockStart -ge 0) "profile.ps1 must contain the ~/.key decrypt block"
    $blockEnd = $blockStart
    while (($blockEnd -lt $blockLines.Length) -and ($blockLines[$blockEnd] -ne "")) { $blockEnd++ }
    $blockFile = Join-Path $renderCfg "sops-block.ps1"
    [System.IO.File]::WriteAllText($blockFile, (($blockLines[$blockStart..($blockEnd - 1)] -join "`n") + "`n"), $Utf8NoBom)
    $blockHome = Join-Path $renderCfg "block-home"
    New-Item -ItemType Directory -Path $blockHome -Force | Out-Null
    [System.IO.File]::WriteAllText("$blockHome\.key", "ciphertext", $Utf8NoBom)
    $blockRun = {
        function global:sops { "A=B=C", "export X=1", " D=1"; $global:LASTEXITCODE = [int]$env:SBX_SOPS_EXIT }
        Set-Variable -Name HOME -Value $env:SBX_HOME -Force
        $warnings = @(. $env:SBX_BLOCK 3>&1 | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        "A=[$($env:A)] X=$([bool]$env:X) D=$([bool]$env:D) warnings=$($warnings.Count) continued"
    }.ToString()
    $env:SBX_BLOCK = $blockFile
    $env:SBX_SOPS_EXIT = "0"
    $env:SBX_HOME = $blockHome
    $blockOut = @(& pwsh -NoProfile -Command $blockRun 2>&1)
    Assert-True (($blockOut -join "`n") -match "A=\[B=C\] X=False D=False warnings=0 continued") "decrypt block must parse KEY=VALUE lines only (got: $($blockOut -join ' '))"
    $env:SBX_SOPS_EXIT = "1"
    $blockOut = @(& pwsh -NoProfile -Command $blockRun 2>&1)
    Assert-True (($blockOut -join "`n") -match "A=\[\] X=False D=False warnings=1 continued") "decrypt block must warn once and continue after a failed decrypt (got: $($blockOut -join ' '))"
    $env:SBX_SOPS_EXIT = "0"
    $env:SBX_HOME = $renderCfg
    $blockOut = @(& pwsh -NoProfile -Command $blockRun 2>&1)
    Assert-True (($blockOut -join "`n") -match "A=\[\] X=False D=False warnings=0 continued") "decrypt block must skip silently without ~/.key (got: $($blockOut -join ' '))"
    Remove-Item Env:SBX_SOPS_EXIT, Env:SBX_BLOCK, Env:SBX_HOME -ErrorAction SilentlyContinue

    # POSIX non-regression: eve/axiom/girl/auxo must not receive AppData or .claude/settings.local.json
    foreach ($h in @("eve", "axiom", "girl", "auxo")) {
        $managed = @(chezmoi -S "$Repo\chezmoi" -D $renderHome -c "$renderCfg\chezmoi.toml" --persistent-state "$renderCfg\state.boltdb" --cache "$renderCfg\cache" --override-data "{`"host`":`"$h`"}" managed --include=files)
        Assert-True (@($managed | Where-Object { $_ -like "AppData/*" }).Count -eq 0) "$h must not include AppData/*"
        Assert-True ($managed -notcontains ".claude/settings.local.json") "$h must not include .claude/settings.local.json"
        Assert-True (@($managed | Where-Object { $_ -like "OneDrive/*" }).Count -eq 0) "$h must not include OneDrive/*"
    }
    Write-Output "windows rendering & POSIX non-regression checks passed"

    # =========================================================================
    # 2. kyolim full migration, negative guards, partial failure, retry, restore
    # =========================================================================
    $kHome = Join-Path $Sandbox "kyolim-home"
    $kCfg = Join-Path $Sandbox "kyolim-cfg"
    New-Item -ItemType Directory -Path "$kHome\.claude", "$kHome\.codex", "$kHome\.gemini\antigravity-cli", "$kHome\.apm", "$kHome\.config", "$kHome\AppData\Local", $kCfg -Force | Out-Null

    $kCommon = @{
        HostName        = "kyolim"
        HomeDir         = $kHome
        ConfigFile      = "$kCfg\chezmoi.toml"
        PersistentState = "$kCfg\state.boltdb"
        CacheDir        = "$kCfg\cache"
    }

    # Local preserved files
    [System.IO.File]::WriteAllText("$kHome\.apm\apm.lock.yaml", "local lock`n", $Utf8NoBom)
    [System.IO.File]::WriteAllText("$kHome\.gemini\antigravity-cli\settings.json", "local agy settings`n", $Utf8NoBom)
    [System.IO.File]::WriteAllText("$kHome\.claude\settings.json", "{`"local`":true}`n", $Utf8NoBom)

    # Legacy folded Junctions
    New-Item -ItemType Junction -Path "$kHome\AppData\Local\nvim" -Target "$Repo\windows\.config\nvim" -Force | Out-Null
    New-Item -ItemType Junction -Path "$kHome\.claude\rules" -Target "$Repo\windows\.claude\rules" -Force | Out-Null
    New-Item -ItemType Junction -Path "$kHome\.codex\rules" -Target "$Repo\windows\.codex\rules" -Force | Out-Null
    New-Item -ItemType Junction -Path "$kHome\.gemini\rules" -Target "$Repo\windows\.gemini\rules" -Force | Out-Null
    New-Item -ItemType Junction -Path "$kHome\.config\claude" -Target "$Repo\base\.config\claude" -Force | Out-Null

    # Legacy file symlinks
    New-Item -ItemType SymbolicLink -Path "$kHome\.gitconfig" -Target "$Repo\windows\.gitconfig" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$Repo\windows\.wezterm.lua" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.claude\CLAUDE.md" -Target "$Repo\windows\.claude\CLAUDE.md" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.claude\settings.local.json" -Target "$Repo\windows\.claude\settings.local.json" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.claude\settings.aperture" -Target "$Repo\kyolim\.claude\settings.aperture" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.claude\settings.zai" -Target "$Repo\kyolim\.claude\settings.zai" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.codex\AGENTS.md" -Target "$Repo\windows\.codex\AGENTS.md" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.codex\config.toml" -Target "$Repo\kyolim\.codex\config.toml" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.gemini\GEMINI.md" -Target "$Repo\windows\.gemini\GEMINI.md" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$kHome\.apm\apm.yml" -Target "$Repo\base\.apm\apm.yml" -Force | Out-Null

    # Negative guard 1: external Junction at .gemini
    $extDir = Join-Path $Sandbox "ext-dir"
    New-Item -ItemType Directory -Path $extDir -Force | Out-Null
    Rename-Item -LiteralPath "$kHome\.gemini" -NewName ".gemini-real"
    New-Item -ItemType Junction -Path "$kHome\.gemini" -Target $extDir -Force | Out-Null
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Linked parent directory" "Whole .gemini Junction"
    [System.IO.Directory]::Delete("$kHome\.gemini", $false)
    Rename-Item -LiteralPath "$kHome\.gemini-real" -NewName ".gemini"

    # Negative guard 2: unexpected file symlink
    $extFile = Join-Path $Sandbox "ext-file.txt"
    [System.IO.File]::WriteAllText($extFile, "ext`n", $Utf8NoBom)
    [System.IO.File]::Delete("$kHome\.gitconfig")
    New-Item -ItemType SymbolicLink -Path "$kHome\.gitconfig" -Target $extFile -Force | Out-Null
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Unexpected link" "External .gitconfig symlink"
    [System.IO.File]::Delete("$kHome\.gitconfig")
    New-Item -ItemType SymbolicLink -Path "$kHome\.gitconfig" -Target "$Repo\windows\.gitconfig" -Force | Out-Null

    # Negative guard 3: unreconciled local file change
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    [System.IO.File]::WriteAllText("$kHome\.wezterm.lua", "local custom edit`n", $Utf8NoBom)
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Preserve local change" "Unreconciled .wezterm.lua"
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$Repo\windows\.wezterm.lua" -Force | Out-Null

    # Negative guard 4: a symlink whose target is missing must still be treated as a link
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$extDir\dangling-target.lua" -Force | Out-Null
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Unexpected link" "Dangling .wezterm.lua symlink"
    [System.IO.File]::Delete("$kHome\.wezterm.lua")

    # Negative guard 5: a hard link is a regular file, not a link
    $hardSrc = Join-Path $extDir "hard-wezterm.lua"
    [System.IO.File]::WriteAllBytes($hardSrc, (Get-ChezmoiCatBytes -HomeDir $kHome -CfgDir $kCfg -HostName "kyolim" -RelPath ".wezterm.lua"))
    New-Item -ItemType HardLink -Path "$kHome\.wezterm.lua" -Target $hardSrc -Force | Out-Null
    $hardOut = @(& $Worker @kCommon -DryRun)
    Assert-True (-not (($hardOut -join "`n") -match "Unexpected link|Linked parent")) "Hard-linked .wezterm.lua must be a regular file"
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$Repo\windows\.wezterm.lua" -Force | Out-Null

    # Dry-run check
    $dryOut = @(& $Worker @kCommon -DryRun)
    foreach ($d in @("AppData/Local/nvim", ".claude/rules", ".codex/rules", ".gemini/rules", ".config/claude")) {
        Assert-True ($dryOut -contains "[unfold] $d") "Dry-run missing [unfold] $d"
        Assert-True (Test-IsReparse (Join-Path $kHome ($d -replace '/', '\'))) "Dry-run must not modify $d"
    }
    Assert-True (Test-IsReparse "$kHome\.gitconfig") "Dry-run must not modify .gitconfig"

    # Partial failure stub (fail on second --force apply)
    $stubDir = Join-Path $Sandbox "stub-bin"
    New-Item -ItemType Directory -Path $stubDir -Force | Out-Null
    $realChezmoi = (Get-Command chezmoi).Source
    $markerFile = Join-Path $kHome "interrupted"
    $stubCmd = Join-Path $stubDir "chezmoi-stub.ps1"
    $stubContent = @"
`$Rest = [string[]]`$args
if ((`$Rest -contains "--force") -and (`$Rest -contains "apply")) {
    if (Test-Path -LiteralPath '$markerFile') { exit 41 }
    New-Item -ItemType File -Path '$markerFile' -Force | Out-Null
}
`$psi = [System.Diagnostics.ProcessStartInfo]::new('$realChezmoi')
foreach (`$a in `$Rest) { `$psi.ArgumentList.Add(`$a) }
`$psi.RedirectStandardOutput = `$true
`$psi.RedirectStandardError = `$true
`$psi.UseShellExecute = `$false
`$p = [System.Diagnostics.Process]::Start(`$psi)
`$errTask = `$p.StandardError.ReadToEndAsync()
`$p.StandardOutput.BaseStream.CopyTo([Console]::OpenStandardOutput())
`$p.WaitForExit()
`$err = `$errTask.GetAwaiter().GetResult()
if (`$err) { [Console]::Error.Write(`$err) }
exit `$p.ExitCode
"@
    [System.IO.File]::WriteAllText($stubCmd, ($stubContent -replace "`r`n", "`n"), $Utf8NoBom)

    $partialBackup = $null
    $partialFailed = $false
    $partialErr = ""
    try {
        $null = & $Worker @kCommon -ChezmoiBin $stubCmd
    } catch {
        $partialFailed = $true
        $partialErr = $_.Exception.Message
    }
    Assert-True $partialFailed "Partial stub should fail"
    Assert-True (Test-Path -LiteralPath $markerFile) "Partial stub marker should exist (err=$partialErr)"
    $partialBackup = (Get-ChildItem "$kHome\.local\state\dotfiles-backups" -Directory | Sort-Object CreationTime | Select-Object -First 1).FullName
    Assert-True ([bool]$partialBackup) "Partial backup dir must exist"

    # Retry with real chezmoi
    $applyOut = @(& $Worker @kCommon)
    $backupLine = ($applyOut | Where-Object { $_ -like "Backup: *" } | Select-Object -First 1)
    Assert-True ([bool]$backupLine) "Apply must print Backup path"
    $applyBackup = $backupLine.Substring("Backup: ".Length)

    # Verify all 5 Junctions are now regular directories
    foreach ($d in @("AppData\Local\nvim", ".claude\rules", ".codex\rules", ".gemini\rules", ".config\claude")) {
        $p = Join-Path $kHome $d
        Assert-True (Test-Path -LiteralPath $p -PathType Container) "$d should be a directory"
        Assert-True (-not (Test-IsReparse $p)) "$d should not be a Junction anymore"
    }

    # Verify managed files are regular files with expected contents
    foreach ($f in @(".gitconfig", ".wezterm.lua", ".key", ".claude\CLAUDE.md", ".claude\settings.local.json", ".claude\rules\00-profile.md", ".codex\AGENTS.md", ".gemini\GEMINI.md", ".apm\apm.yml", "AppData\Local\nvim\init.lua", "OneDrive\Documents\PowerShell\profile.ps1")) {
        $p = Join-Path $kHome $f
        Assert-True (Test-Path -LiteralPath $p -PathType Leaf) "$f should exist"
        Assert-True (-not (Test-IsReparse $p)) "$f should be regular file"
    }
    Assert-BytesEqual "$kHome\.gitconfig" "$Repo\windows\.gitconfig" ".gitconfig matches windows"
    Assert-BytesEqual "$kHome\.wezterm.lua" "$Repo\chezmoi\dot_wezterm.lua" ".wezterm.lua matches chezmoi"
    Assert-BytesEqual "$kHome\AppData\Local\nvim\init.lua" "$Repo\chezmoi\dot_config\nvim\init.lua" "nvim init.lua matches chezmoi"
    Assert-BytesEqual "$kHome\.key" "$Repo\chezmoi\.chezmoitemplates\windows\.key" ".key matches windows sops file"
    Assert-BytesEqual "$kHome\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "pwsh 7 profile matches chezmoi"
    Assert-BytesEqual "$kHome\OneDrive\Documents\PowerShell\profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\profile.ps1" "profile.ps1 matches chezmoi"
    Assert-BytesEqual "$kHome\OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "5.1 profile matches pwsh 7 source"

    # Verify detached files became regular files with exact bytes
    foreach ($det in @(
        @(".codex\rules\default.rules", "$Repo\windows\.codex\rules\default.rules"),
        @(".config\claude\managed-settings.json", "$Repo\base\.config\claude\managed-settings.json"),
        @(".claude\settings.aperture", "$Repo\kyolim\.claude\settings.aperture"),
        @(".claude\settings.zai", "$Repo\kyolim\.claude\settings.zai"),
        @(".codex\config.toml", "$Repo\kyolim\.codex\config.toml")
    )) {
        $p = Join-Path $kHome $det[0]
        Assert-True (Test-Path -LiteralPath $p -PathType Leaf) "$($det[0]) should exist"
        Assert-True (-not (Test-IsReparse $p)) "$($det[0]) should be regular file"
        Assert-BytesEqual $p $det[1] "Detached $($det[0]) matches original"
    }

    # Verify ignored docs NOT copied into unfolded AppData\Local\nvim
    Assert-True (-not (Test-Path -LiteralPath "$kHome\AppData\Local\nvim\README.md")) "README.md must not be copied"
    Assert-True (-not (Test-Path -LiteralPath "$kHome\AppData\Local\nvim\DEPENDENCIES.md")) "DEPENDENCIES.md must not be copied"

    # Verify local preserved files stayed intact and were backed up
    Assert-BytesEqual "$kHome\.apm\apm.lock.yaml" "$partialBackup\files\.apm\apm.lock.yaml" "Local apm.lock preserved"
    Assert-BytesEqual "$kHome\.gemini\antigravity-cli\settings.json" "$partialBackup\files\.gemini\antigravity-cli\settings.json" "Local agy settings preserved"
    Assert-True ((Get-Content "$kHome\.claude\settings.json" -Raw) -eq "{`"local`":true}`n") "Local claude settings.json untouched"

    # Idempotency check
    $secondOut = @(& $Worker @kCommon)
    Assert-True (($secondOut -join "`n") -match "kyolim dotfiles are up to date") "Second run must be up to date"

    # Managed PowerShell profile: a local edit must be refused
    $savedProfilePs1 = [System.IO.File]::ReadAllBytes("$kHome\OneDrive\Documents\PowerShell\profile.ps1")
    [System.IO.File]::WriteAllText("$kHome\OneDrive\Documents\PowerShell\profile.ps1", "local edit`n", $Utf8NoBom)
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Preserve local change" "Unreconciled PowerShell profile.ps1"
    [System.IO.File]::WriteAllBytes("$kHome\OneDrive\Documents\PowerShell\profile.ps1", $savedProfilePs1)

    # Restore safety checks: post-migration edit (before restoring applyBackup) and extra file in unfolded dir
    Assert-True (-not (Test-IsReparse "$kHome\.wezterm.lua")) ".wezterm.lua must be regular file before edit guard test"
    $savedWez = [System.IO.File]::ReadAllBytes("$kHome\.wezterm.lua")
    [System.IO.File]::WriteAllText("$kHome\.wezterm.lua", "post-migration edit`n", $Utf8NoBom)
    Invoke-ExpectError { & $Worker -HomeDir $kHome -Restore $applyBackup } "Preserve post-migration edits" "Restore edited file guard"
    [System.IO.File]::WriteAllBytes("$kHome\.wezterm.lua", $savedWez)

    & $Worker -HomeDir $kHome -Restore $applyBackup
    [System.IO.File]::WriteAllText("$kHome\AppData\Local\nvim\extra.lua", "-- extra`n", $Utf8NoBom)
    Invoke-ExpectError { & $Worker -HomeDir $kHome -Restore $partialBackup } "Preserve post-migration file in directory" "Restore extra file guard"
    [System.IO.File]::Delete("$kHome\AppData\Local\nvim\extra.lua")

    # Full restore + idempotent double restore
    & $Worker -HomeDir $kHome -Restore $partialBackup
    & $Worker -HomeDir $kHome -Restore $partialBackup
    foreach ($d in @("AppData\Local\nvim", ".claude\rules", ".codex\rules", ".gemini\rules", ".config\claude")) {
        Assert-True (Test-IsReparse (Join-Path $kHome $d)) "Restored $d should be Junction again"
    }
    foreach ($f in @(".gitconfig", ".wezterm.lua", ".claude\CLAUDE.md", ".claude\settings.aperture", ".codex\config.toml")) {
        Assert-True (Test-IsReparse (Join-Path $kHome $f)) "Restored $f should be symlink again"
    }
    foreach ($f in @(".key", "OneDrive\Documents\PowerShell\profile.ps1", "OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1")) {
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $kHome $f))) "Restore must remove newly created $f"
    }
    Write-Output "kyolim migration, retry, and restore checks passed"

    # =========================================================================
    # 3. ava layout migration & windows/install.ps1 entrypoint checks
    # =========================================================================
    $aHome = Join-Path $Sandbox "ava-home"
    $aCfg = Join-Path $Sandbox "ava-cfg"
    New-Item -ItemType Directory -Path "$aHome\.claude", "$aHome\.codex\rules", "$aHome\.gemini\antigravity-cli", "$aHome\AppData\Local", "$aHome\.ssh", $aCfg -Force | Out-Null

    New-Item -ItemType SymbolicLink -Path "$aHome\.gitconfig" -Target "$Repo\base\.gitconfig" -Force | Out-Null
    New-Item -ItemType SymbolicLink -Path "$aHome\.wezterm.lua" -Target "$Repo\base\.wezterm.lua" -Force | Out-Null
    New-Item -ItemType Junction -Path "$aHome\AppData\Local\nvim" -Target "$Repo\base\.config\nvim" -Force | Out-Null
    [System.IO.File]::WriteAllText("$aHome\.claude\settings.json", "{`"ava`":true}`n", $Utf8NoBom)
    [System.IO.File]::WriteAllText("$aHome\.gemini\antigravity-cli\settings.json", "ava local agy`n", $Utf8NoBom)
    [System.IO.File]::WriteAllText("$aHome\.ssh\config", "Host test`n", $Utf8NoBom)

    # Wrong host rejected by install.ps1
    $env:TEST_HOST = "wrong-host"
    Invoke-ExpectError {
        & $Install -HostName ava -DryRun -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache"
    } "ava bootstrap requires the ava host" "install.ps1 wrong host"

    # Hostname alias: crong is kyolim, in the entrypoint and in the worker called without -HostName
    $env:TEST_HOST = "crong"
    $aliasErr = $null
    try {
        & $Install -DryRun -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache" -ChezmoiBin "nonexistent-chezmoi-bin-xyz" | Out-Null
    } catch {
        $aliasErr = $_.Exception.Message
    }
    Assert-True ($aliasErr -match "kyolim dry-run requires chezmoi in PATH") "install.ps1 must resolve hostname crong to kyolim (got: $aliasErr)"
    $aliasErr = $null
    try {
        & $Worker -DryRun -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache" -ChezmoiBin "nonexistent-chezmoi-bin-xyz" | Out-Null
    } catch {
        $aliasErr = $_.Exception.Message
    }
    Assert-True ($aliasErr -notmatch "Unsupported Windows host") "worker must resolve hostname crong to kyolim (got: $aliasErr)"

    # Missing chezmoi in dry-run rejected by install.ps1
    $env:TEST_HOST = "ava"
    Invoke-ExpectError {
        & $Install -HostName ava -DryRun -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache" -ChezmoiBin "nonexistent-chezmoi-bin-xyz"
    } "ava dry-run requires chezmoi in PATH" "install.ps1 missing chezmoi dry-run"

    # Valid dry-run
    $instDry = @(& $Install -HostName ava -DryRun -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache")
    Assert-True (($instDry -join "`n") -match "paths to update") "install.ps1 dry-run must report paths"
    Assert-True (Test-IsReparse "$aHome\.gitconfig") "install.ps1 dry-run must not modify .gitconfig"

    # Valid apply via install.ps1
    $instOut = @(& $Install -HostName ava -HomeDir $aHome -ConfigFile "$aCfg\chezmoi.toml" -PersistentState "$aCfg\state.boltdb" -CacheDir "$aCfg\cache")
    $aBackup = ($instOut | Where-Object { $_ -like "Backup: *" } | Select-Object -First 1).Substring("Backup: ".Length)
    Assert-True (-not (Test-IsReparse "$aHome\.gitconfig")) "ava .gitconfig should be regular file"
    Assert-True (-not (Test-IsReparse "$aHome\AppData\Local\nvim")) "ava nvim should be regular dir"
    Assert-BytesEqual "$aHome\.gitconfig" "$Repo\windows\.gitconfig" "ava .gitconfig matches windows"
    Assert-True ((Get-Content "$aHome\.gemini\antigravity-cli\settings.json" -Raw) -eq "ava local agy`n") "ava agy settings preserved"
    Assert-True ((Get-Content "$aHome\.ssh\config" -Raw) -eq "Host test`n") "ava .ssh/config untouched"
    Assert-True (Test-Path -LiteralPath "$aCfg\chezmoi.toml") "install.ps1 should initialize chezmoi.toml"

    # Restore via install.ps1
    & $Install -Restore $aBackup -HomeDir $aHome
    Assert-True (Test-IsReparse "$aHome\.gitconfig") "ava restore restores .gitconfig symlink"
    Assert-True (Test-IsReparse "$aHome\AppData\Local\nvim") "ava restore restores nvim Junction"
    Assert-True (-not (Test-Path -LiteralPath "$aHome\.apm\apm.yml")) "ava restore removes newly created files"

    Write-Output "ava migration & install.ps1 checks passed"
} finally {
    Remove-Item Env:TEST_HOST -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $Sandbox) {
        # Remove any junctions inside sandbox safely before recursive delete
        Get-ChildItem -LiteralPath $Sandbox -Recurse -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                [System.IO.Directory]::Delete($_.FullName, $false)
            }
        }
        Remove-Item -LiteralPath $Sandbox -Recurse -Force -ErrorAction SilentlyContinue
    }
}
