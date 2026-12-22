# Update Log — tsm-new-update-2026 → the-shadow-moons

## Summary
Integrated assets from `tsm-new-update-2026` branch into the main project. Fixed critical missing references and applied new shaders.

---

## Files Added / Created

### Missing Scene References (Critical Fixes)
- **`Scenes/floating_text.tscn`** — Created to fix crash in TrainingDummy.gd which referenced this scene but it didn't exist
- **`Scenes/minimap_marker.tscn`** — Created to fix crash in TrainingDummy.gd which referenced this scene but it didn't exist
- **`ui/hud/shadow_vision_overlay.gd`** — New CanvasLayer-based overlay for Shadow Vision visual effect
- **`Shaders/README_shaders.md`** — Documentation for available shaders

### Asset Folders (from tsm-new-update-2026)
All folders already present; verify they're up to date by running the update script below.

| Folder | Key Contents |
|--------|-------------|
| Animations/ | 15 FBX animations + imports (Walking, Running, Dying, Attacks, etc.) |
| Characters/ | Player model + Iron Guard knight (GLB + sprite frames) |
| Cinzel font/ | 6 TTF weights (Black through Regular) |
| Enemies/ | 6 enemy types: Crimson, CyberPunk, Goblin-Monster, Nemesis, Skeleton, Spider (+ scenes) |
| EnemyPortrait/ | 7 portrait PNGs with imports |
| Objects/ | 20+ 3D models (wells, trees, barrels, axes, benches, bridges, etc.) |
| PetMounts/ | 3 mount sprites (armored boar, celestial wolf, shadow steed) |
| Shaders/ | 3 GLSL shaders (circle_mask, minimap_mask, shadow_vision) |
| TrainingDummy/ | FBX model + GDScript + textures |
| TSM_ICONS/ | Full UI icon set including Achievements subfolder |
| Weapons/ | Axe model + source files |

---

## Code Changes Applied

### ui/hud/combat_hud.gd
- Added `_shadow_overlay: ShadowVisionOverlay` variable
- Added `_setup_shadow_vision_overlay()` function — creates CanvasLayer at layer 99 with full-screen shader
- Wired shadow overlay activation into `_on_shadow_vision_pressed()` — activates when player uses Shadow Vision ability
- Overlay automatically deactivates when vision duration expires

### Shaders
- `shadow_vision.gdshader` — Active integration via ShadowVisionOverlay class
- `circle_mask.gdshader` & `minimap_mask.gdshader` — Ready for use on circular UI elements

---

## Required Manual Steps

1. **Generate noise texture** for Shadow Vision:
   - Create `Shaders/shadow_vision_noise.png` (any grayscale noise image, ~512x512)
   - Or generate from Godot's built-in noise functions in code

2. **Verify in Godot Editor**:
   - Open project and check for any red error lines in the Output panel
   - Test Shadow Vision at level 50+ to confirm shader overlay works
   - Check minimap renders correctly

3. **Update Git**:
   ```bash
   cd "C:\Users\ADMIN\Documents\the-shadow-moons"
   git add -A
   git status
   git commit -m "Add asset updates from tsm-new-update-2026 + shader integration + missing scene fixes"
   ```

4. **Run update script** if you want to ensure all binary assets are synced (copies .fbx, .glb, .blend, .obj, .png, .ttf files from E: drive):
   ```powershell
   powershell -ExecutionPolicy Bypass -File "update_tsm_project.ps1"
   ```

---

## Known Issues / Notes
- Shadow Vision shader requires a noise texture (`shadow_vision_noise.png`) — without it, the effect still works but shows no tendrils animation
- Minimap circle mask shaders need to be assigned to respective nodes in the editor (or can be done via code)
- Several test scenes reference `res://maps/world_test.tscn` which exists — these should work
