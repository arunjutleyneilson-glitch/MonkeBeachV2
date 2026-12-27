extends Node3D
## "Say something" panel for talking to the bots. Same look/feel as the mod menu:
## hovers above the left hand, poke buttons with the right fingertip.

signal phrase_chosen(index: int)

const PHRASES := [
    {"text": "Hey, how's it going?", "action": "chat"},
    {"text": "Tell me a joke", "action": "chat"},
    {"text": "What's your name?", "action": "chat"},
    {"text": "Follow me!", "action": "follow"},
    {"text": "Bye!", "action": "bye"},
]

const PANEL_W := 0.44
const PANEL_H := 0.46
const BTN_W := 0.40
const BTN_H := 0.05
const ROW_TOP := 0.115
const ROW_STEP := 0.062

const COL_PANEL := Color(0.04, 0.04, 0.06)
const COL_TRIM := Color(0.20, 0.70, 0.85)
const COL_BTN := Color(0.18, 0.18, 0.21)
const COL_HOVER := Color(0.30, 0.30, 0.36)
const COL_FLASH := Color(0.15, 0.55, 0.30)

var _mats: Array = []
var _inside: Array = []
var _cooldown := 0.0
var _flash := 0.0
var _flash_i := -1
var cursor: MeshInstance3D = null
var title: Label3D = null
var reply: Label3D = null

func _ready() -> void:
    for p in PHRASES:
        _inside.append(false)

    var trim := _box(Vector3(PANEL_W + 0.012, PANEL_H + 0.012, 0.008), COL_TRIM)
    trim.position = Vector3(0.0, 0.0, -0.004)
    add_child(trim)
    add_child(_box(Vector3(PANEL_W, PANEL_H, 0.010), COL_PANEL))

    title = _label("Talking to: -", Vector3(0.0, 0.198, 0.0125), 52, 0.0005, Color(0.55, 0.9, 1.0))
    add_child(title)
    reply = _label("", Vector3(0.0, -0.195, 0.0125), 34, 0.00062, Color(0.95, 0.95, 0.80))
    reply.width = 620.0
    reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    add_child(reply)

    for i in PHRASES.size():
        var b := _box(Vector3(BTN_W, BTN_H, 0.012), COL_BTN)
        b.position = Vector3(0.0, _row_y(i), 0.011)
        add_child(b)
        _mats.append(b.material_override)
        add_child(_label(PHRASES[i]["text"], Vector3(0.0, _row_y(i), 0.0185), 46, 0.0005, Color.WHITE))

    cursor = MeshInstance3D.new()
    var sm := SphereMesh.new()
    sm.radius = 0.012
    sm.height = 0.024
    sm.radial_segments = 8
    sm.rings = 4
    cursor.mesh = sm
    cursor.material_override = _mat(Color(1.0, 1.0, 1.0))
    cursor.top_level = true
    add_child(cursor)

    set_open(false)

func _row_y(i: int) -> float:
    return ROW_TOP - float(i) * ROW_STEP

func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.albedo_color = c
    return m

func _box(size: Vector3, c: Color) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = _mat(c)
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return mi

func _label(text: String, pos: Vector3, font_size: int, pixel: float, c: Color) -> Label3D:
    var l := Label3D.new()
    l.text = text
    l.font_size = font_size
    l.pixel_size = pixel
    l.modulate = c
    l.outline_size = 0
    l.position = pos
    l.shaded = false
    return l

func set_open(v: bool) -> void:
    visible = v
    if cursor != null:
        cursor.visible = v

func is_open() -> bool:
    return visible

func set_bot_name(n: String) -> void:
    title.text = "Talking to: " + n

func set_reply(t: String) -> void:
    if reply != null and reply.text != t:
        reply.text = t

func _refresh(hover: int) -> void:
    for i in PHRASES.size():
        var c: Color = COL_BTN
        if i == _flash_i and _flash > 0.0:
            c = COL_FLASH
        elif i == hover:
            c = COL_HOVER
        (_mats[i] as StandardMaterial3D).albedo_color = c

func update_poke(tip_world: Vector3, delta: float) -> void:
    if not visible:
        return
    _cooldown = maxf(0.0, _cooldown - delta)
    _flash = maxf(0.0, _flash - delta)
    cursor.global_position = tip_world
    var local: Vector3 = global_transform.affine_inverse() * tip_world
    var hover := -1
    for i in PHRASES.size():
        var in_rect: bool = absf(local.x) < BTN_W * 0.5 and absf(local.y - _row_y(i)) < BTN_H * 0.5
        var near: bool = in_rect and local.z > -0.05 and local.z < 0.10
        var pressed: bool = in_rect and local.z > -0.05 and local.z < 0.04
        if near:
            hover = i
        if pressed and not _inside[i] and _cooldown <= 0.0:
            _cooldown = 0.6
            _flash = 0.25
            _flash_i = i
            phrase_chosen.emit(i)
        _inside[i] = pressed
    _refresh(hover)
