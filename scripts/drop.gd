extends Node3D
## Liegengelassener Gegenstand (Beute von Gegnern, Holz vom Baum, Stein vom Fels ...).
## Fällt auf den Boden, schwebt und dreht sich; läuft man nah heran, fliegt er zu einem und kommt ins Inventar.
## Das Bild ist dasselbe Symbol wie im Inventar. Nach 5 Minuten verschwindet er.
## Mehrspieler: jeder sieht ihn; wer ihn aufhebt, meldet es, dann verschwindet er bei allen.

const LIFETIME := 300.0
const MAGNET := 2.2
const TAKE := 0.7

static var icons := {}   # Gegenstand -> Bild (einmal gezeichnet)

var uid := 0
var item := "wood"
var amount := 1
var wear := 0.0   # Werkzeug: schon verbrauchte Einsätze (bleibt beim Weitergeben erhalten)
var vel := Vector3.ZERO
var ground_y := -INF
var age := 0.0
var landed := false
var taken := false
var hold := false   # weggeworfen: erst nach dem Weggehen wieder einsammelbar
var sprite: Sprite3D
var _ground_at := Vector2.INF


func _ready() -> void:
	add_to_group("drops")
	sprite = Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = 0.0065
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.position.y = 0.3
	sprite.visibility_range_end = 60.0
	add_child(sprite)
	if amount > 1:
		var l := Label3D.new()
		l.text = "×%d" % amount
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 40
		l.pixel_size = 0.004
		l.outline_size = 10
		l.position = Vector3(0.18, 0.12, 0)
		l.visibility_range_end = 14.0
		sprite.add_child(l)
	_set_icon()


func _set_icon() -> void:
	if icons.has(item):
		sprite.texture = icons[item]
		return
	var w := get_parent()
	var hud = w.player.hud if w and w.get("player") and w.player.get("hud") else null
	if hud == null:
		return
	# Symbol einmal in ein kleines Bild zeichnen (wie im Inventar) und für alle Drops merken
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Control.new()
	c.position = Vector2(8, 8)
	c.size = Vector2(48, 48)
	if item == "gold":
		c.draw.connect(func(): _draw_coins(c))
	else:
		c.draw.connect(hud._draw_icon.bind(c, item))
	vp.add_child(c)
	add_child(vp)
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if not icons.has(item):
		icons[item] = ImageTexture.create_from_image(img)
	if is_instance_valid(sprite):
		sprite.texture = icons[item]


static func _draw_coins(c: Control) -> void:
	for p in [Vector2(16, 34), Vector2(30, 30), Vector2(22, 20)]:
		c.draw_circle(p, 10, Color(0.6, 0.42, 0.08))
		c.draw_circle(p, 8, Color(1, 0.8, 0.2))
		c.draw_circle(p - Vector2(2, 2), 3, Color(1, 0.95, 0.6))


func _find_ground() -> void:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * 40.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	ground_y = hit.position.y if not hit.is_empty() else global_position.y - 40.0
	_ground_at = Vector2(global_position.x, global_position.z)


func _physics_process(delta: float) -> void:
	if taken:
		return
	age += delta
	if age > LIFETIME:
		queue_free()
		return
	var p = get_parent().get("player")
	if p and is_instance_valid(p) and p.hp > 0 and p.get("downed") <= 0.0 and not p.get("game_ended"):
		var to: Vector3 = p.global_position + Vector3.UP * 0.6 - global_position
		if hold and to.length() > MAGNET + 0.8:
			hold = false
		if not hold and to.length() < MAGNET and age > 0.5 and (item == "gold" or Game.has_room(item)):
			global_position += to.normalized() * minf(to.length(), (6.0 + age) * delta)
			if to.length() < TAKE:
				_take()
			return
	if not landed:
		if _ground_at.distance_to(Vector2(global_position.x, global_position.z)) > 0.4:
			_find_ground()
		vel.y -= 18.0 * delta
		global_position += vel * delta
		if global_position.y <= ground_y:
			global_position.y = ground_y
			if absf(vel.y) > 3.0:   # kleiner Hüpfer
				vel = Vector3(vel.x * 0.4, -vel.y * 0.3, vel.z * 0.4)
			else:
				landed = true
	elif Engine.get_physics_frames() % 3 == uid % 3:
		_float(delta * 3.0)
	sprite.position.y = 0.3 + sin(age * 2.5 + uid) * 0.06


## Beute im Wasser schwimmt oben und treibt mit dem Bach, bis sie ans Ufer stößt.
func _float(delta: float) -> void:
	var w := get_parent()
	if w.get("water_fx") == null:
		return
	var p := global_position
	var wl: float = w.water_level(p.x, p.z)
	if wl < p.y - 0.4 and p.y > ground_y + 0.05:   # abgetrieben oder Wasser weg: fällt wieder
		landed = false
		vel = Vector3.ZERO
		_find_ground()
	elif wl > ground_y + 0.1:
		global_position.y = move_toward(p.y, wl - 0.1, 1.5 * delta)
		var to: Vector3 = p + w.water_fx.flow(p) * delta
		var g: float = w.ground_y(to.x, to.z)
		if g < wl - 0.1 and w.water_level(to.x, to.z) > wl - 1.5:
			global_position.x = to.x
			global_position.z = to.z
			ground_y = g


func _take() -> void:
	taken = true
	if item == "gold":
		Game.add_money(amount)
		Game.notify("+%d gold" % amount)
	else:
		var before := Game.count(item)
		Game.add_item(item, amount)
		if wear > 0.0 and Game.count(item) > before:
			Game.unpack_wear(item, wear)
			Game.hotbar_changed.emit()
		Sfx.ui("pickup", -8.0)
		Game.notify("+%d %s" % [amount, Game.item_name(item)])
	var w := get_parent()
	if w and w.has_method("net_send"):
		w.net_send("dpick", [uid])
	queue_free()
