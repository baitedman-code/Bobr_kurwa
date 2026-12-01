extends Node2D
# БОБР КУРВА: финальная версия — объединяем лучшее из двух вариантов.
# - Двойной прыжок + рывок (SHIFT)
# - Ёжики из блоков ? — ВРАГИ, кричат "О КУРВА ежик!" при столкновении
# - Сокровища дают усиление (power_level), очки не нужны
# - Бросок бутылок при усилении 2+
# - Босс с пивными кружками на 3 уровне
# - Здание EL6 Новочеркасск на фоне

const TILE := 40
const VIEW_W := 960
const VIEW_H := 520
const ROWS := 13
const GROUND_ROW := 11
const GRAVITY := 1900.0
const JUMP_V := -720.0
const RUN_SPEED := 250.0
const MIX := 22050.0
const INK := Color("1b1b1b")
const LEVELS := 4
const BG_W := 1000.0
const BG_H := 563.0
const ELEC_UP_B := 230.0    # низ захвата с электродами в поднятом положении
const ELEC_DOWN_B := 436.0  # ... и в опущенном (почти до пола)
const ELEC_W := 112.0
const ELEC_H := 96.0
const BOSS_MAX_HP := 9  # фазы: 9-7 обычная, 6-4 раздражённая, 3-1 ярость

var SND := {
	"jump": ["tri", 300, 700, 0.08, 0.18],
	"bottle": ["sine", 620, 210, 0.09, 0.16],
	"stomp": ["square", 200, 80, 0.09, 0.12],
	"hurt": ["saw", 300, 60, 0.12, 0.4],
	"win": ["sine", 523, 1047, 0.1, 0.6],
	"bump": ["square", 150, 100, 0.06, 0.08],
	"hum": ["tri", 58, 52, 0.06, 1.6],
	"clank": ["square", 110, 45, 0.12, 0.25],
	"creak": ["saw", 240, 120, 0.035, 0.35],
}

class Body:
	var x := 0.0
	var y := 0.0
	var w := 26.0
	var h := 36.0
	var vx := 0.0
	var vy := 0.0
	var ground := false
	var hitx := false
	var bump_c := -1
	var bump_r := -1
	var kind := ""
	var alive := true
	var dir := -1.0
	var dead_t := 0.0
	var anim := 0.0
	var spiky_rolling := true
	var spiky_timer := 3.0

# БОСС
var boss: Body
var boss_alive := false
var boss_health := 5
var projectiles: Array = []
var bottle_shots: Array = []
var boss_shoot_t := 0.0
var boss_phase := 1
var boss_mode := "walk"   # walk / windup / charge / jump / recover
var boss_next := "charge" # что делать после замаха
var boss_mode_t := 0.0
var boss_attack_cd := 2.5
var boss_hurt_t := 0.0
var boss_safe_x := 0.0

var grid: Array = []
var cols := 0
var level_idx := 0
var flag_x := 0.0
var enemies: Array = []
var bottle_items: Array = []
var treasures: Array = []
var particles: Array = []
var popups: Array = []
var player: Body
var face := 1.0
var coyote := 0.0
var jump_buf := 0.0
var air_jumps_used := 0
var dash_t := 0.0
var dash_cooldown := 0.0
var dash_requested := false
var invinc := 0.0
var jump_req := false
var pickup_t := 0.0
var throw_t := 0.0
var checkpoint := Vector2.ZERO
var bottles := 0
var power_level := 0
var score := 0
var lives := 3
var state := "title"
var paused := false
var state_t := 0.0
var cutscene_stage := 0
var cutscene_timer := 0.0
var boss_cutscene_seen := false
var cam_x := 0.0
var tm := 0.0
var font: Font
var touches := {}
var touch_mode := false

# Главное меню
var menu_screen := "main"  # "main" или "levels"
var menu_sel := 0

var r_left := Rect2(20, VIEW_H - 120, 100, 100)
var r_right := Rect2(136, VIEW_H - 120, 100, 100)
var r_jump := Rect2(VIEW_W - 124, VIEW_H - 120, 100, 100)
var r_throw := Rect2(VIEW_W - 244, VIEW_H - 120, 100, 100)
var r_pause := Rect2(VIEW_W - 60, 40, 50, 50)

var SPR := {}
var beaver_tex: Texture2D = null
var portrait_kiryuha: Texture2D = null
var menu_bg_tex: Texture2D = null
var bg_tex: Texture2D = null
# Электродный цех
var crane_t := 0.0
var platforms: Array = []
var electrodes: Array = []
var big_bottles: Array = []
var on_platform := -1
var prev_bottom := 0.0
var crane_hum_t := 0.0
var creak_t := 0.0
var shout_t := 0.0
var shake := 0.0
var hedgehog_shout_t := 0.0
var audio_player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var voices: Array = []
var last_snd := {}
var shout_player: AudioStreamPlayer
var music_player: AudioStreamPlayer


func _ready() -> void:
	font = ThemeDB.fallback_font
	touch_mode = DisplayServer.is_touchscreen_available()
	load_sprites()
	setup_audio()
	setup_music()
	load_level(0)


func setup_music() -> void:
	if ResourceLoader.exists("res://assets/music.mp3"):
		music_player = AudioStreamPlayer.new()
		music_player.stream = load("res://assets/music.mp3")
		music_player.volume_db = -10.0
		if music_player.stream is AudioStreamMP3:
			music_player.stream.loop = true
		elif music_player.stream is AudioStreamOggVorbis:
			music_player.stream.loop = true
		add_child(music_player)
		music_player.play()
	else:
		print("Файл музыки не найден: res://assets/music.mp3")


func load_sprites() -> void:
	if ResourceLoader.exists("res://assets/menu_kirill.png"):
		menu_bg_tex = load("res://assets/menu_kirill.png")
	if ResourceLoader.exists("res://assets/beavers.png"):
		beaver_tex = load("res://assets/beavers.png")
	if ResourceLoader.exists("res://assets/bg_electrode.png"):
		bg_tex = load("res://assets/bg_electrode.png")
	if ResourceLoader.exists("res://assets/portrait_kiryuha.png"):
		portrait_kiryuha = load("res://assets/portrait_kiryuha.png")
	for name in ["idle", "run", "jump", "fall", "pickup", "throw"]: # <--- добавили "throw"
		var arr: Array = []
		var i := 0
		while ResourceLoader.exists("res://assets/player_%s%d.png" % [name, i]):
			arr.append(load("res://assets/player_%s%d.png" % [name, i]))
			i += 1
		SPR[name] = arr
	var shout_stream: AudioStream = load("res://assets/kurva.wav")
	if shout_stream != null:
		shout_player = AudioStreamPlayer.new()
		shout_player.stream = shout_stream
		shout_player.volume_db = 2.0
		add_child(shout_player)


func play_kurwa() -> void:
	if shout_player != null:
		shout_player.play()


# ---------------------------------------------------------------- уровни
func new_level(n: int) -> void:
	cols = n
	grid = []
	for r in ROWS:
		var row: Array = []
		row.resize(n)
		row.fill(0)
		grid.append(row)


func ground(c0: int, c1: int) -> void:
	for c in range(c0, c1 + 1):
		grid[GROUND_ROW][c] = 1
		grid[GROUND_ROW + 1][c] = 1


func bricks(c0: int, c1: int, r: int) -> void:
	for c in range(c0, c1 + 1):
		grid[r][c] = 2


func checker_bricks(c0: int, c1: int, r: int) -> void:
	for c in range(c0, c1 + 1):
		if (c - c0) % 2 == 0:
			grid[r][c] = 2
		else:
			grid[r][c] = 5


func qblock(c: int, r: int) -> void:
	grid[r][c] = 3


func secret_block(c: int, r: int) -> void:
	grid[r][c] = 6


func bottle_line(c0: int, c1: int, r: int) -> void:
	for c in range(c0, c1 + 1):
		bottle_items.append({"p": Vector2(c * TILE + TILE / 2.0, r * TILE + TILE / 2.0), "got": false})


func stairs(c0: int, n: int) -> void:
	for i in n:
		for k in range(i + 1):
			grid[GROUND_ROW - 1 - k][c0 + i] = 1


func add_enemy(c: int, kind: String) -> void:
	var e := Body.new()
	e.kind = kind
	e.w = 34.0
	e.h = 28.0
	e.x = c * TILE + 3.0
	e.y = GROUND_ROW * TILE - e.h
	e.dir = -1.0
	if kind == "spiky":
		e.spiky_rolling = true
		e.spiky_timer = 3.0
	enemies.append(e)


func load_level(n: int) -> void:
	level_idx = n
	boss_cutscene_seen = false
	enemies.clear()
	bottle_items.clear()
	treasures.clear()
	particles.clear()
	popups.clear()
	
	boss = null
	boss_alive = false
	boss_health = BOSS_MAX_HP
	boss_phase = 1
	boss_mode = "walk"
	boss_mode_t = 0.0
	boss_attack_cd = 2.5
	boss_hurt_t = 0.0
	projectiles.clear()
	bottle_shots.clear()
	crane_t = 0.0
	platforms.clear()
	electrodes.clear()
	big_bottles.clear()
	on_platform = -1
	
	if n == 0:
		new_level(100)
		ground(0, 21)
		ground(25, 46)
		ground(50, 71)
		ground(75, 99)
		bricks(10, 15, 8)
		checker_bricks(28, 32, 8)
		qblock(12, 8)
		qblock(14, 8)
		secret_block(19, 7)
		bricks(34, 36, 6)
		bottle_line(34, 36, 5)
		bottle_line(5, 7, 9)
		bottle_line(18, 20, 9)
		bottle_line(38, 42, 9)
		bottle_line(56, 59, 9)
		bottle_line(66, 68, 9)
		bricks(60, 62, 8)
		stairs(88, 5)
		flag_x = 96.0 * TILE
		for c in [16, 30, 40, 54, 60, 66, 80]:
			add_enemy(c, "walker")
		treasures = [
			{"p": Vector2(18 * TILE, 7 * TILE), "got": false},
			{"p": Vector2(42 * TILE, 6 * TILE), "got": false},
			{"p": Vector2(68 * TILE, 7 * TILE), "got": false}
		]
	elif n == 1:
		new_level(130)
		ground(0, 14)
		ground(18, 30)
		ground(34, 44)
		ground(48, 60)
		ground(64, 70)
		ground(74, 92)
		ground(96, 129)
		bricks(6, 9, 8)
		qblock(7, 8)
		qblock(8, 8)
		secret_block(16, 7)
		checker_bricks(22, 25, 8)
		bricks(27, 29, 6)
		bottle_line(27, 29, 5)
		bricks(36, 38, 8)
		checker_bricks(40, 42, 6)
		bottle_line(40, 42, 5)
		qblock(52, 8)
		checker_bricks(53, 55, 8)
		bricks(66, 68, 8)
		bricks(78, 81, 8)
		bricks(83, 86, 6)
		bottle_line(83, 86, 5)
		bottle_line(2, 5, 9)
		bottle_line(15, 17, 8)
		bottle_line(31, 33, 8)
		bottle_line(45, 47, 8)
		bottle_line(61, 63, 8)
		bottle_line(71, 73, 8)
		bottle_line(93, 95, 8)
		stairs(112, 5)
		flag_x = 124.0 * TILE
		for c in [10, 24, 38, 54, 66, 79, 100, 106]:
			add_enemy(c, "walker")
		for c in [20, 50, 85, 102]:
			add_enemy(c, "spiky")
		treasures = [
			{"p": Vector2(16 * TILE, 6 * TILE), "got": false},
			{"p": Vector2(57 * TILE, 5 * TILE), "got": false},
			{"p": Vector2(88 * TILE, 6 * TILE), "got": false}
		]
	elif n == 2:
		# ЦЕХ 3: ЭЛЕКТРОДНЫЙ. Краны возят платформы над ямами, захваты с раскалёнными
		# электродами опускаются и поднимаются над дорожкой.
		new_level(150)
		ground(0, 19)
		ground(24, 43)
		ground(58, 79)
		ground(100, 149)
		bricks(8, 12, 8)
		qblock(10, 8)
		secret_block(27, 7)
		checker_bricks(33, 35, 8)
		bricks(62, 66, 8)
		qblock(64, 8)
		bricks(106, 110, 8)
		# Скрытая площадка в конце: туда поднимает самый последний кран-лифт.
		for c in range(127, 132):
			grid[4][c] = 1
		stairs(134, 5)
		flag_x = 142.0 * TILE
		bottle_line(2, 6, 9)
		bottle_line(14, 17, 9)
		bottle_line(26, 29, 9)
		bottle_line(47, 49, 8)
		bottle_line(60, 63, 9)
		bottle_line(70, 73, 9)
		bottle_line(84, 86, 8)
		bottle_line(92, 94, 7)
		bottle_line(102, 105, 9)
		bottle_line(114, 118, 9)
		for c in [8, 14, 27, 34, 40, 61, 68, 75, 104, 112, 120]:
			add_enemy(c, "walker")
		for c in [30, 70, 114]:
			add_enemy(c, "spiky")
		treasures = [
			{"p": Vector2(10 * TILE, 6 * TILE), "got": false},
			{"p": Vector2(64 * TILE, 6 * TILE), "got": false},
			{"p": Vector2(108 * TILE, 6 * TILE), "got": false}
		]
		# Краны-платформы (x0..x1 — ход, y, период, фаза).
		add_platform(1770.0, 2190.0, 420.0, 7.0, 0.0)
		add_platform(3210.0, 3590.0, 420.0, 7.0, 0.0)
		add_platform(3510.0, 3880.0, 420.0, 7.0, 0.5)
		add_lift(4960.0, 420.0, 222.0, 6.0, 0.0)
		# Захваты с электродами (x, размах качания, период качания, сдвиг цикла).
		add_electrode(1200.0, 0.0, 5.0, 0.0)
		add_electrode(1520.0, 36.0, 6.0, 1.7)
		add_electrode(2600.0, 0.0, 5.0, 0.9)
		add_electrode(2920.0, 40.0, 7.0, 2.6)
		add_electrode(3120.0, 0.0, 5.0, 3.5)
		add_electrode(4220.0, 0.0, 5.0, 0.4)
		add_electrode(4460.0, 45.0, 6.0, 2.0)
		add_electrode(4700.0, 0.0, 5.0, 3.2)
		# Секрет: две двухлитровки (по +25 бутылок, вместе дают +1 жизнь).
		big_bottles = [
			{"p": Vector2(128 * TILE + 20.0, 117.0), "got": false},
			{"p": Vector2(130 * TILE + 20.0, 117.0), "got": false}
		]
	else:
		new_level(170)
		ground(0, 9)
		ground(13, 20)
		ground(24, 31)
		ground(35, 40)
		ground(44, 52)
		ground(56, 60)
		ground(64, 80)
		ground(84, 92)
		ground(96, 106)
		ground(110, 169)
		checker_bricks(21, 23, 8)
		checker_bricks(32, 34, 8)
		bricks(41, 43, 8)
		bricks(53, 55, 8)
		bricks(61, 63, 8)
		bricks(81, 83, 8)
		bricks(93, 95, 8)
		bricks(107, 109, 8)
		bricks(4, 6, 8)
		qblock(5, 8)
		secret_block(19, 6)
		bricks(15, 18, 8)
		bricks(26, 29, 6)
		bottle_line(26, 29, 5)
		bricks(46, 50, 8)
		qblock(48, 8)
		bricks(66, 70, 8)
		bricks(72, 76, 6)
		bottle_line(72, 76, 5)
		bricks(98, 104, 8)
		bottle_line(98, 104, 7)
		bricks(114, 118, 8)
		bricks(120, 124, 6)
		bottle_line(120, 124, 5)
		bricks(128, 135, 8)
		bottle_line(21, 23, 7)
		bottle_line(53, 55, 7)
		bottle_line(81, 83, 7)
		flag_x = 162.0 * TILE
		for c in [6, 16, 27, 38, 47, 58, 70, 76, 88, 100, 120, 130]:
			add_enemy(c, "walker")
		for c in [18, 29, 48, 72, 90, 102, 125, 140]:
			add_enemy(c, "spiky")
		
		boss = Body.new()
		boss.kind = "boss"
		boss.w = 100.0
		boss.h = 80.0
		boss.x = 155.0 * TILE
		boss.y = GROUND_ROW * TILE - boss.h
		boss.dir = -1.0
		boss_alive = true
		boss_health = BOSS_MAX_HP
		boss_safe_x = boss.x
		projectiles.clear()
		boss_shoot_t = 1.5
		treasures = [
			{"p": Vector2(18 * TILE, 6 * TILE), "got": false},
			{"p": Vector2(74 * TILE, 5 * TILE), "got": false},
			{"p": Vector2(132 * TILE, 6 * TILE), "got": false}
		]

	player = Body.new()
	air_jumps_used = 0
	dash_t = 0.0
	dash_cooldown = 0.0
	dash_requested = false
	player.x = 2.0 * TILE + 7.0
	player.y = GROUND_ROW * TILE - player.h
	checkpoint = Vector2(player.x, player.y)
	face = 1.0
	invinc = 0.0
	pickup_t = 0.0
	cam_x = 0.0
	paused = false


