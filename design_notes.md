# Render Tuner Design Notes

This is a short guide for new contributors and advanced users that covers what RTG is, where the code lives, and how the main components work. 

Installation and hotkeys are in `README.md`.


## File Layout

The RTG plugin lives in `addons/render_tuner/`.

The only public classes are `RenderTuner`, `RenderTunerModule`, `XeGTAOEffect`, and `CORTAOEffect`.

```text
plugin.cfg                         Plugin manifest

src/
  render_tuner.gd                  RenderTuner: the public API end point, static functions that forward to the RTG autoload
  editor_plugin.gd                 Editor only: adds the RTG autoload, shader globals and the RenderTuner menu

  core/                            Always running; no UI, one camera check per frame
    rtg_core.gd                    The RTG autoload. Watches scenes, applies saved settings, opens the overlay
    rtg_scene.gd                   Finds what the game renders with: viewport, camera, environment, sun, lights, VoxelGI, probes
    rtg_node_index.gd              Keeps a list of the few node types RTG cares about
    rtg_scene_toggles.gd           Debug toggles: textures, lighting, sky off
    rtg_util.gd                    Small shared helpers: debug logging, build and plugin checks, labels

    effects/
      rtg_effects.gd               Effect choices per section (AO, GI) and module discovery
      rtg_compositor_host.gd       Keeps module effects on the camera that renders

    providers/                     The sources of settings, one per engine area
      rtg_settings_provider.gd     Base class for a source of settings
      rtg_property_enum.gd         Environment, Viewport and sun properties
      rtg_group_provider.gd        One setting written to many objects (camera attributes, VoxelGI, reflection probe)
      rtg_rendering_server.gd      RenderingServer settings
      rtg_engine_settings.gd       FPS cap and vsync
      rtg_project_settings.gd      Rendering project settings
      rtg_module_provider.gd       One module's settings
      rtg_integration_provider.gd  Settings of another plugin's node

    settings/
      rtg_settings.gd              The one place to read, change, reset and save settings
      rtg_settings_catalog.gd      The list of sections and their providers
      rtg_schema_builder.gd        Turns Godot's property lists into rows
      rtg_routes.gd                Which section shows each setting, and the blocklist
      rtg_docs.gd                  Tooltip text from the editor's cached class reference
      rtg_layout.gd                Section order, and a project's own hidden/renamed rows

    storage/
      rtg_config_store.gd          Reads and writes rtg_config.ini
      rtg_layers.gd                Each section's Global / Scene layers, and the comparison slots
      rtg_prefs.gd                 The overlay's own preferences (hotkey, save on/off, scopes)

  session/                         Exists only while the overlay is open
    rtg_tuner.gd                   Opens and closes the overlay, saves changes
    rtg_fly_camera.gd              The free-fly camera
    rtg_input_shim.gd              Takes mouse and keys before the game sees them
    rtg_history.gd                 Undo and redo

  ui/                              What the overlay and the scopes draw
    rtg_panel.gd                   The settings panel
    rtg_hud.gd                     FPS, GPU time and VRAM readout
    rtg_theme.gd                   The overlay's look: theme, colors, icons, styleboxes
    rtg_widgets.gd                 The overlay's building blocks: groups, tooltips, setting rows
    scopes/                        Video scopes, in the editor and the overlay
      rtg_scopes.gd                The row of scopes at the bottom of a view
      rtg_scope_view.gd            One scope's frame, scale and labels
      rtg_scopes_gpu.gd            Counts the pixels and draws the traces on the GPU

  integrations/                    Optional support for other plugins, safe to delete
    rtg_sky3d.gd                   Settings of the Sky3D plugin

  modules/                         Optional effects, safe to delete
    render_tuner_module.gd         RenderTunerModule: the base class that defines a module's interface
    xegtao/                        XeGTAOEffect: XeGTAO ambient occlusion
    cortao/                        CORTAOEffect: CORTAO ambient occlusion
    shared/                        Code the AO modules share: the MSAA apply pass and the temporal filter

extras/
  materials/                       Shader include and demo material for the AO modules, for use in your own materials

shared/
  white.png                        Default texture for the AO shader globals
  icons/                           Editor icons copied from Godot (MIT), for the running game
```


## How RTG Hooks Into A Game

- **Installation** - Enabling the editor plugin adds an `RTG` autoload (`src/core/rtg_core.gd`), and removes it on deactivation. The autoload is the only thing RTG inserts into a running game.


