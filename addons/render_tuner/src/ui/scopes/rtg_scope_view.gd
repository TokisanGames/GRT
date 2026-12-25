@tool
class_name RTGScopeView
extends Control
## One video scope: a black frame with an orange graticule and the trace
## texture RTGScopesGPU draws. Levels are 0-100% of the encoded (sRGB) value.

## Opaque, so the scene behind never shows through the traces.
const BACKGROUND := Color(0.02, 0.02, 0.02, 1.0)
const CORNER_RADIUS: int = 4
const ORANGE := Color(0.96, 0.58, 0.16)
## The 100% line while something reaches the clip level (the brightest the
## image can show, 100% unless a LUT or the adjustments lower it): that
## detail is clipped.
const CLIPPED_RED := Color(1.0, 0.16, 0.12)
const TITLE_COLOR := Color(0.85, 0.85, 0.85)
## Base sizes, multiplied by ui_scale: plot size and margins (left, top,
## right, bottom) around it. Every scope is the same height. The margins leave
## PADDING (left/right, top/bottom; the frame's content margins) between the
## frame and the outermost text: the title at the top, and the level labels on
## the left and bottom (waveform, parade) or the percentages on top
## (histogram), which overhang the plot.
const PADDING := Vector2(8.0, 8.0)
const PLOT_SIZES: Dictionary = {
	"waveform": Vector2(280.0, 150.0), "parade": Vector2(300.0, 150.0),
	"vector": Vector2(150.0, 150.0), "histogram": Vector2(280.0, 146.0),
}
const MARGINS: Dictionary = {
	"waveform": Vector4(26.0, 21.0, 8.0, 9.0),
	"parade": Vector4(26.0, 21.0, 8.0, 9.0),
	"vector": Vector4(8.0, 20.0, 8.0, 10.0),
	"histogram": Vector4(13.0, 28.0, 18.0, 6.0),
}
const TITLES: Dictionary = {
	"waveform": "Waveform", "parade": "Parade", "vector": "Vector", "histogram": "Histogram",
}
## The parade's gap between the R, G and B panels.
const PARADE_GAP: float = 6.0
const CHANNEL_COLORS: Array[Color] = [Color(1.0, 0.35, 0.3), Color(0.4, 1.0, 0.4), Color(0.4, 0.6, 1.0)]
## Vectorscope targets: 75% color bars, with their letters.
const TARGETS: Dictionary = {
	"R": Color(0.75, 0.0, 0.0), "M": Color(0.75, 0.0, 0.75), "B": Color(0.0, 0.0, 0.75),
	"C": Color(0.0, 0.75, 0.75), "G": Color(0.0, 0.75, 0.0), "Y": Color(0.75, 0.75, 0.0),
}
## Whether a target's letter goes below its box (else above), clear of the
## axes and the circle.
const LETTER_BELOW: Dictionary = {"R": true, "M": true, "B": true, "C": true, "G": false, "Y": false}
## The skin tone line's angle from the +Cb axis, counterclockwise.
const SKIN_TONE_DEGREES: float = 123.0

## "waveform", "parade", "vector" or "histogram".
var scope: String = "waveform":
	set(value):
		scope = value
		_resize()
var trace: Texture2D
## Whether anything reached 100% (luma, red, green, blue); set by RTGScopes.
var clipped: Array[bool] = [false, false, false, false]:
	set(value):
		if value != clipped:
			clipped = value
			queue_redraw()
var ui_scale: float = 1.0:
	set(value):
		ui_scale = value
		_resize()

var _frame := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_resize()


## The size at scale 1.
static func base_size(id: String) -> Vector2:
	var margin: Vector4 = MARGINS[id]
	var plot: Vector2 = PLOT_SIZES[id]
	return Vector2(plot.x + margin.x + margin.z, plot.y + margin.y + margin.w)


func _resize() -> void:
	custom_minimum_size = base_size(scope) * ui_scale
	_frame.bg_color = BACKGROUND
	_frame.set_corner_radius_all(roundi(CORNER_RADIUS * ui_scale))
	_frame.corner_detail = 4
	_frame.set_content_margin(SIDE_LEFT, PADDING.x * ui_scale)
	_frame.set_content_margin(SIDE_RIGHT, PADDING.x * ui_scale)
	_frame.set_content_margin(SIDE_TOP, PADDING.y * ui_scale)
	_frame.set_content_margin(SIDE_BOTTOM, PADDING.y * ui_scale)
	queue_redraw()


func _plot_rect() -> Rect2:
	var margin: Vector4 = MARGINS[scope] * ui_scale
	return Rect2(Vector2(margin.x, margin.y), size - Vector2(margin.x + margin.z, margin.y + margin.w))


