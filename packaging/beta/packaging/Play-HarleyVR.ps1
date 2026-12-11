#requires -Version 5.1
# USER PLAY ONLY. Automated checks must use -PreflightOnly; never launch with sound.
[CmdletBinding()]
param([ValidateSet('Meta','SteamVR')][string]$Runtime = 'SteamVR', [switch]$PreflightOnly,[switch]$MetaArcadeOnly,
      [ValidateSet('Performance','Balanced','Quality')][string]$MetaRenderPreset)

$ErrorActionPreference = 'Stop'
# A shortcut started by a PowerShell 7 host can pass its module path into Windows
# PowerShell 5.1. Use the built-in 5.1 utility module for package hash checks.
if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1') -ErrorAction Stop
}
$Runtime = $(if ($Runtime -ieq 'Meta') { 'Meta' } else { 'SteamVR' })
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$issues = New-Object 'System.Collections.Generic.List[string]'
$desktopMetaChoice = $PSBoundParameters.ContainsKey('MetaRenderPreset')
if (($desktopMetaChoice -or $MetaArcadeOnly) -and $Runtime -ne 'Meta') { throw 'Choose the arcade fallback or graphics preset only with the direct Meta launcher.' }
$classicMeta = $MetaArcadeOnly -or $desktopMetaChoice
$fullMeta = $Runtime -eq 'Meta' -and -not $classicMeta
$bin = if ($fullMeta) { 'bin\MetaMenu' } else { "bin\$Runtime" }
$exe = Join-Path $root "$bin\supermodel.exe"
$manifestPath = Join-Path $root 'release-ready.json'
$previewPath = Join-Path $root 'verified-preview.json'
. (Join-Path $root 'HarleyVR-Runtime.ps1')
. (Join-Path $root 'HarleyVR-Meta-ASW.ps1')
. (Join-Path $root 'HarleyVR-SessionModes.ps1')
. (Join-Path $root 'HarleyVR-LaunchOptions.ps1')
. (Join-Path $root 'Quality-Policy.ps1')
$preset = 'Balanced'
if ($Runtime -eq 'Meta') {
    . (Join-Path $root 'HarleyVR-Meta-Graphics.ps1')
    $metaPreferences = Join-Path $root 'Config\HarleyVRMetaGraphics.ini'
    $pickerExe = Join-Path $root "$bin\HarleyVR-Meta-Graphics.exe"
    $preset = if ($desktopMetaChoice) {
        [Globalization.CultureInfo]::InvariantCulture.TextInfo.ToTitleCase($MetaRenderPreset.ToLowerInvariant())
    } else { Get-HarleyVRMetaRenderPreset $metaPreferences }
}
$selection = Get-HarleyVRRomSelection (Join-Path $root 'ROMs') (Join-Path $root 'Config\Games.xml')
$rom = $selection.Path
$preferencesPath = if ($fullMeta) { Join-Path $root 'Config\HarleyVRMetaMenu.ini' } else { Join-Path $root 'Config\HarleyVRMenu.ini' }
[string[]]$tokens = @($rom) + @(Get-HarleyVRLaunchOptions $Runtime -MetaRenderPreset $preset -MetaArcadeOnly:$classicMeta)
if (-not $classicMeta) { [string[]]$restartTokens = @($rom) + @(Get-HarleyVRLaunchOptions $Runtime -MetaRenderPreset $preset -AfterStartup) }
$initialTokens = if ($Runtime -eq 'SteamVR') { @(Get-HarleyVRVisibilityTokens $tokens $preferencesPath) } else { $tokens }
$arguments = ConvertTo-HarleyVRCommandLine $initialTokens

