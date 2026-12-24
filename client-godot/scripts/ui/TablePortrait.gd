extends Control
## Circular crop of the same Character ID atlas used by the studio.
const Art := preload("res://scripts/ui/CinemaArt.gd")
var face: AtlasTexture
var highlighted := false
var mic_on := false

var fighter := -1
var focus_weight := 0.0
var directions := PackedVector2Array()

func set_mic(enabled: bool) -> void:
	if mic_on != enabled:
		mic_on = enabled
		queue_redraw()

func emphasize(weight: float) -> void:
	focus_weight = weight
	queue_redraw()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in 64: directions.append(Vector2.from_angle(TAU*i/64))

func select(id: int, acting: bool) -> void:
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
	var points := PackedVector2Array()
	for dir in directions: points.append(center+dir*radius)
	_draw_face(points,face.atlas)
	draw_arc(center,radius,0,TAU,64,Color("#c6ae88"),1.1,true)
	if focus_weight>0:
		draw_arc(center,radius+3,0,TAU,64,Color(1,.74,.36,focus_weight),2.6,true)
		draw_arc(center,radius+7,0,TAU,64,Color(1,.72,.28,focus_weight*.55),1.2,true)

	if mic_on:
		draw_arc(center,radius+2,0,TAU,64,Color("#61edac"),3.0,true)

func _draw_face(points: PackedVector2Array, texture: Texture2D) -> void:
	var uvs := PackedVector2Array()
	var pixels := texture.get_size()
	if pixels.x <= 0 or pixels.y <= 0: return
	var scale_uv := Vector2.ONE*minf(pixels.x,pixels.y)*.5/pixels
	for dir in directions: uvs.append(Vector2(.5,.5)+dir*scale_uv)
	draw_polygon(points,[Color.WHITE],uvs,texture)