- **Forensic Analysis** - At game start, RTG reads the game's starting values you have set in project settings, code, or node parameters.

Next, RTG explores the tree to find what it needs. It listens to Godot's `node_added` and `node_removed` signals to capture things like cameras, WorldEnvironments, lights, SubViewports, VoxelGI, Reflection Probes, etc.

`RenderTuner.retarget()` figures out how the game renders, e.g. the viewport (the root window, or a SubViewport if the game renders into one), the current camera, and the environment and lights that camera uses.


- **Applying Saved Settings** - When a scene loads from start up or via one of the SceneTree.change_scene_to_*() functions, RTG discovers the nodes it needs, then applies each section's saved settings from the layer selected for it in that scene: Global, or the scene's own. `RenderTuner.apply_scene()` is provided for custom scene loaders to manually apply scene settings.


- **Overlay Activation** - RTG uses _input() to capture the activation hotkey. When pressed, it pauses the game, creates the tuner session, spawns its own fly camera and the overlay. With the Pause setting off, the game keeps running and renders through its own camera. It doesn't touch the game's camera or any values in the editor scene. Changes are made to `rtg_config.ini`, and the runtime nodes, RenderingServer, and Project Settings.


## Export Build Runtime Cost

In exported builds, with Export Overlay off, RTG disables input processing. It applies settings as scenes load.

At runtime it consumes only these resources:

- One camera check per frame. The RTG autoload's _process (core/rtg_core.gd) calls get_camera_3d() on the game's viewport and compares the result to the last camera. If the camera has changed, RTG moves the effects and camera settings to the new camera.
- Node add and remove signals. These cost nothing per frame. Each time a node enters or leaves the tree, RTG checks the node's class against a short list. It schedules a re-apply only for the types it cares about (e.g. WorldEnvironment, Camera3D).


## Where Settings Are Saved

Most settings go in `rtg_config.ini`, with some specific settings saved in Project Settings which take effect on the next run.

- At start up (game or editor), RTG reads from the Project Settings for defaults.
- Next, it reads from `res://rtg_config.ini`.
- Then if the game was run from the editor, it continues to use that file for writing changes to so they can be committed to git.
- On exported games, it reads and writes `user://rtg_config.ini` for the local configuration.


## How Settings Are Found

There are specific areas within the engine where RTG looks for properties. Then sections are populated by querying the available options within the engine. Each provider handles one engine area:


| Provider | Settings | How rows are found |
| --- | --- | --- |
| `RTGProjectSettings` | Project settings | Every `rendering/` setting the engine defines, unless another provider shows it |
| `RTGEngineSettings` | FPS cap, vsync | Fixed list |
| `RTGRenderingServer` | RenderingServer | A table of setters (no getters, values start from project settings) |
| `RTGPropertyEnum` | Environment, Viewport, sun | Godot's property list for that class, with its Inspector groups |
| `RTGGroupProvider` | Camera attributes, VoxelGI, reflection probes | Property list; writes go to every object |
| `RTGModuleProvider` | Custom modules (AO, GI) | The module's `get_schema()` |
| `RTGIntegrationProvider` | Other plugins (Sky3D) | The node's property list, filtered by a spec |

`rtg_routes.gd` sends each setting to a topic section (shadows, fog, AO...) by matching patterns against its Inspector group or project setting path, and blocks the ones that don't affect the 3D image (2D, drivers, imports). A setting no pattern matches lands in Other, so a new engine's settings still show up.

`RTGSettingsCatalog` merges the rows, and `rtg_layout.gd` sets the section order. The panel draws whatever the catalog has, so adding a setting never needs panel code.