func solid(c: int, r: int) -> bool:
	if c < 0 or c >= cols:
		return true
	if r < 0 or r >= ROWS:
		return false
	return grid[r][c] != 0


# ---------------------------------------------------------------- физика
func move_box(b: Body, dt: float) -> void:
	b.hitx = false
	b.bump_c = -1
	b.x += b.vx * dt
	var r0 := floori(b.y / TILE)
	var r1 := floori((b.y + b.h - 0.01) / TILE)
	if b.vx > 0.0:
		var cr := floori((b.x + b.w) / TILE)
		for r in range(r0, r1 + 1):
			if solid(cr, r):
				b.x = cr * TILE - b.w
				b.vx = 0.0
				b.hitx = true
				break
	elif b.vx < 0.0:
		var cl := floori(b.x / TILE)
		for r in range(r0, r1 + 1):
			if solid(cl, r):
				b.x = (cl + 1) * TILE
				b.vx = 0.0
				b.hitx = true
				break
	b.y += b.vy * dt
	b.ground = false
	var c0 := floori(b.x / TILE)
	var c1 := floori((b.x + b.w - 0.01) / TILE)
	if b.vy > 0.0:
		var rb := floori((b.y + b.h) / TILE)
		for c in range(c0, c1 + 1):
			if solid(c, rb):
				b.y = rb * TILE - b.h
				b.vy = 0.0
				b.ground = true
				break
	elif b.vy < 0.0:
		var rt := floori(b.y / TILE)
		for c in range(c0, c1 + 1):
			if solid(c, rt):
				b.y = (rt + 1) * TILE
				b.vy = 0.0
				b.bump_c = c
				b.bump_r = rt
				break


func overlap(a: Body, b: Body) -> bool:
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y


func btn_down(r: Rect2) -> bool:
	for k in touches:
		if r.has_point(touches[k]):
			return true
	return false


func left_held() -> bool:
	return Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) or btn_down(r_left)


func right_held() -> bool:
	return Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D) or btn_down(r_right)


func jump_held() -> bool:
	return Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or btn_down(r_jump)


func update_player(dt: float) -> void:
	var p := player
	prev_bottom = p.y + p.h
	var dir := 0.0
	if left_held():
		dir -= 1.0
	if right_held():
		dir += 1.0
	dash_cooldown = maxf(0.0, dash_cooldown - dt)
	dash_t = maxf(0.0, dash_t - dt)
	if dash_requested and dash_cooldown <= 0.0:
		dash_t = 0.18
		dash_cooldown = 0.75
		p.vx = face * 650.0
		p.vy *= 0.25
		burst(Vector2(p.x + p.w / 2.0, p.y + p.h / 2.0), Color("67e8f9"), 16)
		play("jump")
	dash_requested = false
	if dash_t > 0.0:
		p.vx = face * 650.0
	else:
		var acc := 1800.0 if p.ground else 1100.0
		p.vx = move_toward(p.vx, dir * RUN_SPEED, acc * dt)
	if dir != 0.0:
		face = dir
	jump_buf -= dt
	coyote -= dt
	if p.ground:
		coyote = 0.1
		air_jumps_used = 0
	if jump_req:
		jump_buf = 0.12
		jump_req = false
	if jump_buf > 0.0 and (coyote > 0.0 or air_jumps_used < 2):
		var was_ground_jump := coyote > 0.0
		p.vy = JUMP_V if was_ground_jump else JUMP_V * 0.88
		jump_buf = 0.0
		coyote = 0.0
		p.ground = false
		air_jumps_used = 1 if was_ground_jump else 2
		if not was_ground_jump:
			burst(Vector2(p.x + p.w / 2.0, p.y + p.h / 2.0), Color("67e8f9"), 12)
		play("jump")
	if not jump_held() and p.vy < -300.0:
		p.vy = -300.0
	p.vy = minf(p.vy + GRAVITY * dt, 900.0)
	move_box(p, dt)
	if p.bump_c >= 0:
		hit_block(p.bump_c, p.bump_r)
	# Краны-платформы: односторонние, ловят игрока сверху.
	on_platform = -1
	if p.vy >= 0.0:
		for i in platforms.size():
			var pl = platforms[i]
			var px: float = pl["x"]
			var top: float = pl["y"]
			if p.x + p.w > px + 4.0 and p.x < px + float(pl["w"]) - 4.0:
				if prev_bottom <= top + 8.0 and p.y + p.h >= top - 1.0:
					p.y = top - p.h
					p.vy = 0.0
					p.ground = true
					on_platform = i
					break
	if p.ground and absf(p.vx) > 20.0:
		p.anim += absf(p.vx) * dt * 0.06
	if p.ground:
		var below := floori((p.y + p.h + 2.0) / TILE)
		if solid(floori((p.x - TILE) / TILE), below) and solid(floori((p.x + p.w + TILE) / TILE), below):
			checkpoint = Vector2(p.x, p.y)
	if invinc > 0.0:
		invinc -= dt
	if pickup_t > 0.0:
		pickup_t -= dt
	if throw_t > 0.0:
		throw_t -= dt # <--- ТАЙМЕР УМЕНЬШАЕТСЯ

func hit_block(c: int, r: int) -> void:
	if c < 0 or c >= cols or r < 0 or r >= ROWS:
		return
	
	var block_type: int = grid[r][c]
	
	if block_type == 3: # Блок с вопросом
		grid[r][c] = 4
		# Случайно: 50% — ёж, 50% — бобёр (усиления из ? больше не выпадают)
		if randf() < 0.5:
			spawn_hedgehog(Vector2(c * TILE + TILE / 2.0, r * TILE - 8.0))
			popups.append({"p": Vector2(c * TILE + TILE / 2.0, r * TILE - 40), "t": 1.2, "s": "ЁЖИК!"})
		else:
			spawn_beaver(Vector2(c * TILE + TILE / 2.0, r * TILE - 8.0))
			popups.append({"p": Vector2(c * TILE + TILE / 2.0, r * TILE - 40), "t": 1.2, "s": "БОБЁР!"})
		burst(Vector2(c * TILE + TILE / 2.0, r * TILE + TILE / 2.0), Color("facc15"), 10)
		play("bump")
		
	elif block_type == 2 or block_type == 5 or block_type == 6:
		# Ломаем ТОЛЬКО если игрок подобрал усиление с карты (power_level >= 1)
		if power_level >= 1:
			grid[r][c] = 0
			burst(Vector2(c * TILE + TILE / 2.0, r * TILE + TILE / 2.0), Color("c2703d"), 14)
			play("stomp")
			# Если это был секретный блок (6), высыпаем бутылки
			if block_type == 6:
				var bonus_pos := Vector2(c * TILE + TILE / 2.0, r * TILE - 8.0)
				for i in 5:
					bottle_items.append({
						"p": bonus_pos + Vector2((i - 2) * 24.0, -18.0 - absf(i - 2) * 8.0),
						"got": false
					})
				popups.append({"p": bonus_pos + Vector2(0, -34), "t": 1.4, "s": "СЕКРЕТ! +5"})
				play("win")
		else:
			# Без усиления кирпичи не ломаются
			play("bump")
	else:
		play("bump")
func spawn_hedgehog(p: Vector2) -> void:
	var e := Body.new()
	e.kind = "spiky"
	e.w = 34.0
	e.h = 28.0
	e.x = p.x - e.w / 2.0
	e.y = p.y - e.h
	e.dir = -1.0
	e.spiky_rolling = true
	e.spiky_timer = 2.0
	enemies.append(e)
func spawn_beaver(p: Vector2) -> void:
	var e := Body.new()
	e.kind = "walker"
	e.w = 34.0
	e.h = 28.0
	e.x = p.x - e.w / 2.0
	e.y = p.y - e.h
	e.dir = -1.0
	enemies.append(e)

func add_bottle(p: Vector2) -> void:
	bottles += 1
	pickup_t = 0.45
	if bottles % 50 == 0:
		lives += 1
		popups.append({"p": p + Vector2(0, -20), "t": 1.0, "s": "+1 жизнь"})
	popups.append({"p": p, "t": 0.8, "s": "+1"})
	play("bottle")

func throw_bottle() -> void:
	if state != "play" or power_level < 2 or bottles <= 0:
		return
	bottles -= 1
	throw_t = 0.3 # <--- ЗАПУСКАЕМ АНИМАЦИЮ БРОСКА
	var start := Vector2(player.x + player.w / 2.0 + face * 18.0, player.y + player.h * 0.45)
	bottle_shots.append({"p": start, "v": Vector2(face * 520.0, -150.0), "life": 2.2})
	play("bottle")

func update_bottle_shots(dt: float) -> void:
	for shot in bottle_shots:
		shot["life"] -= dt
		shot["v"].y += 520.0 * dt
		shot["p"] += shot["v"] * dt
		var hit_rect := Rect2(shot["p"] - Vector2(9, 15), Vector2(18, 30))
		for enemy in enemies:
			if enemy.alive and hit_rect.intersects(Rect2(enemy.x, enemy.y, enemy.w, enemy.h)):
				enemy.alive = false
				enemy.dead_t = 0.35
				burst(shot["p"], Color("d6a53a"), 10)
				shot["life"] = 0.0
				break
		if shot["life"] > 0.0 and boss_alive and boss != null and hit_rect.intersects(Rect2(boss.x, boss.y, boss.w, boss.h)):
			boss_take_hit(shot["p"])
			shot["life"] = 0.0
	bottle_shots = bottle_shots.filter(func(shot): return shot["life"] > 0.0 and shot["p"].x > -100.0 and shot["p"].x < cols * TILE + 100.0 and shot["p"].y < ROWS * TILE + 100.0)

func hurt(fall := false, is_hedgehog := false) -> void:
	if invinc > 0.0 and not fall:
		return
	lives -= 1
	bottles = 0
	power_level = 0
	bottle_shots.clear()
	
	if not fall:
		# Выбираем, какое облачко показать
		if is_hedgehog:
			hedgehog_shout_t = 1.4
			# Если хочешь, чтобы еж тоже кричал голосом (kurva.wav), оставь play_kurwa()
			# play_kurwa() 
		else:
			shout_t = 1.4
			play_kurwa()
			
		shake = 0.55
		play("hurt")
	else:
		play("hurt")
		
	if lives <= 0:
		lives = 0
		state = "gameover"
		return
	var keep := checkpoint
	player = Body.new()
	air_jumps_used = 0
	player.x = keep.x
	player.y = keep.y
	invinc = 2.0

func update_enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			e.dead_t -= dt
			continue
		if absf(e.x - player.x) > 900.0:
			continue
		e.anim += dt * 8.0
		var enemy_speed := 55.0
		if e.kind == "spiky":
			e.spiky_timer -= dt
			if e.spiky_timer <= 0.0:
				e.spiky_rolling = not e.spiky_rolling
				e.spiky_timer = 3.0 if e.spiky_rolling else 2.0
			enemy_speed = 125.0 if e.spiky_rolling else 0.0
		else:
			enemy_speed = 55.0
		e.vx = e.dir * enemy_speed
		e.vy = minf(e.vy + GRAVITY * dt, 900.0)
		move_box(e, dt)
		if e.hitx and e.vx == 0.0 and enemy_speed > 0.0:
			e.dir = -e.dir
		elif e.ground and enemy_speed > 0.0:
			var ac := floori((e.x + e.w / 2.0 + e.dir * (e.w / 2.0 + 4.0)) / TILE)
			var ar := floori((e.y + e.h + 4.0) / TILE)
			if not solid(ac, ar):
				e.dir = -e.dir
		if e.y > ROWS * TILE + 100.0:
			e.alive = false
			e.dead_t = 0.0
			continue
		if overlap(player, e):
			var stomp: bool = player.vy > 50.0 and (player.y + player.h) - e.y < 24.0
			var stomp_works: bool = (e.kind == "walker" or (e.kind == "spiky" and not e.spiky_rolling))
			if stomp and stomp_works:
				e.alive = false
				e.dead_t = 0.4
				player.vy = -520.0 if jump_held() else -380.0
				play("stomp")
				burst(Vector2(e.x + e.w / 2.0, e.y + e.h / 2.0), Color("a78bfa"), 10)
			elif invinc <= 0.0:
				# Передаём true, если это еж (spiky), и false, если бобер
				hurt(false, e.kind == "spiky")
	enemies = enemies.filter(func(x): return x.alive or x.dead_t > 0.0)


