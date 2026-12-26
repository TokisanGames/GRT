extends RefCounted
## The overlay's building blocks: named nodes, tooltips, header buttons,
## captioned groups and the generic setting rows (label, control, readout).

const RTGTheme = preload("res://addons/render_tuner/src/ui/rtg_theme.gd")


## Node name suffix per control class: every node RTG builds is named
## "<What><Type>" (SaveScopeHBox, GlowExpandButton) so the live tree is
## readable in the remote inspector.
const _TYPE_SUFFIX: Dictionary = {
	"HBoxContainer": "HBox", "VBoxContainer": "VBox", "GridContainer": "Grid",
	"MarginContainer": "Margin", "ScrollContainer": "Scroll",
	"Label": "Label", "RichTextLabel": "Label", "Button": "Button",
	"CheckButton": "Check", "OptionButton": "Option", "HSlider": "Slider",
	"ColorPickerButton": "ColorPicker", "HSeparator": "Separator",
	"ConfirmationDialog": "Dialog", "PanelContainer": "Panel",
	"VSeparator": "Separator",
}


## Names `node` "<Base><Type>" from free text or a key ("Save scope" ->
## "SaveScopeHBox", "light_energy" -> "LightEnergySlider"). Returns the node.
static func named(node: Node, base: String) -> Node:
	var words: PackedStringArray = base.replace("_", " ").replace("/", " ").split(" ", false)
	var pascal: String = ""
	for word: String in words:
		var clean: String = ""
		for c: String in word:
			if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
				clean += c
		if not clean.is_empty():
			pascal += clean[0].to_upper() + clean.substr(1)
	node.name = pascal + _TYPE_SUFFIX.get(node.get_class(), node.get_class())
	return node


## Gives a row's control and its label the same tooltip (a label passes
## clicks on, but still shows the tip). Parts with a tip of their own keep it.
static func tip(control: Control, text: String) -> void:
	control.tooltip_text = text
	var row: Node = control.get_parent()
	if not (row is HBoxContainer):
		return
	for child: Node in row.get_children():
		if child is Control and child != control and (child as Control).tooltip_text.is_empty():
			var other: Control = child
			other.tooltip_text = text
			if other.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				other.mouse_filter = Control.MOUSE_FILTER_PASS


## A small mode button for a section header's strips.
static func header_button(base: String, text: String) -> Button:
	var button: Button = named(Button.new(), base)
	button.text = text
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	RTGTheme.style_mode_button(button, 3.0)
	button.add_theme_font_size_override("font_size", 11)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBox = button.get_theme_stylebox(state)
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
	return button


## A framed group of rows inside a section, captioned `title` in small
## capitals: related rows that belong together but need no collapsing.
## Returns the box to fill.
static func group(parent: Container, title: String) -> VBoxContainer:
	var frame: PanelContainer = named(PanelContainer.new(), title + " Group")
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.03)
	style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 6.0
	frame.add_theme_stylebox_override("panel", style)
	parent.add_child(frame, true)
	var box: VBoxContainer = named(VBoxContainer.new(), title + " Group")
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box, true)
	var caption: Label = named(Label.new(), title + " Caption")
	caption.text = title.to_upper()
	caption.add_theme_font_size_override("font_size", 10)
	caption.modulate = Color(1.0, 1.0, 1.0, 0.5)
	box.add_child(caption, true)
	return box


## A fainter, thinner line between row groups within a section.
static func group_separator(parent: Container) -> HSeparator:
	var sep: HSeparator = named(HSeparator.new(), "Group")
	sep.modulate = Color(1.0, 1.0, 1.0, 0.22)
	sep.add_theme_constant_override("separation", 2)
	parent.add_child(sep, true)
	return sep


static func add_row(parent: Container, label_text: String, control: Control,
		trailing: Control = null, name_base: String = "") -> HBoxContainer:
	var base: String = name_base if not name_base.is_empty() else label_text
	var row: HBoxContainer = named(HBoxContainer.new(), base)
	named(control, base)
	row.add_theme_constant_override("separation", 8)
	# A RichTextLabel so the row can switch to italics (BBCode [i]) while its
	# value is off its default; it wraps long labels at its minimum width.
	var label: RichTextLabel = named(RichTextLabel.new(), base)
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", 12)
	label.add_theme_font_size_override("italics_font_size", 12)
	label.custom_minimum_size = Vector2(140.0, 0.0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.set_meta("plain_text", label_text)
	set_label_italic(label, false)
	row.add_child(label, true)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control, true)
	# Check rows: clicking the label toggles the button too (the label is
	# otherwise dead space next to a small checkbox).
	if control is BaseButton and (control as BaseButton).toggle_mode:
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		label.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed \
					and event.button_index == MOUSE_BUTTON_LEFT:
				var button: BaseButton = control as BaseButton
				button.button_pressed = not button.button_pressed
		)
	if trailing != null:
		named(trailing, base + " Value")
		trailing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(trailing, true)
	parent.add_child(row, true)
	return row


