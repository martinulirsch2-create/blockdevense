extends Node
## Mehrspieler (Schritt 1): Einer hostet, die anderen treten per IP bei.
## Der Host ist der "Chef" der Welt. Wer beitritt, bekommt die Welt als Paket
## (Seed + Spielstand-Daten) und baut sie daraus selbst nach.
## Gegner, Wellen und Arbeiter denkt nur der Host; die Mitspieler sehen Abbilder (snap, 10x pro Sekunde).

signal status(text: String)   # für das Menü: "Verbinde ...", Fehler usw.

const PORT := 24565
const MAX_PLAYERS := 4
var CFG := preload("res://scripts/profile.gd").file("net.cfg")   # Tests: eigene Datei

var active := false        # läuft gerade ein Mehrspieler-Spiel?
var hosting := false
var my_name := "Players"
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
# Vermittlung über noray (Spiel-Code statt IP, auch ohne Portfreigabe)
var noray: Node
var code := ""             # Host: Code für Mitspieler
var _join_code := ""       # Mitspieler: gesuchter Code
var _join_try := ""        # "", "nat" (direkt) oder "relay" (Weiterleitung)
var _client_port := -1
var _relay_tries := 0      # Weiterleitung: zweiter Versuch, wenn der erste nicht durchkommt
var version := ""          # Fingerabdruck dieses Spielstands (Skripte + Shader); muss bei allen gleich sein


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
	noray = preload("res://scripts/noray.gd").new()
	add_child(noray)
	noray.connect_nat.connect(_on_noray_nat)
	noray.connect_relay.connect(_on_noray_relay)
	version = _calc_version() if OS.get_environment("BD_FAKE_VER") == "" else OS.get_environment("BD_FAKE_VER")   # Test: andere Version vortäuschen


## Kurzer Fingerabdruck aller Skripte und Shader: zwei verschiedene Zips haben (fast sicher) verschiedene.
func _calc_version() -> String:
	var parts := PackedStringArray()
	for dir in ["res://scripts", "res://shaders"]:
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()
		for f in files:
			if f == "warm_list.gd":   # nur Vorladeliste; make_zip schreibt darin Bildnamen um, das Spiel ist dasselbe
				continue
			if f.ends_with(".gd") or f.ends_with(".gdshader") or f.ends_with(".gdshaderinc"):
				# Zeilenenden vereinheitlichen (Git/Zip können CRLF und LF mischen)
				parts.append(f + ":" + FileAccess.get_file_as_string(dir + "/" + f).replace("\r", "").replace("\n", "").md5_text())
	return "".join(parts).md5_text().left(6)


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
	var port := OS.get_environment("BD_PORT").to_int() if OS.get_environment("BD_PORT") != "" else PORT   # Tests: eigener Port
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		status.emit("Hosting failed (port %d in use?)" % PORT)
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = true
	names = {1: my_name}
	remember()
	if OS.get_environment("BD_NO_NORAY") == "":
		_noray_host()
	return true


## Host: bei noray anmelden und den Spiel-Code holen (läuft nebenher; Heimnetz geht auch ohne).
func _noray_host() -> void:
	if await noray.connect_server() != OK or await noray.register() != OK:
		if hosting:
			Game.notify("Matchmaking unreachable – joining only via IP address")
		return
	if not hosting:
		noray.disconnect_server()
		return
	code = noray.oid
	var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if mp:
		noray.register_enet(mp.host)
	Game.notify("Game code for friends: %s (pause menu: copy)" % code)
	_noray_keepalive(code)


## Host: Adresse alle paar Sekunden neu anmelden. Ohne Verkehr gibt der Router den Weg nach
## 30–120 s wieder frei, dann fänden später beitretende Mitspieler weder direkt noch über die
## Weiterleitung hin ("Keine Verbindung ...").
func _noray_keepalive(c: String) -> void:
	while hosting and code == c and noray.is_up():
		await get_tree().create_timer(10.0).timeout
		var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if not hosting or code != c or mp == null or mp.host == null:
			return
		noray.register_enet(mp.host, 3)
	# Vermittlung verloren (Internet weg, Server neu gestartet): der alte Code gilt nicht mehr – neuen holen
	if hosting and code == c:
		code = ""
		Game.notify("Game code %s has expired – getting a new one ..." % c)
		await get_tree().create_timer(5.0).timeout
		if hosting and code == "":
			_noray_host()


