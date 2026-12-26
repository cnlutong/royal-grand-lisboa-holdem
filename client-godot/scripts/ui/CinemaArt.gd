extends Control
## Artwork only. Hero scenes are unlettered stills. All UI is rendered separately.
const BASE := Color("#09110f")
const MACAU := preload("res://assets/cinema/macau.png")
const LEADERBOARD := 4
const DETAILS := preload("res://assets/cinema/details.png")

var picture: Texture2D
var art_key := ""
var matched_frame := false
var fraction := 0.735
var banner_height := 0.0
var live := false
var frame: Texture2D
var opacity := 0.0
var account_view := false
var harbour_footer := false

static func tile(sheet: Texture2D, columns: int, index: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = sheet
	var extent := sheet.get_size() / Vector2(columns, 2)
	texture.region = Rect2(Vector2(index % columns, floori(float(index)/columns)) * extent, extent)
	texture.filter_clip = true
	return texture

static func portrait(id: int) -> AtlasTexture:
	var photo := CinemaCast.picture(id,"P05")
	if photo:
		var frame := AtlasTexture.new()
		frame.atlas = photo
		frame.region = Rect2(Vector2.ZERO,photo.get_size())
		return frame

	return null

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func fighter(id: int, studio := false) -> void:
	fraction = .693 if studio else .735
	if CinemaCast.has_actor(id):
		var key := "P02" if studio else "P01B"
		if not studio:
			key = CinemaCast.preview_bags.pick("home"+str(id),["P01","P01B"])
		art_key = key
		picture = CinemaCast.picture(id,key)
	live = false
	queue_redraw()

func account(id: int) -> void:
	# Account art must not advance the lobby portrait rotation.
	art_key = "P03"
	picture = CinemaCast.picture(id, art_key) if CinemaCast.has_actor(id) else null
	live = false
	queue_redraw()
	account_view = true
	fraction = .64

func skyline(height: float) -> void:
	picture = MACAU
	banner_height = height
	queue_redraw()

func banner(index: int, height: float) -> void:
	banner_height = height
	picture = preload("res://assets/cinema/leaderboard.png") if index == LEADERBOARD else tile(DETAILS, 2, index)
	queue_redraw()

func _fade(y: float, end: float, a: Color, b: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0,y),Vector2(size.x,y),Vector2(size.x,end),Vector2(0,end)]),PackedColorArray([a,a,b,b]))

func picture_rect() -> Rect2:
	var h := banner_height if banner_height else size.y * fraction
	var width := minf(size.x, h * (1.8 if banner_height else .79))
	if picture == MACAU:
		width = minf(size.x,h*1.25)
	var x := (size.x-width)*.5
	return Rect2(x,0,width,h)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),BASE)
	if harbour_footer and size.y > 540:
		# Fade the lobby skyline into unused space below its two toggles.
		var band := minf(size.y*.46,size.x/MACAU.get_size().aspect())
		var crop := Vector2(size.x,band) * (MACAU.get_width()/size.x)
		var top := size.y-band
		draw_texture_rect_region(MACAU,Rect2(0,top,size.x,band),Rect2(Vector2(0,(MACAU.get_height()-crop.y)*.5),crop),Color(1,1,1,.48))
		_fade(top,top+band*.5,BASE,Color(BASE,0))
		_fade(top+band*.65,size.y,Color(BASE,0),Color(BASE,.6))
	if not picture or size.x < 1:
		return
	var rect := picture_rect()
	var x := rect.position.x
	var width := rect.size.x
	var h := rect.size.y
	var source := picture.get_size()
	var crop := rect.size / maxf(width/source.x,h/source.y)
	var origin := Vector2.ZERO
	if picture == MACAU:
		origin.x = (source.x-crop.x)*.5
	elif banner_height:
		# Keep the dealer and the cuff inside the safe-area crop on tall phones.
		origin.x = maxf(0,source.x-crop.x)
	else:
		origin.x = (source.x-crop.x)*.5

	# All clips share the still's canvas, crop, edge shading and UI hierarchy.
	if opacity < 1.0 or not frame:
		draw_texture_rect_region(picture,rect,Rect2(origin,crop))
	if live and frame and opacity > 0:
		var pixels := frame.get_size()
		var aspect := pixels.aspect()
		var tint := Color(1,1,1,opacity)
		if matched_frame:
			# Intro videos use the full still canvas, including both side margins.
			var scale_uv := pixels/source
			draw_texture_rect_region(frame,rect,Rect2(origin*scale_uv,crop*scale_uv),tint)
		elif aspect < .85:
			var view := rect.size / maxf(width/pixels.x,h/pixels.y)
			draw_texture_rect_region(frame,rect,Rect2(Vector2((pixels.x-view.x)*.5,0),view),tint)
		else:
			# Wide shots retain the full action. Feather them into a dark backdrop.
			var band := width/aspect
			var y := (h-band)*.46
			draw_rect(rect,Color(BASE,opacity))
			draw_texture_rect(frame,Rect2(x,y,width,band),false,tint)
			var edge := minf(54,band*.19)
			_fade(y,y+edge,Color(BASE,opacity),Color(BASE,0))
			_fade(y+band-edge,y+band,Color(BASE,0),Color(BASE,opacity))
	if x > 0:
		for edge in [x, x+width]:
			var inner: float = edge + (55 if edge == x else -55)
			draw_polygon([Vector2(edge,0),Vector2(inner,0),Vector2(inner,h),Vector2(edge,h)],[BASE,Color(BASE,0),Color(BASE,0),BASE])
	_fade(0,h*.25,Color("#050907ea"),Color(BASE,0))
	_fade(h*(.4 if account_view else .52),h,Color(BASE,0),BASE)
