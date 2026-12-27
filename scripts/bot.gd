extends CharacterBody3D
## An AI monkey. Wanders the beach, swims, jumps small obstacles, follows you when asked and
## chats back through chat_ai.gd (Claude) with a speech bubble + a low male voice.

const AvatarScript = preload("res://scripts/avatar.gd")
const SKIN := "res://assets/character/monke_normal.glb"

const GRAVITY := 9.8
const WALK_SPEED := 3.2
const FOLLOW_SPEED := 4.4
const SWIM_SPEED := 1.8
const HEAD_H := 1.0                      # head height above the feet

# ---- set by main.gd -----------------------------------------------------------------------
var bot_name := "Bot"
var persona := ""
var pitch := 0.8
var fur_color := Color(0.9, 0.5, 0.2)
var water_level := -1.0e9
var land_aabb := AABB()
var player = null                        # player.gd instance
var chat_ai = null                       # chat_ai.gd instance

# ---- chat ---------------------------------------------------------------------------------
var history: Array = []
var last_reply := ""

var avatar = null
var bubble: Label3D = null
var yaw := 0.0
var mode := "wander"                     # wander | follow
var target := Vector3.ZERO
var has_target := false
var wait_t := 0.0
var chat_t := 0.0
var bubble_t := 0.0
var jump_cd := 0.0
var stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _phase := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
    _rng.randomize()
    collision_layer = 4
    collision_mask = 1
    floor_snap_length = 0.4
    floor_max_angle = deg_to_rad(50.0)

    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.25
    cap.height = 1.1
    cs.shape = cap
    cs.position = Vector3(0.0, 0.55, 0.0)
    add_child(cs)

    avatar = AvatarScript.new()
    avatar.top_level = true
    add_child(avatar)
    avatar.load_skin(load(SKIN), fur_color)
    avatar.set_player_name(bot_name)

    bubble = Label3D.new()
    bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    bubble.font_size = 40
    bubble.pixel_size = 0.0028
    bubble.width = 520.0
    bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    bubble.outline_size = 12
    bubble.modulate = Color(1.0, 1.0, 0.8)
    bubble.position = Vector3(0.0, 2.05, 0.0)
    bubble.visible = false
    add_child(bubble)

    yaw = _rng.randf() * TAU
    _last_pos = global_position
    wait_t = _rng.randf_range(0.5, 2.5)

# ---- talking ------------------------------------------------------------------------------
func hear(user_text: String, action: String) -> void:
    chat_t = 8.0
    if action == "follow":
        mode = "follow"
    elif action == "bye":
        mode = "wander"
        has_target = false
        wait_t = 1.0
    last_reply = "..."
    _show_bubble("...", 3.0)
    if chat_ai != null:
        chat_ai.ask(self, user_text)

func receive_reply(text: String, from_ai: bool, user_text: String = "") -> void:
    last_reply = text
    chat_t = maxf(chat_t, 6.0)
    _show_bubble(text, 5.0 + text.length() * 0.06)
    if chat_ai != null:
        chat_ai.speak(text, pitch)
    if from_ai:
        history.append({"role": "user", "content": user_text})
        history.append({"role": "assistant", "content": text})
        while history.size() > 10:
            history.pop_front()
            history.pop_front()

func _show_bubble(text: String, seconds: float) -> void:
    bubble.text = text
    bubble.visible = true
    bubble_t = seconds

# ---- movement -----------------------------------------------------------------------------
func _player_pos() -> Vector3:
    if player != null and is_instance_valid(player):
        return player.get_head_world()
    return global_position

func _flat(v: Vector3) -> Vector3:
    return Vector3(v.x, 0.0, v.z)

func _pick_target() -> void:
    if land_aabb.size == Vector3.ZERO:
        return
    var space := get_world_3d().direct_space_state
    var allow_swim: bool = _rng.randf() < 0.25
    for attempt in 10:
        var x: float = _rng.randf_range(land_aabb.position.x, land_aabb.end.x)
        var z: float = _rng.randf_range(land_aabb.position.z, land_aabb.end.z)
        var q := PhysicsRayQueryParameters3D.create(
            Vector3(x, water_level + 25.0, z), Vector3(x, water_level - 6.0, z), 1)
        var r: Dictionary = space.intersect_ray(q)
        if r.is_empty():
            continue
        var y: float = r["position"].y
        var dry: bool = y > water_level + 0.4 and r["normal"].y > 0.7
        var shallow: bool = allow_swim and y < water_level - 0.5 and y > water_level - 5.0
        if dry or shallow:
            target = r["position"]
            has_target = true
            return

