extends RefCounted
## The keyed settings facade over the provider catalog: get_value(section,
## key) / set_value / reset. The model is "live reads + explicit overrides +
## delta persistence":
##
## - Live reads: with no override, a value is read straight from the engine
##   (the scene's Environment, the viewport, the sun...), so the panel mirrors
##   whatever the host scene shows and nothing is adopted silently.
## - Explicit overrides: set_value() writes the engine live AND records the
##   value, so it survives target swaps (a host replacing its WorldEnvironment)
##   and is the only thing restore() writes. An override equal to the section's
##   baseline is pruned again — setting a value back to the scene's original
##   state is the same as resetting it.
## - Delta persistence: serialize() stores only values that differ from the
##   baseline captured at bind time (the scene's / engine's own state), so
##   adopted host values are never saved and untouched tuning writes nothing.
##
## reset(section, key) removes the override and writes the baseline back.

const RTGEngineSettings = preload("res://addons/render_tuner/src/core/providers/rtg_engine_settings.gd")
const RTGGroupProvider = preload("res://addons/render_tuner/src/core/providers/rtg_group_provider.gd")
const RTGIntegrationProvider = preload("res://addons/render_tuner/src/core/providers/rtg_integration_provider.gd")
const RTGProjectSettings = preload("res://addons/render_tuner/src/core/providers/rtg_project_settings.gd")
const RTGPropertyEnum = preload("res://addons/render_tuner/src/core/providers/rtg_property_enum.gd")
const RTGRenderingServer = preload("res://addons/render_tuner/src/core/providers/rtg_rendering_server.gd")
const RTGSettingsCatalog = preload("res://addons/render_tuner/src/core/settings/rtg_settings_catalog.gd")
const RTGSettingsProvider = preload("res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd")
const RTGUtil = preload("res://addons/render_tuner/src/core/rtg_util.gd")

## Any operator-visible change (not emitted while restoring).
signal settings_changed
## Emitted once after restore() applied a saved config, so UI can re-read.
signal state_restored
## One operator change to one key (set, reset or clear), with the effective
## value before and after: what the session's undo history records. Not
## emitted while restoring.
signal value_changed(section: String, key: String, old: Variant, new: Variant)

var catalog: RTGSettingsCatalog

## section -> {key -> value}: everything the operator (or a saved config)
## explicitly set this session.
var _overrides: Dictionary = {}
## True while restore() applies a saved config: mass-applies must not look
## like user edits (each set would otherwise trigger an ini write).
var _restoring: bool = false
## Registered third-party integrations (Sky3D, ...), in registration order.
var _integrations: Array[RTGIntegrationProvider] = []


func _init() -> void:
	catalog = RTGSettingsCatalog.new()
	# Compose the engine's built-in interfaces. This is the only wiring point:
	# each interface owns its sections and parameter names; the catalog and
	# panel stay generic. Module interfaces register later (effects discovery)
	# into the sections these create.
	catalog.register(RTGPropertyEnum.for_environment())
	catalog.register(RTGPropertyEnum.for_viewport())
	catalog.register(RTGPropertyEnum.for_light())
	catalog.register(RTGGroupProvider.for_camera_attributes())
	catalog.register(RTGGroupProvider.for_voxel_gi())
	catalog.register(RTGGroupProvider.for_reflection_probes())
	catalog.register(RTGRenderingServer.new())
	catalog.register(RTGEngineSettings.new())
	catalog.register(RTGProjectSettings.new())


## Registered later by RTGEffects for each discovered module effect.
func register_provider(provider: RTGSettingsProvider) -> void:
	catalog.register(provider)


## Registers a plugin integration: its rows join the display sections it
## routes them into, and its superseded built-in rows hide while it is bound.
func register_integration(provider: RTGIntegrationProvider) -> void:
	if catalog.get_provider(provider.section) != null:
		return
	catalog.register(provider)
	_integrations.append(provider)


func integrations() -> Array[RTGIntegrationProvider]:
	return _integrations


## Points an integration at `node` (null unbinds). On a change the provider
## captures the new node's state as its baseline and gets its overrides
## replayed, like a built-in target swap. Returns true when it changed.
func bind_integration(provider: RTGIntegrationProvider, node: Node) -> bool:
	if not provider.bind(node):
		return false
	if provider.has_target():
		provider.capture_baseline()
		_replay_overrides(provider)
	return true


## Re-writes an integration's overrides onto its node (after the plugin
## swapped a resource its properties write through to).
func replay_overrides(provider: RTGSettingsProvider) -> void:
	_replay_overrides(provider)