func _on_noray_nat(addr: String, port: int) -> void:
	if hosting:
		var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if mp:
			noray.punch_enet(mp.host, addr, port)
	elif _join_try == "nat":
		_join_try = "nat_punch"
		status.emit("Connecting directly ...")
		if await noray.punch_udp(_client_port, addr, port):
			_enet_client(addr, port)
		else:
			_try_relay()


func _on_noray_relay(addr: String, port: int) -> void:
	if hosting:
		var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if mp:
			noray.punch_enet(mp.host, addr, port)
	elif _join_try == "relay":
		_join_try = "relay_wait"
		status.emit("Connecting via relay ...")
		await noray.punch_udp(_client_port, addr, port, 2.5)   # Host braucht einen Moment, bis sein Weg offen ist
		_enet_client(addr, port)
		_watch(_join_code, "relay_wait", 15.0)   # nie ewig warten: kommt nichts durch, zweiter Versuch bzw. Meldung


## Ein Spiel-Code (keine IP)?
func is_code(t: String) -> bool:
	t = t.strip_edges()
	return t.length() >= 8 and not t.is_valid_ip_address() and not "." in t


## Mitspieler: über noray zum Host mit diesem Code.
func _join_noray(c: String) -> void:
	_join_code = c
	_join_try = "start"
	_relay_tries = 0
	status.emit("Looking for game %s ..." % c)
	if await noray.connect_server() != OK or await noray.register() != OK:
		_join_try = ""
		status.emit("Matchmaking unreachable – is the internet on?")
		return
	_client_port = await noray.register_udp()
	if _client_port < 0 or _join_code != c:
		_join_try = ""
		status.emit("Registering with matchmaking failed.")
		return
	if OS.get_environment("BD_FORCE_RELAY") != "":   # Test: gleich die Weiterleitung nehmen
		_try_relay()
		return
	_join_try = "nat"
	noray.ask_nat(c)
	await get_tree().create_timer(10.0).timeout
	if _join_code == c and _join_try == "nat":   # keine direkte Antwort: noch die Weiterleitung versuchen
		_try_relay()
		await get_tree().create_timer(10.0).timeout
		if _join_code == c and _join_try == "relay":   # auch da nichts: falscher Code oder Host weg
			_join_try = ""
			status.emit("No game with code %s found – check the code, the host must be in the game." % c)


func _try_relay() -> void:
	_relay_tries += 1
	_join_try = "relay"
	status.emit("Direct connection failed – trying relay ...")
	var c := _join_code
	# eigenen Anschluss frisch anmelden: der Weg durch den Router kann inzwischen verfallen sein
	var p: int = await noray.register_udp(_client_port)
	if _join_code != c or _join_try != "relay":
		return
	if p > 0:
		_client_port = p
	noray.ask_relay(c)
	_watch(c, "relay", 12.0)   # Vermittlung antwortet nicht mit einer Weiterleitung


## Hängt der Beitritt nach t Sekunden noch im selben Schritt: wie ein Fehlschlag behandeln.
func _watch(c: String, step: String, t: float) -> void:
	var tries := _relay_tries
	await get_tree().create_timer(t).timeout
	if _join_code != c or _join_try != step or _relay_tries != tries:
		return
	if step == "relay" and _relay_tries < 2:
		_try_relay()
	elif step == "relay":
		leave()
		status.emit("Game %s does not answer – is it still running at the host? Check the code (host's pause menu), then try again." % c)
	else:
		_on_failed()


