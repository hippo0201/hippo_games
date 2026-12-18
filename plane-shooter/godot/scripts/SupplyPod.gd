extends Area2D

signal pod_destroyed(pos: Vector2, score_val: int)

const VIEW_W := 640.0
const TEX_POD := preload("res://assets/sprites/supply_pod.png")

var kind: String = "supply_pod"
var hp: int = 12
var max_hp: int = 12
var vx: float = 125.0
var bob_phase: float = 0.0
var base_y: float = 125.0
var flash_timer: float = 0.0
var _sprite: Sprite2D = null


func setup(from_left: bool, y_pos: float, p_hp: int = 12) -> void:
	base_y = y_pos
	hp = p_hp
	max_hp = p_hp
	vx = 125.0 if from_left else -125.0
	global_position = Vector2(-36.0 if from_left else VIEW_W + 36.0, base_y)
	collision_layer = 8
	collision_mask = 2
	z_index = 0

	if _sprite == null:
		_sprite = Sprite2D.new()
		add_child(_sprite)
	_sprite.texture = TEX_POD
	_sprite.scale = Vector2(0.27, 0.27)
	_sprite.flip_h = (vx < 0.0)
	queue_redraw()


func _ready() -> void:
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return
	var dt := delta * GameState.world_time_scale
	bob_phase += dt * 4.2
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)

	global_position.x += vx * dt
	global_position.y = base_y + sin(bob_phase) * 12.0
	if _sprite:
		_sprite.modulate = Color(1.5, 1.5, 1.5, 1.0) if flash_timer > 0.0 else Color.WHITE
	queue_redraw()

	if (vx > 0.0 and global_position.x > VIEW_W + 56.0) or (vx < 0.0 and global_position.x < -56.0):
		queue_free()


func take_damage(dmg: int, _hit_pos: Vector2 = Vector2.ZERO, _bypass: bool = false, _chain: bool = false) -> void:
	hp -= dmg
	flash_timer = 0.08
	if hp <= 0:
		pod_destroyed.emit(global_position, 150)
		queue_free()
	else:
		AudioManager.play("thock", -8.0, 1.2)


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player_bullet"):
		var id := get_instance_id()
		if not area.can_hit(id):
			return
		var should_free: bool = area.register_hit(id)
		if should_free:
			area.queue_free()
		take_damage(area.damage, area.global_position)


func _draw() -> void:
	# Clean compact HP bar above the Flow golden shuttle sprite
	var ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	draw_rect(Rect2(-20, -23, 40, 4.5), Color(0.04, 0.07, 0.14, 0.85))
	draw_rect(Rect2(-19, -22, 38 * ratio, 2.5), Color(1.0, 0.86, 0.28, 0.96))
