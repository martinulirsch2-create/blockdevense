extends Node
## Mehrspieler (Schritt 1): Einer hostet, die anderen treten per IP bei.
## Der Host ist der "Chef" der Welt. Wer beitritt, bekommt die Welt als Paket
## (Seed + Spielstand-Daten) und baut sie daraus selbst nach.
## Gegner, Wellen und Arbeiter denkt nur der Host; die Mitspieler sehen Abbilder (snap, 10x pro Sekunde).

signal status(text: String)   # für das Menü: "Verbinde ...", Fehler usw.

const PORT := 24565
const MAX_PLAYERS := 4
const CFG := "user://net.cfg"

var active := false        # läuft gerade ein Mehrspieler-Spiel?
var hosting := false
var my_name := "Spieler"
var last_ip := "127.0.0.1"
var names := {}            # Peer-ID -> Name (beim Host alle, beim Mitspieler nur er selbst)
var leave_reason := ""     # wird im Hauptmenü angezeigt
var _sync_t := 0.0
var _state_t := 0.0
const STATE_RATE := 1.0 / 15.0   # so oft schickt jeder seinen Platz an die anderen
const RemotePlayerScript := preload("res://scripts/remote_player.gd")
var remotes := {}          # Peer-ID -> Figur des Mitspielers in der Welt
var _snap_t := 0.0
const SNAP_RATE := 0.1     # so oft schickt der Host Gegner und Arbeiter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		my_name = cf.get_value("net", "name", my_name)
		last_ip = cf.get_value("net", "ip", last_ip)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)


func remember() -> void:
	var cf := ConfigFile.new()
	cf.set_value("net", "name", my_name)
	cf.set_value("net", "ip", last_ip)
	cf.save(CFG)


func is_client() -> bool:
	return active and not hosting


## Spiel für andere öffnen. Danach startet das Menü die Welt ganz normal.
func host() -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		status.emit("Hosten geht nicht (Port %d belegt?)" % PORT)
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = true
	names = {1: my_name}
	remember()
	return true


func join(ip: String) -> void:
	leave()
	last_ip = ip.strip_edges()
	remember()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(last_ip, PORT)
	if err != OK:
		status.emit("Verbindung geht nicht: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = false
	status.emit("Verbinde mit %s ..." % last_ip)


func leave() -> void:
	send_pstate()   # Mitspieler: letzter Stand an den Host (geht meist noch durch)
	for r in remotes.values():
		if is_instance_valid(r):
			r.queue_free()
	remotes.clear()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var mp: ENetMultiplayerPeer = multiplayer.multiplayer_peer
		if not hosting and mp.host:
			mp.host.flush()   # letzten Stand wirklich abschicken, bevor die Verbindung zu ist
			var srv := mp.get_peer(1)
			if srv:
				srv.peer_disconnect_later()   # trennt erst, wenn alles Ausstehende angekommen ist
				mp.host.flush()
		mp.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	hosting = false
	names.clear()


## Eigene Adressen im Heimnetz (zum Weitersagen an die Mitspieler).
func local_ips() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and a.split(".").size() == 4 and int(a.split(".")[1]) in range(16, 32)):
			out.append(a)
	return out


## Die Spielwelt (oder null im Menü).
func world() -> Node:
	return _world()


## Eigene Veränderung an der Welt weitergeben (Kurzform für Bäume, Truhen usw.).
func send(kind: String, args: Array) -> void:
	var w := _world()
	if w:
		w.net_send(kind, args)


func _world() -> Node:
	var w := get_tree().current_scene
	if w and not w.has_method("save_data"):   # Tests: Welt steckt unter der Testszene
		for c in w.get_children():
			if c.has_method("save_data"):
				return c
		return null
	return w


