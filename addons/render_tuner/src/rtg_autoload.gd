class_name RTGAutoload
extends Node
## Autoload singleton (registered as "RTG"). With the plugin installed it
## consumes nothing while the game runs: no per-frame polling, no UI. It only
## reacts to events:
##
## - Scene content arriving (a WorldEnvironment or a new root child, e.g. a
##   loading screen finishing): applies rtg_config.ini for the current scene —
##   the environment (WorldEnvironment, else the world's own Environment), the
##   sun, the viewport and the active camera — unless the overlay's
##   "Load environment at start" preference is off. The scene's
##   existing state is always read so the panel can mirror it, but nothing is
##   written until the operator changes something.
## - The overlay hotkey opens or closes the tuner session (RTGTuner).
##
## Nodes created here (the settings engine, the effects model, the scene
## toggles, the tuner session) live under the autoload, never inside the
## user's scene. If the editor plugin has been disabled, this autoload
## early-exits: a stale entry in an exported project then does nothing.

const RTGConfigStore = preload("res://addons/render_tuner/src/core/storage/rtg_config_store.gd")
const RTGEffects = preload("res://addons/render_tuner/src/core/effects/rtg_effects.gd")
const RTGIntegrationProvider = preload("res://addons/render_tuner/src/core/providers/rtg_integration_provider.gd")
const RTGLayers = preload("res://addons/render_tuner/src/core/storage/rtg_layers.gd")
const RTGNodeIndex = preload("res://addons/render_tuner/src/core/rtg_node_index.gd")
const RTGPrefs = preload("res://addons/render_tuner/src/core/storage/rtg_prefs.gd")
const RTGScene = preload("res://addons/render_tuner/src/core/rtg_scene.gd")
const RTGSceneToggles = preload("res://addons/render_tuner/src/core/rtg_scene_toggles.gd")
const RTGSettings = preload("res://addons/render_tuner/src/core/settings/rtg_settings.gd")
const RTGTuner = preload("res://addons/render_tuner/src/session/rtg_tuner.gd")
const RTGUtil = preload("res://addons/render_tuner/src/core/rtg_util.gd")

## Plugin version, mirrored from plugin.cfg's `version` — bump both together.
## Read-only by design, for hosts that want to show or check it.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var version: String = "0.5.0"

## The event-fed index of the few node kinds targets are resolved from
## (seeded once at startup, then maintained by node_added / node_removed).
var index: RTGNodeIndex
## Core's single resolved view of the host game (game viewport, game camera,
## the rendering camera, environment, sun, lights, level root). Re-resolved by
## retarget() on tree events; a session sets its camera_override.
var scene: RTGScene
## The keyed settings facade over the provider catalog.
var settings: RTGSettings
## The shared effects model, created lazily on first use. Child of this autoload.
var effects: RTGEffects
## The shared scene toggles, created lazily on first use.
var toggles: RTGSceneToggles
## The overlay's own preferences (apply_at_start, persist, export_overlay,
## hotkey). Stored in the ini's [global] settings.rtg dict.
var prefs: RTGPrefs
var store: RTGConfigStore
## The Global / Scene layers per panel section and the comparison slots: what
## is applied at scene start and where the overlay's changes go.
var layers: RTGLayers
## The active tuner session, created by open_tuner() and freed by
## close_tuner(). Null while the game runs untouched.
var tuner: RTGTuner

## The root window, cached for the per-node event filter.
var _root: Window
var _apply_scheduled: bool = false
## The camera the game's viewport rendered with last frame (see _process).
var _watched_camera: Camera3D
## The config section apply_scene() named for its level ("" = derive it from
## the level's scene file path).
var _scene_id: String = ""
## Process frame of the last apply_scene(): tree events from the same load
## still re-resolve targets but must not restore the config a second time.
var _applied_frame: int = -1
var _reapply_scheduled: bool = false
var _seeded: bool = false
## The scene section the last restore was for: a different one starts from
## the game's own state, so the last scene's values don't carry over.
var _restored_scene: String = ""
## The scene toggles' own state: everything shown.
const SCENE_DEFAULTS: Dictionary = {"textures_off": false, "lighting_off": false, "sky_off": false}
## Optional integration specs for other plugins; see _discover_integrations().
const INTEGRATIONS_DIR: String = "res://addons/render_tuner/src/integrations"
var _retarget_scheduled: bool = false
var _retarget_pending: Array[RTGIntegrationProvider] = []


