# Render Tuner Design Notes

A short guide for new contributors: what RTG is, where the code lives, and how the main parts work. Installation and hotkeys are in `README.md`.


## 1. What RTG Is

Godot spreads its rendering settings across many places: the Environment, the Viewport, RenderingServer, Project Settings, camera attributes, and node parameters. Tuning a game's look means hunting through all of them, often while the game is running. RTG gathers them into one overlay that works on any game with no setup.

Install the plugin, run the game, press the hotkey, and you get a free-fly camera and an overlay to tune all settings, which are automatically saved and applied on future scene loads.

When the overlay is closed RTG costs nothing per frame.


## 2. File Layout

The RTG plugin lives in `addons/render_tuner/`

```text
plugin.cfg                         Plugin manifest

src/
  editor_plugin.gd                 Editor only: adds the RTG autoload, shader globals and the RTG menu
  rtg_autoload.gd                  RTGAutoload: the RTG autoload. Watches scenes, applies saved settings, opens the overlay, public API
  rtg_log.gd                       RTGLog: debug logging

  core/                            Always running; no UI, no per-frame work
    rtg_scene.gd                   RTGScene: finds what the game renders with: viewport, camera, environment, sun, lights, VoxelGI, probes
    rtg_node_index.gd              RTGNodeIndex: keeps a list of the few node types RTG cares about
    rtg_scene_toggles.gd           RTGSceneToggles: debug toggles: textures, lighting, sky off
    rtg_config_store.gd            RTGConfigStore: reads and writes rtg_config.ini

    effects/
      rtg_effects.gd               RTGEffects: effect choices per section (AO, GI) and module discovery
      rtg_compositor_host.gd       RTGCompositorHost: keeps module effects on the camera that renders
      rtg_effect_provider.gd       RTGModuleEffectProvider: one module's settings

    settings/
      rtg_settings.gd              RTGSettings: the one place to read, change, reset and save settings
      rtg_settings_catalog.gd      RTGSettingsCatalog: the list of sections and their providers
      rtg_settings_provider.gd     RTGSettingsProvider: base class for a source of settings
      rtg_schema_builder.gd        RTGSchemaBuilder: turns Godot's property lists into rows
      rtg_property_enum.gd         RTGPropertyEnum: Environment, Viewport and sun properties
      rtg_group_provider.gd        RTGGroupProvider: one setting written to many objects (camera attributes, VoxelGI, reflection probe)
      rtg_rendering_server.gd      RTGRenderingServer: RenderingServer settings
      rtg_engine_settings.gd       RTGEngineSettings: FPS cap and vsync
      rtg_project_settings.gd      RTGProjectSettings: rendering project settings
      rtg_integration_provider.gd  RTGIntegrationProvider: settings of another plugin's node
      rtg_layers.gd                RTGLayers: each section's Global / Scene layers, and the comparison slots
      rtg_routes.gd                RTGRoutes: which section shows each setting, and the blocklist
      rtg_docs.gd                  RTGDocs: tooltip text from the editor's cached class reference
      rtg_layout.gd                RTGLayout: section order, and a project's own hidden/renamed rows
      rtg_prefs.gd                 RTGPrefs: RTG's own preferences (hotkey, save on/off, scopes)

  session/                         Exists only while the overlay is open
    rtg_tuner.gd                   RTGTuner: opens and closes the overlay, saves changes
    rtg_panel.gd                   RTGPanel: the settings panel
    rtg_hud.gd                     RTGHud: FPS, GPU time and VRAM readout
    rtg_fly_camera.gd              RTGFlyCamera: the free-fly camera
    rtg_input_shim.gd              RTGInputShim: takes mouse and keys before the game sees them
    rtg_history.gd                 RTGHistory: undo and redo

  scopes/                          Video scopes, in the editor and the overlay
    rtg_scopes.gd                  RTGScopes: the row of scopes at the bottom of a view
    rtg_scope_view.gd              RTGScopeView: one scope's frame, scale and labels
    rtg_scopes_gpu.gd              RTGScopesGPU: counts the pixels and draws the traces on the GPU

  integrations/                    Optional support for other plugins, safe to delete
    rtg_sky3d.gd                   RTGSky3D: settings of the Sky3D plugin

  modules/                         Optional effects, safe to delete
    xegtao/                        XeGTAOEffect: XeGTAO ambient occlusion
    cortao/                        CortaoEffect: CORTAO ambient occlusion

extras/
  materials/                       Shader include and demo material for the AO modules

shared/
  white.png                        Default texture for the AO shader globals
  ao_apply_msaa.gd                 RTGAOApplyMSAA: darkens the MSAA color buffer with AO
  ao_temporal.gd                   RTGAOTemporal: the AO modules' temporal filter
  icons/                           Editor icons copied from Godot (MIT), for the running game
```


## 3. How RTG Hooks Into A Game

