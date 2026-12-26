class_name RenderTuner
extends Object
## Render Tuner's API for games and plugins.
##
## Render Tuner applies the settings saved in [code]rtg_config.ini[/code]
## whenever a scene loads, and opens its overlay on the hotkey (default Alt+`).
## Most games need no code at all. Call these functions only when the game loads
## levels itself, swaps scene nodes in ways Render Tuner can't see, or wants to
## open the overlay from its own UI:
## [codeblock]
## RenderTuner.apply_scene(level_root)
## [/codeblock]
## Every function is static and does nothing while the plugin is disabled, so
## calls can stay in the game's code. Removing the addon's folder removes this
## class too.
##
## A plugin that works with or without Render Tuner can reach the same functions
## on the [code]RTG[/code] autoload, without naming this class:
## [codeblock]
## var rtg: Node = get_node_or_null("/root/RTG")
## if rtg:
##     rtg.register_integration(spec)
## [/codeblock]

const RTGCore = preload("res://addons/render_tuner/src/core/rtg_core.gd")

## Plugin version, mirrored from plugin.cfg's [code]version[/code]. Bump both
## together.
const VERSION: String = "0.5.0"
## The name of the autoload these functions forward to.
const AUTOLOAD_NAME: String = "RTG"


## For games with their own level loader (levels added under a persistent main
## scene, so the tree's current scene never changes). Call it once the level is
## in the tree.
##
## Points Render Tuner at [param level_root]: its environment, camera and lights
## win over other loaded content. Then applies the saved config:
## [code][global][/code], then the level's section. [param scene_id] names that
## section; empty uses the level's scene file path. While the overlay is open,
## it only reconnects to the level and keeps the operator's live changes.
## Passing [code]null[/code] returns to following the tree's current scene.
static func apply_scene(level_root: Node, scene_id: String = "") -> void:
	var core: RTGCore = _core()
	if core != null:
		core.apply_scene(level_root, scene_id)


## Reconnects Render Tuner to the scene's nodes: the game viewport, the camera
## that renders, the environment, the sun and the lights. It does this by itself
## on scene changes and when such nodes are added, removed or made current; call
## it after the game swaps one of them in a way it can't see, like assigning a
## new [Environment] resource. Returns [code]true[/code] when anything changed.
static func retarget() -> bool:
	var core: RTGCore = _core()
	return core != null and core.retarget()


## Opens the overlay, as the hotkey does. In an exported game it opens only when
## Render Tuner's Export Overlay setting is on.
static func open_tuner() -> void:
	var core: RTGCore = _core()
	if core != null:
		core.open_tuner()


## Closes the overlay, as the hotkey does.
static func close_tuner() -> void:
	var core: RTGCore = _core()
	if core != null:
		core.close_tuner()


## Adds another plugin's settings to the overlay from a plain-data spec, so the
## plugin needs no Render Tuner types. [code]src/integrations/rtg_sky3d.gd[/code]
## is a complete example.
## [codeblock]
## RenderTuner.register_integration({"id": "weather", "title": "Weather",
##     "class": "Weather", "contributions": [...]})
## [/codeblock]
## Spec keys:
## - [code]id[/code]: String. Names the settings in [code]rtg_config.ini[/code].
## - [code]title[/code]: String. The display title.
## - [code]class[/code]: String. The node's class: a global script class name
##   like [code]"Sky3D"[/code], or a native class.
## - [code]contributions[/code]: Array. Rows routed into overlay sections, each
##   [code]{"section": {"id", "name"?, "priority"?}, "keys": [...],
##   "labels"?: {key: label}, "overrides"?: {key: {min, max, step}}}[/code].
## - [code]no_persist[/code]: Array. Keys tuned live but never saved, like a
##   time of day that a cycle keeps moving.
## - [code]supersedes[/code]: Dictionary. Source id to keys: built-in rows the
##   plugin drives while bound, hidden so Render Tuner never fights the plugin.
## - [code]retarget_signals[/code]: Array. Signals of the node after which
##   Render Tuner reconnects, like the plugin swapping its [Environment].
##
## Render Tuner binds the spec to one node of [code]class[/code], preferring one
## inside the current level. Returns [code]false[/code] when the spec is
## malformed, its class doesn't exist in this project, or the id is taken. The
## rows join the overlay the next time it opens.
static func register_integration(spec: Dictionary) -> bool:
	var core: RTGCore = _core()
	return core != null and core.register_integration(spec)


## The RTG autoload, or null while the plugin is disabled or no game is running.
static func _core() -> RTGCore:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(AUTOLOAD_NAME) as RTGCore
