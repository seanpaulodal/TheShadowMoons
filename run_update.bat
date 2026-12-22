@echo off
setlocal enabledelayedexpansion

:: TSM Update Integration Script
:: Copies new assets from the update package into The Shadow Moons project

set "SRC=E:\SeansFiles\tsm-new-update-2026(working!!!)\tsm-new-update-2026\tsm-new-update-2026"
set "DST=C:\Users\ADMIN\Documents\the-shadow-moons"

echo ==========================================================
echo  The Shadow Moons - Asset Update Integration
echo ==========================================================
echo.

:: Create destination directories
for %%d in (assets wepon assets weapons assets characters assets enemies assets animations assets fonts assets icons assets enemyportraits assets shaders assets petmounts assets trainingdummy) do (
    set "ddir=%%~d"
    if not exist "%DST%\%ddir%" mkdir "%DST%\%ddir%"
)

:: Ensure base directories exist
mkdir "%DST%\assets\weapons" 2>nul
mkdir "%DST%\assets\characters" 2>nul
mkdir "%DST%\assets\enemies" 2>nul
mkdir "%DST%\assets\animations" 2>nul
mkdir "%DST%\assets\fonts" 2>nul
mkdir "%DST%\assets\icons" 2>nul
mkdir "%DST%\assets\enemyportraits" 2>nul
mkdir "%DST%\assets\shaders" 2>nul
mkdir "%DST%\assets\petmounts" 2>nul
mkdir "%DST%\assets\trainingdummy" 2>nul

:: Copy Weapons
if exist "%SRC%\Weapons" (
    echo [Weapons] copying...
    xcopy "%SRC%\Weapons\*" "%DST%\assets\weapons\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Characters
if exist "%SRC%\Characters" (
    echo [Characters] copying...
    xcopy "%SRC%\Characters\*" "%DST%\assets\characters\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Enemies
if exist "%SRC%\Enemies" (
    echo [Enemies] copying...
    xcopy "%SRC%\Enemies\*" "%DST%\assets\enemies\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Animations
if exist "%SRC%\Animations" (
    echo [Animations] copying...
    xcopy "%SRC%\Animations\*" "%DST%\assets\animations\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Fonts (Cinzel)
if exist "%SRC%\Cinzel font" (
    echo [Fonts] copying...
    xcopy "%SRC%\Cinzel font\*" "%DST%\assets\fonts\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Icons
if exist "%SRC%\TSM_ICONS" (
    echo [Icons] copying...
    xcopy "%SRC%\TSM_ICONS\*" "%DST%\assets\icons\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Enemy Portraits
if exist "%SRC%\EnemyPortrait" (
    echo [EnemyPortraits] copying...
    xcopy "%SRC%\EnemyPortrait\*" "%DST%\assets\enemyportraits\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Shaders
if exist "%SRC%\Shaders" (
    echo [Shaders] copying...
    xcopy "%SRC%\Shaders\*" "%DST%\assets\shaders\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Pet Mounts
if exist "%SRC%\PetMounts" (
    echo [PetMounts] copying...
    xcopy "%SRC%\PetMounts\*" "%DST%\assets\petmounts\" /E /I /Y >nul 2>&1
    echo   Done
)

:: Copy Training Dummy
if exist "%SRC%\TrainingDummy" (
    echo [TrainingDummy] copying...
    xcopy "%SRC%\TrainingDummy\*" "%DST%\assets\trainingdummy\" /E /I /Y >nul 2>&1
    echo   Done
)

echo.
echo ==========================================================
echo  All assets copied successfully!
echo  Open Godot and it will auto-import the new resources.
echo  If you get import errors, just delete .godot/imported/
echo  and let Godot re-import everything.
echo ==========================================================
pause
