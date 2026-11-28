extends Node2D
## The garden scene. Places the scenery from layout.json and keeps the 2048x1536 play
## area centred on screens that aren't exactly 4:3 (stretch aspect "expand").

const BASE_SIZE := Vector2(2048, 1536)

@onready var _world: Node2D = $World
@onready var _background: Sprite2D = $World/Background


func _ready() -> void:
	Data.place($World/Hollow, "hollow")
	Data.place($World/HollowFront, "hollow_front")
	_background.texture = Data.texture("background")
	_background.centered = true
	_background.position = Data.layout_pos("background")
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


func _fit_to_screen() -> void:
	var visible_size := get_viewport_rect().size
	_world.position = (visible_size - BASE_SIZE) / 2.0
	var tex_size := _background.texture.get_size()
	var s := maxf(visible_size.x / tex_size.x, visible_size.y / tex_size.y)
	_background.scale = Vector2(s, s)