if (-not [Environment]::Is64BitProcess) {
    $issues.Add('Use the 64-bit Windows launcher. This package is Windows x64 only.')
}
# A source-tree scaffold must never become launchable just by dropping in an EXE.
# Release packaging creates this manifest only after source/licenses and tests pass.
$manifest = $null
$preview = -not (Test-Path -LiteralPath $manifestPath) -and (Test-Path -LiteralPath $previewPath -PathType Leaf)
if ($preview) { $manifestPath = $previewPath }
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    $issues.Add('This is a source/package draft, not a prepared release. Download a completed Windows release ZIP when available.')
} else {
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        if ($manifest.schema -ne 2 -or $manifest.sessionContract -ne 2 -or $manifest.mode -cne 'regular') { throw 'Unknown package contract.' }
        $sources = [ordered]@{ SteamVR='HarleyVR-PSVR2-source.zip'; Meta='HarleyVR-RiftS-source.zip'; MetaRide='HarleyVR-MetaRide-source.zip'; Launchers='HarleyVR-Launchers-source.zip' }
        if ($preview) {
            if ($manifest.previewReady -isnot [bool] -or -not $manifest.previewReady -or $manifest.releaseReady -or @($manifest.sources).Count -ne $sources.Count) {
                throw 'Invalid verified-preview manifest.'
            }
            $required = $sources.Keys
        } else {
            if ($manifest.releaseReady -isnot [bool] -or -not $manifest.releaseReady -or $manifest.tag -cnotmatch '^v[0-9][0-9A-Za-z.-]*$') { throw 'Invalid release manifest.' }
            $required = @($(if ($fullMeta) { 'MetaRide' } else { $Runtime }), 'Launchers')
        }
        foreach ($key in $required) {
            $entries = @($manifest.sources | Where-Object { $_.route -ceq $key })
            if ($entries.Count -ne 1 -or $entries[0].sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw "Missing source identity: $key" }
            $source = $entries[0]
            if ($preview) {
                $relative = 'Sources/'+$sources[$key]
                $path = Join-Path $root $relative
                $entry = @($manifest.files | Where-Object { $_.path -ceq $relative.Replace('/','\') })
                if ($source.path -cne $relative -or $source.PSObject.Properties['url'] -or $entry.Count -ne 1 -or
                    $entry[0].sha256 -ne $source.sha256 -or -not (Test-Path -LiteralPath $path -PathType Leaf) -or
                    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $source.sha256) { throw "Preview source file does not match: $key" }
            } else {
                $expected = 'https://github.com/WiseSoundDaryl/harley-supermodel-vr/releases/download/'+$manifest.tag+'/'+$sources[$key]
                if ($source.url -cne $expected) { throw "Invalid release source URL: $key" }
            }
        }
        if (@($manifest.validatedRoutes) -cnotcontains $Runtime) {
            $issues.Add("This package has not been released for the selected $Runtime route.")
        }
    } catch {
        $issues.Add("Release metadata is incomplete. Extract the complete ZIP again. $($_.Exception.Message)")
    }
}
$immutable = @(
    "$bin\supermodel.exe", "$bin\libopenxr_loader.dll", "$bin\libgcc_s_seh-1.dll",
    "$bin\libstdc++-6.dll", "$bin\libwinpthread-1.dll", 'Config\Games.xml', 'Config\Music.xml',
    'Assets\p1crosshair.bmp', 'Assets\p2crosshair.bmp',
    'LICENSE.txt', 'Docs\THIRD-PARTY-NOTICES.md', 'Docs\licenses\SHA256.json','README.md',
    "Play-HarleyVR-$Runtime.cmd",
    'Play-HarleyVR.ps1', 'HarleyVR-Runtime.ps1', 'HarleyVR-Meta-ASW.ps1',
    'HarleyVR-SessionModes.ps1', 'HarleyVR-LaunchOptions.ps1', 'HarleyVR-Start.ps1','Quality-Policy.ps1',
    "HarleyVR-$Runtime.exe"
)
if ($Runtime -eq 'Meta') { $immutable += 'HarleyVR-Meta-Graphics.ps1' }
if ($classicMeta -and -not $desktopMetaChoice) { $immutable += "$bin\HarleyVR-Meta-Graphics.exe" }
try {
    $licenseManifest = Get-Content -LiteralPath (Join-Path $root 'Docs\licenses\SHA256.json') -Raw | ConvertFrom-Json
    foreach ($leaf in $licenseManifest.RequiredFiles) {
        if ($leaf -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]+\.(txt|json)$') { throw 'Unexpected notice filename' }
        $immutable += "Docs\licenses\$leaf"
    }
} catch { $issues.Add('The license directory is incomplete. Extract the complete player package again.') }
foreach ($name in $immutable) {
    $path = Join-Path $root $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $issues.Add("Required package file is missing: $name")
        continue
    }
    if ($null -ne $manifest) {
        $entry = @($manifest.files | Where-Object { $_.path -ceq $name })
        if ($entry.Count -ne 1 -or $entry[0].sha256 -notmatch '^[a-fA-F0-9]{64}$') {
            $issues.Add("Release manifest has no unique hash for $name")
        } elseif ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry[0].sha256) {
            $issues.Add("Package file does not match this release: $name")
        }
    }
}
# Editable user settings are intentionally not hash-locked after installation.
if (-not (Test-Path -LiteralPath (Join-Path $root 'Config\Supermodel.ini') -PathType Leaf)) {
    $issues.Add('Default configuration is missing: Config\Supermodel.ini')
}
if ($selection.Issue) { $issues.Add($selection.Issue) }
$packageReady = $issues.Count -eq 0