func boss_phase_of(hp: int) -> int:
	if hp > 6:
		return 1
	if hp > 3:
		return 2
	return 3


func boss_take_hit(pos: Vector2) -> bool:
	# Урон боссу; после удара короткая неуязвимость, чтобы нельзя было слить его очередью.
	if not boss_alive or boss_hurt_t > 0.0:
		return false
	boss_health -= 1
	boss_hurt_t = 0.9
	shake = 0.5
	burst(pos, Color("fbbf24"), 16)
	if boss_health <= 0:
		boss_alive = false
		score += 2000
		projectiles.clear()
		popups.append({"p": Vector2(boss.x, boss.y - 20), "t": 2.0, "s": "БОСС ПОВЕРЖЕН!"})
		play("win")
		shake = 1.0
		return true
	var ph := boss_phase_of(boss_health)
	if ph != boss_phase:
		boss_phase = ph
		boss_mode = "walk"
		boss_attack_cd = 1.4
		boss_shoot_t = 1.2
		popups.append({"p": Vector2(boss.x, boss.y - 40), "t": 2.0, "s": "БОСС В ЯРОСТИ!" if ph == 3 else "БОСС ЗЛИТСЯ!"})
	return true


func boss_pit_ahead() -> bool:
	var fx := boss.x + (boss.w if boss.dir > 0.0 else 0.0) + boss.dir * 30.0
	return not solid(floori(fx / TILE), GROUND_ROW)


func boss_fire(distance: float) -> void:
	# Кружки летят в сторону игрока; во 2–3 фазе — веер из трёх с разной дальностью.
	var base := clampf(distance * 1.5, 250.0, 520.0)
	var shots: Array = [[1.0, -300.0]]
	if boss_phase >= 2:
		shots = [[0.8, -330.0], [1.0, -300.0], [1.25, -270.0]]
	for sh in shots:
		projectiles.append({
			"p": Vector2(boss.x + boss.w / 2.0, boss.y + 20.0),
			"v": Vector2(boss.dir * base * float(sh[0]), float(sh[1]))
		})


func update_boss(dt: float) -> void:
	if not boss_alive or boss == null:
		return
	if boss_hurt_t > 0.0:
		boss_hurt_t -= dt
	var dist_x := player.x + player.w * 0.5 - (boss.x + boss.w * 0.5)
	var distance := absf(dist_x)
	var ph := boss_phase
	var walk_speed: float = [0.0, 55.0, 80.0, 105.0][ph]
	var shoot_gap: float = [0.0, 1.9, 1.5, 1.0][ph]
	var charge_speed := 400.0 + ph * 40.0
	if boss.ground and not boss_pit_ahead():
		boss_safe_x = boss.x
	match boss_mode:
		"windup":
			boss.vx = 0.0
			boss.dir = -1.0 if dist_x < 0.0 else 1.0
			boss_mode_t -= dt
			if boss_mode_t <= 0.0:
				play("bump")
				if boss_next == "jump":
					boss_mode = "jump"
					boss_mode_t = 1.6
					boss.vy = -780.0
					boss.vx = boss.dir * clampf(distance / 0.8, 120.0, 330.0)
				else:
					boss_mode = "charge"
					boss_mode_t = 0.85
		"charge":
			boss.vx = boss.dir * charge_speed
			boss_mode_t -= dt
			if boss.hitx or boss_mode_t <= 0.0 or boss_pit_ahead():
				if boss.hitx:
					shake = 0.4
				boss.vx = 0.0
				boss_mode = "recover"
				boss_mode_t = 0.7 if ph < 3 else 0.45
		"jump":
			boss_mode_t -= dt
			if boss.ground and boss_mode_t < 1.5:
				# Приземление: ударная волна бьёт того, кто стоит на земле.
				shake = 0.7
				play("stomp")
				burst(Vector2(boss.x + boss.w / 2.0, boss.y + boss.h), Color("d6a53a"), 18)
				boss.vx = 0.0
				if player.ground and invinc <= 0.0 and distance < 240.0:
					hurt()
				boss_mode = "recover"
				boss_mode_t = 0.6
		"recover":
			boss.vx = 0.0
			boss_mode_t -= dt
			if boss_mode_t <= 0.0:
				boss_mode = "walk"
				boss_attack_cd = [0.0, 0.0, 2.6, 1.8][ph]
		_:
			boss.dir = -1.0 if dist_x < 0.0 else 1.0
			if distance > 330.0:
				# До приближения Кирюхи босс спокойно ждёт у своего места.
				boss.vx = 0.0
				boss_shoot_t = maxf(boss_shoot_t, 0.8)
			else:
				boss.vx = boss.dir * walk_speed if distance > 145.0 else 0.0
				if boss_pit_ahead():
					boss.vx = 0.0
				boss_shoot_t -= dt
				if boss_shoot_t <= 0.0:
					boss_shoot_t = shoot_gap
					boss_fire(distance)
				if ph >= 2:
					boss_attack_cd -= dt
					if boss_attack_cd <= 0.0 and not boss_pit_ahead():
						boss_next = "jump" if (ph == 3 and randi() % 2 == 0) else "charge"
						boss_mode = "windup"
						boss_mode_t = 0.65 if ph == 2 else 0.5
			if boss.hitx:
				boss.vx = 0.0
	boss.vy = minf(boss.vy + GRAVITY * dt, 900.0)
	move_box(boss, dt)
	if boss.y > ROWS * TILE + 60.0:
		# Страховка: если босс всё же свалился в яму — вернуть на последнее твёрдое место.
		boss.x = boss_safe_x
		boss.y = GROUND_ROW * TILE - boss.h
		boss.vy = 0.0
		boss_mode = "walk"
	for pr in projectiles:
		pr["v"].y += GRAVITY * 0.5 * dt
		pr["p"] += pr["v"] * dt
		var pr_rect := Rect2(pr["p"] - Vector2(10, 10), Vector2(20, 20))
		var pl_rect := Rect2(player.x, player.y, player.w, player.h)
		if pr_rect.intersects(pl_rect):
			hurt()
			pr["p"] = Vector2(-9999, -9999)
	projectiles = projectiles.filter(func(p): return p["p"].y < ROWS * TILE + 100 and p["p"].x > -100 and p["p"].x < cols * TILE + 100)
	if overlap(player, boss):
		var is_falling := player.vy > 0.0
		var player_bottom := player.y + player.h
		var boss_mid := boss.y + (boss.h / 2.0)
		var stomp := is_falling and (player_bottom < boss_mid)
		if stomp:
			player.vy = -600.0
			play("stomp")
			boss_take_hit(Vector2(boss.x + boss.w / 2.0, boss.y + boss.h / 2.0))
		elif invinc <= 0.0:
			hurt()
			shake = 0.8
			player.vx = -signf(dist_x) * 300.0
			player.vy = -200.0


func check_pickups() -> void:
	var c := Vector2(player.x + player.w / 2.0, player.y + player.h / 2.0)
	for bb in big_bottles:
		if not bb["got"] and c.distance_to(bb["p"]) < 44.0:
			bb["got"] = true
			var before := bottles
			bottles += 25
			pickup_t = 0.6
			burst(bb["p"], Color("fbbf24"), 24)
			popups.append({"p": bb["p"] + Vector2(0, -50), "t": 1.6, "s": "2 ЛИТРА! +25"})
			if bottles / 50 > before / 50:
				lives += 1
				popups.append({"p": bb["p"] + Vector2(0, -80), "t": 1.6, "s": "+1 жизнь"})
			play("win")
	for it in bottle_items:
		if not it["got"] and c.distance_to(it["p"]) < 24.0:
			it["got"] = true
			add_bottle(it["p"])
	for gem in treasures:
		if not gem["got"] and c.distance_to(gem["p"]) < 30.0:
			gem["got"] = true
			power_level = mini(power_level + 1, 2)
			burst(gem["p"], Color("facc15"), 20)
			if power_level == 1:
				popups.append({"p": gem["p"] + Vector2(0, -24), "t": 1.2, "s": "УСИЛЕНИЕ 1!"})
			else:
				popups.append({"p": gem["p"] + Vector2(0, -24), "t": 1.2, "s": "УСИЛЕНИЕ 2! БРОСАЙ БУТЫЛКИ!"})
			play("win")


func burst(p: Vector2, col: Color, n: int) -> void:
	for i in n:
		var a := randf() * TAU
		var sp := 60.0 + randf() * 160.0
		particles.append({"pos": p, "vel": Vector2(cos(a), sin(a) - 0.5) * sp, "life": 0.4 + randf() * 0.3, "color": col})


func start_game(lvl := 0) -> void:
	bottles = 0
	power_level = 0
	score = 0
	lives = 5
	load_level(lvl)
	jump_req = false
	air_jumps_used = 0
	state = "play"
	paused = false


func menu_btn_visible() -> bool:
	return (state == "play" and paused) or state == "gameover" or state == "end"


func menu_btn_rect() -> Rect2:
	if state == "gameover":
		return Rect2(330, 380, 300, 48)
	if state == "end":
		return Rect2(330, 405, 300, 48)
	return Rect2(330, 320, 300, 48)


func go_to_menu() -> void:
	state = "title"
	paused = false
	menu_screen = "main"
	menu_sel = 0
	jump_req = false
	dash_requested = false
	touches.clear()
	load_level(0)
	cam_x = 0.0


# ---------------------------------------------------------------- главное меню
func menu_items() -> Array:
	if menu_screen == "levels":
		return ["Цех 1", "Цех 2", "Цех 3 · Электродный", "Цех 4 · Босс", "Назад"]
	var a := ["Начать игру", "Выбрать уровень"]
	if not OS.has_feature("web"):
		a.append("Выход")
	return a


func menu_rects() -> Array:
	var out: Array = []
	if menu_screen == "main":
		# Прозрачные зоны клика точно поверх трёх кнопок на заставке.
		for y in [191.0, 231.0, 267.0]:
			out.append(Rect2(492.0, y, 232.0, 38.0))
		return out
	var items := menu_items()
	var h := 38.0
	for i in items.size():
		out.append(Rect2(492.0, 190.0 + i * 43.0, 232.0, h))
	return out


func menu_activate(i: int) -> void:
	play("win")
	if menu_screen == "levels":
		if i < LEVELS:
			start_game(i)
		else:
			menu_screen = "main"
			menu_sel = 1
		return
	match i:
		0:
			start_game(0)
		1:
			menu_screen = "levels"
			menu_sel = 0
		2:
			get_tree().quit()


func menu_hit(pos: Vector2) -> int:
	var rects := menu_rects()
	for i in rects.size():
		if (rects[i] as Rect2).has_point(pos):
			return i
	return -1


func menu_input(event: InputEvent) -> void:
	var n := menu_items().size()
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k == KEY_UP or k == KEY_W:
			menu_sel = (menu_sel + n - 1) % n
			play("bump")
		elif k == KEY_DOWN or k == KEY_S:
			menu_sel = (menu_sel + 1) % n
			play("bump")
		elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE or k == KEY_Z:
			menu_activate(menu_sel)
		elif k == KEY_ESCAPE and menu_screen == "levels":
			menu_screen = "main"
			menu_sel = 1
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var h := menu_hit(event.position)
		if h >= 0 and h != menu_sel:
			menu_sel = h
			play("bump")
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return  # дубль от касания — его уже обработал InputEventScreenTouch
		var h := menu_hit(event.position)
		if h >= 0:
			menu_sel = h
			menu_activate(h)
	elif event is InputEventScreenTouch and event.pressed:
		touch_mode = true
		var h := menu_hit(event.position)
		if h >= 0:
			menu_sel = h
			menu_activate(h)


func next_level() -> void:
	if level_idx + 1 >= LEVELS:
		state = "end"
	else:
		load_level(level_idx + 1)
		state = "play"


func advance_state() -> void:
	if state == "title" or state == "gameover" or state == "end":
		start_game()


func start_boss_cutscene() -> void:
	boss_cutscene_seen = true
	state = "cutscene"
	cutscene_stage = 0
	cutscene_timer = 1.4
	player.vx = 0.0
	player.vy = 0.0
	jump_req = false
	dash_requested = false
	touches.clear()

func update_cutscene(dt: float) -> void:
	cutscene_timer -= dt
	if cutscene_timer <= 0.0:
		cutscene_stage += 1
		match cutscene_stage:
			1:
				cutscene_timer = 2.8
			2:
				cutscene_timer = 2.8
			3:
				cutscene_timer = 1.8
			_:
				state = "play"
				cutscene_stage = 0
				boss_shoot_t = 1.0

func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	tm += dt
	fill_audio()
	if shout_t > 0.0:
		shout_t -= dt
	if hedgehog_shout_t > 0.0:
		hedgehog_shout_t -= dt
	if shake > 0.0:
		shake -= dt
	for p in particles:
		p["pos"] += p["vel"] * dt
		p["vel"] += Vector2(0, 600.0) * dt
		p["life"] -= dt
	particles = particles.filter(func(p): return p["life"] > 0.0)
	for pu in popups:
		pu["t"] -= dt
		pu["p"] += Vector2(0, -40.0) * dt
	popups = popups.filter(func(pu): return pu["t"] > 0.0)
	if state == "play" and not paused:
		if level_idx == 2:
			update_cranes(dt)
		update_player(dt)
		if level_idx == 3 and boss_alive and boss != null and not boss_cutscene_seen and player.x + player.w >= boss.x - 190.0:
			start_boss_cutscene()
		if state == "play":
			update_enemies(dt)
			update_boss(dt)
			update_bottle_shots(dt)
			check_pickups()
			if level_idx == 2 and state == "play":
				check_electrodes()
			if player.y > ROWS * TILE + 80.0:
				hurt(true)
			if state == "play" and player.x + player.w > flag_x:
				if not boss_alive:
					state = "win"
					state_t = 2.5
					score += 500
					play("win")
			cam_x = floorf(clampf(player.x + player.w / 2.0 - 380.0, 0.0, float(cols * TILE - VIEW_W)))
	elif state == "cutscene":
		update_cutscene(dt)
	elif state == "win":
		state_t -= dt
		if state_t <= 0.0:
			next_level()
	else:
		jump_req = false
	queue_redraw()