## True when a bound integration drives `key` of built-in source `source`.
func is_superseded(source: String, key: String) -> bool:
	for provider: RTGIntegrationProvider in _integrations:
		if provider.supersedes_key(source, key):
			return true
	return false


## True when the panel must not show `row`: hidden by its interface,
## superseded by a bound integration, or its interface has nothing to read
## and write (no VoxelGI in the scene, an integration with no node).
func row_hidden(row: Dictionary) -> bool:
	if bool(row.get("hidden", false)):
		return true
	var source: String = row.get("source", "")
	if is_superseded(source, row.get("key", "")):
		return true
	var provider: RTGSettingsProvider = catalog.get_provider(source)
	return provider != null and not provider.has_target()


## True when `source`/`key` is saved: a registered key that is not
## selector-owned, live-only or driven by a bound integration.
func persists(source: String, key: String) -> bool:
	var provider: RTGSettingsProvider = catalog.get_provider(source)
	if provider == null:
		return false
	var entry: Dictionary = provider.schema_entry(key)
	return not entry.is_empty() and not _skips_persistence(source, entry)


## Keys never written to the config: selector-owned (hidden), live-only
## (persist: false), or driven by a bound integration.
func _skips_persistence(source: String, entry: Dictionary) -> bool:
	return bool(entry.get("hidden", false)) or not bool(entry.get("persist", true)) \
			or is_superseded(source, entry["key"])


# --- Keyed API --------------------------------------------------------------


## The effective value: an explicit override if one exists, else the live
## engine value, else the section baseline. Null when the section/key is not
## registered or the provider has no target yet.
func get_value(section: String, key: String) -> Variant:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null or not provider.has_key(key):
		return null
	if _overrides.get(section, {}).has(key):
		return _overrides[section][key]
	var live: Variant = provider.get_live(key)
	if live != null:
		return live
	return provider.get_baseline(key)


## Writes the value through to the live engine and records the override.
func set_value(section: String, key: String, value: Variant) -> void:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null or not provider.has_key(key):
		return
	var old: Variant = get_value(section, key)
	provider.set_live(key, value)
	if value == null or value == provider.get_baseline(key):
		# Back at the section's original state: drop the override.
		_overrides.get(section, {}).erase(key)
	else:
		if not _overrides.has(section):
			_overrides[section] = {}
		_overrides[section][key] = value
	if not _restoring:
		value_changed.emit(section, key, old, get_value(section, key))
		settings_changed.emit()


## Removes the override and writes the key's default (the engine's own
## default for generated properties, the module's constructed state, the
## seeded engine setting) through to the live engine. No write when neither
## default nor baseline is known.
func reset(section: String, key: String) -> void:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null or not provider.has_key(key):
		return
	var value: Variant = provider.get_default(key)
	if value == null:
		value = provider.get_baseline(key)
	if value == null:
		return
	var old: Variant = get_value(section, key)
	_overrides.get(section, {}).erase(key)
	provider.set_live(key, value)
	if not _restoring:
		value_changed.emit(section, key, old, get_value(section, key))
		settings_changed.emit()


## Drops the operator's change: removes the override and writes the starting
## value back (the state captured at bind; for settings the engine cannot
## read back, the project default they were seeded from).
func clear(section: String, key: String) -> void:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null or not provider.has_key(key):
		return
	var value: Variant = provider.get_baseline(key)
	if value == null:
		value = provider.get_default(key)
	var old: Variant = get_value(section, key)
	_overrides.get(section, {}).erase(key)
	if value != null:
		provider.set_live(key, value)
	if not _restoring:
		value_changed.emit(section, key, old, get_value(section, key))
		settings_changed.emit()


## Drops every change: each key whose value differs from its starting value
## (or that has an override) gets the starting value back. Selector-owned,
## live-only and integration-driven keys are left alone. Silent like
## restore(); emits state_restored once so the panel re-reads.
func clear_all() -> void:
	_restoring = true
	for provider: RTGSettingsProvider in catalog.providers():
		if not provider.has_target() or not provider.has_baseline():
			continue
		for entry: Dictionary in provider.schema:
			if _skips_persistence(provider.section, entry):
				continue
			var key: String = entry["key"]
			var start: Variant = provider.get_baseline(key)
			var value: Variant = get_value(provider.section, key)
			if has_override(provider.section, key) \
					or (start != null and value != null and not RTGUtil.same(value, start)):
				clear(provider.section, key)
	_restoring = false
	state_restored.emit()


