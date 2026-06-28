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

    throw "Could not find the FSX root. Rerun with -FsxRoot 'C:\Path\To\FSX'."
}

function Remove-BursGaugeLine {
    param([string]$PanelCfgPath)

    $lines = [System.IO.File]::ReadAllLines($PanelCfgPath)
    $filtered = New-Object 'System.Collections.Generic.List[string]'
    $removed = 0
    $skipComment = $false

    foreach ($line in $lines) {
        if ($line -match '^\s*//\s*Ballistic Upset Recovery System invisible logic gauge\s*$') {
            $skipComment = $true
            $removed++
            continue
        }

        if ($line -match '^\s*gauge\d+\s*=\s*BURS!BURS\s*,') {
            if (-not $skipComment) {
                $removed++
            }
            $skipComment = $false
            continue
        }

        $skipComment = $false
        $filtered.Add($line)
    }

    if ($removed -gt 0) {
        $timestamp = Get-Date -Format "yyyyMMddHHmmss"
        Copy-Item -LiteralPath $PanelCfgPath -Destination "$PanelCfgPath.burs-uninstall-backup-$timestamp" -Force
        [System.IO.File]::WriteAllLines($PanelCfgPath, [string[]]$filtered, [System.Text.Encoding]::ASCII)
    }

    return $removed
}

$resolvedRoot = Resolve-FsxRoot -RequestedRoot $FsxRoot
Write-Host "Removing BURS from FSX root: $resolvedRoot"

$touched = 0
foreach ($aircraft in $TargetAircraft) {
    $panelRoot = Join-Path $resolvedRoot "SimObjects\Airplanes\$($aircraft.Folder)\panel"
    $panelCfg = Join-Path $panelRoot "panel.cfg"
    $destGauge = Join-Path $panelRoot "BURS"

    if (Test-Path -LiteralPath $panelCfg -PathType Leaf) {
        $removed = Remove-BursGaugeLine -PanelCfgPath $panelCfg
        if ($removed -gt 0) {
            Write-Host "$($aircraft.Name): removed panel.cfg BURS entry."
            $touched++
        } else {
            Write-Host "$($aircraft.Name): no panel.cfg BURS entry found."
        }
    } else {
        Write-Warning "Skipping $($aircraft.Name): panel.cfg not found at '$panelCfg'."
    }

    if (Test-Path -LiteralPath $destGauge -PathType Container) {
        Remove-Item -LiteralPath $destGauge -Recurse -Force
        Write-Host "$($aircraft.Name): removed copied BURS gauge folder."
        $touched++
    }
}

if ($touched -eq 0) {
    Write-Host "No BURS installation artifacts were found."
} else {
    Write-Host "BURS uninstall complete. Restart FSX or reload the aircraft."
}