func _ready() -> void:
	if not RTGUtil.plugin_enabled():
		set_process(false)
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	store = RTGConfigStore.new()
	_root = get_tree().root
	index = RTGNodeIndex.new()
	scene = RTGScene.new(index)
	settings = RTGSettings.new()
	layers = RTGLayers.new(store, settings)
	# Integrations shipped in src/integrations/ (optional, deletable); each
	# registers only when the project has the plugin's class. Registered
	# before the seed so the seed indexes their nodes.
	for spec: Dictionary in _discover_integrations():
		register_integration(spec)
	prefs = RTGPrefs.new()
	prefs.load(store.load_settings(RTGConfigStore.GLOBAL_SECTION).get("rtg", {}))
	prefs.prefs_changed.connect(_save_prefs)
	# Event-based scene watch: no per-frame polling. A scene bringing its
	# environment (or any new root child — loading screens, UI layers) into
	# the tree is the moment saved settings may need applying; a host freeing
	# its environment or camera orphans the providers and needs a re-resolve.
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)
	# The one walk of the tree RTG ever does: the boot scene is already in the
	# tree, so seed the index with it. Events keep it current from here on.
	index.seed(get_tree().root)
	_seeded = true
	# The overlay hotkey: off with its input in an export without the overlay.
	_update_hotkey_watch()
	prefs.prefs_changed.connect(func(_key: String) -> void: _update_hotkey_watch())
	RTGUtil.debug("autoload ready: store=%s prefs=%s" % [store._path, prefs.serialize()])
	# The boot scene is already in the tree by the time the autoload's _ready
	# runs (Main::start adds it first), so no node_added event will fire for
	# it: apply the saved config for it right here. Everything that arrives
	# later — scene changes, rebuilt environments, spawned cameras — is
	# covered by the hooks above.
	_apply_for_scene(get_tree().current_scene, true)


## Root-child order, re-asserted whenever anything (the host, the session,
## this autoload) adds, removes or moves a root child:
## - this autoload last: its `_input` sees the overlay hotkey before any
##   host `_input` handler can consume it;
## - the session UI layer second-to-last while a session is open: its input
##   shim still runs before the host's UI, right after this handler.
## Moving only fires when the position actually changes, so this terminates.
func _reassert_order() -> void:
	if not is_inside_tree():
		return
	# The signal can fire while a parent is mid `add_child` ("busy setting up
	# children"): defer the actual moves to the end of the frame.
	_reassert_order_deferred.call_deferred()


func _reassert_order_deferred() -> void:
	if not is_inside_tree():
		return
	var root: Window = get_tree().root
	if get_index() != root.get_child_count() - 1:
		root.move_child(self, root.get_child_count() - 1)
	if tuner != null and tuner._ui_layer != null \
			and is_instance_valid(tuner._ui_layer) \
			and tuner._ui_layer.get_parent() == root:
		var target: int = root.get_child_count() - 2
		if tuner._ui_layer.get_index() != target:
			root.move_child(tuner._ui_layer, target)


## Cheap filter on every node addition: only a WorldEnvironment, a Camera3D
## (the host spawning or switching its view — the effects must follow it),
## or a direct child of the root (scene roots, loading screens, UI layers) can
## change what the saved config applies to or which camera renders.
##
## While a session is open the filter is wider — lights (sun swaps), canvas
## layers (a host layer above the tuner UI) and SubViewports (the game view
## moving) — because the session re-resolves on events instead of scanning
## the tree periodically. Outside a session those would only cost restores.
##
## This runs for every node a level loads, so the common case (an irrelevant
## node) costs one index probe and one parent check.
func _on_node_added(node: Node) -> void:
	if index.candidates.has(node.get_class()) and index.add(node):
		if node is WorldEnvironment or node is Camera3D \
				or (tuner != null and _session_relevant(node)):
			_schedule_apply()
			return
	if node.get_parent() == _root:
		_schedule_apply()