func _physics_process(delta: float) -> void:
    jump_cd = maxf(0.0, jump_cd - delta)
    chat_t = maxf(0.0, chat_t - delta)
    var swimming: bool = global_position.y + 0.5 < water_level
    var p: Vector3 = _player_pos()

    var want_dir := Vector3.ZERO
    var face_dir := Vector3.ZERO
    var speed: float = WALK_SPEED

    if chat_t > 0.0:                                   # chatting: stop and face the player
        face_dir = _flat(p - global_position)
    elif mode == "follow":
        var to: Vector3 = _flat(p - global_position)
        speed = FOLLOW_SPEED
        if to.length() > 2.5:
            want_dir = to.normalized()
        else:
            face_dir = to
    else:
        if wait_t > 0.0:
            wait_t -= delta
        else:
            if not has_target:
                _pick_target()
            if has_target:
                var to2: Vector3 = _flat(target - global_position)
                if to2.length() < 1.2:
                    has_target = false
                    wait_t = _rng.randf_range(1.0, 4.0)
                else:
                    want_dir = to2.normalized()
    if swimming:
        speed = SWIM_SPEED

    var tv: Vector3 = want_dir * speed
    var k: float = 1.0 - exp(-8.0 * delta)
    velocity.x = lerpf(velocity.x, tv.x, k)
    velocity.z = lerpf(velocity.z, tv.z, k)

    if swimming:
        var float_target: float = clampf((water_level - (global_position.y + HEAD_H)) * 2.0, -1.0, 2.0)
        velocity.y = lerpf(velocity.y, float_target, 1.0 - exp(-4.0 * delta))
    else:
        velocity.y -= GRAVITY * delta

    if want_dir.length() > 0.01:
        yaw = lerp_angle(yaw, atan2(-want_dir.x, -want_dir.z), 1.0 - exp(-8.0 * delta))
    elif face_dir.length() > 0.1:
        yaw = lerp_angle(yaw, atan2(-face_dir.x, -face_dir.z), 1.0 - exp(-6.0 * delta))

    move_and_slide()

    # Hop over small obstacles.
    if is_on_floor() and jump_cd <= 0.0 and want_dir.length() > 0.01:
        for i in get_slide_collision_count():
            if get_slide_collision(i).get_normal().y < 0.3:
                velocity.y = 5.0
                jump_cd = 0.8
                break

    # Not getting anywhere? Choose another destination.
    stuck_t += delta
    if stuck_t > 1.5:
        if has_target and chat_t <= 0.0 and _flat(global_position - _last_pos).length() < 0.4:
            has_target = false
        _last_pos = global_position
        stuck_t = 0.0

    # Safety net: fell out of the world -> come back next to the player.
    if global_position.y < -60.0:
        global_position = p + Vector3(2.0, 1.0, 2.0)
        velocity = Vector3.ZERO

# ---- looks --------------------------------------------------------------------------------
func _process(delta: float) -> void:
    if bubble_t > 0.0:
        bubble_t -= delta
        if bubble_t <= 0.0:
            bubble.visible = false
    var speed: float = Vector2(velocity.x, velocity.z).length()
    _phase += delta * (2.0 + speed * 2.2)
    var swing: float = sin(_phase) * 0.22 * clampf(speed / 3.0, 0.0, 1.0)
    var b := Basis(Vector3.UP, yaw)
    var tilt := Basis(Vector3.RIGHT, deg_to_rad(-50.0))
    var head_pos: Vector3 = global_position + Vector3(0.0, HEAD_H, 0.0)
    var head_xf := Transform3D(b, head_pos)
    var l := Transform3D(b * tilt, head_pos + b * Vector3(-0.24, -0.52, -0.22 + swing))
    var r := Transform3D(b * tilt, head_pos + b * Vector3(0.24, -0.52, -0.22 - swing))
    avatar.apply_pose(delta, head_xf, l, r, 1.0)