func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	var plot: Rect2 = _plot_rect()
	_text(TITLES[scope], (PADDING + Vector2(0.0, 6.0)) * ui_scale, TITLE_COLOR)
	match scope:
		"waveform":
			_draw_levels(plot, [plot], [clipped[0]])
			_draw_trace(plot, Rect2(0.0, 0.0, 256.0, 256.0))
		"parade":
			var gap: float = PARADE_GAP * ui_scale
			var width: float = (plot.size.x - gap * 2.0) / 3.0
			var panels: Array[Rect2] = []
			for c: int in 3:
				panels.append(Rect2(plot.position + Vector2((width + gap) * c, 0.0), Vector2(width, plot.size.y)))
			_draw_levels(plot, panels, clipped.slice(1, 4))
			for c: int in 3:
				_draw_trace(panels[c], Rect2(128.0 * c, 0.0, 128.0, 256.0))
				_text("RGB"[c], panels[c].end - Vector2(9.0, 3.0) * ui_scale, CHANNEL_COLORS[c])
		"vector":
			_draw_vector_graticule(plot)
			_draw_trace(plot, Rect2(0.0, 0.0, 256.0, 256.0))
		"histogram":
			_draw_histogram_graticule(plot)
			_draw_trace(plot, Rect2(0.0, 0.0, 256.0, 128.0))


## Skipped until RTGScopesGPU has made the trace texture: until then the
## texture is a placeholder, which draws magenta.
func _draw_trace(rect: Rect2, region: Rect2) -> void:
	var texture: Texture2DRD = trace as Texture2DRD
	if texture != null and texture.texture_rd_rid.is_valid():
		draw_texture_rect_region(texture, rect, region)


## Waveform and parade: a line every 10%, brighter at 0, 50 and 100%, with
## the levels left of the first panel. A panel's 100% line is red while its
## values reach it (`panel_clipped`).
func _draw_levels(plot: Rect2, panels: Array[Rect2], panel_clipped: Array[bool]) -> void:
	for i: int in 11:
		var y: float = plot.end.y - plot.size.y * i / 10.0
		var color: Color = ORANGE
		color.a = 0.6 if i % 5 == 0 else 0.25
		for p: int in panels.size():
			var line_color: Color = CLIPPED_RED if i == 10 and panel_clipped[p] else color
			draw_line(Vector2(panels[p].position.x, y), Vector2(panels[p].end.x, y), line_color,
					2.0 if line_color == CLIPPED_RED else 1.0)
		_text(str(i * 10), Vector2(plot.position.x - 4.0 * ui_scale, y + 3.0 * ui_scale), ORANGE,
				HORIZONTAL_ALIGNMENT_RIGHT)


## Vectorscope: the edge circle (full saturation), the axes, the skin tone
## line (S) and a box per 75% color bar, its letter right above or below it.
func _draw_vector_graticule(plot: Rect2) -> void:
	var center: Vector2 = plot.get_center()
	var radius: float = plot.size.x * 0.5
	var dim: Color = ORANGE
	dim.a = 0.3
	draw_arc(center, radius, 0.0, TAU, 96, dim, 1.0, true)
	draw_line(center - Vector2(radius, 0.0), center + Vector2(radius, 0.0), dim, 1.0)
	draw_line(center - Vector2(0.0, radius), center + Vector2(0.0, radius), dim, 1.0)
	var skin: Vector2 = Vector2(cos(deg_to_rad(SKIN_TONE_DEGREES)), -sin(deg_to_rad(SKIN_TONE_DEGREES)))
	draw_dashed_line(center, center + skin * radius, dim, 1.0, 3.0 * ui_scale)
	_text("S", center + skin * (radius + 6.0 * ui_scale) + Vector2(0.0, 3.0) * ui_scale, ORANGE,
			HORIZONTAL_ALIGNMENT_CENTER)
	var box: float = 9.0 * ui_scale
	for letter: String in TARGETS:
		var color: Color = TARGETS[letter]
		var luma: float = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
		var chroma := Vector2((color.b - luma) / 1.8556, -(color.r - luma) / 1.5748)
		var at: Vector2 = center + chroma * plot.size.x
		draw_rect(Rect2(at - Vector2(box, box) * 0.5, Vector2(box, box)), ORANGE, false, 1.0)
		# 3 px between the box and the letter (6 px high, drawn from its baseline).
		var baseline: float = box * 0.5 + 9.0 * ui_scale if LETTER_BELOW[letter] else -box * 0.5 - 3.0 * ui_scale
		_text(letter, at + Vector2(0.0, baseline), ORANGE, HORIZONTAL_ALIGNMENT_CENTER)


## Histogram: dashed lines every 10% with their percentages above.
func _draw_histogram_graticule(plot: Rect2) -> void:
	for i: int in 11:
		var x: float = plot.position.x + plot.size.x * i / 10.0
		var color: Color = ORANGE
		color.a = 0.55 if i % 5 == 0 else 0.3
		if i == 10 and clipped[0]:
			draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), CLIPPED_RED, 2.0)
		else:
			draw_dashed_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), color, 1.0, 3.0 * ui_scale)
		_text("%d%%" % (i * 10), Vector2(x, plot.position.y - 5.0 * ui_scale), ORANGE,
				HORIZONTAL_ALIGNMENT_CENTER)


## Small graticule text; `at` is the baseline point the alignment refers to.
func _text(text: String, at: Vector2, color: Color,
		alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font: Font = get_theme_default_font()
	var font_size: int = maxi(6, roundi(8.0 * ui_scale))
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x: float = at.x
	if alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
