extends Node
## Steckt in irgendeiner Bewegung eine Hand in einem Gegenstand, knickt ein Handgelenk zu weit, kommt eine Hand nicht an ihren Griff?
## Schreibt Hände und Gegenstände je Stellung nach SHOT_DIR/haende.bin + .json; Auswertung: tools/check_hands.py. NUR=axe,bow (sonst alle)
var main: Node3D
var p
var sk: Skeleton3D
var mi: MeshInstance3D
var out: FileAccess
var hands: Array = []
var idx := []
var pose := []      # fertige Knochen, vom Skelett gemeldet
var part := PackedInt32Array()   # je Punkt: 1 Hand R, 2 Hand L, 3 Unterarm R, 4 Unterarm L
var arr: Array
var bind_b := PackedInt32Array()


func _use(m: MeshInstance3D, s: Skeleton3D, names: Dictionary) -> void:
	if sk and sk.skeleton_updated.is_connected(_grab):
		sk.skeleton_updated.disconnect(_grab)
	mi = m
	sk = s
	arr = mi.mesh.surface_get_arrays(0)
	bind_b.resize(mi.skin.get_bind_count())
	for i in mi.skin.get_bind_count():
		var n := mi.skin.get_bind_name(i)
		bind_b[i] = sk.find_bone(n) if n != "" else mi.skin.get_bind_bone(i)
	var nv: int = arr[Mesh.ARRAY_VERTEX].size()
	var per: int = arr[Mesh.ARRAY_BONES].size() / nv
	part.resize(nv)
	for v in nv:
		var best := 0
		for k in per:
			if arr[Mesh.ARRAY_WEIGHTS][v * per + k] > arr[Mesh.ARRAY_WEIGHTS][v * per + best]:
				best = k
		var b := bind_b[arr[Mesh.ARRAY_BONES][v * per + best]]
		var lab := 0
		while b >= 0 and lab == 0:   # Finger gehören zur Hand
			lab = names.get(sk.get_bone_name(b), 0)
			b = sk.get_bone_parent(b)
		part[v] = lab
	sk.skeleton_updated.connect(_grab)


func _grab() -> void:
	pose.clear()
	for b in sk.get_bone_count():
		pose.append(sk.get_bone_global_pose(b))