## Makes the row's label clickable: clicking it runs the reset callable.
## Only for value rows — toggle rows must not get this, or the reset would
## undo the toggle on the same click.
static func make_resettable(row: HBoxContainer, reset: Callable) -> void:
	var label: RichTextLabel = row.get_child(0) as RichTextLabel
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.tooltip_text = "Click to reset to default"
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			reset.call()
	)


## Standard slider row: value readout on the right, label click resets.
## Clicking the readout turns it into a field to type a value in (Enter or
## clicking away applies it, clamped to the slider's range; Esc cancels).
## With `apply_on_release`, a drag only moves the readout and the value is
## applied once when the drag ends — for settings whose every write costs
## engine work (buffer reallocation, cascade or pipeline rebuilds). Clicks on
## the track and wheel steps still apply immediately: they are single writes.
static func slider_row(parent: Container, label_text: String, slider: HSlider,
		on_change: Callable, reset: Callable, apply_on_release: bool = false,
		name_base: String = "") -> HBoxContainer:
	var value_label := Label.new()
	value_label.add_theme_font_size_override("font_size", 12)
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	value_label.text = String.num(slider.value, 4)
	var readout := HBoxContainer.new()
	readout.add_child(value_label)
	readout.add_child(_value_editor(slider, value_label))
	# Lambdas capture locals by value: a one-element array is shared state.
	var dragging: Array[bool] = [false]
	if apply_on_release:
		slider.drag_started.connect(func() -> void: dragging[0] = true)
		slider.drag_ended.connect(func(value_changed: bool) -> void:
			dragging[0] = false
			if value_changed:
				on_change.call(slider.value)
		)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = String.num(value, 4)
		if not dragging[0]:
			on_change.call(value)
	)
	# The readout is updated together with the slider by row refreshers.
	slider.set_meta("value_label", value_label)
	var row: HBoxContainer = add_row(parent, label_text, slider, readout, name_base)
	make_resettable(row, reset)
	# While the mouse hovers a slider, the wheel adjusts it (and is consumed,
	# so the panel doesn't scroll instead).
	slider.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			var direction: float = 0.0
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				direction = 1.0
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				direction = -1.0
			if direction != 0.0:
				var wheel_step: float = maxf(slider.step, (slider.max_value - slider.min_value) * 0.01)
				slider.value = clampf(slider.value + direction * wheel_step,
						slider.min_value, slider.max_value)
				slider.get_viewport().set_input_as_handled()
	)
	return row


## The field that replaces `value_label` while a value is typed, hidden
## until the label is clicked.
static func _value_editor(slider: HSlider, value_label: Label) -> LineEdit:
	var field := LineEdit.new()
	field.visible = false
	field.custom_minimum_size = value_label.custom_minimum_size
	field.add_theme_font_size_override("font_size", 12)
	field.select_all_on_focus = true
	value_label.mouse_filter = Control.MOUSE_FILTER_STOP
	value_label.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	value_label.tooltip_text = "Click to type a value"
	var finish: Callable = func(apply: bool) -> void:
		if not field.visible:
			return
		field.visible = false
		value_label.visible = true
		var text: String = field.text.strip_edges()
		if apply and text.is_valid_float():
			slider.value = clampf(text.to_float(), slider.min_value, slider.max_value)
		field.release_focus()
	value_label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			field.text = value_label.text
			value_label.visible = false
			field.visible = true
			field.grab_focus()
			field.select_all()
			value_label.accept_event()
	)
	field.text_submitted.connect(func(_text: String) -> void: finish.call(true))
	field.focus_exited.connect(func() -> void: finish.call(true))
	field.gui_input.connect(func(event: InputEvent) -> void:
		var key: InputEventKey = event as InputEventKey
		if key != null and key.pressed and key.keycode == KEY_ESCAPE:
			finish.call(false)
			field.accept_event()
	)
	return field


static func toggle_row(parent: Container, label: String, getter: Callable, setter: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = bool(getter.call())
	check.toggled.connect(func(on: bool) -> void: setter.call(on))
	add_row(parent, label, check)
	return check


static func clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


## Sets a row label's BBCode from its plain text, in italics or not.
static func set_label_italic(label: RichTextLabel, italic: bool) -> void:
	var plain: String = label.get_meta("plain_text", "")
	var escaped: String = plain.replace("[", "[lb]")
	var text: String = "[i]%s[/i]" % escaped if italic else escaped
	if label.text != text:
		label.text = text
