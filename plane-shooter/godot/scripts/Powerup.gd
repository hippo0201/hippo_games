extends Area2D

const TEX_CORE := preload("res://assets/sprites/powerup_core.png")

var kind: String = "weapon" # weapon | shield | heal | bomb
var speed_y: float = 95.0
var pulse_time: float = 0.0
var player_ref: Node2D = null
var _is_magnetized: bool = false
var _sprite: Sprite2D = null

const KIND_COLORS := {
	"weapon": Color(0.32, 0.88, 1.0),
	"shield": Color(0.28, 0.96, 0.65),
	"heal": Color(1.0, 0.44, 0.56),
	"bomb": Color(1.0, 0.84, 0.24),
}

const KIND_LABELS := {
	"weapon": "武",
	"shield": "盾",
	"heal": "血",
	"bomb": "爆",
}


func setup(pos: Vector2, p_kind: String, p_player: Node2D = null) -> void:
	global_position = pos
	kind = p_kind
	player_ref = p_player
	_is_magnetized = false
	collision_layer = 16
	collision_mask = 1
	z_index = 1

	if _sprite == null:
		_sprite = Sprite2D.new()
		add_child(_sprite)
	_sprite.texture = TEX_CORE
	var col: Color = KIND_COLORS.get(kind, Color.WHITE)
	_sprite.modulate = col.lerp(Color.WHITE, 0.28)
	_sprite.scale = Vector2(0.23, 0.23)
	queue_redraw()


func _physics_process(delta: float) -> void:
	pulse_time += delta
	var move := Vector2(0.0, speed_y * GameState.world_time_scale)
	_is_magnetized = false

	if is_instance_valid(player_ref) and player_ref.visible:
		var to_player := player_ref.global_position - global_position
		var dist := to_player.length()
		var mag_radius := 148.0 * GameState.magnet_mult
		if dist < mag_radius and dist > 1.0:
			_is_magnetized = true
			var pull_strength := lerpf(240.0, 660.0, 1.0 - (dist / mag_radius))
			move = to_player.normalized() * pull_strength

	global_position += move * delta
	if _sprite:
		var sc := 0.23 * (1.0 + 0.06 * sin(pulse_time * 6.5))
		_sprite.scale = Vector2(sc, sc)
		_sprite.rotation = sin(pulse_time * 2.4) * 0.14
	if global_position.y > 1000.0:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var col: Color = KIND_COLORS.get(kind, Color.WHITE)
	if _is_magnetized and is_instance_valid(player_ref):
		var rel := player_ref.global_position - global_position
		draw_line(Vector2.ZERO, rel, Color(col.r, col.g, col.b, 0.24), 1.4, true)

	# Crisp small badge overlaid cleanly on the hexagonal crystal sprite
	var lbl: String = KIND_LABELS.get(kind, "?")
	var font := ThemeDB.fallback_font
	var sz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
	var pos := Vector2(-sz.x * 0.5, 4.2)
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, pos + d, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.02, 0.04, 0.10, 0.95))
	draw_string(font, pos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 1.0, 1.0, 0.98))
