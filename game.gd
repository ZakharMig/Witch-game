extends Node2D

# Witch Game — original witch fallback and user-supplied scarecrow idle/walk/jump atlases (Godot 4 / Xogot).
# The former witch.png asset is retained as a fallback art reference.
const VIEW_W := 1280.0
const VIEW_H := 720.0
const MIN_X := 65.0
const MAX_X := 1215.0
const MIN_Y := 450.0
const MAX_Y := 615.0
const MOVE_SPEED := 245.0
const JUMP_SPEED := 510.0
const GRAVITY := 1300.0
const CAST_SPEED := 680.0
const CAST_RANGE_Y := 48.0
const SLIME_SPEED := 78.0
const SLIME_CHASE_RANGE := 540.0
const ENEMY_TOUCH_DAMAGE := 12
const ENEMY_ATTACK_COOLDOWN := 1.35
const PLAYER_INVULNERABLE_TIME := 0.75
const WITCH_IDLE_ATLAS: Texture2D = preload("res://art/witch_idle_v011.png")
const WITCH_WALK_ATLAS: Texture2D = preload("res://art/witch_walk_v011.png")
const WITCH_ATTACK_ATLAS: Texture2D = preload("res://art/witch_attack_v011.png")
const FRAME_EDGE := 512.0
const HERO_EDGE := 384.0
const HERO_IDLE_PATH := "res://art/scarecrow_idle.png"
const HERO_WALK_PATH := "res://art/scarecrow_walk.png"
const HERO_JUMP_PATH := "res://art/scarecrow_jump.png"
var hero_idle: Texture2D
var hero_walk: Texture2D
var hero_jump: Texture2D
var hero_ready := false
const IDLE_FRAME_TIME := 0.160
const WALK_FRAME_TIME := 0.080
# Durations match the user's 16-frame attack GIF: the striking frames play faster.
const ATTACK_FRAME_MS := [110, 110, 110, 110, 110, 110, 110, 40, 40, 40, 40, 110, 110, 110, 110, 110]
const CAST_ANIM_DURATION := 1.480
const CAST_RELEASE_TIME := 0.800
const FARM_SIZE := Vector2(3072, 1730)
const FARM_DOOR := Vector2(700, 660)
const FARM_START := Vector2(650, 734)
const LANTERN := Vector2(1344, 522)
const INTERIOR_ART: Texture2D = preload("res://art/interior_v04.svg")

var witch_position := FARM_START # Ground coordinates (X, depth).
var jump_height := 0.0
var jump_velocity := 0.0
var facing := 1
var moving := false
var elapsed := 0.0
var hp := 100
var xp := 0
var level := 1

var slime_position := Vector2(930, 548)
var slime_hp := 3
var slime_alive := false
var slime_attack_timer := 0.65
var slime_hit_timer := 0.0
var player_hurt_timer := 0.0
var player_defeated := false
var victory_timer := 0.0
var respawn_hint := 0.0
var slime_walk_clock := 0.0
var cast_cooldown := 0.0
var cast_flash := 0.0
var spells: Array[Dictionary] = []
var touches: Dictionary = {} # finger index -> active control
var mouse_control := ""
var indoors := false
var use_was_down := false
var jump_was_down := false
var anim_state := "idle"
var anim_clock := 0.0
var cast_anim_timer := 0.0
var cast_spell_pending := false
var door_pos := FARM_DOOR
var exit_pos := Vector2(640, 487)
var enter_spawn := Vector2(640, 535)
var exit_spawn := FARM_DOOR + Vector2(0, 60)

func _ready() -> void:
    # Load the user's ORIGINAL scarecrow GIF frames converted to 4x4 transparent PNG atlases. All three PNGs are required.
    if ResourceLoader.exists(HERO_IDLE_PATH) and ResourceLoader.exists(HERO_WALK_PATH) and ResourceLoader.exists(HERO_JUMP_PATH):
        hero_idle = load(HERO_IDLE_PATH) as Texture2D
        hero_walk = load(HERO_WALK_PATH) as Texture2D
        hero_jump = load(HERO_JUMP_PATH) as Texture2D
        hero_ready = hero_idle != null and hero_walk != null and hero_jump != null
    _update_farm_view()
    queue_redraw()