## grips: [rechts, links] oder null; things: Gegenstände
func _dump(name: String, things: Array, grips := [null, null]) -> void:
	for i in 2 if name.ends_with("-") else 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless" and not name.ends_with("-"):   # mit Fenster: Bild dazu
		var im := get_viewport().get_texture().get_image()
		im.resize(1280, 720)
		im.save_jpg(OS.get_environment("SHOT_DIR") + "/h_%s.jpg" % name.replace(" ", "_"), 0.88)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo = arr[Mesh.ARRAY_BONES]
	var we = arr[Mesh.ARRAY_WEIGHTS]
	var per: int = bo.size() / vs.size()
	var mats := []
	for i in bind_b.size():
		mats.append(sk.global_transform * pose[bind_b[i]] * mi.skin.get_bind_pose(i))
	var o := PackedVector3Array()
	var f := PackedInt32Array()
	var lab := PackedInt32Array()
	for h in hands:   # Hände mit Fingern
		var hm: MeshInstance3D = h.sk.find_children("*", "MeshInstance3D", true, false)[0]
		var ha: Array = hm.mesh.surface_get_arrays(0)
		var hv: PackedVector3Array = ha[Mesh.ARRAY_VERTEX]
		var hb = ha[Mesh.ARRAY_BONES]
		var hw = ha[Mesh.ARRAY_WEIGHTS]
		var hp: int = hb.size() / hv.size()
		var ms := []
		for i in hm.skin.get_bind_count():
			var bn := hm.skin.get_bind_name(i)
			ms.append(h.sk.global_transform * h.sk.get_bone_global_pose(h.sk.find_bone(bn) if bn != "" else hm.skin.get_bind_bone(i)) * hm.skin.get_bind_pose(i))
		var base := o.size()
		for v in hv.size():
			var q := Vector3.ZERO
			for k in hp:
				if hw[v * hp + k] > 0.0:
					q += ms[hb[v * hp + k]] * hv[v] * hw[v * hp + k]
			o.append(q)
			lab.append(2 if h.left else 1)
		for i in ha[Mesh.ARRAY_INDEX]:
			f.append(base + i)
	var map := PackedInt32Array()
	map.resize(vs.size())
	map.fill(-1)
	for v in vs.size():
		if part[v] < 3:
			continue
		var q := Vector3.ZERO
		for k in per:
			var w: float = we[v * per + k]
			if w > 0.0:
				q += mats[bo[v * per + k]] * vs[v] * w
		map[v] = o.size()
		o.append(q)
		lab.append(part[v])
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for t in range(0, ix.size(), 3):
		if map[ix[t]] >= 0 and map[ix[t + 1]] >= 0 and map[ix[t + 2]] >= 0:
			f.append_array([map[ix[t]], map[ix[t + 1]], map[ix[t + 2]]])
	var tv := PackedVector3Array()
	var names := []
	for th in things:
		for m: MeshInstance3D in th.find_children("*", "MeshInstance3D", true, false):
			if not m.is_visible_in_tree() or m.mesh == null:
				continue
			var mesh: Mesh = m.bake_mesh_from_current_blend_shape_mix() if m.mesh is ArrayMesh and m.get_blend_shape_count() > 0 else m.mesh
			var n0 := tv.size()
			for q in mesh.get_faces():
				tv.append(m.global_transform * q)
			names.append([String(m.name), n0 / 3, tv.size() / 3])
	var g := []
	for i in 2:
		if grips[i] != null:
			var x: Transform3D = grips[i].global_transform.orthonormalized()
			g.append([x.origin.x, x.origin.y, x.origin.z, x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z, x.basis.z.x, x.basis.z.y, x.basis.z.z])
		else:
			g.append(null)
	var arms := []
	for s in ["R", "L"]:
		var lo := {}
		for w in ["ha", "lo", "up"]:
			var x: Transform3D = sk.global_transform * pose[p_b[w + "." + s]]
			var r: Transform3D = sk.global_transform * p_g[w + "." + s]
			lo[w] = [_l(x.origin), _l(x.basis.x.normalized()), _l(x.basis.y.normalized()), _l(x.basis.z.normalized()), _l(r.basis.x.normalized()), _l(r.basis.y.normalized()), _l(r.basis.z.normalized()), _l(r.origin)]
		arms.append(lo)
	idx.append({"name": name, "at": out.get_position(), "v": o.size(), "f": f.size(), "t": tv.size(), "teile": names, "grips": g, "arms": arms})
	out.store_buffer(o.to_byte_array())
	out.store_buffer(lab.to_byte_array())
	out.store_buffer(f.to_byte_array())
	out.store_buffer(tv.to_byte_array())


