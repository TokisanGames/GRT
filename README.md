# Render Tuner

Render Tuner for Godot (RTG) is a persistent run-time overlay tuner for the Godot renderer.

Run in game, tune the renderer, and the config is saved and applied to future runs.


## Why Is It Needed?

Godot rendering settings are spread all over the place: the Environment, Viewport, RenderingServer, Project Settings, and scene node parameters for cameras, lights, reflection probes, voxel gi, etc. Tuning a game's look means running the game while tweaking editor settings on another screen or window, hunting through disparate sections for settings, while moving your game camera around to explore the environment. It's unwieldly.

RTG allows you to work in a more professional workflow as a film colorist or VFX artist would with centralized access to all settings, and quick toggling between saved profiles so you can rapidly compare before and afters.

Install the plugin, run the game, press the hotkey, and you get a free-fly camera and an overlay to tune all settings. Those settings are automatically saved and reloaded on future scene loads. When closed, RTG has no cost per frame.


## Features

* AO Implementations: CORTAO, XeGTAO
* In-editor and in-game video scopes: waveform, RGB parade, vectorscope, histogram
* Runtime overlay to configure lighting & post effects
* Persistent settings globally or per scene


## Requirements

### Core Requirements

* Godot 4.3+

RTG can be used to configure available built-in settings on any renderer.


### Optional Module Requirements

The optional modules use the CompositorEffect, Compute, and the normal-roughness buffer available only in the Forward+ renderer. They do not work on Mobile or Compatibility.

All Modules
* Forward+ renderer (Vulkan or D3D12)

CORTAO + D3D12
* Shader Model 6.7 with `Advanced Texture Ops`. Use Vulkan if not available.
* GT 1030 (Pascal); AMD Vega 10 (Vega) / RX 5300 (RDNA); Intel Arc B570 (Xe2)

All modern NVidia and AMD _desktop_ cards and the newest Intel cards should work fine. Use Vulkan for older desktop cards.


## Installation Instructions