## A game that makes another camera current (a camera tour, a cutscene) sends
## no tree event, so this looks once a frame (one call) at the camera the game
## view renders with. On a change the effects and camera settings move onto
## it; under a session, the session re-resolves its view.
func _process(_delta: float) -> void:
	if scene == null or scene.viewport == null or not is_instance_valid(scene.viewport):
		return
	var live: Camera3D = scene.viewport.get_camera_3d()
	if live == _watched_camera:
		return
	_watched_camera = live
	var resolved: Camera3D = scene.camera if is_instance_valid(scene.camera) else null
	if live == resolved:
		return
	if tuner != null:
		if is_instance_valid(tuner) and tuner.is_inside_tree():
			tuner.refresh_from_tree()
	else:
		retarget()


## A host freeing its WorldEnvironment (rebuilding lighting, leaving a scene)
## orphans the providers' cached environment: re-resolve as soon as the tree
## settles, so the saved settings land on whatever environment is live now.
func _on_node_removed(node: Node) -> void:
	if index.candidates.has(node.get_class()) and index.remove(node):
		if node is WorldEnvironment or node is Camera3D \
				or (tuner != null and _session_relevant(node)):
			_schedule_apply()


func _session_relevant(node: Node) -> bool:
	if node is DirectionalLight3D or node is SubViewport:
		return true
	# The session's own UI layer is not a host change.
	return node is CanvasLayer and node != tuner._ui_layer


func _schedule_apply() -> void:
	if _apply_scheduled:
		return
	_apply_scheduled = true
	_run_scheduled_apply.call_deferred()


func _run_scheduled_apply() -> void:
	_apply_scheduled = false
	var current: Node = get_tree().current_scene
	# While a session is open, only re-wire the session's view: saved state
	# must not be re-applied over the operator's live changes.
	if tuner != null:
		if is_instance_valid(tuner) and tuner.is_inside_tree():
			tuner.refresh_from_tree()
		return
	# The loader already applied this load through apply_scene().
	if _applied_frame == Engine.get_process_frames():
		retarget()
		return
	_apply_for_scene(current, true)
	# A boot can schedule this before Main::start assigns current_scene; the
	# null-scene pass still applies the [global] config via a root scan, and
	# this extra pass picks the scene section up as soon as the scene is known.
	if current == null and not _reapply_scheduled:
		_reapply_scheduled = true
		_run_reapply.call_deferred()


func _run_reapply() -> void:
	_reapply_scheduled = false
	var current: Node = get_tree().current_scene
	if current != null:
		_apply_for_scene(current, tuner == null)


## Watches for the overlay hotkey only where it can open or close the
## overlay: an exported game with Export Overlay off and no session open gets
## no `_input` calls and no root-order hook, which exist only for the hotkey.
## Input priority: while watching, this autoload stays the LAST root child so
## its `_input` runs before any host node's `_input`.
func _update_hotkey_watch() -> void:
	var on: bool = not RTGUtil.is_exported() or tuner != null \
			or bool(prefs.get_value("export_overlay", false))
	set_process_input(on)
	var order: Signal = get_tree().root.child_order_changed
	if on and not order.is_connected(_reassert_order):
		order.connect(_reassert_order)
		_reassert_order()
	elif not on and order.is_connected(_reassert_order):
		order.disconnect(_reassert_order)


## The overlay hotkey (default Alt+`, rebindable in the overlay). Detected in
## `_input` — the autoload keeps itself as the LAST root child so its `_input`
## runs before any host node's `_input`, which is what lets it survive games
## that consume keys (their UIs commonly `accept_event()` them). Toggles the
## tuner session.
func _input(event: InputEvent) -> void:
	if store == null or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	# While a rebind capture is active the session's shim owns the keys.
	if tuner != null and tuner.hotkey_capture:
		return
	if not prefs.matches_hotkey(key):
		return
	if tuner == null:
		open_tuner()
	else:
		close_tuner()
	get_viewport().set_input_as_handled()


