[CmdletBinding()]
param(
    [string]$FsxRoot
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

$TargetAircraft = @(
    [pscustomobject]@{ Name = "Cessna 172 Skyhawk"; Folder = "C172" },
    [pscustomobject]@{ Name = "Beechcraft Bonanza A36"; Folder = "Beech_Bonanza_A36" },
    [pscustomobject]@{ Name = "Maule M7 260C Orion"; Folder = "Maule_M7_260C" }
)

function Test-FsxRoot {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $false
    }

    $airplanes = Join-Path $Path "SimObjects\Airplanes"
    return (Test-Path -LiteralPath $airplanes -PathType Container)
}

function Resolve-FsxRoot {
    param([string]$RequestedRoot)

    if ($RequestedRoot) {
        $resolved = (Resolve-Path -LiteralPath $RequestedRoot).Path
        if (-not (Test-FsxRoot $resolved)) {
            throw "FSX root not found at '$resolved'. Expected SimObjects\Airplanes under that path."
        }
        return $resolved
    }

    $scriptRoot = $PSScriptRoot
    $candidates = @(
        (Get-Location).Path,
        $scriptRoot,
        (Split-Path -Parent $scriptRoot)
    ) | Where-Object { $_ } | Select-Object -Unique

    foreach ($candidate in $candidates) {
        if (Test-FsxRoot $candidate) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    throw "Could not find the FSX root. Copy this package into the FSX Steam Edition folder or rerun with -FsxRoot 'C:\Path\To\FSX'."
}

function Get-PanelSection {
    param([string[]]$Lines)

    $sections = @()
    for ($i = 0; $i -lt $Lines.Length; $i++) {
        if ($Lines[$i] -match '^\s*\[(?<name>[^\]]+)\]\s*$') {
            $sections += [pscustomobject]@{ Name = $Matches["name"]; Index = $i }
        }
    }

    $vcockpit = $sections | Where-Object { $_.Name -match '^Vcockpit\d+$' } | Select-Object -First 1
    if ($vcockpit) {
        return $vcockpit
    }

    $window00 = $sections | Where-Object { $_.Name -ieq "Window00" } | Select-Object -First 1
    if ($window00) {
        return $window00
    }

    $window = $sections | Where-Object { $_.Name -match '^Window\d+$' } | Select-Object -First 1
    if ($window) {
        return $window
    }

    return $null
}

function Get-SectionEndIndex {
    param(
        [string[]]$Lines,
        [int]$StartIndex
    )

    for ($i = $StartIndex + 1; $i -lt $Lines.Length; $i++) {
        if ($Lines[$i] -match '^\s*\[[^\]]+\]\s*$') {
            return $i
        }
    }

    return $Lines.Length
}

function Get-NextGaugeName {
    param(
        [string[]]$Lines,
        [int]$StartIndex,
        [int]$EndIndex
    )

    $used = New-Object 'System.Collections.Generic.HashSet[int]'
    for ($i = $StartIndex + 1; $i -lt $EndIndex; $i++) {
        if ($Lines[$i] -match '^\s*gauge(?<num>\d+)\s*=') {
            [void]$used.Add([int]$Matches["num"])
        }
    }

    $next = 0
    while ($used.Contains($next)) {
        $next++
    }

    return ("gauge{0:D2}" -f $next)
}

function Add-BursGaugeLine {
    param([string]$PanelCfgPath)

    $lines = [System.IO.File]::ReadAllLines($PanelCfgPath)
    foreach ($line in $lines) {
        if ($line -match '^\s*gauge\d+\s*=\s*BURS!BURS\s*,') {
            return "already-present"
        }
    }

    $section = Get-PanelSection -Lines $lines
    if (-not $section) {
        throw "No [VcockpitNN] or [WindowNN] section found in '$PanelCfgPath'."
    }

    $sectionEnd = Get-SectionEndIndex -Lines $lines -StartIndex $section.Index
    $gaugeName = Get-NextGaugeName -Lines $lines -StartIndex $section.Index -EndIndex $sectionEnd
    $gaugeLine = "$gaugeName=BURS!BURS, 0,0,1,1"

    $list = New-Object 'System.Collections.Generic.List[string]'
    $list.AddRange([string[]]$lines)
    $list.Insert($sectionEnd, $gaugeLine)
    $list.Insert($sectionEnd, "// Ballistic Upset Recovery System invisible logic gauge")

    $timestamp = Get-Date -Format "yyyyMMddHHmmss"
    Copy-Item -LiteralPath $PanelCfgPath -Destination "$PanelCfgPath.burs-backup-$timestamp" -Force
    [System.IO.File]::WriteAllLines($PanelCfgPath, [string[]]$list, [System.Text.Encoding]::ASCII)

    return "added to [$($section.Name)] as $gaugeName"
}

$resolvedRoot = Resolve-FsxRoot -RequestedRoot $FsxRoot
$sourceGauge = Join-Path $PSScriptRoot "Gauges\BURS"
if (-not (Test-Path -LiteralPath (Join-Path $sourceGauge "BURS.xml") -PathType Leaf)) {
    throw "Gauge source not found at '$sourceGauge'. Keep install-burs.ps1 next to the Gauges\BURS folder."
}

Write-Host "Installing BURS into FSX root: $resolvedRoot"

$installed = 0
foreach ($aircraft in $TargetAircraft) {
    $aircraftRoot = Join-Path $resolvedRoot "SimObjects\Airplanes\$($aircraft.Folder)"
    $panelRoot = Join-Path $aircraftRoot "panel"
    $panelCfg = Join-Path $panelRoot "panel.cfg"

    if (-not (Test-Path -LiteralPath $panelCfg -PathType Leaf)) {
        Write-Warning "Skipping $($aircraft.Name): panel.cfg not found at '$panelCfg'."
        continue
    }

    $destGauge = Join-Path $panelRoot "BURS"
    if (-not (Test-Path -LiteralPath $destGauge -PathType Container)) {
        New-Item -ItemType Directory -Path $destGauge | Out-Null
    }

    Copy-Item -Path (Join-Path $sourceGauge "*") -Destination $destGauge -Recurse -Force
    $result = Add-BursGaugeLine -PanelCfgPath $panelCfg
    Write-Host "$($aircraft.Name): gauge files copied; panel.cfg $result."
    $installed++
}

if ($installed -eq 0) {
    throw "No target aircraft were installed. Confirm the default FSX aircraft folders are present."
}

Write-Host "BURS installation complete. Restart FSX or reload the aircraft before testing."