`RTGSettings` is the single entry point: `get_value`, `set_value`, `reset` and `clear` by section and key. A reset (clicking a row's label) sets Godot's default for the setting. The RenderingServer, FPS cap and vsync rows reset to the project's value instead, since the engine can't report them. A clear returns to the game's own value, which each provider remembers from start. In the overlay, Clear Global and Clear Scene clear a whole section.

Some sections are only visible when the element they are responsible for exists, e.g. if VoxelGI or Reflection Probes are in the scene.


## Public API

Search Godot's help for `RenderTuner` to find the public classes and functions available for your use.

One noteworthy function that may be needed by games with custom scene loaders is `RenderTuner.apply_scene(level_root)` to tell RTG to apply scene specific settings.


## Video Scopes

Scopes show the brightness and color of every pixel as graphs, so you can judge an image by numbers instead of by eye, which a monitor or a tired eye can fool.

- **Waveform** - each column of the image becomes a column of dots, placed by brightness: 0 is black, 100 is white.
- **Parade** - the same for red, green and blue side by side, which shows color casts.
- **Vectorscope** - hue as the angle and saturation as the distance from the center. The boxes are where pure color bars land. S is the skin tone line.
- **Histogram** - how many pixels have each brightness, black on the left, white on the right.

They measure the final image, after tonemapping, so 100 is the brightest the screen shows: a pile at 100 is clipped detail, and the 100 line turns red. A color correction LUT can lower that ceiling (many LUTs map white to 252, not 255), so RTG reads the LUT and treats its white as the clipping point. Zebra stripes, like on a camera, mark the clipped areas right on the view. Turn them on in the RenderTuner menu above the 3D view, or under Render Tuner Settings > Scopes in the overlay. Both write the same settings in `[global]`, and they show in every view (F12 or X) while on.

Each frame, a compute shader counts the pixels into bins and a second one draws the traces into textures. That runs only while a scope is shown, and the scopes always show the frame before.


## Writing A Custom Module

A module is an optional effect that uses the compositor, and exposes its settings to RTG. Included examples are the screen space AO implementations of XeGTAO and CORTAO. RTG adds the effect to the camera's `Compositor` when enabled and saves its settings in `rtg_config.ini`.

Place files in a dedicated folder under `addons/render_tuner/src/modules/`.

Create a `.gd` file that extends `RenderTunerModule` and overrides its functions. Its help page documents each one. A script that extends `CompositorEffect` and defines the same functions works too.

- `get_section() -> String` - The name of the overlay section the module appears in, e.g. `"Ambient Occlusion"`, `"Global Illumination"`, or `"My Custom Effect"`. Modules naming the same section share it, and a new name adds a new section. RTG skips a module without it.

- `get_schema() -> Array` - An ordered list of available module settings. Each element is a Dictionary describing one setting, which RTG displays as one row in the panel:
  - `key`: the setting's name, matching the property of the module.
  - `label`: the text shown in the panel.
  - `type`: `"float"`, `"int"`, `"bool"`, `"enum"` or `"color"`.
  - `min`, `max`, `step`: the slider range, for `"float"` and `"int"`.
  - `options`: the names shown in the dropdown, for `"enum"`. The value is the index, or the matching entry of an optional `values` list.

- `apply_setting(key: String, value: Variant)` - Optional. Called when a setting changes in the panel, or when RTG loads a saved value. The default sets the property; override it to rebuild what depends on it. RTG saves it.

- `set_active(active: bool)` - Optional. Called when the module is enabled or disabled. The default sets `enabled`.

- `get_hint() -> String` - Optional. Adds a note in the UI below its settings.


RTG reads the current values with the standard `get(key)`, so each setting needs a property of the name provided in the schema. The value a property starts with is its default, which a reset returns to. The `##` doc comment on that property becomes the row's tooltip.


Example:

```gdscript
@tool
class_name MyAOEffect
extends RenderTunerModule

var radius: float = 2.0
var quality: int = 1
var half_resolution: bool = false


func get_section() -> String:
    return "Ambient Occlusion"


func get_schema() -> Array:
    return [
        {"key": "radius", "label": "Radius", "type": "float",
            "min": 0.1, "max": 10.0, "step": 0.1},
        {"key": "quality", "label": "Quality", "type": "enum",
            "options": ["Low", "Medium", "High"]},
        {"key": "half_resolution", "label": "Half Resolution", "type": "bool"},
    ]


func apply_setting(key: String, value: Variant) -> void:
    super(key, value)
    # Rebuild anything that depends on the setting here.


func _render_callback(effect_callback_type: int, render_data: RenderData) -> void:
    pass  # Does the rendering, like any CompositorEffect.
```

Rules:

- Nothing outside the module folder may load or `#include` files from it. We should be able to delete the folder without breaking RTG or the game.
- Code several modules share goes in `src/modules/shared/`, which is not a module. Resources go in `shared/`, and includes for your own shaders in `extras/`.
- Saved settings of deleted modules stay in the ini and do nothing until the module is restored, or until Clear Global.