* Download the plugin and place `addons/render_tuner` in your project.
* Activate the plugin in Project Settings / Plugins. RTG registers itself as an autoload, and deregisters on deactivation.
* Run your game or a scene.
* Press the RTG activation key (Alt+\` by default). This pauses the game, provides a free-fly camera, and opens the RTG overlay. With Pause the game off in RTG Settings (or `P`), the game keeps running on its own camera instead.
* Change settings as desired, which are automatically saved and loaded at start.


Notes:
* The config file is written to res://rtg_config.ini if run from the editor, or user://rtg_config.ini in an export build.
* Optional modules in `addons/render_tuner/src/modules/` are detected at startup and safe to delete.
* CORTAO and XeGTAO have two modes:
  * Multiply (default) applies AO to the whole screen, after transparent objects. It works with all materials, but also darkens direct light, emission, and transparent surfaces in front of occluded areas.
  * Materials feeds AO into the AO channel of materials. This runs after the depth prepass. You must use ShaderMaterials and the snippet found in `addons/render_tuner/extras/materials/ao_demo_material.gdshader`. It more correctly handles occluded areas, darkens ambient light, and combines AO with the material's AO.
  

## RTG Overlay Controls

Press the overlay activation key (Alt+\` by default) to bring up the overlay. The following controls are available:

| Key | Action |
| --- | --- |
| `F12` / `X` | Change between Overlay Panel, FPS/GPU HUD, Hidden |
| `F11` | Toggle full screen |
| `Esc` | Toggle mouse capture |
| LMB | Capture mouse |
| RMB | Toggle mouse capture |
| `W A S D Q E` | Fly |
| `Shift` | Sprint |
| Mouse wheel | Camera FOV 30°–110° |
| `T` / `L` / `K` / `C` | Toggle textures / lighting / sky / color |
| `Z` | Toggle zebra stripes on clipped areas |
| `V` | Toggle the video scopes |
| `P` | Toggle pausing the game while RTG is open |
| `R` | Reset camera |
| `1` ... `0` | Load a comparison slot into the compared sections |
| `Tab` / `SHIFT+TAB` | Rotate through the filled comparison slots |
| `CTRL+S` | Save changes (when Autosave is off) |
| `CTRL+Z` | Undo setting changes |
| `CTRL+SHIFT+Z` | Redo setting changes |


Note:
* **Labels are clickable** and reset the slider to the project starting value.


## Renderer Support

Availability of individual features depends on the renderer and Godot version:

| Feature 				| Forward+ 	| Mobile 	| Compatibility	|
| --- 					| --- 		| --- 		| --- 			|
| Lighting				|			|			|				|
| Lights/Shadows		| ✔️ 		| ✔️ 		| ✔️ 			|
| Sky/Ambient Light		| ✔️ 		| ✔️ 		| ✔️ 			|
| Contact shadows 		| ✔️ (4.8+)	| ❌ 		| ❌ 			|
| Multi-bounce AO		| ✔️ (4.8+)	| ❌ 		| ❌ 			|
| Ambient Occlusion		|			|			|				|
| Built-in SSAO 		| ✔️ 		| ❌ 		| ✔️ (4.6+) 		|
| CORTAO 		 		| ✔️ 		| ❌ 		| ❌ 			|
| XeGTAO 				| ✔️ 		| ❌ 		| ❌ 			|
| Global Illumination	|			|			|				|
| SSIL 					| ✔️ 		| ❌ 		| ❌ 			|
| SDFGI 				| ✔️ 		| ❌ 		| ❌ 			|
| VoxelGI 				| ✔️ 		| ❌ 		| ❌ 			|
| Tonemapping 			| ✔️ 		| ✔️ 		| ✔️ 			|
| Anti-Aliasing			|			|			|				|
| MSAA	 				| ✔️ 		| ✔️ 		| ✔️ 			|
| FXAA 					| ✔️ 		| ✔️ 		| ❌ 			|
| SMAA 					| ✔️ (4.5+)	| ✔️ (4.5+)	| ❌ 			|
| TAA 					| ✔️ 		| ❌ 		| ❌ 			|
| Debanding 			| ✔️ 		| ✔️ 		| ❌ 			|
| Fog					|			|			|				|
| Depth/height fog 		| ✔️ 		| ✔️ 		| ✔️ 			|
| Volumetric fog 		| ✔️ 		| ❌ 		| ❌ 			|
| Misc Post FX			|			|			|				|
| SS Reflections 		| ✔️ 		| ❌ 		| ❌ 			|
| Glow 					| ✔️ 		| ✔️ 		| ✔️ 			|
| Color Adjustments 	| ✔️ 		| ✔️ 		| ✔️ 			|
| RTG Tools				|			|			|				|
| Video scopes			| ✔️ 		| ✔️ 		| ❌ 			|
| Zebra stripes			| ✔️ 		| ✔️ 		| ✔️ 			|



## Future Plans

* Camera attributes (via sky3d) don't update while paused
* Save snippets into named profiles (e.g. AO low, medium, high)
* Do profiles per section - All, 0-9 ; or global/profile
* Allow export of profiles
* Review environment, expose reflection source, others
* Use RT pumbing https://github.com/godotengine/godot/pull/99119
* Clean up / move AO example shader
* Save screenshots
* Hotkeys by options
* Expose editor shortcut key that spawns overlay
* Save Camera, Sun settings, expand sun ranges
* Disable autoload
* CORTAO: Add support for shader model 6.6 workarounds (R32_SFLOAT packed buffer + UNORM LUT copies (upstream ships UNORM tables) + the RGBA8 filter path)
* CORTAO: 16-bit option for more performance, less comptability
* CORTAO: better filtering
* CORTAO & XeGTAO: distance
* Implement SSGI (+cortao) and/or new SSIL (+vbao)
* holographic radiance cascades
* Expose remaining Environment parameters (e.g. lut)
* Add user profiles (overcast, sunny)
* Add LUTs
* Refine API
* Look at compositor effects: https://github.com/DevPoodle/compositor-effect-library
https://github.com/nekotogd/Raytracing_Godot4
* Write compute shaders in godot https://godotengine.org/asset-library/asset/2415
https://github.com/pascal-ballet/ComputeShaderStudio
http://www.rajinshankar.com/projects/godot-raytracing.html
https://www.antoniocaggiano.eu/posts/integrating-vulkan-ray-tracing-in-godot/
* Screen space detail (SSD) or S/POM



## Attribution

* Circular Occluder Ray-Traced Ambient Occlusion - CORTAO v1.0.3
Reference implementation, Daniel Isheden, MIT https://github.com/theagentd/CORTAO

* Intel Ground Truth Ambient Occlusion - XeGTAO
Reference implementation, Intel Corporation, MIT https://github.com/GameTechDev/XeGTAO

* XeGTAO Godot implementation, Tom Wor, MIT https://github.com/tomwor/godot-xegtao

* Sponza Atrium Palace
Original model by Marko Dabrovic, 2002.
Improved version by Frank Meinl at Crytek.
CRYENGINE Limited License Agreement https://www.cryengine.com/ce-terms
https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/Sponza 
https://www.cryengine.com/asset-db/product/crytek/sponza-sample-scene


## License

MIT License