## Creates the tuner session. No-op while one is open, and in exported builds
## while the overlay is disabled.
func open_tuner() -> void:
	if tuner != null or store == null:
		return
	if RTGUtil.is_exported() and not bool(prefs.get_value("export_overlay", false)):
		return
	tuner = RTGTuner.new()
	tuner.name = "RTGTuner"
	tuner.autoload = self
	add_child(tuner, true)
	RTGUtil.debug("tuner session opened")


## Closes the tuner session. The session's _exit_tree restores the pause
## state, mouse mode and the providers' targets.
func close_tuner() -> void:
	if tuner == null:
		return
	var session: RTGTuner = tuner
	tuner = null
	session._closing = true
	session.queue_free()
	_update_hotkey_watch()
	RTGUtil.debug("tuner session closed")


## Re-reads the overlay prefs from the store (after an external ini change or
## a store reload) and announces it, so open panels refresh their labels.
func reload_prefs() -> void:
	if store == null or prefs == null:
		return
	prefs.load(store.load_settings(RTGConfigStore.GLOBAL_SECTION).get("rtg", {}))
	prefs.prefs_changed.emit("hotkey_key")
	RTGUtil.debug("prefs reloaded: %s" % prefs.serialize())


## Persists the overlay's own preferences immediately: they are the overlay's
## state and are not gated by the persist toggle (otherwise it could never be
## turned back on). Merged into the stored [global] settings so a concurrent
## tuning save is not clobbered. (Default arg so it can hang on
## prefs_changed, which carries the changed key.)
func _save_prefs(_key: String = "") -> void:
	if store == null:
		return
	var data: Dictionary = store.load_settings(RTGConfigStore.GLOBAL_SECTION)
	data["rtg"] = prefs.serialize()
	store.save_settings(RTGConfigStore.GLOBAL_SECTION, data)


## The keyed settings facade is shared: the tuner session, the panel and the
## boot applier all go through this one instance.
func ensure_settings(env: Environment, viewport: Viewport,
		sun: DirectionalLight3D) -> RTGSettings:
	if settings == null:
		settings = RTGSettings.new()
	if settings.rebind_targets(env, viewport, sun):
		RTGUtil.debug("settings targets rebound: env=%s viewport=%s sun=%s"
				% [env, viewport, sun])
	return settings


## The effects model is shared: the tuner session, the panel and explicit API
## calls all go through this one instance. Created after ensure_settings so
## module discovery can register its providers in the catalog.
func ensure_effects(env: Environment, camera: Camera3D) -> RTGEffects:
	if effects == null:
		effects = RTGEffects.new()
		effects.name = "RTGEffects"
		effects.settings = settings
		add_child(effects, true)
		layers.effects = effects
	effects.configure(env, camera)
	return effects


## The scene toggles are shared with the effects: the panel and hotkeys drive
## one instance, and it always sees every directional light the "lighting off"
## toggle should zero.
func ensure_toggles(env: Environment, lights: Array,
		level_root: Node) -> RTGSceneToggles:
	if toggles == null:
		toggles = RTGSceneToggles.new()
		toggles.name = "RTGSceneToggles"
		add_child(toggles, true)
		layers.toggles = toggles
	toggles.configure(env, lights, level_root)
	return toggles


## Clears this scene's Scene layer in every section, then applies what is
## left (Global). Written by the caller's next flush.
func clear_scene() -> void:
	if layers == null:
		return
	layers.clear_scene()
	reload_saved()


## Clears the Global layer in every section, then applies what is left (the
## sections this scene keeps in its Scene layer).
func clear_global() -> void:
	if layers == null:
		return
	layers.clear_global()
	reload_saved()


## Puts every setting, effect selection and scene toggle back to the game's
## own state (nothing is written).
func _reset_to_game() -> void:
	settings.clear_all()
	effects.restore(layers.game_selection())
	toggles.restore(SCENE_DEFAULTS)


## Puts the game back to its own state, then applies each section's selected
## layer, as at scene start.
func reload_saved() -> void:
	if settings == null or effects == null:
		return
	_reset_to_game()
	_restore_layers()