# ---------------------------------------------------------------- звук
func setup_audio() -> void:
	audio_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX
	gen.buffer_length = 0.25
	audio_player.stream = gen
	add_child(audio_player)
	audio_player.play()
	playback = audio_player.get_stream_playback()


func play(kind: String) -> void:
	if not SND.has(kind):
		return
	var now := Time.get_ticks_msec()
	if now - int(last_snd.get(kind, 0)) < 45:
		return
	last_snd[kind] = now
	var p: Array = SND[kind]
	voices.append({"w": p[0], "f0": float(p[1]), "f1": float(p[2]), "vol": float(p[3]), "dur": float(p[4]), "t": 0.0, "ph": 0.0})


func fill_audio() -> void:
	if playback == null:
		return
	var n := playback.get_frames_available()
	for i in n:
		var s := 0.0
		for v in voices:
			var u: float = v["t"] / v["dur"]
			var fr: float = v["f0"] * pow(v["f1"] / v["f0"], u)
			v["ph"] = fmod(v["ph"] + fr / MIX, 1.0)
			var ph: float = v["ph"]
			var w := 0.0
			match v["w"]:
				"sine":
					w = sin(ph * TAU)
				"square":
					w = 1.0 if ph < 0.5 else -1.0
				"saw":
					w = ph * 2.0 - 1.0
				_:
					w = absf(ph * 4.0 - 2.0) - 1.0
			s += w * float(v["vol"]) * (1.0 - u)
			v["t"] += 1.0 / MIX
		playback.push_frame(Vector2(s, s))
	voices = voices.filter(func(v): return v["t"] < v["dur"])


# ---------------------------------------------------------------- ввод
func _input(event: InputEvent) -> void:
	if state == "cutscene":
		return
	if state == "title":
		menu_input(event)
		return
	if event is InputEventScreenTouch:
		touch_mode = true
		if event.pressed:
			touches[event.index] = event.position
			if menu_btn_visible() and menu_btn_rect().has_point(event.position):
				touches.clear()
				go_to_menu()
				return
			if paused:
				paused = false
				return
			if r_pause.has_point(event.position) and state == "play":
				paused = true
				jump_req = false
				return
			if r_throw.has_point(event.position) and state == "play":
				throw_bottle()
				return
			if r_jump.has_point(event.position):
				jump_req = true
			if state != "play":
				advance_state()
		else:
			touches.erase(event.index)
	elif event is InputEventScreenDrag:
		touches[event.index] = event.position
	elif event is InputEventMouseButton and event.pressed and not touch_mode:
		if menu_btn_visible() and menu_btn_rect().has_point(event.position):
			go_to_menu()
			return
		if state != "play":
			advance_state()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if (k == KEY_SHIFT or k == KEY_CTRL) and state == "play" and not paused:
			dash_requested = true
		if k == KEY_M and ((state == "play" and paused) or state == "gameover" or state == "end"):
			go_to_menu()
			return
		if k == KEY_ESCAPE and (state == "gameover" or state == "end"):
			go_to_menu()
			return
		if k == KEY_ESCAPE and state == "play":
			paused = not paused
			if paused:
				jump_req = false
		elif k == KEY_X and state == "play":
			throw_bottle()
		elif k == KEY_SPACE or k == KEY_UP or k == KEY_W or k == KEY_Z or k == KEY_ENTER:
			jump_req = true
			if state != "play":
				advance_state()


# ---------------------------------------------------------------- рисование: помощники
func xf(pos: Vector2, sx: float, sy: float) -> void:
	draw_set_transform(pos, 0.0, Vector2(sx, sy))

func xf_reset() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func poly(pts: PackedVector2Array, fill: Color, line := INK, w := 1.5) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, line, w, true)

func ell(cx: float, cy: float, rx: float, ry: float, col: Color, outline := false) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cx + rx * cos(a), cy + ry * sin(a)))
	draw_colored_polygon(pts, col)
	if outline:
		pts.append(pts[0])
		draw_polyline(pts, INK, 1.5, true)

func circ(c: Vector2, r: float, col: Color, outline := false) -> void:
	draw_circle(c, r, col)
	if outline:
		draw_arc(c, r, 0.0, TAU, 20, INK, 1.5, true)

func text(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, pos, s, align, width, size, col)


# ---------------------------------------------------------------- рисование: мир
func _draw() -> void:
	if state == "title":
		draw_menu()
		return
	var real_cam := cam_x
	if shake > 0.0:
		cam_x += randf_range(-1.0, 1.0) * shake * 16.0
	draw_background()
	draw_pits()
	draw_world_details()
	draw_tiles()
	draw_cranes()
	draw_bottles()
	draw_big_bottles()
	draw_treasures()
	draw_flag()
	for e in enemies:
		draw_enemy(e)
	draw_boss()
	draw_projectiles()
	draw_bottle_shots()
	if state != "gameover" and state != "title":
		draw_hero()
	draw_shout()
	for p in particles:
		var c: Color = p["color"]
		c.a = clampf(p["life"] * 2.0, 0.0, 1.0)
		draw_circle(p["pos"] - Vector2(cam_x, 0), 3.5, c)
	for pu in popups:
		text(pu["s"], pu["p"] - Vector2(cam_x + 30, 0), 20, Color(1, 0.95, 0.4, clampf(pu["t"] * 2.0, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	cam_x = real_cam
	draw_hud()
	if touch_mode and state != "cutscene":
		draw_touch_buttons()
	draw_overlay()


func draw_background() -> void:
	if level_idx == 2:
		draw_electrode_background()
		return
	# Небо и дальний промышленный горизонт.
	var sky_top := Color("8db9c9") if level_idx == 0 else Color("718b98")
	var sky_bottom := Color("d8c7a2") if level_idx == 0 else Color("a9a69a")
	for i in 12:
		draw_rect(Rect2(0, i * VIEW_H / 12.0, VIEW_W, VIEW_H / 12.0 + 1.0), sky_top.lerp(sky_bottom, float(i) / 11.0))
	# Солнце/свет за заводской дымкой.
	draw_circle(Vector2(790, 105), 42.0, Color(1.0, 0.83, 0.58, 0.34))
	# Дальние трубы и корпуса заводов движутся медленнее игрового мира.
	for i in 7:
		var bx := fposmod(i * 205.0 - cam_x * 0.18, VIEW_W + 260.0) - 130.0
		var bh := 105.0 + float((i * 37) % 90)
		draw_rect(Rect2(bx, 280.0 - bh, 190.0, bh + 100.0), Color("66757a"))
		draw_rect(Rect2(bx + 8.0, 290.0 - bh, 174.0, 8.0), Color("46565c"))
		for w in 4:
			draw_rect(Rect2(bx + 18.0 + w * 40.0, 310.0 - bh, 22.0, 18.0), Color("d5a45e", 0.65))
		# Крыша, вентиляционные короба и дымовая труба.
		draw_rect(Rect2(bx + 128.0, 260.0 - bh, 24.0, 65.0), Color("59666b"))
		draw_rect(Rect2(bx + 124.0, 255.0 - bh, 32.0, 7.0), Color("3e4b50"))
	# Плавучие облака дыма.
	for i in 8:
		var sx := fposmod(i * 147.0 - cam_x * 0.12 + tm * 7.0, VIEW_W + 180.0) - 90.0
		var sy := 105.0 + float((i * 29) % 95) + sin(tm * 0.55 + i) * 5.0
		var smoke := Color("e4e3dc", 0.32)
		draw_circle(Vector2(sx, sy), 16.0, smoke)
		draw_circle(Vector2(sx + 15.0, sy - 7.0), 20.0, smoke)
		draw_circle(Vector2(sx + 32.0, sy + 1.0), 14.0, smoke)
	if level_idx == 0:
		# Первый уровень: подход к проходной и главному зданию EL 6.
		var fx := fposmod(280.0 - cam_x * 0.42, VIEW_W + 1050.0) - 520.0
		var fy := 250.0
		# Основной корпус.
		draw_rect(Rect2(fx, fy, 650.0, 260.0), Color("9b7770"))
		draw_rect(Rect2(fx, fy, 650.0, 260.0), Color("594b4a"), false, 4.0)
		draw_rect(Rect2(fx - 12.0, fy - 22.0, 674.0, 26.0), Color("39464a"))
		draw_rect(Rect2(fx + 38.0, fy + 35.0, 574.0, 74.0), Color("313d43"))
		draw_rect(Rect2(fx + 52.0, fy + 46.0, 550.0, 52.0), Color("e7d6b5"))
		text("ЭЛЕКТРОДНЫЙ ЗАВОД", Vector2(fx + 72.0, fy + 81.0), 26, Color("263238"))
		draw_rect(Rect2(fx + 240.0, fy + 132.0, 180.0, 128.0), Color("27343a"))
		draw_rect(Rect2(fx + 248.0, fy + 140.0, 164.0, 120.0), Color("d1b58b"))
		draw_rect(Rect2(fx + 310.0, fy + 140.0, 42.0, 120.0), Color("7a5746"))
		draw_rect(Rect2(fx + 270.0, fy + 154.0, 22.0, 34.0), Color("f6c66a"))
		draw_rect(Rect2(fx + 368.0, fy + 154.0, 22.0, 34.0), Color("f6c66a"))
		# Вывеска EL 6 и проходная.
		draw_rect(Rect2(fx + 452.0, fy - 72.0, 150.0, 58.0), Color("1f2933"))
		draw_rect(Rect2(fx + 462.0, fy - 62.0, 130.0, 38.0), Color("f97316"))
		text("EL 6", Vector2(fx + 492.0, fy - 34.0), 30, Color.WHITE)
		text("НОВОЧЕРКАССК", Vector2(fx + 424.0, fy + 132.0), 17, Color("fff1d6"))
		# Забор, шлагбаум, фонари и парковка.
		for i in 12:
			var gx := fx - 80.0 + i * 62.0
			draw_line(Vector2(gx, 445), Vector2(gx, 510), Color("424b50"), 4.0)
			draw_line(Vector2(gx, 462), Vector2(gx + 62.0, 462), Color("424b50"), 3.0)
			draw_line(Vector2(gx, 490), Vector2(gx + 62.0, 490), Color("424b50"), 3.0)
		draw_rect(Rect2(fx + 75.0, 430.0, 10.0, 75.0), Color("e8e2d4"))
		draw_rect(Rect2(fx + 82.0, 430.0, 115.0, 8.0), Color("d94b3d"))
	else:
		# Второй и третий уровни: пространство между производственными цехами.
		for i in 4:
			var bx := fposmod(i * 310.0 - cam_x * 0.38, VIEW_W + 360.0) - 180.0
			var by := 260.0 + float((i % 2) * 22)
			var wall := Color("59666a") if level_idx == 1 else Color("555c60")
			draw_rect(Rect2(bx, by, 260.0, 260.0), wall)
			draw_rect(Rect2(bx - 8.0, by - 18.0, 276.0, 22.0), Color("343f43"))
			# Высокие окна цеха с тёплым светом.
			for w in 5:
				draw_rect(Rect2(bx + 16.0 + w * 48.0, by + 35.0, 34.0, 46.0), Color("d7a85f", 0.8))
				draw_rect(Rect2(bx + 16.0 + w * 48.0, by + 35.0, 34.0, 46.0), Color("303a3e"), false, 3.0)
			# Большие ворота и маркировка цеха.
			draw_rect(Rect2(bx + 72.0, by + 112.0, 118.0, 148.0), Color("303b40"))
			draw_rect(Rect2(bx + 80.0, by + 120.0, 102.0, 140.0), Color("879092"))
			for stripe in 6:
				draw_line(Vector2(bx + 82.0, by + 126.0 + stripe * 22.0), Vector2(bx + 180.0, by + 126.0 + stripe * 22.0), Color("667276"), 2.0)
		# Трубы, кабельные эстакады, ёмкости и технологические линии на переднем плане.
		for i in 5:
			var px := fposmod(i * 235.0 - cam_x * 0.55, VIEW_W + 260.0) - 130.0
			draw_rect(Rect2(px, 350.0, 46.0, 105.0), Color("64777b"))
			draw_rect(Rect2(px - 5.0, 345.0, 56.0, 10.0), Color("3e4c50"))
			draw_rect(Rect2(px + 7.0, 380.0, 32.0, 12.0), Color("d18b45"))
			draw_line(Vector2(px + 23.0, 350.0), Vector2(px + 23.0, 305.0), Color("9da9a7"), 7.0)
			draw_line(Vector2(px + 23.0, 305.0), Vector2(px + 110.0, 305.0), Color("9da9a7"), 7.0)
		# Предупреждающая жёлто-чёрная разметка.
		for i in 16:
			var sx := i * 66.0 - fposmod(cam_x * 0.7, 66.0)
			draw_rect(Rect2(sx, 500.0, 34.0, 20.0), Color("d4a43c"))
			draw_rect(Rect2(sx + 17.0, 500.0, 17.0, 20.0), Color("30383b"))
	# Передний план: асфальт/бетон и разметка.
	draw_rect(Rect2(0, 500, VIEW_W, 20), Color("555b5d"))
	draw_line(Vector2(0, 500), Vector2(VIEW_W, 500), Color("30383b"), 3.0)


func draw_world_details() -> void:
	if level_idx == 2:
		draw_crane_rails()
	# Маленькие комедийные детали заводского мира и атмосферная глубина.
	for i in 9:
		var sx := fposmod(i * 137.0 - cam_x * 0.30, VIEW_W + 80.0) - 40.0
		var sy := 185.0 + float((i * 43) % 115)
		# Парящие искры/пылинки в контровом свете.
		var pulse := 0.45 + 0.35 * sin(tm * 2.2 + i * 1.7)
		draw_circle(Vector2(sx, sy), 2.0 + pulse, Color(1.0, 0.78, 0.42, 0.45))
	# Кабельная эстакада с повторяющимися опорами.
	for i in (0 if level_idx == 2 else 8):
		var px := fposmod(i * 158.0 - cam_x * 0.48, VIEW_W + 160.0) - 80.0
		draw_line(Vector2(px, 390), Vector2(px, 468), Color("34474b"), 5.0)
		draw_line(Vector2(px + 7, 390), Vector2(px + 7, 468), Color("9ba7a0", 0.55), 2.0)
	# Кромка пола рисуется только над реальными клетками земли — над ямами
	# больше нет ложной сплошной полосы, которая маскировала провал.
	var edge_start := maxi(0, floori(cam_x / TILE))
	var edge_end := mini(cols - 1, edge_start + VIEW_W / TILE + 1)
	for c in range(edge_start, edge_end + 1):
		if grid[GROUND_ROW][c] == 0:
			continue
		var sx := c * TILE - cam_x
		draw_rect(Rect2(sx, GROUND_ROW * TILE, TILE, 5), Color("e4b66d") if level_idx != 2 else Color("f2b01e"))
		draw_rect(Rect2(sx, GROUND_ROW * TILE + 5, TILE, 3), Color("8a5a36") if level_idx != 2 else Color("2b3450"))
		for k in 2:
			var chip_x := sx + 7.0 + k * 21.0
			var chip_y := GROUND_ROW * TILE + 14.0 + float((c * 7 + k * 11) % 22)
			draw_line(Vector2(chip_x, chip_y), Vector2(chip_x + 5, chip_y - 2), Color("d2a16b", 0.45), 1.5)


func draw_pits() -> void:
	# Контрастная глубина провала. Рисуем только там, где в карте уровня
	# отсутствует опорная клетка пола; игровая коллизия не меняется.
	var c0 := maxi(0, floori(cam_x / TILE))
	var c1 := mini(cols - 1, c0 + VIEW_W / TILE + 1)
	var c := c0
	while c <= c1:
		if grid[GROUND_ROW][c] != 0:
			c += 1
			continue
		var gap_start := c
		while c <= c1 and grid[GROUND_ROW][c] == 0:
			c += 1
		var gap_end := c
		var left_x := gap_start * TILE - cam_x
		var right_x := gap_end * TILE - cam_x
		var top_y := float(GROUND_ROW * TILE)
		var width := right_x - left_x
		# Чёрная шахта с холодным внутренним свечением и нижней глубиной.
		draw_rect(Rect2(left_x, top_y + 2.0, width, VIEW_H - top_y), Color("10171b"))
		draw_rect(Rect2(left_x + 5.0, top_y + 12.0, maxf(0.0, width - 10.0), 42.0), Color("263238"))
		draw_rect(Rect2(left_x + 8.0, top_y + 54.0, maxf(0.0, width - 16.0), VIEW_H - top_y - 54.0), Color("090d10"))
		# Боковые бетонные стенки подчёркивают вертикальный обрыв.
		draw_colored_polygon(PackedVector2Array([Vector2(left_x, top_y), Vector2(left_x + 9, top_y + 8), Vector2(left_x + 9, VIEW_H), Vector2(left_x, VIEW_H)]), Color("687276"))
		draw_colored_polygon(PackedVector2Array([Vector2(right_x, top_y), Vector2(right_x - 9, top_y + 8), Vector2(right_x - 9, VIEW_H), Vector2(right_x, VIEW_H)]), Color("687276"))
		draw_line(Vector2(left_x + 1, top_y + 2), Vector2(left_x + 1, VIEW_H), Color("aab2ad", 0.8), 2.0)
		draw_line(Vector2(right_x - 1, top_y + 2), Vector2(right_x - 1, VIEW_H), Color("aab2ad", 0.8), 2.0)
		# Предупреждающая жёлтая разметка на торцах провала.
		for k in range(3):
			var yy := top_y + 9.0 + k * 10.0
			draw_line(Vector2(left_x + 2, yy), Vector2(left_x + 8, yy - 5), Color("f4bd4f"), 3.0)
			draw_line(Vector2(right_x - 2, yy), Vector2(right_x - 8, yy - 5), Color("f4bd4f"), 3.0)
		# Редкие блики внизу дают ощущение глубины, но не похожи на платформу.
		if width > 30.0:
			var glint_x := left_x + width * 0.5 + sin(tm * 1.7 + gap_start) * width * 0.18
			draw_line(Vector2(glint_x - 5, VIEW_H - 18), Vector2(glint_x + 5, VIEW_H - 18), Color("52636a", 0.55), 2.0)


func draw_tiles() -> void:
	var c0 := maxi(0, floori(cam_x / TILE))
	var c1 := mini(cols - 1, c0 + VIEW_W / TILE + 1)
	for r in ROWS:
		for c in range(c0, c1 + 1):
			var tt: int = grid[r][c]
			if tt == 0:
				continue
			var x := c * TILE - cam_x
			var y := float(r * TILE)
			var rect := Rect2(x, y, TILE, TILE)
			match tt:
				1:
					draw_rect(rect, Color("62686a"))
					draw_rect(Rect2(x + 2, y + 2, TILE - 4, TILE - 4), Color("737879"))
					draw_line(Vector2(x + 4, y + 12), Vector2(x + TILE - 5, y + 12), Color("89908d", 0.7), 1.5)
					draw_line(Vector2(x + 5, y + 29), Vector2(x + 17, y + 27), Color("424b4c", 0.8), 1.5)
					draw_circle(Vector2(x + 29, y + 7), 1.5, Color("c4b79b", 0.7))
					draw_rect(rect, Color("30393b"), false, 2.0)
					if r == 0 or grid[r - 1][c] == 0:
						draw_rect(Rect2(x, y, TILE, 7), Color("d6a86e"))
						draw_rect(Rect2(x, y + 7, TILE, 3), Color("8e6847"))
				2, 6:
					draw_rect(rect, Color("a0522d") if tt == 2 else Color("8b5a2b"))
					draw_line(Vector2(x, y + 13), Vector2(x + TILE, y + 13), Color("5c2e16"), 2.0)
					draw_line(Vector2(x, y + 26), Vector2(x + TILE, y + 26), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 20, y), Vector2(x + 20, y + 13), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 10, y + 13), Vector2(x + 10, y + 26), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 30, y + 13), Vector2(x + 30, y + 26), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 20, y + 26), Vector2(x + 20, y + 40), Color("5c2e16"), 2.0)
					draw_rect(rect, Color("3b1c0a"), false, 2.0)
					draw_line(Vector2(x + 2, y + 2), Vector2(x + TILE - 3, y + 2), Color("f0a36b", 0.7), 2.0)
					draw_line(Vector2(x + 2, y + TILE - 3), Vector2(x + TILE - 3, y + TILE - 3), Color("30170e", 0.65), 2.0)
					if tt == 6:
						draw_circle(Vector2(x + 33, y + 7), 2.5, Color("facc15"))
				3:
					var pulse := 0.5 + 0.5 * sin(tm * 5.0)
					draw_rect(rect, Color("fbbf24").lerp(Color("fde68a"), pulse * 0.5))
					draw_rect(rect, Color("b45309"), false, 3.0)
					text("?", Vector2(x, y + 29), 28, Color("7c2d12"), HORIZONTAL_ALIGNMENT_CENTER, TILE)
				4:
					draw_rect(rect, Color("a8a29e"))
					draw_rect(rect, Color("57534e"), false, 3.0)
				5:
					draw_rect(rect, Color("c2703d"))
					draw_line(Vector2(x + 10, y), Vector2(x + 10, y + 40), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 30, y), Vector2(x + 30, y + 40), Color("5c2e16"), 2.0)
					draw_line(Vector2(x + 5, y + 5), Vector2(x + 20, y + 20), Color("3b1c0a"), 2.0)
					draw_line(Vector2(x + 20, y + 20), Vector2(x + 35, y + 10), Color("3b1c0a"), 2.0)
					draw_rect(rect, Color("5c2e16"), false, 2.0)