# ---------------------------------------------------------------- Host
## Beim Beitreten baut der Mitspieler die Welt auf und reagiert dabei bis zu ~30 s nicht:
## so lange darf die Verbindung nicht als abgerissen gelten.
func _patient(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		var pc: ENetPacketPeer = mp.get_peer(id)
		if pc:
			pc.set_timeout(256, 60000, 90000)


func _on_peer_connected(id: int) -> void:
	_patient(id)
	if hosting:
		_send_world.call_deferred(id)


func _send_world(id: int) -> void:
	var w := _world()
	if w == null:
		return
	var d: Dictionary = w.save_data()
	var bytes := var_to_bytes(d)
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	receive_world.rpc_id(id, packed, bytes.size())


func _on_peer_disconnected(id: int) -> void:
	if names.has(id):
		Game.notify("%s hat das Spiel verlassen." % names[id])
		names.erase(id)
		if hosting:
			set_names.rpc(names)
	if remotes.has(id):
		if is_instance_valid(remotes[id]):
			remotes[id].queue_free()
		remotes.erase(id)


@rpc("any_peer", "reliable")
func hello(n: String) -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	names[id] = n.strip_edges().left(20) if n.strip_edges() != "" else "Spieler %d" % names.size()
	Game.announce("%s ist beigetreten!" % names[id])
	Sfx.ui("levelup", -6.0)
	set_names.rpc(names)


## Namen aller Spieler (vom Host an alle).
@rpc("authority", "reliable")
func set_names(all: Dictionary) -> void:
	for id in all:
		if not names.has(id) and id != multiplayer.get_unique_id() and not names.is_empty():
			Game.notify("%s ist dabei." % all[id])
	names = all
	for r in remotes.values():
		if is_instance_valid(r):
			r._update_label()


## Eigener Platz an alle (jeder Spieler), Tageszeit und Wetter (nur der Host).
func _process(delta: float) -> void:
	if not active:
		return
	_send_state(delta)
	if not hosting:
		_send_pstate(delta)
		return
	_send_snaps(delta)
	_sync_t -= delta
	if _sync_t > 0.0:
		return
	_sync_t = 4.0
	var w := _world()
	if w and multiplayer.get_peers().size() > 0:
		sync_time.rpc(w.hour, w.day_count, w.weather, Game.money, Game.waves_done)


# ---------------------------------------------------------------- Gegner und Arbeiter (vom Host)
func _send_snaps(delta: float) -> void:
	_snap_t -= delta
	if _snap_t > 0.0 or multiplayer.get_peers().is_empty():
		return
	_snap_t = SNAP_RATE
	var w := _world()
	if w == null or not w.has_method("snap_for"):
		return
	var camp := []
	for n in get_tree().get_nodes_in_group("inhabitants"):
		camp.append([n.name, n.hp])
	for id in multiplayer.get_peers():
		var r = remotes.get(id)
		var at: Vector3 = r.global_position if r and is_instance_valid(r) else Vector3.ZERO
		var s: Array = w.snap_for(at)
		snap.rpc_id(id, s[0], s[1], camp, w.wave_alive)


@rpc("authority", "unreliable_ordered")
func snap(foes: Array, ws: Array, camp: Array, wave_alive: int) -> void:
	var w := _world()
	if w == null or Game.load_pending or not w.has_method("apply_snap"):
		return
	w.apply_snap(foes, ws)
	w.wave_alive = wave_alive   # Musik: Kampf, solange eine Welle läuft
	for c in camp:
		var n = w.get_node_or_null("Camp/" + str(c[0]))
		if n and not is_equal_approx(n.hp, c[1]):
			n.hp = c[1]
			if n.has_method("_update_label"):
				n._update_label()


## Ein Gegner hat diesen Mitspieler beim Host getroffen.
@rpc("authority", "reliable")
func hurt(amount: float, from: Vector3) -> void:
	var w := _world()
	if w and w.player:
		w.player.take_damage(amount, from)


# ---------------------------------------------------------------- Gemeinsames Gold, Gegenstände
## Gold gehört allen: jede Änderung geht an die anderen (der Host leitet weiter).
func share_gold(amount: int) -> void:
	if active and amount != 0 and not multiplayer.get_peers().is_empty():
		gold.rpc(amount)


@rpc("any_peer", "reliable")
func gold(amount: int) -> void:
	Game.add_money(amount, false)


## Host: einem Mitspieler einen Gegenstand in den Rucksack legen (z. B. von einem Arbeiter zurück).
func give_to(peer: int, id: String, n: int) -> void:
	if n <= 0 or id == "":
		return
	if peer == multiplayer.get_unique_id() or not active:
		Game.add_item(id, n)
	else:
		give.rpc_id(peer, id, n)


@rpc("authority", "reliable")
func give(id: String, n: int) -> void:
	Game.add_item(id, n)
	Game.notify("+%d %s" % [n, Game.item_name(id)])


# ---------------------------------------------------------------- Aufhelfen
## Ein Mitspieler hilft uns auf, während wir niedergeschlagen sind.
@rpc("any_peer", "reliable")
func revive() -> void:
	var w := _world()
	if w and w.player:
		w.player.revive(names.get(multiplayer.get_remote_sender_id(), "Ein Mitspieler"))


# ---------------------------------------------------------------- Spielstände der Mitspieler
## Der Host bewahrt Rucksack, Leiste, Fähigkeiten und Platz jedes Mitspielers (nach Name) auf
## und speichert sie mit der Welt. Kommt der Mitspieler wieder, bekommt er alles zurück.
var guest_saves := {}
var _pstate_t := 20.0
const PSTATE_RATE := 15.0


func _send_pstate(delta: float) -> void:
	_pstate_t -= delta
	if _pstate_t > 0.0 or hosting or not active or Game.load_pending:
		return
	_pstate_t = PSTATE_RATE
	send_pstate()


func send_pstate() -> void:
	var w := _world()
	if w == null or w.player == null or hosting or not active or multiplayer.get_peers().is_empty():
		return
	var p: Node3D = w.player
	pstate.rpc_id(1, my_name, {"game": Game.save_state(),
		"player": {"pos": p.global_position, "rot": p.rotation.y, "hp": maxf(p.hp, 30.0)}})


@rpc("any_peer", "reliable")
func pstate(who: String, data: Dictionary) -> void:
	if hosting and who != "":
		guest_saves[who] = data


# ---------------------------------------------------------------- Statistik am Spielende
func share_stats() -> void:
	if active and not multiplayer.get_peers().is_empty():
		pstats.rpc(my_name, Game.stats)


@rpc("any_peer", "reliable")
func pstats(who: String, st: Dictionary) -> void:
	var w := _world()
	if w and w.player and w.player.hud:
		w.player.hud.add_end_row(who, st)


# ---------------------------------------------------------------- Chat
func chat_send(text: String) -> void:
	text = text.strip_edges().left(200)
	if text == "":
		return
	Game.chat.emit("%s: %s" % [my_name, text])
	if active and not multiplayer.get_peers().is_empty():
		chat.rpc(my_name, text)


@rpc("any_peer", "reliable")
func chat(who: String, text: String) -> void:
	Game.chat.emit("%s: %s" % [who, text.left(200)])
	Sfx.ui("click", -10.0)


# ---------------------------------------------------------------- Spielerfiguren
func _send_state(delta: float) -> void:
	_state_t -= delta
	if _state_t > 0.0 or multiplayer.get_peers().is_empty():
		return
	_state_t = STATE_RATE
	var w := _world()
	if w == null or w.player == null or (not hosting and Game.load_pending):
		return
	var p: Node3D = w.player
	player_state.rpc(p.global_position, p.rotation.y + PI, Game.selected_item(), p.swing_n, p.hp)


@rpc("any_peer", "unreliable_ordered")
func player_state(pos: Vector3, rot: float, held: String, swings: int, life: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	var w := _world()
	if w == null or id == multiplayer.get_unique_id():
		return
	var r = remotes.get(id)
	if r == null or not is_instance_valid(r) or r.get_parent() != w:
		r = Node3D.new()
		r.set_script(RemotePlayerScript)
		w.add_child(r)
		r.setup(id)
		remotes[id] = r
	r.apply(pos, rot, held, swings, life)


# ---------------------------------------------------------------- Welt-Ereignisse
## Ein Spieler hat die Welt verändert (gebaut, gefällt, gegraben ...): alle anderen machen es nach.
## Der Host leitet die Nachricht eines Mitspielers automatisch an die übrigen weiter.
func world_event(kind: String, args: Array) -> void:
	if active and not multiplayer.get_peers().is_empty():
		ev.rpc(kind, args)


@rpc("any_peer", "reliable")
func ev(kind: String, args: Array) -> void:
	var w := _world()
	if w:
		w.net_apply(kind, args)


# ---------------------------------------------------------------- Mitspieler
func _on_connected() -> void:
	_patient(1)
	status.emit("Verbunden – lade die Welt ...")
	hello.rpc_id(1, my_name)


func _on_failed() -> void:
	leave()
	status.emit("Keine Verbindung zu %s. Läuft dort ein gehostetes Spiel?" % last_ip)


func _on_server_gone() -> void:
	leave()
	leave_reason = "Die Verbindung zum Host wurde getrennt."
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


@rpc("authority", "reliable")
func receive_world(packed: PackedByteArray, size: int) -> void:
	var d = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if not d is Dictionary:
		status.emit("Die Welt kam beschädigt an.")
		leave()
		return
	Game.reset()
	Game.load_data = d
	Game.load_pending = true
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")


@rpc("authority", "unreliable_ordered")
func sync_time(hour: float, day: int, weather: String, money: int, waves: int) -> void:
	var w := _world()
	if w == null:
		return
	if absf(w.hour - hour) > 0.05:
		w.hour = hour
	w.day_count = day
	if w.weather != weather:
		w.set_weather(weather)
	if Game.money != money:   # Gold gehört allen
		Game.money = money
		Game.inventory_changed.emit()
	Game.waves_done = waves