$runtimePath = $null
$runtimeLibrary = $null
$runtimeIsSteamVR = $false
$runtimeInfo = $null
try {
    $runtimeInfo = Find-HarleyVRRuntime $Runtime
    $runtimePath = $runtimeInfo.Manifest; $runtimeLibrary = $runtimeInfo.Library
    $runtimeIsSteamVR = $Runtime -eq 'SteamVR'
} catch {
    $issues.Add($_.Exception.Message)
}
$steamRunning = [bool](Get-Process -Name vrserver,vrcompositor -ErrorAction SilentlyContinue)
if ($Runtime -eq 'Meta') {
    $metaProcesses = @(Get-Process -Name OVRServer_x64 -ErrorAction SilentlyContinue)
    $runtimeRunning = $metaProcesses.Count -eq 1
    if ($metaProcesses.Count -eq 0) {
        $issues.Add('Open Meta Horizon Link on the PC and check that your headset is connected. On Quest, enter Quest Link using a USB cable or Air Link. If you are using the Steam Link app, open HarleyVR-SteamVR.exe.')
    } elseif ($metaProcesses.Count -gt 1) {
        $issues.Add('Multiple Meta runtime services are running. Restart Meta Horizon Link, reconnect the headset, then open HarleyVR-Meta.exe again.')
    }
    if ($runtimeRunning -and $runtimeInfo) {
        $expectedService = Join-Path (Split-Path -Parent $runtimeLibrary) 'OVRServer_x64.exe'
        if ([string]$metaProcesses[0].Path -ine $expectedService) { $issues.Add('The running Meta service does not match the selected installed runtime. Close other VR software and use the matching Meta installation.') }
    }
    if ($steamRunning) { $issues.Add('SteamVR is running. For Quest Link, Air Link, or Rift, exit SteamVR before opening HarleyVR-Meta.exe. To play through SteamVR, including Steam Link, open HarleyVR-SteamVR.exe.') }
    if (Get-Process -Name 'HarleyVR-Meta-Graphics' -ErrorAction SilentlyContinue) { $issues.Add('The Meta headset graphics menu is already open. Use the menu in the headset or exit it before starting a new ride.') }
} else {
    $runtimeRunning = [bool](Get-Process -Name vrserver -ErrorAction SilentlyContinue) -and [bool](Get-Process -Name vrcompositor -ErrorAction SilentlyContinue)
    if (-not $runtimeRunning) { $issues.Add('Open SteamVR and connect the headset and controllers before starting the game.') }
}
$gameRunning = [bool](Get-Process -Name supermodel,candidate -ErrorAction SilentlyContinue)
if ($gameRunning) { $issues.Add('An emulator is already running. Close it normally first; it has not been interrupted.') }

$result = [pscustomobject]@{
    Passed = ($issues.Count -eq 0)
    PackageReady = $packageReady
    PackageRoot = $root
    Executable = $exe
    ROM = $rom
    Arguments = $arguments
    StartupMenu = (-not $classicMeta)
    MenuPreferences = $(if (-not $classicMeta) { $preferencesPath })
    MetaGraphicsMenu = ($classicMeta -and -not $desktopMetaChoice)
    MetaRenderPreset = $(if ($Runtime -eq 'Meta') { $preset })
    MaximumStartupSettingsRestarts = [int](-not $classicMeta)
    SessionContract = 2
    SupportedRestartCodes = @(if (-not $classicMeta) {75,76,77,78,79,80})
    ActiveRuntime = $runtimePath
    SelectedRoute = $Runtime
    SystemDefaultRuntimeChanged = $false
    RuntimeLibrary = $runtimeLibrary
    RuntimeIsSteamVR = $runtimeIsSteamVR
    RuntimeProcessesRunning = $runtimeRunning
    GameAlreadyRunning = $gameRunning
    WriteAccessTested = $false
    HeadsetTrackingVerified = $false
    GameLaunched = $false
    RuntimeLoaded = $false
    AswQueriedOrChanged = $false
    Issues = @($issues.ToArray())
}
if ($PreflightOnly) { return $result }
if (-not $result.Passed) { throw ($issues -join [Environment]::NewLine) }