func _pause_farm_audio(paused: bool) -> void:
    $Music.stream_paused = paused
    $Insects.stream_paused = paused
    $Owl.stream_paused = paused
    $OwlTimer.paused = paused

func _schedule_owl() -> void:
    $OwlTimer.start(randf_range(22.0, 42.0))

func _process(delta: float) -> void:
    elapsed += delta
    var motion := Vector2.ZERO
    if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or _has_control("left"):
        motion.x -= 1.0
    if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or _has_control("right"):
        motion.x += 1.0
    if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or _has_control("up"):
        motion.y -= 1.0
    if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or _has_control("down"):
        motion.y += 1.0

    if player_defeated:
        motion = Vector2.ZERO
    moving = motion.length_squared() > 0.0
    if moving:
        motion = motion.normalized()
        witch_position += motion * MOVE_SPEED * delta
        var right_edge := MAX_X if indoors else FARM_SIZE.x - MIN_X
        var far_edge := MIN_Y if indoors else FARM_DOOR.y
        var near_edge := MAX_Y if indoors else FARM_SIZE.y - 55.0
        witch_position = witch_position.clamp(Vector2(MIN_X, far_edge), Vector2(right_edge, near_edge))
        if motion.x != 0.0:
            facing = 1 if motion.x > 0.0 else -1

    var jumping := Input.is_physical_key_pressed(KEY_G) or Input.is_key_pressed(KEY_SPACE) or _has_control("jump")
    if jump_height <= 0.0 and jumping and not jump_was_down and not player_defeated:
        jump_velocity = JUMP_SPEED
    jump_was_down = jumping
    if jump_height > 0.0 or jump_velocity > 0.0:
        jump_height += jump_velocity * delta
        jump_velocity -= GRAVITY * delta
        if jump_height <= 0.0:
            jump_height = 0.0
            jump_velocity = 0.0

    var using := Input.is_key_pressed(KEY_E) or _has_control("use")
    if using and not use_was_down and jump_height <= 0.0:
        if player_defeated:
            _restart_encounter()
        elif _near_door():
            indoors = not indoors
            _pause_farm_audio(indoors)
            witch_position = enter_spawn if indoors else exit_spawn
            spells.clear()
            if indoors:
                hp = mini(100, hp + 35)
    use_was_down = using
    cast_cooldown = maxf(0.0, cast_cooldown - delta)
    cast_flash = maxf(0.0, cast_flash - delta)
    cast_anim_timer = maxf(0.0, cast_anim_timer - delta)
    # Spawn the projectile at the actual hand-strike frame, not when the book first opens.
    if cast_spell_pending and cast_anim_timer <= CAST_ANIM_DURATION - CAST_RELEASE_TIME:
        cast_spell_pending = false
        spells.append({"x": witch_position.x + facing * 42.0, "depth": witch_position.y, "dir": facing, "altitude": jump_height})
    player_hurt_timer = maxf(0.0, player_hurt_timer - delta)
    slime_hit_timer = maxf(0.0, slime_hit_timer - delta)
    slime_attack_timer = maxf(0.0, slime_attack_timer - delta)
    victory_timer = maxf(0.0, victory_timer - delta)
    respawn_hint = maxf(0.0, respawn_hint - delta)
    if not indoors and slime_alive and not player_defeated:
        _update_slime(delta)
    if not player_defeated and (Input.is_key_pressed(KEY_J) or _has_control("cast")) and cast_cooldown <= 0.0:
        _cast()

    for i in range(spells.size() - 1, -1, -1):
        var spell := spells[i]
        spell["x"] = float(spell["x"]) + float(spell["dir"]) * CAST_SPEED * delta
        if not indoors and slime_alive and absf(float(spell["x"]) - slime_position.x) < 40.0 and absf(float(spell["depth"]) - slime_position.y) < CAST_RANGE_Y:
            slime_hp -= 1
            slime_hit_timer = 0.16
            slime_attack_timer = maxf(slime_attack_timer, 0.35)
            slime_position.x = clampf(slime_position.x + float(spell["dir"]) * 24.0, MIN_X, MAX_X)
            spells.remove_at(i)
            if slime_hp <= 0:
                slime_alive = false
                victory_timer = 2.4
                xp += 25
                if xp >= level * 50:
                    xp -= level * 50
                    level += 1
            continue
        if float(spell["x"]) < -30.0 or float(spell["x"]) > (VIEW_W if indoors else FARM_SIZE.x) + 30.0:
            spells.remove_at(i)

    var next_state := "cast" if cast_anim_timer > 0.0 else ("jump" if jump_height > 0.0 or jump_velocity > 0.0 else ("walk" if moving else "idle"))
    if next_state != anim_state:
        anim_state = next_state
        anim_clock = 0.0
    else:
        anim_clock += delta
    _update_farm_view()
    queue_redraw()

