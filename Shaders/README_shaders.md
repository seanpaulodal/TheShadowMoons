# Shaders Directory

This directory contains all Godot 4 GLSL shaders used in The Shadow Moons.

## Available Shaders

### circle_mask.gdshader
A rounded-rectangle mask shader. Used for circular UI elements like the minimap container.
Parameters:
- `rect_size`: Size of the rectangle in pixels (default: 128x128)
- `corner_radius`: Per-corner radii as vec4 (top-left, top-right, bottom-right, bottom-left)
- `softness`: Anti-aliasing blur width

### minimap_mask.gdshader
Same as circle_mask.gdshader — exported separately for the minimap. Applies a rounded-box mask to the minimap viewport texture.

### shadow_vision.gdshader
Full-screen post-process for the Shadow Vision ability. Requires:
- `noise_tex`: A grayscale noise/smile texture for the drifting tendrils effect
  - **IMPORTANT**: You must provide `res://Shaders/shadow_vision_noise.png` or assign one
  - Without it, the shader works but shows no noise tendrils
- `enemy_mask`: A separate render target showing enemy silhouettes
  - This is populated by a secondary "mask camera" that only renders enemies
- Other uniforms control color grading, vignette, edge detection, and pulse effects

## Required Texture
Create a simple grayscale noise texture named `shadow_vision_noise.png` (512x512 or 1024x1024) and place it in this folder.
You can generate one using any noise tool or take a photo of TV static/grain.

## Integration Status
- `circle_mask.gdshader` — Ready (assigned via code to minimap Container)
- `minimap_mask.gdshader` — Ready (same as circle_mask)
- `shadow_vision.gdshader` — Integrated into ShadowVisionOverlay system
  - Activates automatically when player uses Shadow Vision at level 50+
  - Deactivates after duration expires or cooldown ends
