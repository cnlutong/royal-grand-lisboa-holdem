extends TextureRect
## Only the unlettered plate is sampled. Extend the plain felt between the
## dealer and hero so their proportions stay fixed on tall phones.
const PLATE := preload("res://assets/cinema/table.png")
const SHADER := preload("res://scripts/ui/table_felt.gdshader")

var dealer := preload("res://scripts/ui/DealerStage.gd").new()
var _material := ShaderMaterial.new()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture = PLATE
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_SCALE
	_material.shader = SHADER
	material = _material
	resized.connect(func(): _material.set_shader_parameter("stage_height",maxf(1,size.y)))
	apply_theme()

func _ready() -> void:
	add_child(dealer)
	dealer.setup(_material)

func apply_theme() -> void:
	var theme_data := TableThemes.get_current()
	_material.set_shader_parameter("felt",theme_data.felt_mid)
	_material.set_shader_parameter("original",AppSettings.table_theme == TableThemes.DEFAULT_THEME_ID)