var p_b := {}
var p_g := {}
func _l(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _bones(wp) -> void:
	p_b = {}
	for k in wp._r.b:
		p_b[k] = wp._r.b[k]
	p_g = wp._r.g


func _want(n: String) -> bool:
	var o := OS.get_environment("NUR").split(",", false)
	return o.is_empty() or n in o


func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	p = main.player
	Game.ui_open = false
	p.global_position = Vector3(3, main.h_at(3, 7) + 0.2, 7)
	p.cam.rotation.x = 0.0
	p.set_physics_process(false)
	p.attack_cd = 0.0 if OS.has_environment("LOCKER") else 1e9   # fester Griff wie im Schlag (LOCKER=1: wie im Stehen)
	var dir := OS.get_environment("SHOT_DIR")
	out = FileAccess.open(dir + "/haende.bin", FileAccess.WRITE)
	if OS.has_environment("SPAET"):   # späteres Aussehen
		Game.camp_level = 3
	var fig = p.body_fig
	await get_tree().process_frame
	_use(fig.body, fig._sk, {fig._sk.get_bone_name(fig.pose._r.b["ha.R"]): 1, fig._sk.get_bone_name(fig.pose._r.b["ha.L"]): 2, fig._sk.get_bone_name(fig.pose._r.b["lo.R"]): 3, fig._sk.get_bone_name(fig.pose._r.b["lo.L"]): 4})
	_bones(fig.pose)
	hands = fig.fingers
	var all: Array = p.tools.values() + [p.bow, p.xbow, p.ak]
	var hide := func(): for n in all: n.visible = false
	var done := {}
	for id: String in p.tools:
		var n: Node3D = p.tools[id]
		if not _want(id) or done.has(n) or (OS.get_environment("NUR") == "" and id in ["iron_axe", "wood_axe", "wood_pickaxe", "iron_pickaxe", "fine_rod", "wand_fire", "water_bucket", "pitch_bucket_full", "baked_potato", "cooked_fish", "cooked_meat", "mana_potion"]):
			continue
		done[n] = 1
		hide.call()
		n.visible = true
		if n.has_meta("sword"):
			var from: Array = p.SWORD_REST
			await _dump(id + " ruhe", [n], p.view_grips())
			if id == "iron_sword":
				for i in p.SWORD_CUT.size():
					for k in [0.5, 1.0]:
						p._sword_mix(k, from, p.SWORD_CUT[i][1], n)
						await _dump("%s hieb%d%s" % [id, i, "" if k == 1.0 else "-"], [n], p.view_grips())
					from = p.SWORD_CUT[i][1]
				p._sword_mix(1.0, from, p.SWORD_BLOCK, n)
				await _dump(id + " block", [n], p.view_grips())
				p._sword_mix(1.0, from, p.SWORD_REST, n)
				for up in 2:
					p.shield_view.visible = true
					p.shield_view.position = p.SHIELD_UP if up else p.SHIELD_POS
					p.shield_view.rotation = Vector3(0.05, -0.12, 0) if up else p.SHIELD_ROT
					await _dump("schild %d" % up, [n, p.shield_view], p.view_grips())
				p.shield_view.visible = false
			continue
		var rest: Array = n.get_meta("rest")
		await _dump(id + " ruhe", [n], p.view_grips())
		var keys := []
		if "bucket" in id:
			for w in [["dip", Vector3(0.12, -0.28, -0.82), -0.7], ["pour", Vector3(0.18, -0.43, -0.7), -0.86]]:
				for k in [0.5, 1.0]:
					n.position = p.BUCKET_POS.lerp(w[1], k)
					p._tilt = w[2] * k
					p.busy = w[0]
					await get_tree().create_timer(0.3).timeout
					await _dump("%s %s%.1f" % [id, w[0], k], [n], p.view_grips())
			p.busy = ""
			p._tilt = 0.0
			n.position = p.BUCKET_POS
			continue
		if id.begins_with("wand"): keys = ["cast"]
		elif id in ["heal_potion", "mana_potion"] or Game.POTIONS.has(id): keys = ["sip"]
		elif Game.EDIBLE.has(id): keys = ["eat"]
		elif id == "shovel": keys = ["dig", "two"]
		elif id in ["cobble", "fishing_rod", "fine_rod"]: keys = ["one"]
		else: keys = [n.get_meta("strike", "two" if n.has_node("GripL") else "one")]
		for key in keys:
			var ks: Array = p.STRIKES[key]
			var a := [Vector3.ZERO, Vector3.ZERO]
			for i in ks.size() - 1:
				for k in [0.5, 1.0]:
					n.position = rest[0] + a[0].lerp(ks[i][1], k)
					n.rotation = rest[1] + a[1].lerp(ks[i][2], k)
					await _dump("%s %s%d%s" % [id, key, i, "" if k == 1.0 else "-"], [n], p.view_grips())
				a = [ks[i][1], ks[i][2]]
		n.position = rest[0]
		n.rotation = rest[1]
	if _want("bow"):
		hide.call()
		p.bow.visible = true
		await _dump("bow ruhe", [p.bow], p.view_grips())
		Input.action_press("attack")
		for d in [0.03, 0.1, 0.2, 0.35, 0.6, 0.9, 1.05]:
			p.draw_t = d
			p.bow_e = minf(1.0, d * 4.0)
			p._update_bow(0.0)
			await _dump("bow %.2f" % d, [p.bow, p.nocked], p.view_grips())
		Input.action_release("attack")
		p.draw_t = -1.0
	if _want("crossbow"):
		hide.call()
		p.xbow.visible = true
		p.xbow_loaded = true
		await _dump("crossbow ruhe", [p.xbow], p.view_grips())
		p.xbow_loaded = false
		for q in 20:
			p.xbow_load = q / 20.0 * p.XBOW_LOAD
			p._update_xbow(0.0)
			await _dump("crossbow %.2f" % (q / 20.0), [p.xbow], p.view_grips())
	if _want("ak"):
		hide.call()
		p.ak.visible = true
		await _dump("ak ruhe", [p.ak], p.view_grips())
	var j := FileAccess.open(dir + "/haende.json", FileAccess.WRITE)
	j.store_string(JSON.stringify(idx))
	j.close()
	out.close()
	print("TEST DONE ", idx.size())
	get_tree().quit()