- **Installation** - Enabling the editor plugin adds `RTG` as an autoload, and removes it on deactivation. The autoload is the only thing RTG inserts into a running game.


- **Forensic Analysis** - At game start, RTG reads the game's starting values you have set in project settings, code, or node parameters.

Next, RTG explores the tree to find what it needs. It listens to Godot's `node_added` and `node_removed` signals to capture things like cameras, WorldEnvironments, lights, SubViewports, VoxelGI, Reflection Probes, etc.

`retarget()` figures out how the game renders, e.g. the viewport (the root window, or a SubViewport if the game renders into one), the current camera, and the environment and lights that camera uses.


- **Applying Saved Settings** - When a scene loads from start up or via change_scene(), RTG discovers the nodes it needs, then applies each section's saved settings from the layer selected for it in that scene: Global, or the scene's own. An `apply_scene()` is provided for custom scene loaders to manually apply scene settings (see the API section).


- **Overlay Activation** - RTG uses _input() to capture the activation hotkey. When pressed, it pauses the game, creates a `RTGTuner` node, spawns its own fly camera and the overlay. With the Pause the game setting off, the game keeps running and renders through its own camera. It doesn't touch the game's camera or any values in the editor scene. Changes are made to `rtg_config.ini`, and the runtime nodes, RenderingServer, and Project Settings.


## 4. Where Settings Are Saved

Settings generally go in one file, `rtg_config.ini`, with some specific settings saved in Project Settings.

- When run from the editor it uses: `res://rtg_config.ini`, so changes can be committed in git with the project.
- On exported games, it reads `res://rtg_config.ini` for defaults, then uses: `user://rtg_config.ini` for the local configuration.

Each panel section has a Global layer, shared by every scene, and a Scene layer per scene. The section shows and edits the one selected for it in that scene: a scene's values don't override Global unless Scene is selected. Selecting Scene the first time copies Global. A section's reset button clears its selected layer (Scene reverts to Global, Global to the project settings) or, on Global, sets every value to its default, the state that shows the section's title upright.

Compare moves a section to the top of the panel and shows slots 1 ... 0 in the title bar. A slot holds the values of every compared section; the first compared section's values go into slot 1, and a section added later gets its values in every filled slot. Loading a slot (its button or number key) writes into each section's selected layer, so the layers always hold what is on screen; Ctrl+click or Ctrl+number saves what is on screen into a slot instead. Removing a section removes it from every slot; removing the last one clears them. Each slot shows the GPU frame time measured while it was on screen, for this session only.

The file has a `[global]` section and one section per scene, named by the scene's path, or by an id passed to `apply_scene()`; a scene's section also records which sections select Scene. The comparison and its slots are saved in `[global]`. Only changed values are saved, not everything.

With Autosave on, changes are written once per frame. With it off they wait for Save (Ctrl+S). The reset button in the title bar clears this scene's layers, Global, or the comparison.


## 5. How Settings Are Found

Rows are not written by hand. Each provider class knows how to enumerate the settings from one type of source:

| Provider | Settings | How rows are found |
| --- | --- | --- |
| `RTGPropertyEnum` | Environment, Viewport, sun | Godot's property list for that class, with its Inspector groups |
| `RTGGroupProvider` | Camera attributes, VoxelGI, reflection probes | Property list; writes go to every object |
| `RTGEngineSettings` | FPS cap, vsync | Fixed list |
| `RTGRenderingServer` | RenderingServer | A table of setters (no getters, values start from project settings) |
| `RTGProjectSettings` | Project settings | Every `rendering/` setting the engine defines, unless another provider shows it |
| `RTGModuleEffectProvider` | Custom modules (AO, GI) | The module's `get_schema()` |
| `RTGIntegrationProvider` | Other plugins (Sky3D) | The node's property list, filtered by a spec |

`rtg_routes.gd` sends each setting to a topic section (shadows, fog, AO...) by matching patterns against its Inspector group or project setting path, and blocks
the ones that don't affect the 3D image (2D, drivers, imports). A setting no pattern matches lands in Other, so a new engine's settings still show up.
`RTGSettingsCatalog` merges the rows, and `rtg_layout.gd` sets the section order. The panel draws whatever the catalog has, so adding a setting never needs panel code.

`RTGSettings` is the single entry point: `get_value`, `set_value`, `reset` and `clear` by section and key. Each provider remembers the value it found at start, so a reset returns to the game's value, not Godot's default.

Some sections are only visible when the element they are responsible for exists, e.g. if VoxelGI or Reflection Probes are in the scene.


## 6. Public API

All of RTG classes have docs accessible in the help built into Godot. Classes are prefixed with RTG.


### Accessing RTG
Games and plugins reach RTG through the autoload.

When the plugin is disabled, RTG is not autoloaded and does nothing. You can check that it exists, so your game will run without RTG:

```gdscript
var rtg: Node = get_node_or_null("/root/RTG")
if rtg:
    rtg.apply_scene(level_root)
```

Or if you plan to export your game with RTG, you can simply refer to it:
```gdscript
RTG.apply_scene(level_root)
```

### Notable functions

- **`open_tuner()` / `close_tuner()`** - Open or close the overlay via code.

- **`retarget()`** - Reconnects RTG to the scenes nodes. Use this after the game has changed cameras or environments.

- **`apply_scene(level_root: Node, scene_id: String = "")`** - For games with a custom scene loader that doesn't use change_scene(). Points RTG at the scene to explore and apply settings. `scene_id` matches the section in the ini. Empty uses the scene path.

- **`register_integration(spec: Dictionary) -> bool`**: Allows another plugin to add its node's settings to the panel. See `rtg_integration_provider.gd` for the keys and `rtg_sky3d.gd` for an example.


## 7. Writing A Custom Module

A module is an optional effect that uses the compositor, and exposes its settings to RTG. Included examples are the screen space AO implementations of XeGTAO and CORTAO. RTG adds the effect to the camera's `Compositor` when enabled and saves its settings in `rtg_config.ini`.

Place files in a dedicated folder under `addons/render_tuner/src/modules/`.

Create a `.gd` file that extends `CompositorEffect` and implements this interface:

- `get_section() -> String` - The name of the overlay section the module appears in, e.g. `"Ambient Occlusion"`, `"Global Illumination"`, or `"My Custom Effect"`. Modules naming the same section share it, and a new name adds a new section. RTG skips a module without it.

- `get_schema() -> Array` - An ordered list of available module settings. Each element is a Dictionary describing one setting, which RTG displays as one row in the panel:
  - `key`: the setting's name, matching the property of the module.
  - `label`: the text shown in the panel.
  - `type`: `"float"`, `"int"`, `"bool"` or `"enum"`.
  - `min`, `max`, `step`: the slider range, for `"float"` and `"int"`.
  - `options`: the names shown in the dropdown, for `"enum"`. The value is the index.
  - `default`: the starting value.

- `apply_setting(key: String, value: Variant)` - Called when a setting changes in the panel, or when RTG loads a saved value. Apply it to the effect. RTG saves it.

- `set_active(active: bool)` - Optional. Called when the module is enabled or disabled.

- `get_hint() -> String` - Optional. Adds a note in the UI below its settings.


RTG reads the current values with the standard `get(key)`, so each setting needs a property of the name provided in the schema.


Example:

```gdscript
@tool
class_name MyAOEffect
extends CompositorEffect

var radius: float = 2.0
var quality: int = 1
var half_resolution: bool = false


func get_section() -> String:
    return "Ambient Occlusion"


func get_schema() -> Array:
    return [
        {"key": "radius", "label": "Radius", "type": "float",
            "min": 0.1, "max": 10.0, "step": 0.1, "default": 2.0},
        {"key": "quality", "label": "Quality", "type": "enum",
            "options": ["Low", "Medium", "High"], "default": 1},
        {"key": "half_resolution", "label": "Half Resolution", "type": "bool",
            "default": false},
    ]


func apply_setting(key: String, value: Variant) -> void:
    set(key, value)
    # Rebuild anything that depends on the setting here.


func _render_callback() -> void:
	# Does the rendering, like all CompositorEffect.

```

Rules:

- Nothing outside the module folder may load or `#include` files from it. We should be able to delete the folder without breaking RTG or the game.
- Shared files (default textures, includes used by other shaders) go in `shared/` or `extras/`.
- Saved settings of deleted modules stay in the ini and do nothing until the module is restored, or until Clear All.

## 8. Video Scopes

Scopes show the brightness and color of every pixel as graphs, so you can judge an image by numbers instead of by eye, which a monitor or a tired eye can fool.

- **Waveform** - each column of the image becomes a column of dots, placed by brightness: 0 is black, 100 is white.
- **Parade** - the same for red, green and blue side by side, which shows color casts.
- **Vectorscope** - hue as the angle and saturation as the distance from the center. The boxes are where pure color bars land. S is the skin tone line.
- **Histogram** - how many pixels have each brightness, black on the left, white on the right.

They measure the final image, after tonemapping, so 100 is the brightest the screen shows: a pile at 100 is clipped detail, and the 100 line turns red. A color correction LUT can lower that ceiling (many LUTs map white to 252, not 255), so RTG reads the LUT and treats its white as the clipping point. Zebra stripes, like on a camera, mark the clipped areas right on the view. Turn them on in the RTG menu above the 3D view, or under RTG Settings > Scopes in the overlay. Both write the same settings in `[global]`, and they show in every view (F12 or X) while on.

Each frame, a compute shader counts the pixels into bins and a second one draws the traces into textures. That runs only while a scope is shown, and the scopes always show the frame before.