func draw_bottle_shape() -> void:
	var glass := Color("6b3d0e")
	var glass_l := Color("8a5a1e")
	draw_rect(Rect2(-2.5, -30, 5, 8), glass_l)
	draw_rect(Rect2(-3.5, -34, 7, 5), Color("d4a017"))
	draw_rect(Rect2(-3.5, -34, 7, 5), INK, false, 1.2)
	poly(PackedVector2Array([Vector2(-2.5, -22), Vector2(-7, -16), Vector2(7, -16), Vector2(2.5, -22)]), glass_l)
	draw_rect(Rect2(-8, -16, 16, 16), glass)
	draw_rect(Rect2(-8, -13, 16, 10), Color("f5e6c8"))
	draw_rect(Rect2(-8, -13, 16, 10), Color("b91c1c"), false, 1.2)
	text("ПИВО", Vector2(-7, -6.0), 6, Color("7c2d12"), HORIZONTAL_ALIGNMENT_CENTER, 16)
	draw_line(Vector2(-5, -15), Vector2(-5, -3), Color(1, 1, 1, 0.35), 1.5)
	draw_rect(Rect2(-8, -16, 16, 16), INK, false, 1.2)


func draw_bottles() -> void:
	for it in bottle_items:
		if it["got"]:
			continue
		var p: Vector2 = (it["p"] as Vector2) - Vector2(cam_x, 0)
		if p.x < -30 or p.x > VIEW_W + 30:
			continue
		var src: Vector2 = it["p"]
		var bob := sin(tm * 3.0 + src.x * 0.05) * 3.0
		xf(p + Vector2(0, 16 + bob), 1.0, 1.0)
		draw_bottle_shape()
		xf_reset()


func draw_treasures() -> void:
	for gem in treasures:
		if gem["got"]:
			continue
		var p: Vector2 = gem["p"] - Vector2(cam_x, 0)
		if p.x < -50 or p.x > VIEW_W + 50:
			continue
		var bob := sin(tm * 4.0 + p.x * 0.02) * 4.0
		
		# Рисуем ОГРОМНУЮ бутылку (масштаб 2.5)
		xf(p + Vector2(0, 24 + bob), 2.5, 2.5)
		draw_bottle_shape()
		xf_reset()
		
		# Добавляем золотое свечение вокруг
		circ(p + Vector2(0, bob), 35.0, Color(1, 0.8, 0.2, 0.2 + 0.1 * sin(tm * 5.0)))
	for gem in treasures:
		if gem["got"]:
			continue
		var p: Vector2 = gem["p"] - Vector2(cam_x, 0)
		if p.x < -30 or p.x > VIEW_W + 30:
			continue
		var bob := sin(tm * 4.0 + p.x * 0.02) * 4.0
		var center := p + Vector2(0, bob)
		var points := PackedVector2Array([
			center + Vector2(0, -16), center + Vector2(12, -5),
			center + Vector2(8, 12), center + Vector2(0, 17),
			center + Vector2(-8, 12), center + Vector2(-12, -5)
		])
		draw_colored_polygon(points, Color("facc15"))
		draw_polyline(points + PackedVector2Array([points[0]]), Color("92400e"), 2.0)
		draw_line(center + Vector2(-3, -7), center + Vector2(2, 7), Color("fff7ae"), 2.0)


func draw_flag() -> void:
	var x := flag_x - cam_x
	var base_y := GROUND_ROW * TILE
	var cone_pts := PackedVector2Array()
	cone_pts.append(Vector2(x - 100, base_y - 40))
	cone_pts.append(Vector2(x + 100, base_y - 40))
	cone_pts.append(Vector2(x, base_y - 200))
	draw_colored_polygon(cone_pts, Color("15803d"))
	draw_rect(Rect2(x - 10, base_y - 40, 20, 40), Color("5c3a21"))
	draw_line(Vector2(x - 5, base_y - 40), Vector2(x - 5, base_y), Color("3b2210"), 2.0)
	draw_line(Vector2(x + 5, base_y - 40), Vector2(x + 5, base_y), Color("3b2210"), 2.0)
	var rows := 5
	var bottles_per_row := [5, 4, 3, 2, 1]
	for r in rows:
		var num: int = bottles_per_row[r]
		var row_y := base_y - 40 - r * 32.0
		var start_x := x - (num - 1) * 14.0
		for i in num:
			var bx := start_x + i * 28.0
			xf(Vector2(bx, row_y), 1.2, 1.2)
			draw_bottle_shape()
			xf_reset()
			var needle_col := Color("16a34a")
			draw_line(Vector2(bx - 15, row_y - 10), Vector2(bx - 25, row_y - 20), needle_col, 3.0)
			draw_line(Vector2(bx + 15, row_y - 10), Vector2(bx + 25, row_y - 20), needle_col, 3.0)
	var top_y := base_y - 40 - rows * 32.0
	var star_c := Vector2(x, top_y + 10)
	var star_pts := PackedVector2Array()
	for i in 10:
		var a := -PI/2 + i * PI/5
		var rad := 15.0 if i % 2 == 0 else 6.0
		star_pts.append(star_c + Vector2(cos(a), sin(a)) * rad)
	poly(star_pts, Color("fbbf24"), Color("b45309"), 2.0)
	circ(star_c, 20.0, Color(1, 0.8, 0.2, 0.3))
	for i in 15:
		var fx := x + randf_range(-80, 80)
		var fy := base_y - randf_range(20, 200)
		var alpha := 0.5 + 0.5 * sin(tm * 5.0 + i)
		circ(Vector2(fx, fy), 3.0, Color(1, 1, 0, alpha))