## Public API for games with their own level loader (levels added under a
## persistent main scene, so current_scene never changes). Call it once the
## level is in the tree:
##
##     var rtg: Node = get_node_or_null("/root/RTG")
##     if rtg:
##         rtg.apply_scene(level_root)
##
## Points RTG at `level_root` (its environment, camera and lights win over
## other loaded content) and applies the saved config: [global], then the
## level's section. `scene_id` names that section; empty uses the level's
## scene file path. While a tuner session is open the targets are re-resolved
## but nothing is restored over the operator's live changes. Passing null
## returns to following the tree's current scene.
func apply_scene(level_root: Node, scene_id: String = "") -> void:
	if scene == null:
		return  # Plugin disabled: the API does nothing.
	scene.level_override = level_root
	_scene_id = scene_id if level_root != null else ""
	_applied_frame = Engine.get_process_frames()
	_apply_for_scene(get_tree().current_scene, tuner == null)
	if tuner != null and is_instance_valid(tuner) and tuner.is_inside_tree():
		tuner.refresh_from_tree()


## The config section scene-scoped settings load from and save to: the id
## apply_scene() set, else the level's (or current scene's) file path, else
## [global].
func scene_section(current: Node = null) -> String:
	if scene == null:
		return RTGConfigStore.GLOBAL_SECTION
	if is_instance_valid(scene.level_override):
		if not _scene_id.is_empty():
			return _scene_id
		return RTGConfigStore.scene_section_for(scene.level_override)
	if current == null:
		current = get_tree().current_scene
	return RTGConfigStore.scene_section_for(current)


## Public API: registers a plugin's settings with RTG from a plain-data spec
## (see RTGIntegrationProvider for the keys; src/integrations/rtg_sky3d.gd is
## a complete example). Needs no RTG types, so a plugin can call it guarded:
##
##     var rtg: Node = get_node_or_null("/root/RTG")
##     if rtg:
##         rtg.register_integration({"id": "weather", "class": "Weather", ...})
##
## Returns false when the spec is malformed, its class does not exist in this
## project, or the id is taken. Rows join the panel the next time it opens.
func register_integration(spec: Dictionary) -> bool:
	if index == null:
		return false
	var provider: RTGIntegrationProvider = RTGIntegrationProvider.from_spec(spec)
	if provider == null or (settings != null
			and settings.catalog.get_provider(provider.section) != null):
		return false
	if settings == null:
		settings = RTGSettings.new()
	index.watch_class(provider.class_name_str)
	settings.register_integration(provider)
	provider.retarget_requested.connect(_schedule_retarget.bind(provider))
	RTGUtil.debug("integration registered: %s (%s)" % [provider.section,
			provider.class_name_str])
	if _seeded:
		var tree_scene: Node = get_tree().current_scene
		index.adopt_existing(provider.class_name_str,
				tree_scene if tree_scene != null else get_tree().root)
		retarget()
	return true


## The specs of the integration scripts in INTEGRATIONS_DIR: every script
## with a static spec() -> Dictionary. Nothing else in RTG names them, so
## deleting one, or the whole folder, only removes that plugin's rows.
func _discover_integrations() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(INTEGRATIONS_DIR):
		return specs
	for path: String in RTGUtil.script_files(INTEGRATIONS_DIR):
		var script: GDScript = load(path)
		if script == null:
			continue
		for method: Dictionary in script.get_script_method_list():
			if method["name"] == "spec" and method["flags"] & METHOD_FLAG_STATIC:
				var spec: Variant = script.call("spec")
				if spec is Dictionary:
					specs.append(spec)
				break
	return specs


## Re-resolves targets (no config restore) once the tree settles: a plugin
## swapped a resource RTG points at. The plugin's own overrides are replayed
## too, since some of its properties write through to that resource.
func _schedule_retarget(provider: RTGIntegrationProvider) -> void:
	if not _retarget_pending.has(provider):
		_retarget_pending.append(provider)
	if _retarget_scheduled:
		return
	_retarget_scheduled = true
	_run_scheduled_retarget.call_deferred()