func _update_slime(delta: float) -> void:
    # The slime navigates across the same 2.5D ground plane as the witch.
    var separation := witch_position - slime_position
    if separation.length() < SLIME_CHASE_RANGE and separation.length() > 50.0:
        slime_position += separation.normalized() * SLIME_SPEED * delta
        slime_position.x = clampf(slime_position.x, MIN_X, MAX_X)
        slime_position.y = clampf(slime_position.y, MIN_Y, MAX_Y)
        slime_walk_clock += delta * 9.0
    if absf(separation.x) < 49.0 and absf(separation.y) < 38.0 and jump_height < 30.0 and slime_attack_timer <= 0.0 and player_hurt_timer <= 0.0:
        hp = maxi(0, hp - ENEMY_TOUCH_DAMAGE)
        player_hurt_timer = PLAYER_INVULNERABLE_TIME
        slime_attack_timer = ENEMY_ATTACK_COOLDOWN
        var push_direction := 1.0 if separation.x >= 0.0 else -1.0
        witch_position.x = clampf(witch_position.x + push_direction * 28.0, MIN_X, MAX_X)
        if hp <= 0:
            player_defeated = true
            respawn_hint = 3.0

func _restart_encounter() -> void:
    # Respawn at the cottage; XP is retained as this is a small gameplay prototype.
    hp = 100
    player_defeated = false
    indoors = false
    witch_position = FARM_START
    jump_height = 0.0
    jump_velocity = 0.0
    slime_position = Vector2(960.0, 548.0)
    slime_hp = 3
    slime_alive = false
    slime_attack_timer = 0.9
    player_hurt_timer = 0.0
    cast_anim_timer = 0.0
    cast_spell_pending = false
    spells.clear()
    victory_timer = 0.0

func _cast() -> void:
    cast_cooldown = CAST_ANIM_DURATION
    cast_flash = 0.2
    cast_anim_timer = CAST_ANIM_DURATION
    cast_spell_pending = true

func _has_control(control: String) -> bool:
    if mouse_control == control:
        return true
    return touches.values().has(control)

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            touches[event.index] = _control_at(event.position)
        else:
            touches.erase(event.index)
    elif event is InputEventScreenDrag:
        touches[event.index] = _control_at(event.position)
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        mouse_control = _control_at(event.position) if event.pressed else ""
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
        mouse_control = _control_at(event.position)

func _control_at(point: Vector2) -> String:
    # Button areas are in viewport coordinates.
    if point.distance_to(Vector2(160, 510)) < 58.0:
        return "up"
    if point.distance_to(Vector2(160, 656)) < 58.0:
        return "down"
    if point.distance_to(Vector2(80, 583)) < 58.0:
        return "left"
    if point.distance_to(Vector2(240, 583)) < 58.0:
        return "right"
    if point.distance_to(Vector2(1000, 625)) < 72.0:
        return "jump"
    if point.distance_to(Vector2(1100, 486)) < 50.0:
        return "use"
    if point.distance_to(Vector2(1170, 625)) < 72.0:
        return "cast"
    return ""

func _update_farm_view() -> void:
    $Farm.visible = not indoors
    if indoors:
        $Camera.position = Vector2.ZERO
        return
    var frame_size := get_viewport_rect().size
    var anchor := frame_size * Vector2(0.5, 0.78)
    $Camera.position = (witch_position - anchor).clamp(Vector2.ZERO, Vector2(maxf(FARM_SIZE.x - frame_size.x, 0.0), maxf(FARM_SIZE.y - frame_size.y, 0.0)))
    $Farm.material.set_shader_parameter("wind_seconds", elapsed)