## True when the key's current value is not known: the engine has no getter
## for it and nothing has set it this session (the game may have changed it
## at runtime, so the seeded project value is only a guess).
func is_unknown(section: String, key: String) -> bool:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null:
		return false
	return bool(provider.schema_entry(key).get("unreadable", false)) \
			and not has_override(section, key)


## True when the key's effective value differs from the default a reset
## restores (the panel's italic label). Numbers and colors compare
## approximately, so a slider landing on the default reads as unchanged.
func is_modified(section: String, key: String) -> bool:
	var value: Variant = get_value(section, key)
	var default: Variant = get_default(section, key)
	if value == null or default == null:
		return false
	return not RTGUtil.same(value, default)


## Resets every visible key of a section (the panel's group reset).
func reset_section(section: String) -> void:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null:
		return
	for entry: Dictionary in provider.schema:
		if not bool(entry.get("hidden", false)):
			reset(section, entry["key"])


func get_baseline(section: String, key: String) -> Variant:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	return provider.get_baseline(key) if provider != null else null


## The value a reset restores (the engine default where known).
func get_default(section: String, key: String) -> Variant:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	return provider.get_default(key) if provider != null else null


## One schema entry for a key, or {} when the key is not registered.
func schema_entry(section: String, key: String) -> Dictionary:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	return provider.schema_entry(key) if provider != null else {}


func get_schema(section: String) -> Array:
	# Source-facing: the interface's own key list (module schemas, harness
	# checks, gpu resets). The display view is sections()/get_rows().
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	return provider.schema if provider != null else []


## A display section's name, or `section` itself when there is none.
func section_title(section: String) -> String:
	for meta: Dictionary in sections():
		if meta["id"] == section:
			return meta["name"]
	return section


## True when the section's provider has a live engine target to read and
## write right now (the light source without a sun anywhere, for example).
func has_target(section: String) -> bool:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	return provider != null and provider.has_target()


## The interface (source) ids in registration order — the keys of the keyed
## API and the ini's settings sub-dictionaries.
func sources() -> Array[String]:
	return catalog.sources()


# --- Display schema ---------------------------------------------------------
#
# Display sections merge rows from every engine interface that feeds them
# (see RTGSettingsCatalog). Rows carry "source" + "key" — the path back to
# this facade's keyed API. Sub-scopes are switchable views within a section;
# family sections bind their scope to the effects model instead.


## Display sections in priority order:
## [{id, name, family, scopes: [{id, title}]}].
func sections() -> Array:
	return catalog.sections_meta()


## All display rows of a section (across its scopes), tagged with their
## source, scope and effect ownership.
func get_rows(section: String) -> Array:
	return catalog.rows(section)


## A section renders when at least one of its rows' sources has a live target.
func section_available(section: String) -> bool:
	return catalog.section_available(section)


## A section's currently selected sub-scope (persisted via ui meta).
func get_scope(section: String) -> String:
	return catalog.get_scope(section)


func set_scope(section: String, scope: String) -> void:
	if catalog.get_scope(section) == scope:
		return
	catalog.set_scope(section, scope)
	if not _restoring:
		settings_changed.emit()


## Snapshot of the display-layout preferences (section priorities and scope
## selections) for rtg_config's ui dict.
func ui_meta() -> Dictionary:
	return catalog.ui_meta()


func apply_ui_meta(meta: Dictionary) -> void:
	catalog.apply_ui_meta(meta)


func has_override(section: String, key: String) -> bool:
	return _overrides.get(section, {}).has(key)


## Pushes every override of a section through to the live engine. Used when
## an effect activates and must bring its saved tuning with it.
func apply_overrides(section: String) -> void:
	var provider: RTGSettingsProvider = catalog.get_provider(section)
	if provider == null or not _overrides.has(section):
		return
	for key: String in _overrides[section]:
		if provider.has_key(key):
			provider.set_live(key, _overrides[section][key])


# --- Targets ----------------------------------------------------------------


