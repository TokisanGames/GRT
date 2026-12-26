@tool
class_name RenderTunerModule
extends CompositorEffect
## The base class of a Render Tuner module: a [CompositorEffect] that Render
## Tuner offers as an option in one of its overlay sections and tunes through a
## list of settings. [XeGTAOEffect] and [CORTAOEffect] are complete examples.
##
## Render Tuner finds a module by its folder: each folder in
## [code]res://addons/render_tuner/src/modules/[/code] holds one, and the first
## script there that extends [CompositorEffect] is the module. Deleting the
## folder removes it. Render Tuner adds the selected module to the rendering
## camera's [Compositor] and takes it off again when another option is chosen.
##
## A module only needs [method get_section]; override the others as needed.
## Render Tuner checks for each function by name, so a [CompositorEffect] that
## defines them without extending this class works too.

## The overlay section the module is an option in, like
## [code]"Ambient Occlusion"[/code]. A module in a section of its own gets a new
## section with a "None" option. Required: Render Tuner skips a module that
## returns an empty name.
func get_section() -> String:
	return ""


## The module's settings, shown as the overlay's rows while the module is
## selected, one dictionary each. Every entry has [code]key[/code], the property
## name; [code]label[/code]; and [code]type[/code], one of [code]"float"[/code],
## [code]"int"[/code], [code]"bool"[/code], [code]"enum"[/code] or
## [code]"color"[/code]. Numbers also have [code]min[/code], [code]max[/code]
## and [code]step[/code]; an enum has [code]options[/code], its item names, and
## optionally [code]values[/code], the value stored for each item when it isn't
## the item's index.
## [codeblock]
## func get_schema() -> Array:
##     return [
##         {"key": "radius", "label": "Radius", "type": "float",
##             "min": 0.1, "max": 4.0, "step": 0.01},
##         {"key": "quality", "label": "Quality", "type": "enum",
##             "options": ["Low", "High"]},
##     ]
## [/codeblock]
## Render Tuner reads each setting with [method Object.get], so each key needs a
## matching property. The [code]##[/code] doc comment on that property becomes
## the row's tooltip. The value a property starts with is its default, which a
## reset returns to.
func get_schema() -> Array:
	return []


## Sets one of the settings from [method get_schema]. The default sets the
## property; override it to clamp the value or rebuild what depends on it.
func apply_setting(key: String, value: Variant) -> void:
	set(key, value)


## Called when the module is selected ([code]true[/code]) or another option is
## chosen ([code]false[/code]). The default sets [member CompositorEffect.enabled];
## override it to also clear what the module publishes, like a global shader
## texture.
func set_active(active: bool) -> void:
	enabled = active


## A short note shown under the module's rows in the overlay. Empty shows none.
func get_hint() -> String:
	return ""
