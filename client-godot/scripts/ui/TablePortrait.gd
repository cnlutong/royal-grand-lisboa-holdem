extends Control
## Circular crop of the same Character ID atlas used by the studio.
const Art := preload("res://scripts/ui/CinemaArt.gd")
var face: AtlasTexture
var highlighted := false
var _silver_focus := false
var mic_on := false

var fighter := -1
var focus_weight := 0.0
var directions := PackedVector2Array()
var _points := PackedVector2Array()
var _uvs := PackedVector2Array()
var _face_size := Vector2.ZERO
var _diameter := 0.0

func set_mic(enabled: bool) -> void:
	if mic_on != enabled:
		mic_on = enabled
		queue_redraw()

func emphasize(weight: float) -> void:
	if focus_weight == weight: return
	focus_weight = weight
	queue_redraw()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in 64: directions.append(Vector2.from_angle(TAU*i/64))

func select(id: int, acting: bool, settled := false) -> void:
	# The close-up still follows a losing player. During settlement, only
	# a paid seat gets gold, even at the peak of that close-up.
	var silver := settled and not acting
	if fighter == id and highlighted == acting and _silver_focus == silver and face != null: return
	_silver_focus = silver
	if fighter != id:
		fighter = id
		face = Art.portrait(Characters.active_id(id))
	highlighted = acting
	queue_redraw()

func _draw() -> void:
	if not face:
		return
	var radius := size.x*.5
	var center := Vector2.ONE*radius
	if highlighted:
		for i in 10:
			draw_circle(center,radius+4+i,Color(1,.63,.24,.033))
		draw_arc(center,radius+3,0,TAU,64,Color("#ffc361"),2.6,true)
	if _diameter != size.x:
		_diameter = size.x
		_points.clear()
		for dir in directions: _points.append(center+dir*radius)
	_draw_face(face.atlas)
	draw_arc(center,radius,0,TAU,64,Color("#c6ae88"),1.1,true)
	if focus_weight>0:
		var inner := Color(.80,.86,.93,focus_weight) if _silver_focus else Color(1,.74,.36,focus_weight)
		var outer := Color(.68,.76,.87,focus_weight*.55) if _silver_focus else Color(1,.72,.28,focus_weight*.55)
		draw_arc(center,radius+3,0,TAU,64,inner,2.6,true)
		draw_arc(center,radius+7,0,TAU,64,outer,1.2,true)

	if mic_on:
		draw_arc(center,radius+2,0,TAU,64,Color("#61edac"),3.0,true)

func _draw_face(texture: Texture2D) -> void:
	var pixels := texture.get_size()
	if pixels.x <= 0 or pixels.y <= 0 or _points.is_empty(): return
	if pixels != _face_size:
		_face_size = pixels
		_uvs.clear()
		var scale_uv := Vector2.ONE*minf(pixels.x,pixels.y)*.5/pixels
		for dir in directions: _uvs.append(Vector2(.5,.5)+dir*scale_uv)
	draw_polygon(_points,[Color.WHITE],_uvs,texture)