func draw_hero() -> void:
	var p := player
	if invinc > 0.0 and int(tm * 20.0) % 2 == 0:
		return
	var cx := p.x + p.w / 2.0 - cam_x
	var fy := p.y + p.h
	var shadow_scale := clampf(1.0 - absf(p.vy) / 1100.0, 0.35, 1.0)
	draw_set_transform(Vector2(cx, fy + 3.0), 0.0, Vector2(shadow_scale, 1.0))
	draw_circle(Vector2.ZERO, 18.0, Color(0.08, 0.10, 0.10, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var frames: Array = SPR["idle"]
	var idx := 0
	
	# --- 1. АНИМАЦИЯ БРОСКА ---
	if throw_t > 0.0:
		frames = SPR["throw"]
		idx = clampi(int((0.3 - throw_t) * 7.0), 0, maxi(frames.size() - 1, 0))
		
	# --- 2. АНИМАЦИЯ ПОДБОРА БУТЫЛКИ ---
	elif pickup_t > 0.0:
		frames = SPR["pickup"]
		idx = clampi(int((0.45 - pickup_t) * 9.0), 0, maxi(frames.size() - 1, 0))
		
	# --- 3. АНИМАЦИИ В ВОЗДУХЕ ---
	elif not p.ground:
		if p.vy < 0.0:
			frames = SPR["jump"]
			idx = clampi(int(absf(p.vy) / 320.0), 0, maxi(frames.size() - 1, 0))
		else:
			frames = SPR["fall"]
			idx = mini(int(tm * 8.0) % 2, maxi(frames.size() - 1, 0))
			
	# --- 4. АНИМАЦИЯ БЕГА ---
	elif absf(p.vx) > 20.0:
		frames = SPR["run"]
		idx = int(p.anim) % maxi(frames.size(), 1)
		
	# --- 5. АНИМАЦИЯ СТОЯНИЯ ---
	else:
		frames = SPR["idle"]
		idx = int(tm * 5.0) % maxi(frames.size(), 1)
		
	if frames.is_empty():
		return
	idx = clampi(idx, 0, frames.size() - 1)
	var tex: Texture2D = frames[idx]
	var s := 64.0 / tex.get_height()
	
	# Масштабирование от усилений (power_level)
	var power_scale := 1.0 if power_level == 0 else (1.18 if power_level == 1 else 1.32)
	
	xf(Vector2(cx, fy + 1.0), face * s * power_scale, s * power_scale)
	draw_texture(tex, Vector2(-tex.get_width() / 2.0, -tex.get_height()))
	
	# (Блок с отрисовкой очков удален)
	
	xf_reset()

func draw_shout() -> void:
	if (shout_t <= 0.0 and hedgehog_shout_t <= 0.0) or state == "gameover":
		return
	var active_t := 0.0
	var msg := ""
	var col_txt := Color("dc2626")
	if shout_t > 0.0:
		active_t = shout_t
		msg = "БОБР КУРВА!"
	elif hedgehog_shout_t > 0.0:
		active_t = hedgehog_shout_t
		msg = "О КУРВА ежик!"
		col_txt = Color("16a34a")
	var u := 1.0 - active_t / 1.4
	var scale_pop := clampf(u * 6.0, 0.15, 1.0)
	var alpha := clampf(active_t * 2.0, 0.0, 1.0)
	var head := Vector2(player.x + player.w / 2.0 - cam_x, player.y - 26.0)
	var wob := sin(tm * 30.0) * 0.06 * scale_pop
	xf(head, scale_pop, scale_pop)
	var bx := -130.0
	var by := -64.0
	var bw := 260.0
	var bh := 46.0
	var bubble := PackedVector2Array([
		Vector2(bx + 14, by), Vector2(bx + bw - 14, by), Vector2(bx + bw, by + bh / 2.0),
		Vector2(bx + bw - 14, by + bh), Vector2(bx + 34, by + bh), Vector2(bx + 14, by + bh),
		Vector2(bx, by + bh / 2.0)
	])
	var col := Color(1, 1, 1, alpha)
	poly(bubble, col, INK, 2.5)
	poly(PackedVector2Array([Vector2(-6, by + bh - 2), Vector2(10, by + bh - 2), Vector2(2, by + bh + 16)]), col, INK, 2.5)
	draw_set_transform(head, wob, Vector2.ONE * scale_pop)
	col_txt.a = alpha
	text(msg, Vector2(bx, by + 33), 28, col_txt, HORIZONTAL_ALIGNMENT_CENTER, bw)
	xf_reset()


func draw_enemy(e: Body) -> void:
	var cx := e.x + e.w / 2.0 - cam_x
	if cx < -70 or cx > VIEW_W + 70:
		return
	var fy := e.y + e.h
	var wob := 1.0 + sin(e.anim) * 0.06
	var sy := 0.3 if not e.alive else wob
	if e.kind == "spiky":
		xf(Vector2(cx, fy), 1.0, sy)
		if e.spiky_rolling:
			# Колючий ёж сворачивается в тяжёлый мультяшный шар.
			draw_circle(Vector2(0, -15), 15.0, Color("8b4e2c"))
			draw_arc(Vector2(0, -15), 15.0, 0.0, TAU, 28, Color("3b241d"), 2.0, true)
			for i in 12:
				var a := TAU * float(i) / 12.0 + e.anim * 0.55
				var base := Vector2(cos(a), sin(a)) * 10.0 + Vector2(0, -15)
				var tip := Vector2(cos(a), sin(a)) * 23.0 + Vector2(0, -15)
				draw_line(base + Vector2(1, 1), tip + Vector2(1, 1), Color("3b241d"), 4.0)
				draw_line(base, tip, Color("d69a4d"), 2.4)
			draw_circle(Vector2(8, -17), 3.0, Color("fff1d2"))
			draw_circle(Vector2(9, -17), 1.5, INK)
		else:
			# Тело, мордочка и лапки с толстой комиксной обводкой.
			ell(-2, -13, 14, 11, Color("b97843"), true)
			ell(7, -22, 10, 9, Color("d69a60"), true)
			ell(12, -18, 5, 4, Color("f2c58a"))
			circ(Vector2(16, -21), 2.3, Color("2b1a16"))
			circ(Vector2(9, -25), 3.0, Color.WHITE, true)
			circ(Vector2(10, -25), 1.4, INK)
			draw_line(Vector2(4, -30), Vector2(12, -29), Color("3b241d"), 2.5)
			# Золотистые иголки с тёмной подложкой.
			for i in 9:
				var x := -13.0 + float(i) * 3.2
				var tip := Vector2(x - 3.0, -34.0 + absf(x) * 0.34)
				draw_line(Vector2(x, -23), tip + Vector2(1, 1), Color("3b241d"), 4.0)
				draw_line(Vector2(x, -23), tip, Color("d99a4e"), 2.4)
			ell(-8, -2, 5, 2.5, Color("5a3426"), true)
			ell(7, -2, 5, 2.5, Color("5a3426"), true)
		xf_reset()
		return
	if beaver_tex != null:
		var fxd := 1.0 if e.dir > 0.0 else -1.0
		var brow := 1 if e.kind == "spiky" else 0
		var bframe := int(e.anim * 0.75) % 4
		xf(Vector2(cx, fy + 2.0), fxd, sy)
		draw_texture_rect_region(beaver_tex, Rect2(-27, -45, 54, 45), Rect2(bframe * 96, brow * 80, 96, 80))
		xf_reset()
		return
	xf(Vector2(cx, fy), 1.0, sy)
	var body_col := Color("8a5a2b")
	var body_d := Color("6b4220")
	var tail_c := Color("5b3a1a")
	if e.alive:
		var step := sin(e.anim) * 3.0
		draw_rect(Rect2(-12 + step, -4, 7, 4), body_d)
		draw_rect(Rect2(5 - step, -4, 7, 4), body_d)
	# Хвост рисуется только в резервном режиме без спрайта;
	# при наличии beavers.png используется хвост из самого кадра.
	ell(0, -12, 16, 12, body_col, true)
	ell(8, -20, 10, 9, body_col, true)
	circ(Vector2(4, -28), 2.6, body_d, true)
	circ(Vector2(13, -27), 2.6, body_d, true)
	ell(13, -17, 6, 5, body_d)
	circ(Vector2(18.5, -19), 2.0, Color("2b1708"))
	draw_rect(Rect2(12, -14, 3.5, 5), Color.WHITE)
	draw_rect(Rect2(15.5, -14, 3.5, 5), Color.WHITE)
	draw_rect(Rect2(12, -14, 7, 5), INK, false, 1.0)
	if e.alive:
		var lx := e.dir * 1.6
		circ(Vector2(7, -22), 3.2, Color.WHITE, true)
		circ(Vector2(13, -22), 3.2, Color.WHITE, true)
		circ(Vector2(7 + lx, -22), 1.5, INK)
		circ(Vector2(13 + lx, -22), 1.5, INK)
		draw_line(Vector2(3, -27), Vector2(9, -25), INK, 1.8)
		draw_line(Vector2(17, -27), Vector2(12, -25), INK, 1.8)
	else:
		draw_line(Vector2(5, -24), Vector2(9, -20), INK, 1.5)
		draw_line(Vector2(9, -24), Vector2(5, -20), INK, 1.5)
		draw_line(Vector2(11, -24), Vector2(15, -20), INK, 1.5)
		draw_line(Vector2(15, -24), Vector2(11, -20), INK, 1.5)
	xf_reset()


func draw_boss_body(cx: float, fy: float) -> void:
	var bmod := Color.WHITE
	if boss_phase == 3:
		bmod = Color(1.0, 0.8, 0.8)
	if boss_mode == "windup" and int(tm * 14.0) % 2 == 0:
		bmod = Color(1.0, 0.45, 0.45)
	if beaver_tex != null:
		var fxb := 1.0 if boss.dir > 0.0 else -1.0
		var bfr := int(tm * 6.0) % 4 if absf(boss.vx) > 1.0 else 0
		xf(Vector2(cx, fy + 4.0), fxb, 1.0)
		draw_texture_rect_region(beaver_tex, Rect2(-65, -108, 130, 108), Rect2(bfr * 96, 80, 96, 80), bmod)
		xf_reset()
	else:
		xf(Vector2(cx, fy), 1.0, 1.0)
		ell(0, -30, 40, 30, Color("6b3a1a"), true)
		ell(20, -50, 25, 22, Color("6b3a1a"), true)
		circ(Vector2(10, -65), 8.0, Color("4a2510"), true)
		circ(Vector2(30, -65), 8.0, Color("4a2510"), true)
		circ(Vector2(15, -55), 6.0, Color.WHITE, true)
		circ(Vector2(30, -55), 6.0, Color.WHITE, true)
		circ(Vector2(15 + boss.dir * 3, -55), 3.0, Color.BLACK)
		circ(Vector2(30 + boss.dir * 3, -55), 3.0, Color.BLACK)
		draw_rect(Rect2(25, -40, 10, 15), Color.WHITE)
		draw_rect(Rect2(25, -40, 10, 15), INK, false, 2.0)
		var crown_col := Color("fbbf24")
		poly(PackedVector2Array([Vector2(5, -75), Vector2(0, -95), Vector2(15, -80), Vector2(25, -100), Vector2(35, -80), Vector2(50, -95), Vector2(45, -75)]), crown_col, Color("b45309"), 2.0)
		ell(-40, -20, 20, 8, Color("4a2510"), true)
		xf_reset()


func draw_boss() -> void:
	if not boss_alive or boss == null:
		return
	var cx := boss.x + boss.w / 2.0 - cam_x
	var fy := boss.y + boss.h
	# Мигание после удара: на «выключенных» кадрах тело не рисуем.
	if not (boss_hurt_t > 0.0 and int(tm * 20.0) % 2 == 0):
		draw_boss_body(cx, fy)
	if boss_mode == "windup":
		text("!", Vector2(cx - 15, boss.y - 40), 54, Color("ef4444"), HORIZONTAL_ALIGNMENT_CENTER, 30.0)
	var bar_w := 150.0
	var bar_x := cx - bar_w * 0.5
	var bar_y := boss.y - 126.0
	draw_rect(Rect2(bar_x - 2.0, bar_y - 2.0, bar_w + 4.0, 16.0), Color("111827"))
	draw_rect(Rect2(bar_x, bar_y, bar_w, 12.0), Color("374151"))
	draw_rect(Rect2(bar_x, bar_y, bar_w * clampf(float(boss_health) / float(BOSS_MAX_HP), 0.0, 1.0), 12.0), [Color("22c55e"), Color("22c55e"), Color("f59e0b"), Color("ef4444")][boss_phase])
	draw_rect(Rect2(bar_x, bar_y, bar_w, 12.0), Color("d1fae5"), false, 1.5)
	text("БОСС  %d/%d" % [boss_health, BOSS_MAX_HP], Vector2(bar_x, bar_y - 8.0), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bar_w)


func draw_bottle_shots() -> void:
	for shot in bottle_shots:
		var pos: Vector2 = shot["p"] - Vector2(cam_x, 0)
		xf(pos, 0.72, 0.72)
		draw_bottle_shape()
		xf_reset()


func draw_projectiles() -> void:
	for pr in projectiles:
		var pos: Vector2 = pr["p"] - Vector2(cam_x, 0)
		draw_rect(Rect2(pos.x - 8, pos.y - 10, 15, 18), Color("d6a53a"))
		draw_rect(Rect2(pos.x - 8, pos.y - 10, 15, 18), Color("5b3712"), false, 2.0)
		draw_rect(Rect2(pos.x - 6, pos.y - 7, 11, 4), Color("fff1b8"))
		draw_arc(pos + Vector2(8, -1), 6.0, -PI / 2.0, PI / 2.0, 12, Color("f5deb3"), 3.0)
		draw_circle(pos + Vector2(-3, -5), 2.0, Color(1, 1, 1, 0.55))


# ---------------------------------------------------------------- интерфейс
func draw_hud() -> void:
	# Полупрозрачная панель с двойной окантовкой — читается на любом фоне.
	draw_rect(Rect2(12, 9, VIEW_W - 24, 42), Color("101c24", 0.78))
	draw_rect(Rect2(14, 11, VIEW_W - 28, 38), Color("263b43", 0.72))
	draw_rect(Rect2(12, 9, VIEW_W - 24, 42), Color("e8bd73", 0.9), false, 2.0)
	# Иконка бутылки и индикатор усиления.
	xf(Vector2(31, 43), 0.62, 0.62)
	draw_bottle_shape()
	xf_reset()
	text("× %d" % bottles, Vector2(49, 37), 19, Color("fff1cf"))
	text("♥ %d" % lives, Vector2(125, 37), 19, Color("ff9b91"))
	text("УСИЛЕНИЕ", Vector2(202, 25), 10, Color("b8d5d4"))
	for i in 2:
		var col := Color("ffd166") if power_level > i else Color("56666a")
		draw_rect(Rect2(202 + i * 23, 29, 17, 10), col)
		draw_rect(Rect2(202 + i * 23, 29, 17, 10), Color("18252a"), false, 1.0)
	text("ЦЕХ %d / %d" % [level_idx + 1, LEVELS], Vector2(292, 37), 17, Color("d8e8e4"))
	if not touch_mode:
		text("SHIFT  РЫВОК     X  БРОСОК", Vector2(VIEW_W - 300, 36), 14, Color("ffe0a3"))


func touch_button(r: Rect2, label: String, down: bool) -> void:
	draw_rect(r, Color(1, 1, 1, 0.35 if down else 0.18))
	draw_rect(r, Color(1, 1, 1, 0.6), false, 3.0)
	text(label, Vector2(r.position.x, r.position.y + r.size.y / 2.0 + 12), 34, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func draw_touch_buttons() -> void:
	touch_button(r_left, "<", btn_down(r_left))
	touch_button(r_right, ">", btn_down(r_right))
	touch_button(r_jump, "^", btn_down(r_jump))
	if power_level >= 2 and bottles > 0:
		touch_button(r_throw, "БУТ", btn_down(r_throw))
	if state == "play":
		draw_rect(r_pause, Color(1, 1, 1, 0.2))
		draw_rect(r_pause, Color(1, 1, 1, 0.6), false, 3.0)
		var cx := r_pause.position.x + r_pause.size.x / 2.0
		var cy := r_pause.position.y + r_pause.size.y / 2.0
		draw_rect(Rect2(cx - 8, cy - 12, 6, 24), Color.WHITE)
		draw_rect(Rect2(cx + 2, cy - 12, 6, 24), Color.WHITE)


func draw_overlay() -> void:
	var cx := VIEW_W / 2.0
	if state == "title":
		draw_menu()
	elif state == "win":
		draw_rect(Rect2(0, 190, VIEW_W, 110), Color(0, 0, 0, 0.55))
		text("НУ ТЫ И БОБЁР!", Vector2(0, 260), 56, Color("fbbf24"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
	elif state == "gameover":
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 0.7))
		text("ИГРА ОКОНЧЕНА", Vector2(0, 230), 64, Color("ef4444"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Бобры победили... Бутылок: %d" % bottles, Vector2(0, 285), 26, Color("e2e8f0"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Нажми Пробел или коснись экрана", Vector2(0, 330), 24, Color("4ade80"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		draw_menu_button(menu_btn_rect(), "В главное меню", false)
	elif state == "end":
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 0.7))
		text("ПОБЕДА!", Vector2(0, 210), 72, Color("fbbf24"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Все бобры отбиты, все бутылки собраны!", Vector2(0, 262), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Бутылок собрано: %d" % bottles, Vector2(0, 300), 26, Color("e2e8f0"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Нажми Пробел или коснись экрана, чтобы сыграть ещё", Vector2(0, 350), 24, Color("4ade80"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		draw_menu_button(menu_btn_rect(), "В главное меню", false)
	if state == "cutscene":
		# Затемнение и кинематографическая плашка диалога
		draw_rect(Rect2(0, 0, VIEW_W, 72), Color(0, 0, 0, 0.58))
		draw_rect(Rect2(0, VIEW_H - 154, VIEW_W, 154), Color(0, 0, 0, 0.78))
		draw_rect(Rect2(24, VIEW_H - 142, VIEW_W - 48, 130), Color("263238"), false, 4.0)
		draw_rect(Rect2(32, VIEW_H - 134, VIEW_W - 64, 114), Color("111827"), false, 2.0)
		match cutscene_stage:
			0:
				text("ЛОГОВО БОБРА-БОССА", Vector2(0, 205), 38, Color("fbbf24"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
				text("Кирюха наконец добрался до главаря...", Vector2(0, 246), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
			1:
				draw_portrait(false)
				text("БОБР-БОСС", Vector2(58, VIEW_H - 98), 22, Color("fbbf24"))
				text("Ля, Кирюха, ну ты бобр!", Vector2(58, VIEW_H - 60), 32, Color.WHITE)
			2:
				draw_portrait(true)
				text("КИРЮХА", Vector2(180, VIEW_H - 98), 22, Color("67e8f9"))
				text("Сам ты Курва!", Vector2(180, VIEW_H - 60), 32, Color.WHITE)
			3:
				text("Бобёр хватает пивные кружки. Начинается разборка!", Vector2(58, VIEW_H - 72), 25, Color("fbbf24"))
	if paused:
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0, 0, 0, 0.7))
		text("ПАУЗА", Vector2(0, 230), 64, Color("fbbf24"), HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		text("Нажми ESC или коснись экрана, чтобы продолжить", Vector2(0, 290), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, VIEW_W)
		draw_menu_button(menu_btn_rect(), "В главное меню", false)


# ---------------------------------------------------------------- рисование: главное меню
func text_o(s: String, pos: Vector2, size: int, col: Color, out_col: Color, out_w: int, align := HORIZONTAL_ALIGNMENT_CENTER, width: float = 960.0) -> void:
	draw_string_outline(font, pos, s, align, width, size, out_w, out_col)
	draw_string(font, pos, s, align, width, size, col)


func draw_menu_scene() -> void:
	# Закатное небо над заводом.
	var c_top := Color("2b1f55")
	var c_mid := Color("7a3f6e")
	var c_low := Color("e07a43")
	for i in 27:
		var t := i / 26.0
		var col := c_top.lerp(c_mid, t * 2.0) if t < 0.5 else c_mid.lerp(c_low, (t - 0.5) * 2.0)
		draw_rect(Rect2(0, i * 16.0, VIEW_W, 17), col)
	for g in 5:
		draw_circle(Vector2(480, 410), 280.0 - g * 45.0, Color(1.0, 0.55, 0.2, 0.05))
	# Дальние корпуса с освещёнными окнами.
	for i in 14:
		var bx := i * 72.0 - 10.0
		var bh := 90.0 + float((i * 53) % 80)
		draw_rect(Rect2(bx, 410.0 - bh, 62, bh + 60), Color("4a3570"))
		for wy in range(0, int(bh) - 14, 22):
			for wx in 3:
				var lit := ((i * 7 + wy / 22 * 3 + wx * 5) % 4) != 0
				if lit:
					draw_rect(Rect2(bx + 8 + wx * 18, 410.0 - bh + 10 + wy, 9, 11), Color(1.0, 0.8, 0.4, 0.75))
	# Трубы с красно-белой полосой и дымом.
	for chx in [70.0, 205.0, 760.0, 885.0]:
		draw_rect(Rect2(chx, 170, 26, 240), Color("3b2a5e"))
		for k in 6:
			draw_rect(Rect2(chx, 170.0 + k * 16.0, 26, 8), Color("c0392b") if k % 2 == 0 else Color("e8e0d8"))
		for k in 7:
			var u := fposmod(tm * 0.12 + k / 7.0 + chx * 0.003, 1.0)
			draw_circle(Vector2(chx + 13.0 + sin(u * 6.0 + k) * 16.0 + u * 40.0, 170.0 - u * 150.0), 12.0 + u * 26.0, Color(0.78, 0.72, 0.9, 0.28 * (1.0 - u)))
	# Ближний план.
	for i in 9:
		var bx2 := i * 115.0 - 20.0
		var bh2 := 60.0 + float((i * 37) % 50)
		draw_rect(Rect2(bx2, 455.0 - bh2, 100, bh2 + 20), Color("2a1f45"))
		draw_rect(Rect2(bx2, 455.0 - bh2, 100, 4), Color("4b3a78"))
	# Земля.
	draw_rect(Rect2(0, 452, VIEW_W, 68), Color("1b1530"))
	draw_rect(Rect2(0, 452, VIEW_W, 5), Color("5a4890"))
	for k in 21:
		draw_line(Vector2(k * 48.0, 457), Vector2(k * 48.0, VIEW_H), Color("2a2145"), 2.0)
	draw_line(Vector2(0, 486), Vector2(VIEW_W, 486), Color("2a2145"), 2.0)
	# Плакат «Бобры рулят!» слева сверху.
	draw_set_transform(Vector2(95, 92), -0.06, Vector2.ONE)
	draw_rect(Rect2(-70, -48, 140, 96), Color("2a2236"))
	draw_rect(Rect2(-70, -48, 140, 96), Color("6b5a8a"), false, 3.0)
	text_o("БОБРЫ", Vector2(-70, -4), 30, Color("f0a8b0"), Color("2a1020"), 4, HORIZONTAL_ALIGNMENT_CENTER, 140.0)
	text_o("РУЛЯТ!", Vector2(-70, 34), 30, Color("f0a8b0"), Color("2a1020"), 4, HORIZONTAL_ALIGNMENT_CENTER, 140.0)
	xf_reset()
	# Жёлтая записка справа сверху.
	draw_set_transform(Vector2(868, 102), 0.05, Vector2.ONE)
	draw_rect(Rect2(-48, -46, 96, 92), Color("f4d03f"))
	draw_rect(Rect2(-48, 38, 96, 8), Color("d4b020"))
	text_o("Бобер", Vector2(-48, -8), 24, Color("2b2b2b"), Color(0, 0, 0, 0), 0, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	text_o("Курва", Vector2(-48, 18), 24, Color("2b2b2b"), Color(0, 0, 0, 0), 0, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	draw_arc(Vector2(20, 30), 9.0, 0.3, PI - 0.3, 10, Color("2b2b2b"), 2.0)
	xf_reset()
	# Виньетка.
	for k in 8:
		var a := 0.07
		draw_rect(Rect2(0, 0, VIEW_W, 6.0 + k * 7.0), Color(0, 0, 0, a))
		draw_rect(Rect2(0, VIEW_H - 6.0 - k * 7.0, VIEW_W, 6.0 + k * 7.0), Color(0, 0, 0, a))
		draw_rect(Rect2(0, 0, 8.0 + k * 10.0, VIEW_H), Color(0, 0, 0, a))
		draw_rect(Rect2(VIEW_W - 8.0 - k * 10.0, 0, 8.0 + k * 10.0, VIEW_H), Color(0, 0, 0, a))


func draw_menu_characters() -> void:
	var wob := sin(tm * 3.0) * 0.02
	ell(150, 452, 86, 11, Color(0, 0, 0, 0.45))
	ell(812, 452, 80, 11, Color(0, 0, 0, 0.45))
	draw_circle(Vector2(150, 360), 130.0, Color(1.0, 0.5, 0.15, 0.08))
	draw_circle(Vector2(812, 360), 120.0, Color(0.5, 0.6, 1.0, 0.07))
	if beaver_tex != null:
		# Король-бобр слева, рабочий бобр справа (смотрит влево).
		draw_set_transform(Vector2(150, 452), 0.0, Vector2(1.0, 1.0 + wob))
		draw_texture_rect_region(beaver_tex, Rect2(-120, -200, 240, 200), Rect2(0, 80, 96, 80))
		draw_set_transform(Vector2(812, 452), 0.0, Vector2(-1.0, 1.0 - wob))
		draw_texture_rect_region(beaver_tex, Rect2(-110, -184, 220, 184), Rect2(0, 0, 96, 80))
		xf_reset()
	# Бутылки пива рядом с королём.
	for bx in [236.0, 262.0, 288.0]:
		xf(Vector2(bx, 452), 1.8, 1.8)
		draw_bottle_shape()
		xf_reset()
	# Ёжик у правого бобра.
	var hx := 668.0
	var hy := 440.0
	for k in 13:
		var ang := PI + k * (PI / 12.0)
		draw_line(Vector2(hx, hy), Vector2(hx + cos(ang) * 26.0, hy + sin(ang) * 26.0), Color("4a2f18"), 3.0)
	ell(hx, hy + 2.0, 22.0, 13.0, Color("8a5a30"))
	ell(hx + 15.0, hy + 5.0, 9.0, 7.0, Color("e0b080"))
	circ(Vector2(hx + 18.0, hy + 2.0), 1.8, Color.BLACK, true)
	circ(Vector2(hx + 23.0, hy + 5.0), 2.2, Color.BLACK, true)


func draw_menu_button(r: Rect2, label: String, selected: bool) -> void:
	if selected:
		var pulse := 0.5 + 0.5 * sin(tm * 5.0)
		for g in 3:
			var e := 3.0 + g * 3.0
			draw_rect(r.grow(e), Color("ffb02e", (0.22 - g * 0.06) * (0.6 + 0.4 * pulse)))
		draw_rect(r, Color("c2410c"))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, r.size.y * 0.5), Color("ea6a14"))
		draw_rect(r, Color("ffd166"), false, 3.0)
		text_o(label, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 11), 30, Color.WHITE, Color("5a1d06"), 5, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	else:
		draw_rect(r, Color("6e4626"))
		for k in 2:
			draw_line(Vector2(r.position.x + 4, r.position.y + r.size.y * (0.33 + k * 0.34)), Vector2(r.end.x - 4, r.position.y + r.size.y * (0.33 + k * 0.34)), Color("4a2d16"), 1.5)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 4), Color("8f6234"))
		draw_rect(r, Color("2a1608"), false, 3.0)
		text_o(label, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 10), 27, Color("fff4dc"), Color("2b1708"), 4, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func draw_menu() -> void:
	# Полноэкранная заставка с Кириллом и бобрами. Кнопки на картинке
	# уже нарисованы; menu_rects() задаёт поверх них реальные зоны нажатия.
	if menu_bg_tex != null:
		draw_texture_rect(menu_bg_tex, Rect2(0, 0, VIEW_W, VIEW_H), false)
	else:
		draw_menu_scene()
		draw_menu_characters()
	if menu_screen == "levels":
		# Панель выбора уровня поверх области кнопок на мониторе.
		draw_rect(Rect2(478, 174, 260, 174), Color(0.08, 0.035, 0.025, 0.94))
		draw_rect(Rect2(478, 174, 260, 174), Color("f59e0b"), false, 3.0)
		text_o("ВЫБОР УРОВНЯ", Vector2(478, 205), 22, Color("fbbf24"), Color("2a1205"), 4, HORIZONTAL_ALIGNMENT_CENTER, 260)
		var items := menu_items()
		var rects := menu_rects()
		for i in items.size():
			var r: Rect2 = rects[i]
			var selected := i == menu_sel
			draw_rect(r, Color("a64b18") if selected else Color("70401f"))
			draw_rect(r, Color("ffd166") if selected else Color("2a1608"), false, 2.0)
			text_o(items[i], Vector2(r.position.x, r.position.y + 26), 17, Color.WHITE, Color("2b1708"), 3, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	else:
		# Небольшая подсветка при выборе второй/третьей кнопки.
		if menu_sel > 0:
			var r: Rect2 = menu_rects()[menu_sel]
			draw_rect(r.grow(3.0), Color("ffd166", 0.9), false, 2.0)
		if not touch_mode:
			text_o("W/S или стрелки — выбор · Enter / клик — подтвердить", Vector2(0, 510), 13, Color("fff1cf"), Color(0, 0, 0, 0.8), 3)


# ---------------------------------------------------------------- портреты в диалогах
func draw_portrait(hero: bool) -> void:
	# Кирюха — слева, бобр-босс — справа. Говорящий слегка подпрыгивает.
	var hop := -absf(sin(tm * 11.0)) * 3.0
	var r := Rect2(44.0 if hero else VIEW_W - 146.0, VIEW_H - 128.0 + hop, 102, 102)
	var edge := Color("67e8f9") if hero else Color("fbbf24")
	draw_rect(r.grow(6), Color("0b1220"))
	draw_rect(r, Color("1e3a5f") if hero else Color("2a1a10"))
	if hero and portrait_kiryuha != null:
		var tw := float(portrait_kiryuha.get_width())
		draw_texture_rect_region(portrait_kiryuha, r, Rect2(0, 0, tw, tw))
	elif not hero and beaver_tex != null:
		draw_texture_rect_region(beaver_tex, r, Rect2(24, 80, 64, 64))
	draw_rect(r.grow(6), edge, false, 3.0)


# ---------------------------------------------------------------- ЭЛЕКТРОДНЫЙ ЦЕХ: краны и электроды
func add_platform(x0: float, x1: float, y: float, period: float, phase: float, w := 120.0) -> void:
	platforms.append({"x0": x0, "x1": x1, "y0": y, "y1": y, "w": w, "period": period, "phase": phase, "x": x0, "y": y, "px": x0, "py": y})


func add_lift(x: float, y_low: float, y_high: float, period: float, phase: float, w := 100.0) -> void:
	platforms.append({"x0": x, "x1": x, "y0": y_low, "y1": y_high, "w": w, "period": period, "phase": phase, "x": x, "y": y_low, "px": x, "py": y_low})


func add_electrode(x0: float, amp: float, xper: float, off: float) -> void:
	electrodes.append({"x0": x0, "amp": amp, "xper": xper, "off": off, "x": x0, "bottom": ELEC_UP_B, "was_down": false})


func elec_bottom(off: float) -> float:
	# Цикл: ждёт наверху -> опускается -> стоит внизу -> поднимается.
	var up_t := 2.0
	var desc := 0.7
	var down_t := 1.0
	var asc := 0.9
	var u := fposmod(crane_t + off, up_t + desc + down_t + asc)
	if u < up_t:
		return ELEC_UP_B
	if u < up_t + desc:
		var k := (u - up_t) / desc
		return lerpf(ELEC_UP_B, ELEC_DOWN_B, k * k * (3.0 - 2.0 * k))
	if u < up_t + desc + down_t:
		return ELEC_DOWN_B
	var k2 := (u - up_t - desc - down_t) / asc
	return lerpf(ELEC_DOWN_B, ELEC_UP_B, k2 * k2 * (3.0 - 2.0 * k2))


func update_cranes(dt: float) -> void:
	crane_t += dt
	crane_hum_t -= dt
	if crane_hum_t <= 0.0:
		crane_hum_t = 1.5
		play("hum")
	for i in platforms.size():
		var pl = platforms[i]
		pl["px"] = pl["x"]
		pl["py"] = pl["y"]
		var k := 0.5 - 0.5 * cos(TAU * (crane_t / float(pl["period"]) + float(pl["phase"])))
		pl["x"] = lerpf(float(pl["x0"]), float(pl["x1"]), k)
		pl["y"] = lerpf(float(pl["y0"]), float(pl["y1"]), k)
		if on_platform == i:
			# Платформа везёт Кирюху с собой.
			player.x += float(pl["x"]) - float(pl["px"])
			player.y += float(pl["y"]) - float(pl["py"])
	if on_platform >= 0:
		creak_t -= dt
		if creak_t <= 0.0:
			creak_t = 2.4
			play("creak")
	for e in electrodes:
		e["x"] = float(e["x0"]) + float(e["amp"]) * sin(TAU * (crane_t / float(e["xper"])) + float(e["off"]))
		var b := elec_bottom(float(e["off"]))
		e["bottom"] = b
		var is_down := b >= ELEC_DOWN_B - 1.0
		if is_down and not bool(e["was_down"]):
			var dx := absf(float(e["x"]) - (player.x + player.w * 0.5))
			if dx < 520.0:
				play("clank")
				if dx < 320.0:
					shake = maxf(shake, 0.14)
		e["was_down"] = is_down


func check_electrodes() -> void:
	var pr := Rect2(player.x + 3.0, player.y + 3.0, player.w - 6.0, player.h - 6.0)
	for e in electrodes:
		var b: float = e["bottom"]
		var r := Rect2(float(e["x"]) - ELEC_W / 2.0 + 6.0, b - ELEC_H, ELEC_W - 12.0, ELEC_H)
		if invinc <= 0.0 and r.intersects(pr):
			burst(Vector2(player.x + player.w / 2.0, player.y + player.h / 2.0), Color("ff6a1f"), 18)
			hurt()
			shake = 0.5
			break


func draw_crane_rails() -> void:
	# Передний мостовой рельс кранов с предупреждающей разметкой.
	draw_rect(Rect2(0, 56, VIEW_W, 20), Color("b9811c"))
	draw_rect(Rect2(0, 56, VIEW_W, 4), Color("e8b13a"))
	draw_rect(Rect2(0, 72, VIEW_W, 4), Color("6e4a10"))
	var off := fposmod(cam_x, 48.0)
	for k in 22:
		var x := k * 48.0 - off
		draw_colored_polygon(PackedVector2Array([Vector2(x, 72), Vector2(x + 12, 72), Vector2(x + 22, 60), Vector2(x + 10, 60)]), Color(0.1, 0.08, 0.05, 0.85))
	draw_rect(Rect2(0, 76, VIEW_W, 3), Color(0, 0, 0, 0.35))


func draw_grab(cx: float, bottom: float, w: float, glow: float, far: bool) -> void:
	# Захват с пачкой раскалённых электродов. bottom — нижний край пачки.
	var t := w * 0.16
	var claw_h := w * 0.36
	var claw_top := bottom - 3.0 * t - claw_h
	var dark := Color("1b2236")
	var light := Color("3a4668")
	if far:
		dark = dark.darkened(0.15)
		light = light.darkened(0.2)
	draw_circle(Vector2(cx, bottom - 1.5 * t), w * 0.75, Color(1.0, 0.45, 0.1, 0.06 + 0.07 * glow))
	for l in 3:
		var ry := bottom - (l + 1) * t
		var rx := cx - w / 2.0 + (l % 2) * 4.0
		var col := Color("5b1f1a").lerp(Color("ff5a1c"), 0.45 + 0.55 * glow)
		draw_rect(Rect2(rx, ry, w - 6.0, t), col)
		draw_rect(Rect2(rx, ry, w - 6.0, t * 0.35), col.lightened(0.35))
		draw_circle(Vector2(rx, ry + t / 2.0), t / 2.0, col.lightened(0.15))
		draw_circle(Vector2(rx + w - 6.0, ry + t / 2.0), t / 2.0, col.lightened(0.25))
	draw_rect(Rect2(cx - w * 0.28, claw_top, w * 0.56, claw_h * 0.4), dark)
	draw_rect(Rect2(cx - w * 0.28, claw_top, w * 0.56, 3.0), light)
	for sgn in [-1.0, 1.0]:
		poly(PackedVector2Array([
			Vector2(cx + sgn * w * 0.22, claw_top + claw_h * 0.4),
			Vector2(cx + sgn * w * 0.5, bottom - 3.0 * t + 4.0),
			Vector2(cx + sgn * w * 0.5, bottom - t),
			Vector2(cx + sgn * w * 0.42, bottom - t),
			Vector2(cx + sgn * w * 0.38, bottom - 3.0 * t + 14.0),
			Vector2(cx + sgn * w * 0.12, claw_top + claw_h * 0.4)
		]), dark, INK, 1.5)
	# Дым и жар над пачкой.
	for k in 3:
		var u := fposmod(tm * 0.5 + k * 0.33 + cx * 0.01, 1.0)
		draw_circle(Vector2(cx + sin(tm + k * 2.0) * 8.0, claw_top - u * w * 0.6), w * 0.07 + u * w * 0.13, Color(0.55, 0.6, 0.75, 0.16 * (1.0 - u)))


func draw_cranes() -> void:
	if level_idx != 2:
		return
	for e in electrodes:
		var x: float = float(e["x"]) - cam_x
		if x < -90.0 or x > VIEW_W + 90.0:
			continue
		var b: float = e["bottom"]
		var heat := clampf((b - ELEC_UP_B) / (ELEC_DOWN_B - ELEC_UP_B), 0.0, 1.0)
		var top := b - ELEC_H
		# Тележка на рельсе и два троса.
		draw_rect(Rect2(x - 34, 76, 68, 16), Color("d99a1f"))
		draw_rect(Rect2(x - 34, 76, 68, 16), INK, false, 1.5)
		circ(Vector2(x, 84), 3.0, Color("ef4444") if int(tm * 2.0) % 2 == 0 else Color("7f1d1d"))
		draw_line(Vector2(x - 20, 92), Vector2(x - 20, top + 6), Color("2a3550"), 3.0)
		draw_line(Vector2(x + 20, 92), Vector2(x + 20, top + 6), Color("2a3550"), 3.0)
		draw_line(Vector2(x - 21, 92), Vector2(x - 21, top + 6), Color("7e8cb0", 0.6), 1.0)
		draw_line(Vector2(x + 19, 92), Vector2(x + 19, top + 6), Color("7e8cb0", 0.6), 1.0)
		if heat > 0.5:
			ell(x, 441, 64.0, 8.0, Color(1.0, 0.4, 0.1, 0.3 * heat))
		draw_grab(x, b, ELEC_W, 0.7 + 0.3 * heat, false)
	for pl in platforms:
		var px: float = float(pl["x"]) - cam_x
		var py: float = pl["y"]
		var pw: float = pl["w"]
		if px > VIEW_W + 10.0 or px + pw < -10.0:
			continue
		# Подвесная балка на рельсе и тросы вниз к площадке.
		draw_rect(Rect2(px, 76, pw, 14), Color("d99a1f"))
		draw_rect(Rect2(px, 76, pw, 14), INK, false, 1.5)
		circ(Vector2(px + pw / 2.0, 83), 3.0, Color("ef4444") if int(tm * 2.0 + px * 0.01) % 2 == 0 else Color("7f1d1d"))
		draw_line(Vector2(px + 10, 90), Vector2(px + 10, py), Color("2a3550"), 3.0)
		draw_line(Vector2(px + pw - 10, 90), Vector2(px + pw - 10, py), Color("2a3550"), 3.0)
		draw_line(Vector2(px + 9, 90), Vector2(px + 9, py), Color("7e8cb0", 0.6), 1.0)
		draw_line(Vector2(px + pw - 11, 90), Vector2(px + pw - 11, py), Color("7e8cb0", 0.6), 1.0)
		# Сама площадка.
		draw_rect(Rect2(px, py, pw, 14), Color("56627e"))
		draw_rect(Rect2(px, py + 10, pw, 4), Color("2c3850"))
		for k in int(pw / 20.0):
			var sx := px + k * 20.0
			if k % 2 == 0:
				draw_rect(Rect2(sx, py, 10, 5), Color("f2b01e"))
			else:
				draw_rect(Rect2(sx, py, 10, 5), Color("1b1b1b"))
		draw_rect(Rect2(px, py, pw, 14), INK, false, 1.5)


func draw_big_bottles() -> void:
	for bb in big_bottles:
		if bb["got"]:
			continue
		var p: Vector2 = bb["p"] - Vector2(cam_x, 0)
		if p.x < -60.0 or p.x > VIEW_W + 60.0:
			continue
		var bob := sin(tm * 3.0 + p.x * 0.05) * 3.0
		draw_circle(p + Vector2(0, bob), 40.0, Color(1.0, 0.85, 0.3, 0.12 + 0.06 * sin(tm * 5.0)))
		xf(p + Vector2(0, 41.0 + bob), 2.4, 2.4)
		draw_bottle_shape()
		xf_reset()
		text_o("2 Л", p + Vector2(-30, 62.0 + bob), 16, Color("fde68a"), Color(0, 0, 0, 0.85), 4, HORIZONTAL_ALIGNMENT_CENTER, 60.0)


func draw_electrode_background() -> void:
	if bg_tex == null:
		draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color("101a33"))
		return
	var off := cam_x * 0.3
	var i0 := floori(off / BG_W)
	# Печи: x, y, rx, ry в координатах картинки.
	var flames: Array = [[144.0, 250.0, 46.0, 26.0], [300.0, 318.0, 50.0, 16.0], [600.0, 345.0, 40.0, 12.0]]
	# Мостовые краны на заднем плане: x, размах, скорость, высота троса, фаза.
	var cranes_bg: Array = [[383.0, 70.0, 0.31, 47.0, 0.0], [700.0, 55.0, 0.23, 85.0, 1.7]]
	for i in range(i0, i0 + 3):
		var tx := i * BG_W - off
		if tx > VIEW_W or tx + BG_W < 0.0:
			continue
		var flip := (i % 2) != 0
		if flip:
			draw_set_transform(Vector2(tx + BG_W, 0), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(bg_tex, Rect2(0, VIEW_H - BG_H, BG_W, BG_H), false)
			xf_reset()
		else:
			draw_texture_rect(bg_tex, Rect2(tx, VIEW_H - BG_H, BG_W, BG_H), false)
		for cr in cranes_bg:
			var fx: float = cr[0]
			var bx := tx + ((BG_W - fx) if flip else fx) + sin(tm * float(cr[2]) + float(cr[4])) * float(cr[1])
			if bx < -80.0 or bx > VIEW_W + 80.0:
				continue
			var ct: float = cr[3]
			var lift := 0.5 - 0.5 * cos(tm * 0.35 + float(cr[4]) * 2.0)
			var gw := 84.0
			var bottom := ct + 30.0 + 70.0 + lift * 70.0
			draw_rect(Rect2(bx - 34, ct, 68, 14), Color("8a6420"))
			draw_rect(Rect2(bx - 34, ct, 68, 14), Color("1b1b1b"), false, 1.0)
			circ(Vector2(bx, ct + 7), 2.5, Color("ef4444") if int(tm * 2.0 + float(cr[4])) % 2 == 0 else Color("7f1d1d"))
			draw_line(Vector2(bx - 14, ct + 14), Vector2(bx - 14, bottom - 70.0), Color("1c2438"), 2.0)
			draw_line(Vector2(bx + 14, ct + 14), Vector2(bx + 14, bottom - 70.0), Color("1c2438"), 2.0)
			draw_grab(bx, bottom, gw, 0.7 + 0.3 * sin(tm * 3.0 + float(cr[4])), true)
		for fl in flames:
			var fxx: float = fl[0]
			var fxp := tx + ((BG_W - fxx) if flip else fxx)
			var flick := 0.5 + 0.25 * sin(tm * 9.0 + fxx) + 0.25 * sin(tm * 13.7 + fxx * 2.0)
			var flare := pow(maxf(0.0, sin(tm * 1.1 + fxx * 0.01)), 8.0)
			ell(fxp, float(fl[1]), float(fl[2]) * (1.0 + 0.25 * flick + 0.6 * flare), float(fl[3]) * (1.0 + 0.3 * flick + 0.8 * flare), Color(1.0, 0.5, 0.12, 0.10 + 0.10 * flick + 0.25 * flare))
	# Лёгкое затемнение, чтобы платформы и враги читались поверх фона.
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0.02, 0.04, 0.12, 0.2))
