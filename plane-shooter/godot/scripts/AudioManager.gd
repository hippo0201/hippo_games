extends Node

const POOL_SIZE := 16
const BGM_NORMAL := "res://assets/audio/bgm_normal.mp3"
const BGM_BOSS := "res://assets/audio/bgm_boss.mp3"

const SFX_FILES := {
	"laser": "res://assets/audio/laser.wav",
	"laser_wind": "res://assets/audio/laser_wind.wav",
	"laser_fire": "res://assets/audio/laser_fire.wav",
	"laser_lightning": "res://assets/audio/laser_lightning.wav",
	"thock": "res://assets/audio/thock.wav",
	"shield_hit": "res://assets/audio/shield_hit.wav",
	"crit": "res://assets/audio/crit.wav",
	"graze": "res://assets/audio/graze.wav",
	"chain_zap": "res://assets/audio/chain_zap.wav",
	"kill": "res://assets/audio/kill.wav",
	"hurt": "res://assets/audio/hurt.wav",
	"pickup": "res://assets/audio/pickup.wav",
	"dash": "res://assets/audio/dash.wav",
	"big_boom": "res://assets/audio/big_boom.wav",
	"bomb": "res://assets/audio/bomb.wav",
	"warning": "res://assets/audio/warning.wav",
	"overdrive": "res://assets/audio/overdrive.wav",
	"ui_click": "res://assets/audio/ui_click.wav",
	"card_hover": "res://assets/audio/card_hover.wav",
	"card_pick": "res://assets/audio/card_pick.wav",
	"parry": "res://assets/audio/parry.wav",
	"meteor_kick": "res://assets/audio/meteor_kick.wav",
	"bullet_time": "res://assets/audio/bullet_time.wav",
	"react_tornado": "res://assets/audio/react_tornado.wav",
	"react_overload": "res://assets/audio/react_overload.wav",
	"react_storm": "res://assets/audio/react_storm.wav",
	"formation_swap": "res://assets/audio/formation_swap.wav",
	"railgun": "res://assets/audio/railgun.wav",
	"prism_split": "res://assets/audio/prism_split.wav",
	"emp_blast": "res://assets/audio/emp_blast.wav",
	"bounty_clear": "res://assets/audio/bounty_clear.wav",
}

const SFX_COOLDOWN_MS := {
	"thock": 35,
	"crit": 50,
	"graze": 45,
	"chain_zap": 65,
	"shield_hit": 45,
	"parry": 85,
	"meteor_kick": 90,
	"bullet_time": 180,
	"prism_split": 75,
	"react_tornado": 220,
	"react_overload": 160,
	"react_storm": 160,
	"laser": 40,
	"laser_wind": 40,
	"laser_fire": 40,
	"laser_lightning": 40,
}

var _streams: Dictionary = {}
var _last_play_ms: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0

var _bgm_normal: AudioStreamPlayer = null
var _bgm_boss: AudioStreamPlayer = null
var _boss_active: bool = false
var _was_overdrive: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in SFX_FILES:
		var path: String = SFX_FILES[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)

	_bgm_normal = _create_bgm_player(BGM_NORMAL, -16.0)
	_bgm_boss = _create_bgm_player(BGM_BOSS, -50.0)

	GameState.boss_hp_changed.connect(func(_hp: int, _max: int, active: bool): _boss_active = active)
	GameState.boss_warning_triggered.connect(func(active: bool):
		if active:
			_boss_active = true
	)
	GameState.game_mode_changed.connect(func(mode: String):
		if mode == "menu":
			_boss_active = false
			_was_overdrive = false
	)
	GameState.overdrive_changed.connect(func(active: bool, _left: float, _dur: float):
		if active and not _was_overdrive:
			play("overdrive", -1.5, 1.0)
		_was_overdrive = active
	)


func _create_bgm_player(path: String, init_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Master"
	p.volume_db = init_db
	add_child(p)
	if ResourceLoader.exists(path):
		var s = load(path)
		if s is AudioStreamMP3:
			s.loop = true
		elif s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			var wav_bytes: PackedByteArray = s.data
			if wav_bytes.size() > 0:
				s.loop_end = wav_bytes.size() / 2
		p.stream = s
		p.finished.connect(_on_bgm_finished.bind(p))
	return p


func _on_bgm_finished(p: AudioStreamPlayer) -> void:
	if is_instance_valid(p) and p.stream and not GameState.muted:
		p.play()


func _process(delta: float) -> void:
	if not _bgm_normal or not _bgm_boss:
		return

	if GameState.muted:
		_bgm_normal.volume_db = -80.0
		_bgm_boss.volume_db = -80.0
		return

	if _bgm_normal.stream and not _bgm_normal.playing:
		_bgm_normal.play()
	if _bgm_boss.stream and not _bgm_boss.playing:
		_bgm_boss.play()

	var is_playing := (GameState.mode == "playing")
	var target_norm := -7.5
	var target_boss := -50.0
	if not is_playing:
		target_norm = -16.0 if not _boss_active else -50.0
		target_boss = -16.0 if _boss_active else -50.0
	elif _boss_active:
		target_norm = -50.0
		target_boss = -6.5

	var rate := clampf(delta * 4.5, 0.0, 1.0)
	_bgm_normal.volume_db = lerpf(_bgm_normal.volume_db, target_norm, rate)
	_bgm_boss.volume_db = lerpf(_bgm_boss.volume_db, target_boss, rate)


func play(sfx_name: String, volume_db: float = -4.0, pitch_scale: float = 1.0) -> void:
	if GameState.muted:
		return
	if not _streams.has(sfx_name):
		return
	if SFX_COOLDOWN_MS.has(sfx_name):
		var now_ms := Time.get_ticks_msec()
		var prev_ms: int = _last_play_ms.get(sfx_name, 0)
		if now_ms - prev_ms < int(SFX_COOLDOWN_MS[sfx_name]):
			return
		_last_play_ms[sfx_name] = now_ms
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % POOL_SIZE
	p.stream = _streams[sfx_name]
	p.volume_db = minf(2.0, volume_db + 3.5)
	p.pitch_scale = pitch_scale * randf_range(0.95, 1.05)
	p.play()
