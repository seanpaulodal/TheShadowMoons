# TSM Update Integration Script
# Run this from PowerShell to copy new assets from the update package

$SrcBase = "E:\SeansFiles\tsm-new-update-2026(working!!!)\tsm-new-update-2026\tsm-new-update-2026"
$DstBase = "C:\Users\ADMIN\Documents\the-shadow-moons"
$AssetsDir = "$DstBase\assets"

Write-Host "=========================================================="
Write-Host " The Shadow Moons - Asset Update Integration"
Write-Host "=========================================================="
Write-Host ""

# Create asset directories
$Dirs = @(
    "assets/weapons",
    "assets/characters",
    "assets/enemies",
    "assets/animations",
    "assets/fonts",
    "assets/icons",
    "assets/enemyposterportraits",
    "assets/shaders",
    "assets/petmounts",
    "assets/trainingdummy"
)

foreach ($dir in $Dirs) {
    $fullPath = Join-Path $DstBase $dir
    if (-not (Test-Path $fullPath)) {
        New-Item -ItemType Directory -Path $fullPath -Force | Out-Null
        Write-Host "  [+] Created: $dir"
    }
}

# Mapping of source dir names -> dest relative paths
$Mappings = @{
    "Weapons"       = "assets/weapons"
    "Characters"    = "assets/characters"
    "Enemies"       = "assets/enemies"
    "Animations"    = "assets/animations"
    "Cinzel font"   = "assets/fonts"
    "TSM_ICONS"     = "assets/icons"
    "EnemyPortrait" = "assets/enemyposterportraits"
    "Shaders"       = "assets/shaders"
    "PetMounts"     = "assets/petmounts"
    "TrainingDummy" = "assets/trainingdummy"
}

$totalCopied = 0
$totalSkipped = 0
$totalErrors = 0

foreach ($srcFolder in $Mappings.Keys) {
    $srcPath = Join-Path $SrcBase $srcFolder
    $dstRel = $Mappings[$srcFolder]
    $dstPath = Join-Path $DstBase $dstRel

    if (Test-Path $srcPath) {
        $count = 0
        $skip = 0
        $errors = 0

        # Get all files recursively, skip temp files
        $files = Get-ChildItem -Path $srcPath -Recurse -File | Where-Object {
            $_.Name -notlike "*~*" -and
            $_.Extension -notin @(".tmp") -and
            $_.FullName -notlike "*\.import13480250.tmp"
        }

        foreach ($file in $files) {
            $relPath = $file.FullName.Substring($srcPath.Length).TrimStart("\")
            $destFile = Join-Path $dstPath $relPath
            $destDir = Split-Path $destFile -Parent

            if (-not (Test-Path $destDir)) {
                New-Item -ItemType Directory -Path $destDir -Force | Out-Null
            }

            # Skip if identical
            if (Test-Path $destFile) {
                $srcSize = $file.Length
                $dstSize = (Get-Item $destFile).Length
                if ($srcSize -eq $dstSize) {
                    $skip++
                    continue
                }
            }

            try {
                Copy-Item -Path $file.FullName -Destination $destFile -Force
                $count++
            } catch {
                $errors++
                Write-Host "  [ERROR] $srcFolder/$relPath : $($_.Exception.Message)"
            }
        }

        Write-Host "  [$srcFolder] +$count copied, $skip skipped (identical), $errors errors"
        $totalCopied += $count
        $totalSkipped += $skip
        $totalErrors += $errors
    } else {
        Write-Host "  [$srcFolder] NOT FOUND at $srcPath"
    }
}

Write-Host ""
Write-Host "=========================================================="
Write-Host " COMPLETION SUMMARY"
Write-Host "=========================================================="
Write-Host "  Copied:   $totalCopied files"
Write-Host "  Skipped:  $totalSkipped identical files"
Write-Host "  Errors:   $totalErrors"
Write-Host ""
Write-Host " Next steps:"
Write-Host "  1. Open The Shadow Moons in Godot"
Write-Host "  2. Godot will auto-import FBX/GLB/PNG textures"
Write-Host "  3. If import fails, clear .godot/imported/ folder"
Write-Host "=========================================================="