func _draw_fireflies() -> void:
    for i in range(9):
        var seed_angle := i * 2.39996
        var phase := elapsed * (0.43 + 0.047 * i) + seed_angle
        var offset := Vector2(cos(phase) * (28.0 + 7.0 * i), sin(phase * 1.37) * (15.0 + 3.2 * i))
        offset += Vector2(sin(phase * 2.1) * 11.0, 22.0 + cos(phase * 0.7) * 17.0)
        var point := LANTERN + offset
        var intensity := smoothstep(-0.7, 0.85, sin(elapsed * (1.1 + 0.08 * i) + seed_angle))
        draw_circle(point, 5.5, Color(0.96, 0.86, 0.36, intensity * 0.14))
        draw_circle(point, 1.8, Color(1.0, 0.95, 0.56, intensity))

func _draw() -> void:
    var font := ThemeDB.fallback_font
    if indoors:
        _draw_interior()
    else:
        _draw_fireflies()

    # Draw characters in order of their ground Y (pseudo-depth sorting).
    if not indoors and slime_alive and slime_position.y <= witch_position.y:
        _draw_slime()
    _draw_witch()
    if not indoors and slime_alive and slime_position.y > witch_position.y:
        _draw_slime()

    for spell in spells:
        var pos := Vector2(float(spell["x"]), float(spell["depth"]) - float(spell["altitude"]) - 87.0)
        draw_circle(pos, 25, Color(0.23, 0.98, 0.53, 0.27))
        draw_circle(pos, 15, Color("#84f994"))
        draw_circle(pos + Vector2(-5, -5), 6, Color("#eeffd0"))

    if _near_door() and jump_height <= 0.0:
        draw_string(font, witch_position + Vector2(-80, -205), "E / USE: %s" % ("EXIT" if indoors else "ENTER"), HORIZONTAL_ALIGNMENT_LEFT, 190, 20, Color("#ffe1a2"))
    draw_set_transform($Camera.position)

    # Bold inked comic interface. Portrait is cropped from the new idle PNG atlas.
    draw_rect(Rect2(10, 13, 410, 101), Color(0.025, 0.035, 0.075, 0.84))
    draw_rect(Rect2(11, 14, 408, 2), Color("#bd9974"))
    if hero_ready:
        draw_texture_rect_region(hero_idle, Rect2(16, 17, 90, 91), Rect2(88, 75, 208, 210))
    else:
        draw_texture_rect_region(WITCH_IDLE_ATLAS, Rect2(16, 17, 90, 91), Rect2(180, 10, 170, 180))
    draw_rect(Rect2(105, 18, 303, 33), Color(0.035, 0.04, 0.08, 0.68))
    draw_string(font, Vector2(119, 43), ("%s   LVL %d" % ["SCARECROW" if hero_ready else "WITCH", level]), HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#ffe0b0"))
    draw_rect(Rect2(119, 57, 278, 18), Color("#221c31"))
    draw_rect(Rect2(122, 60, float(hp) / 100.0 * 272.0, 12), Color("#ea4967"))
    draw_string(font, Vector2(351, 70), "%d HP" % hp, HORIZONTAL_ALIGNMENT_RIGHT, -1, 17, Color.WHITE)
    draw_rect(Rect2(119, 82, 278, 11), Color("#182f4a"))
    draw_rect(Rect2(121, 84, clampf(float(xp) / maxf(50.0, float(level * 50)), 0.0, 1.0) * 273.0, 7), Color("#51aee0"))
    draw_string(font, Vector2(119, 109), "XP %d   %s" % [xp, "HOME" if indoors else "FARM"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#d9e8ef"))
    if victory_timer > 0.0 and not indoors:
        draw_string(font, Vector2(465, 230), "VICTORY! +25 XP", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#ffe2a1"))
    if player_defeated:
        draw_rect(Rect2(365, 275, 552, 140), Color(0.08, 0.04, 0.09, 0.82))
        draw_string(font, Vector2(465, 335), "YOU WERE DEFEATED", HORIZONTAL_ALIGNMENT_LEFT, 400, 32, Color("#ffc8ca"))
        draw_string(font, Vector2(480, 386), "PRESS USE TO TRY AGAIN", HORIZONTAL_ALIGNMENT_LEFT, 360, 21, Color.WHITE)
    draw_rect(Rect2(530, 19, 735, 32), Color(0.025, 0.032, 0.079, 0.65))
    draw_string(font, Vector2(548, 41), "WASD: MOVE      G: JUMP      J: CAST      E: USE", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#ffe5bf"))

    _draw_button(Vector2(160, 510), "UP", "up", 50)
    _draw_button(Vector2(160, 656), "DOWN", "down", 50)
    _draw_button(Vector2(80, 583), "LEFT", "left", 50)
    _draw_button(Vector2(240, 583), "RIGHT", "right", 50)
    _draw_button(Vector2(1000, 625), "JUMP", "jump", 64)
    _draw_button(Vector2(1170, 625), "CAST", "cast", 64)
    _draw_button(Vector2(1100, 486), "RETRY" if player_defeated else "USE", "use", 46)

func _draw_witch() -> void:
    # High-resolution 4x4 PNG atlases. Every animation frame is 512x512.
    # Screen translation is ONLY the game's ground position, not the GIF's background.
    draw_ground_ellipse(witch_position + Vector2(0.0, 2.0), 46.0, 12.0, Color(0.07, 0.08, 0.11, 0.42))
    if hero_ready:
        _draw_scarecrow_sprite()
        return
    var atlas: Texture2D = WITCH_IDLE_ATLAS
    var frame_index := 0
    match anim_state:
        "walk":
            atlas = WITCH_WALK_ATLAS
            frame_index = int(anim_clock / WALK_FRAME_TIME) % 16
        "cast":
            atlas = WITCH_ATTACK_ATLAS
            var remaining_ms := clampf((CAST_ANIM_DURATION - cast_anim_timer) * 1000.0, 0.0, 1479.0)
            for i in range(ATTACK_FRAME_MS.size()):
                var duration_ms := float(ATTACK_FRAME_MS[i])
                if remaining_ms < duration_ms:
                    frame_index = i
                    break
                remaining_ms -= duration_ms
        "jump":
            # Until a jump animation is drawn, reuse the SAME witch rather than
            # suddenly switching to the old, differently dressed character.
            frame_index = 0
        _:
            frame_index = int(anim_clock / IDLE_FRAME_TIME) % 16

    var screen_pos := witch_position + Vector2(0.0, -jump_height)
    if player_hurt_timer > 0.0 and int(elapsed * 18.0) % 2 == 0:
        return
    var sprite_size := Vector2(232.0, 224.0)
    var atlas_col := frame_index % 4
    var atlas_row := int(frame_index / 4)
    var source_rect := Rect2(float(atlas_col) * FRAME_EDGE, float(atlas_row) * FRAME_EDGE, FRAME_EDGE, FRAME_EDGE)
    draw_set_transform(screen_pos, 0.0, Vector2(float(facing), 1.0))
    draw_texture_rect_region(atlas, Rect2(-sprite_size.x * 0.5, -sprite_size.y, sprite_size.x, sprite_size.y), source_rect)
    draw_set_transform(Vector2.ZERO)
    # The gold magical light is already painted into the attack frames.
    # The old green staff-glow would obscure the chained grimoire.

func _draw_scarecrow_sprite() -> void:
    if player_hurt_timer > 0.0 and int(elapsed * 18.0) % 2 == 0:
        return
    var atlas: Texture2D = hero_idle
    var index := int(anim_clock / IDLE_FRAME_TIME) % 16
    if jump_height > 0.0 or jump_velocity > 0.0:
        atlas = hero_jump
        var phase := clampf((JUMP_SPEED - jump_velocity) / (2.0 * JUMP_SPEED), 0.0, 0.999)
        index = mini(11, int(phase * 12.0))
    elif moving:
        atlas = hero_walk
        index = int(anim_clock / WALK_FRAME_TIME) % 16
    var size := Vector2(224.0, 224.0)
    var source := Rect2(float(index % 4) * HERO_EDGE, float(int(index / 4)) * HERO_EDGE, HERO_EDGE, HERO_EDGE)
    draw_set_transform(witch_position + Vector2(0.0, -jump_height), 0.0, Vector2(float(facing), 1.0))
    draw_texture_rect_region(atlas, Rect2(-size.x * 0.5, -size.y + 14.0 * size.y / HERO_EDGE, size.x, size.y), source)
    draw_set_transform(Vector2.ZERO)

func draw_ground_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
    draw_set_transform(center, 0, Vector2(rx / ry, 1.0))
    draw_circle(Vector2.ZERO, ry, color)
    draw_set_transform(Vector2.ZERO)

func _draw_slime() -> void:
    # Jade slime uses ink outlines and saturated comic highlights.
    draw_ground_ellipse(slime_position + Vector2(0.0, 3.0), 47.0, 11.0, Color(0.0, 0.04, 0.09, 0.53))
    var bounce := absf(sin(slime_walk_clock)) * 8.0
    var jelly := Color("#afff82") if slime_hit_timer > 0.0 else Color("#449b6e")
    var centre := slime_position + Vector2(0.0, -27.0 - bounce)
    draw_set_transform(centre, 0.0, Vector2(1.0 + bounce / 75.0, 1.0 - bounce / 95.0))
    draw_circle(Vector2.ZERO, 36.0, Color("#172a35"))
    draw_circle(Vector2.ZERO, 31.5, jelly)
    draw_rect(Rect2(-31.0, -2.0, 62.0, 26.0), jelly)
    draw_circle(Vector2(-10.0, -10.0), 5.5, Color("#fff4a1"))
    draw_circle(Vector2(12.0, -10.0), 5.5, Color("#fff4a1"))
    draw_circle(Vector2(-9.0, -10.0), 2.3, Color("#172a35"))
    draw_circle(Vector2(13.0, -10.0), 2.3, Color("#172a35"))
    draw_arc(Vector2(-10.0, -19.0), 13.0, PI * 1.18, TAU * 0.98, 17, Color("#a4f49b"), 3.5)
    draw_set_transform(Vector2.ZERO)
    draw_rect(Rect2(slime_position.x - 38.0, slime_position.y - 87.0 - bounce, 76.0, 8.0), Color("#15202c"))
    draw_rect(Rect2(slime_position.x - 36.0, slime_position.y - 85.0 - bounce, float(slime_hp) / 3.0 * 72.0, 5.0), Color("#e66d83"))

func _draw_button(center: Vector2, caption: String, control: String, radius: float) -> void:
    var active := _has_control(control)
    var tint := Color(0.17, 0.18, 0.33, 0.94) if active else Color(0.025, 0.040, 0.092, 0.80)
    draw_circle(center, radius + 3.0, Color(0.015, 0.024, 0.056, 0.83))
    draw_circle(center, radius, tint)
    draw_arc(center, radius - 1.0, 0.0, TAU, 40, Color("#e7c58c"), 2.8)
    draw_arc(center, radius - 6.0, 0.0, TAU, 40, Color(0.91, 0.76, 0.49, 0.25), 1.3)
    var font := ThemeDB.fallback_font
    draw_string(font, center + Vector2(-radius + 5.0, 7.0), caption, HORIZONTAL_ALIGNMENT_CENTER, (radius - 5.0) * 2.0, 19, Color("#ffe7bf"))

func _near_door() -> bool:
    var target := exit_pos if indoors else door_pos
    return absf(witch_position.x - target.x) < 90.0 and absf(witch_position.y - target.y) < 73.0

func _warm_glow(pos: Vector2, radius: float, alpha: float) -> void:
    for i in range(5, 0, -1):
        var t := float(i) / 5.0
        draw_circle(pos, radius * t, Color(1.0, 0.62, 0.26, alpha * (1.0 - t) * 0.55))

func _draw_interior() -> void:
    draw_texture_rect(INTERIOR_ART, Rect2(0.0, 0.0, VIEW_W, VIEW_H), false)