# Only an actual USER launch creates writable folders. Existing files are untouched.
try {
    foreach ($folder in @('Saves', 'NVRAM', 'Diagnostics')) {
        $path = Join-Path $root $folder
        if (-not (Test-Path -LiteralPath $path -PathType Container)) {
            New-Item -ItemType Directory -Path $path -ErrorAction Stop | Out-Null
        }
    }
    foreach ($directory in @($root, (Join-Path $root 'Config'), (Join-Path $root 'Saves'), (Join-Path $root 'NVRAM'), (Join-Path $root 'Diagnostics'))) {
        $probe = Join-Path $directory ('.harleyvr-write-' + [guid]::NewGuid().ToString('N') + '.tmp')
        $stream = $null
        try {
            $stream = [IO.File]::Open($probe, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        } finally {
            if ($null -ne $stream) {
                $stream.Dispose()
                Remove-Item -LiteralPath $probe -ErrorAction Stop
            }
        }
    }
} catch {
    throw 'The game folder is not writable. Extract the ZIP into a folder you own, such as Documents\HarleyVR, then try again. Do not run it directly inside the ZIP.'
}
Write-Host "HarleyVR - regular game / $Runtime"
if ($Runtime -eq 'Meta') {
    Write-Host 'A: start. X: coin. Left stick: steer. Right trigger: gas. Left trigger: brake.'
    Write-Host 'Y: view. B: music. Right stick click: recenter. Both grips for 2 seconds: exit.'
} else {
    Write-Host 'A / Cross: start. X / Square: coin. Left stick: steer. Right trigger: gas. Left trigger: brake.'
    Write-Host 'Y / Triangle: view. B / Circle: music. Right stick click: recenter. Both grips for 2 seconds: exit.'
}

# Child-only environment: no global or parent-process runtime changes.
$asw = $null; $metaMutex = $null; $ownsMutex = $false
$sessionMutex = $null; $ownsSessionMutex = $false
$journal = Join-Path $root 'Diagnostics\meta-asw-recovery.json'
try {
    $sessionMutex = New-Object Threading.Mutex($false, 'Local\HarleyVR-Game-Session')
    try { $ownsSessionMutex = $sessionMutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsSessionMutex = $true }
    if (-not $ownsSessionMutex) { throw 'Another HarleyVR launcher is active. Close its game normally first.' }
    if (Get-Process -Name supermodel,candidate -ErrorAction SilentlyContinue) { throw 'A game is already running. It has not been interrupted.' }
    if ($Runtime -eq 'Meta') {
        $metaMutex = New-Object Threading.Mutex($false, 'Local\HarleyVR-RiftS-ASW-Guard')
        try { $ownsMutex = $metaMutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
        if (-not $ownsMutex) { throw 'Another HarleyVR Meta launcher is active. Close its game normally first.' }
        $runner = New-MetaAswRunner $runtimeInfo.DiagnosticCLI
        $null = Repair-MetaAswPending -Path $journal -Runner $runner
        if ($classicMeta -and -not $desktopMetaChoice) {
            $preset = Invoke-HarleyVRMetaGraphicsPicker -Executable $pickerExe -RuntimeManifest $runtimePath -WorkingDirectory $root -Preset $preset
            if (-not $preset) { return }
            $tokens = @($rom) + @(Get-HarleyVRLaunchOptions Meta -MetaRenderPreset $preset -MetaArcadeOnly)
        }
        $asw = Start-MetaAswGuard -Path $journal -Runner $runner
    }
    $makeChild = {
        param([string[]]$childTokens)
        $child = New-Object Diagnostics.Process
        if ($Runtime -eq 'SteamVR') {
            $childTokens = @(Get-HarleyVRVisibilityTokens $childTokens $preferencesPath)
        }
        $child.StartInfo = New-HarleyVRGameStartInfo $exe (ConvertTo-HarleyVRCommandLine $childTokens) $root $runtimePath
        $child.StartInfo.EnvironmentVariables.Remove('SMVR_HEADSET_GPU_TIMING')
        return $child
    }
    if (-not $classicMeta) {
        $callbacks = @{}
        if ($fullMeta) { $callbacks.OnGameStarted = { param($game) Set-MetaAswGame $asw $game } }
        $null = Invoke-HarleyVRModeSession -Arguments $tokens -RestartArguments $restartTokens -ProcessFactory $makeChild @callbacks
    } else {
        $child = & $makeChild $tokens
        $started = $false
        try {
            $started = $child.Start()
            if (-not $started) { throw 'The game process did not start.' }
            Set-MetaAswGame $asw $child
            try { Set-HarleyVRMetaRenderPreset $metaPreferences $preset }
            catch { Write-Warning "The ride is running at $preset. Windows could not save that preset for next time." }
            $child.WaitForExit()
            if ($child.ExitCode -ne 0) { throw "The game exited with code $($child.ExitCode). See Supermodel.log." }
        } finally {
            try { if ($started -and -not $child.HasExited) { $child.WaitForExit() } }
            finally { $child.Dispose() }
        }
    }
} finally {
    # The session helper waits for each actual child even if journaling fails.
    # One startup-settings restart stays inside this same ASW guard and mutex.
    try {
        if ($asw) {
            try { $null = Complete-MetaAswGuard $asw }
            catch { throw "Meta ASW restoration needs attention: $($_.Exception.Message) Recovery is saved in $journal. Restart this same Meta launcher after closing the game to retry safely." }
        }
    } finally {
        if ($ownsMutex) { $metaMutex.ReleaseMutex() }
        if ($metaMutex) { $metaMutex.Dispose() }
        if ($ownsSessionMutex) { $sessionMutex.ReleaseMutex() }
        if ($sessionMutex) { $sessionMutex.Dispose() }
    }
}