func _run_scheduled_retarget() -> void:
	_retarget_scheduled = false
	for provider: RTGIntegrationProvider in _retarget_pending:
		settings.replay_overrides(provider)
	_retarget_pending.clear()
	if tuner != null and is_instance_valid(tuner) and tuner.is_inside_tree():
		tuner.refresh_from_tree()
	else:
		retarget()


## Binds each integration to its node: the instance inside the current level
## if any, else the first one in the tree.
func _bind_integrations() -> void:
	for provider: RTGIntegrationProvider in settings.integrations():
		var pick: Node = null
		for node: Node in index.instances_of(provider.class_name_str):
			if not is_instance_valid(node) or not node.is_inside_tree():
				continue
			if pick == null or (scene.level_root != null
					and scene.level_root.is_ancestor_of(node)):
				pick = node
		if settings.bind_integration(provider, pick):
			RTGUtil.debug("integration %s bound to %s" % [provider.section, pick])


## The multi-object providers' current objects: source id -> Array.
func _group_targets() -> Dictionary:
	return {
		"camera": [scene.camera_attributes, scene.view_attributes],
		"voxel_gi": scene.voxel_gis,
		"reflection_probe": scene.reflection_probes,
	}


## Re-resolves Core's view of the host game and re-points every consumer at
## it: the settings providers (environment, game viewport, sun), the effects
## (environment + the camera that renders, which hosts module compositor
## effects) and the scene toggles. The one place targets are resolved — boot,
## scene changes, tree events and the tuner session all come through here.
## Returns true when any target changed.
func retarget() -> bool:
	if scene == null:
		return false  # Plugin disabled: the API does nothing.
	var changed: bool = scene.resolve(get_tree())
	ensure_settings(scene.environment, scene.viewport, scene.sun)
	settings.rebind_groups(_group_targets())
	_bind_integrations()
	ensure_effects(scene.environment, scene.camera)
	ensure_toggles(scene.environment, scene.lights, scene.level_root)
	if changed:
		RTGUtil.debug("retarget: level=%s viewport=%s camera=%s env=%s sun=%s"
				% [scene.level_root, scene.viewport, scene.camera,
				scene.environment, scene.sun])
	return changed


## Applies the saved config for `current` (the tree's current scene; null when
## the apply runs before Main::start has assigned it — then only the [global]
## section applies). When `allow_restore` is false (a tuner session is open)
## the targets are still re-resolved but saved state is not re-applied over
## the operator's live changes. The restore itself is gated by the overlay's
## "Load environment at start" preference; reading the scene's
## existing state (adoption) always happens so the panel mirrors reality.
func _apply_for_scene(current: Node = null, allow_restore: bool = true) -> void:
	retarget()
	if scene.environment == null:
		RTGUtil.debug("apply: no environment found for scene=%s" % current)
		return
	var restore_on: bool = allow_restore and bool(prefs.get_value("apply_at_start", true))
	RTGUtil.debug("apply: scene=%s session=%s restore=%s" % [current,
			tuner != null, restore_on])
	# The layers follow the scene, except under an open session: its changes
	# keep going where they went.
	if tuner == null:
		layers.scene_id = scene_section(current)
	if not restore_on:
		return
	if layers.scene_id != _restored_scene and not _restored_scene.is_empty():
		_reset_to_game()
	_restored_scene = layers.scene_id
	_restore_layers()


## Applies the saved panel layout, the scene toggles and each section's
## selected layer (Global, or this scene's Scene).
func _restore_layers() -> void:
	var ui: Dictionary = layers.saved_ui()
	if not ui.is_empty():
		settings.apply_ui_meta(ui)
	# Scene toggles first: the effects' state_restored signal (the UI refresh
	# hook) then fires with every provider already restored.
	toggles.restore(layers.saved_toggles())
	var data: Dictionary = layers.compose()
	effects.restore(data.get("effects", {}))
	settings.restore(data)
	RTGUtil.debug("apply: restored [%s] layers (selection=%s)"
			% [layers.scene_id, effects.serialize()])


func _notification(what: int) -> void:
	# A quit with pending writes must not lose them: the tuner's deferred
	# save would never run once the tree is being torn down.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and store != null:
		store.save()