## Re-points every object-backed provider at the host's live targets. On a
## target change the provider captures a fresh baseline FIRST (the new
## target's own state), then the facade replays that provider's overrides on
## top, so a host swapping its WorldEnvironment keeps the tuning and its own
## look as the new baseline. Only providers whose target actually changed (or
## that just captured their first baseline) are touched: an unchanged target
## already holds every override, and re-writing it would re-trigger engine
## work (buffer reallocation, pipeline rebuilds) for nothing. Returns true
## when any target changed.
func rebind_targets(env: Environment, viewport: Viewport, sun: DirectionalLight3D) -> bool:
	var rebound: Array[RTGSettingsProvider] = []
	for pair: Array in [["environment", env], ["viewport", viewport], ["light", sun]]:
		var provider: RTGPropertyEnum = catalog.get_provider(pair[0]) as RTGPropertyEnum
		if provider != null and provider.bind(pair[1]):
			provider.capture_baseline()
			rebound.append(provider)
	var changed: bool = not rebound.is_empty()
	# Providers without bind targets (RenderingServer, ProjectSettings) still
	# capture their baseline once, so resets and delta persistence work.
	for provider: RTGSettingsProvider in catalog.providers():
		if provider.has_target() and not provider.has_baseline():
			provider.capture_baseline()
			rebound.append(provider)
	for provider: RTGSettingsProvider in rebound:
		_replay_overrides(provider)
	return changed


## Writes a provider's recorded overrides onto its (new) live target. An
## override that equals the new target's own state is pruned: it is no longer
## a change.
func _replay_overrides(provider: RTGSettingsProvider) -> void:
	if not provider.has_target() or not _overrides.has(provider.section):
		return
	var overrides: Dictionary = _overrides[provider.section]
	var pruned: Array[String] = []
	for key: String in overrides:
		if provider.has_key(key):
			provider.set_live(key, overrides[key])
			if overrides[key] == provider.get_baseline(key):
				pruned.append(key)
	for key: String in pruned:
		overrides.erase(key)


## Points the multi-target providers (camera attributes, VoxelGI data,
## reflection probes) at their current objects: source id -> Array of
## objects. A provider whose list changed captures baselines for objects it
## has not seen and gets its overrides replayed onto all of them. Returns true
## when any list changed.
func rebind_groups(groups: Dictionary) -> bool:
	var changed: bool = false
	for source: String in groups:
		var provider: RTGGroupProvider = catalog.get_provider(source) as RTGGroupProvider
		if provider == null or not provider.bind_all(groups[source]):
			continue
		changed = true
		if provider.has_target():
			provider.capture_baseline()
			_replay_overrides(provider)
	return changed


# --- Persistence ------------------------------------------------------------


## Deltas only: for every available source, keys whose effective value
## differs from the baseline. Sources with no provider (unknown, removed
## module) are simply absent — they are never retained. Hidden rows (the
## enable flags a family selector owns) are skipped too: their state is fully
## determined by the selection, and persisting them could contradict it.
func serialize() -> Dictionary:
	var out: Dictionary = {}
	for provider: RTGSettingsProvider in catalog.providers():
		if not provider.is_available():
			continue
		var values: Dictionary = {}
		for entry: Dictionary in provider.schema:
			if _skips_persistence(provider.section, entry):
				continue
			var key: String = entry["key"]
			var value: Variant = get_value(provider.section, key)
			if value == null or value == provider.get_baseline(key):
				continue
			values[key] = value
		if values.is_empty():
			continue
		out[provider.section] = values
	return out


## Puts each of `rows` ([{source, key}]) to its value in `data` (a saved
## settings dict), or back to its starting value where `data` has none.
## Silent like restore(); emits state_restored once.
func apply_values(rows: Array, data: Dictionary) -> void:
	_restoring = true
	for row: Dictionary in rows:
		var source: String = row["source"]
		var key: String = row["key"]
		var values: Variant = data.get(source)
		var value: Variant = values.get(key) if values is Dictionary else null
		if value != null:
			set_value(source, key, value)
			continue
		var start: Variant = get_baseline(source, key)
		var now: Variant = get_value(source, key)
		if has_override(source, key) or (start != null and now != null and not RTGUtil.same(now, start)):
			clear(source, key)
	_restoring = false
	state_restored.emit()


## Applies a saved settings dict. Sources without a provider, keys without a
## schema entry, hidden (selector-owned) keys, and null values are ignored
## (unknown state is never retained). Missing sections leave the live state
## alone.
func restore(data: Dictionary) -> void:
	_restoring = true
	for section: String in data:
		var provider: RTGSettingsProvider = catalog.get_provider(section)
		if provider == null or not (data[section] is Dictionary):
			continue
		var values: Dictionary = data[section]
		for key: String in values:
			var entry: Dictionary = provider.schema_entry(key)
			if entry.is_empty() or _skips_persistence(section, entry):
				continue
			if values[key] != null:
				set_value(section, key, values[key])
	_restoring = false
	state_restored.emit()