func _enet_client(addr: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(addr, port, 0, 0, 0, _client_port)
	if err != OK:
		if _join_try == "nat_punch":
			_try_relay()
		else:
			status.emit("Connection failed: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = false


func join(ip: String) -> void:
	leave()
	last_ip = ip.strip_edges()
	remember()
	if is_code(last_ip):
		_join_noray(last_ip)
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(last_ip, OS.get_environment("BD_PORT").to_int() if OS.get_environment("BD_PORT") != "" else PORT)   # Tests: eigener Port
	if err != OK:
		status.emit("Connection failed: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = false
	status.emit("Connecting to %s ..." % last_ip)


func leave() -> void:
	_late.clear()
	_loading.clear()
	_waiting = false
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
	if noray:
		noray.disconnect_server()
	code = ""
	_join_code = ""
	_join_try = ""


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
	_patient(id)   # die Welt bekommt der Mitspieler erst nach hello() mit passender Version


func _send_world(id: int) -> void:
	var w := _world()
	if w == null:
		return
	var d: Dictionary = w.save_data()
	_loading[id] = []   # ab hier sammeln, bis er fertig geladen hat
	w.live_water.resend_all()
	var bytes := var_to_bytes(d)
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	receive_world.rpc_id(id, packed, bytes.size())


## Host: Peer -> Weltmeldungen, seit er die Welt bekam. Beim Laden antwortet er bis zu 40 s nicht; die Netzwerkschicht
## schickt Unbestätigtes dann in immer größeren Abständen neu, und alles käme erst lange nach dem Laden an.
var _loading := {}
var _waiting := false   # Mitspieler: Gesammeltes noch nicht da


## Mitspieler baut gerade die Welt auf (ein einziges langes Bild): zwischendurch dem Host antworten. Sonst hält die Leitung
## ihn für 20 s entfernt und wartet danach bei jedem verlorenen Paket bis zu einer Minute. Verarbeitet wird erst nach dem Laden.
func breathe(_n: Node = null) -> void:
	if _waiting and active and Time.get_ticks_msec() > _breath:
		_breath = Time.get_ticks_msec() + 100
		multiplayer.multiplayer_peer.poll()


var _breath := 0


## Mitspieler an Host: Welt steht.
@rpc("any_peer", "reliable")
func loaded() -> void:
	var id := multiplayer.get_remote_sender_id()
	if hosting and _loading.has(id):
		missed.rpc_id(id, _loading[id])
		_loading.erase(id)


## Host an Mitspieler: alles aus der Ladezeit in der richtigen Reihenfolge (was andere Mitspieler direkt schickten, steckt mit drin).
@rpc("authority", "reliable")
func missed(list: Array) -> void:
	_late = list
	_waiting = false


var team_research := {}   # Peer -> erforschte ids der Mitspieler (für gemeinsame Arbeiter, Game.team_has)


func _on_peer_disconnected(id: int) -> void:
	team_research.erase(id)
	_loading.erase(id)
	if names.has(id):
		Game.notify("%s left the game." % names[id])
		names.erase(id)
		if hosting:
			set_names.rpc(names)
	if remotes.has(id):
		if is_instance_valid(remotes[id]):
			remotes[id].queue_free()
		remotes.erase(id)


@rpc("any_peer", "reliable")
func hello(n: String, ver := "") -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	if ver != version:
		wrong_version.rpc_id(id, version)
		Game.notify("%s has a different game version (%s instead of %s) – both need the same zip." % [n.strip_edges().left(20), ver if ver != "" else "alt", version])
		get_tree().create_timer(1.0).timeout.connect(func():
			var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
			if mp and mp.get_peer(id):
				mp.get_peer(id).peer_disconnect_later())
		return
	_send_world(id)
	names[id] = n.strip_edges().left(20) if n.strip_edges() != "" else "Player %d" % names.size()
	Game.announce("%s joined!" % names[id])
	Sfx.ui("levelup", -6.0)
	set_names.rpc(names)


## Host an Mitspieler: Version passt nicht – nicht in die Welt, verständliche Meldung im Menü.
@rpc("authority", "reliable")
func wrong_version(host_ver: String) -> void:
	_wrong_ver = host_ver


var _wrong_ver := ""


## Namen aller Spieler (vom Host an alle).
@rpc("authority", "reliable")
func set_names(all: Dictionary) -> void:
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
		_catch_up()
		_send_pstate(delta)
		return
	_send_snaps(delta)
	_sync_t -= delta
	if _sync_t > 0.0:
		return
	_sync_t = 4.0
	var w := _world()
	if w and multiplayer.get_peers().size() > 0:
		sync_time.rpc(w.hour, w.day_count, w.weather, Game.money, Game.waves_done, w.wave)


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
		if _loading.has(id):
			continue
		var r = remotes.get(id)
		var at: Vector3 = r.global_position if r and is_instance_valid(r) else Vector3.ZERO
		var s: Array = w.snap_for(at)
		_send_parts(id, s[0], s[1], camp, w.wave_alive)


## Die Lage in Stücken unter 1200 Bytes: größere Pakete zerlegt das Netz, und geht ein Teil verloren, fehlt alles.
func _send_parts(id: int, foes: Array, ws: Array, camp: Array, wave_alive: int) -> void:
	var part := [[], []]
	var size := var_to_bytes(camp).size() + 60
	for q in 2:
		for e in [foes, ws][q]:
			var b := var_to_bytes(e).size()
			if size + b > 1200:
				snap.rpc_id(id, part[0], part[1], camp, wave_alive)
				camp = []
				part = [[], []]
				size = 60
			part[q].append(e)
			size += b
	snap.rpc_id(id, part[0], part[1], camp, wave_alive)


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


## Ein Schattengeist hat diesen Mitspieler beim Host berührt: Kälte trifft nur ihn.
@rpc("authority", "reliable")
func chill() -> void:
	var w := _world()
	if w and w.player:
		w.player.chill()


## Eine Spinne hat diesen Mitspieler beim Host vergiftet: Meldung und Schaden nur bei ihm.
@rpc("authority", "reliable")
func poison() -> void:
	var w := _world()
	if w and w.player:
		w.player.poison()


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


# ---------------------------------------------------------------- Hinterhalt
## Ein Mitspieler hat die Pyramidenkiste geöffnet: der Host lässt die Gegner kommen.
@rpc("any_peer", "reliable")
func ambush(at: Vector3, fw: Vector3, chest_pos: Vector3) -> void:
	var w := _world()
	if w and hosting:
		w.chest_ambush(at, fw, chest_pos, false)


# ---------------------------------------------------------------- Aufhelfen
## Ein Mitspieler hilft uns auf, während wir niedergeschlagen sind.
@rpc("any_peer", "reliable")
func revive() -> void:
	var w := _world()
	if w and w.player:
		w.player.revive(names.get(multiplayer.get_remote_sender_id(), "A teammate"))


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
	Sfx.ui("ui_click", -10.0)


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
	var held := Game.selected_item() if Game.count(Game.selected_item()) > 0 else ""
	if p.carried != "":
		held = "carry_" + p.carried
	player_state.rpc(p.global_position, p.horse.rotation.y if p.horse else p.rotation.y + PI, held, p.swing_n, p.hp, Game.player_class, p.act, p.act_len, p.stance(), p.cam.rotation.x)


@rpc("any_peer", "unreliable_ordered")
func player_state(pos: Vector3, rot: float, held: String, swings: int, life: float, cls := "", act := "", act_len := 0.45, stance := ["", 0.0], look := 0.0) -> void:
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
	r.apply(pos, rot, held, swings, life, act, act_len, stance, look)
	r.set_class(cls)


# ---------------------------------------------------------------- Welt-Ereignisse
## Ein Spieler hat die Welt verändert (gebaut, gefällt, gegraben ...): alle anderen machen es nach.
## Der Host leitet die Nachricht eines Mitspielers automatisch an die übrigen weiter.
func world_event(kind: String, args: Array) -> void:
	if not active or multiplayer.get_peers().is_empty():
		return
	if _loading.is_empty():
		ev.rpc(kind, args)
		return
	for id in multiplayer.get_peers():
		if _loading.has(id):
			_loading[id].append([kind, args.duplicate(true)])
		else:
			ev.rpc_id(id, kind, args)


@rpc("any_peer", "reliable")
func ev(kind: String, args: Array) -> void:
	if not hosting:
		_late.append([kind, args])
		_catch_up()
		return
	for id in _loading:
		if id != multiplayer.get_remote_sender_id():
			_loading[id].append([kind, args.duplicate(true)])
	var w := _world()
	if w:
		w.net_apply(kind, args)


var _asked := false
var _late := []   # Mitspieler: Weltmeldungen, die noch während des Ladens ankommen


## Meldungen der Reihe nach anwenden, sobald die Welt steht (sonst fehlte alles, was in der Ladezeit gebaut wurde).
func _catch_up() -> void:
	if not _waiting and _late.is_empty() or Game.load_pending:
		return
	var w := _world()
	if w == null or not w.is_node_ready():
		return
	if _waiting:
		if not _asked:
			_asked = true
			get_tree().node_added.disconnect(breathe)
			loaded.rpc_id(1)
		return
	var todo := _late
	_late = []
	for e in todo:
		w.net_apply(e[0], e[1])


# ---------------------------------------------------------------- Mitspieler
func _on_connected() -> void:
	if _join_try != "":   # über noray verbunden: Vermittlung wird nicht mehr gebraucht
		_join_try = ""
		noray.disconnect_server()
	_patient(1)
	status.emit("Connected – loading the world ...")
	_wrong_ver = ""
	hello.rpc_id(1, my_name, version)


func _on_failed() -> void:
	if _join_try == "nat_punch" or (_join_try == "relay_wait" and _relay_tries < 2):
		# direkt hat nicht geklappt bzw. erste Weiterleitung nicht: (nochmal) Weiterleitung
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		active = false
		if _join_try == "relay_wait":
			status.emit("Relay is stuck – second attempt ...")
		_try_relay()
		return
	if _join_try == "relay_wait":
		var c := _join_code
		leave()
		status.emit("No connection to game %s. Turn off VPN and allow the game in the Windows firewall (both of you), then try again." % c)
		return
	leave()
	status.emit("No connection to %s. Is a hosted game running there?" % last_ip)


func _on_server_gone() -> void:
	var wv := _wrong_ver
	leave()
	leave_reason = "The connection to the host was lost."
	if wv != "":
		leave_reason = "Different game version: host has %s, you have %s. You both need the same zip." % [wv, version]
		status.emit(leave_reason)
		leave_reason = ""
		return
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


@rpc("authority", "reliable")
func receive_world(packed: PackedByteArray, size: int) -> void:
	var d = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if not d is Dictionary:
		status.emit("The world arrived damaged.")
		leave()
		return
	_late.clear()   # steckt schon in der Welt, die gerade kam
	_waiting = true
	_asked = false
	if not get_tree().node_added.is_connected(breathe):
		get_tree().node_added.connect(breathe)
	Game.reset()
	Game.load_data = d
	Game.load_pending = true
	get_tree().paused = false
	preload("res://scripts/loading_screen.gd").go(get_tree(), "res://main.tscn", false)


@rpc("authority", "unreliable_ordered")
func sync_time(hour: float, day: int, weather: String, money: int, waves: int, wave: int) -> void:
	var w := _world()
	if w == null:
		return
	if absf(w.hour - hour) > 0.05:
		w.hour = hour
	w.day_count = day
	w.wave = wave   # danach richten sich Boss- und Sondernächte (nights.gd)
	if w.weather != weather:
		w.set_weather(weather)
	if Game.money != money:   # Gold gehört allen
		Game.money = money
		Game.inventory_changed.emit()
	Game.waves_done = waves
