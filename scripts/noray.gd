extends Node
## Kleiner Anschluss an einen noray-Vermittlungsserver (kostenlos, öffentlich: tomfol.io).
## Nach dem Vorbild von netfox.noray (MIT-Lizenz, Copyright 2023 Gálffy Tamás, github.com/foxssake/netfox).
##
## Host: meldet sich an und bekommt einen Code (oid), den er Mitspielern schickt.
## Mitspieler: fragt mit dem Code nach dem Host. noray nennt beiden die Adresse des anderen
## (direkt durch den Router = "NAT") oder leitet über sich selbst weiter ("Relay"), wenn direkt nicht geht.

signal got_code(code: String)
signal connect_nat(address: String, port: int)
signal connect_relay(address: String, port: int)

const HOST := "tomfol.io"
const PORT := 8890            # Befehle (TCP)
const REGISTRAR_PORT := 8809  # Adresse anmelden (UDP)

var tcp := StreamPeerTCP.new()
var address := ""            # aufgelöste IP des noray-Servers
var oid := ""                # öffentlicher Code
var pid := ""                # geheimer Schlüssel (nur für noray)
var _buf := ""


func connect_server() -> Error:
	disconnect_server()
	address = IP.resolve_hostname(HOST, IP.TYPE_IPV4)
	if address == "":
		return ERR_CANT_RESOLVE
	var err := tcp.connect_to_host(address, PORT)
	if err != OK:
		return err
	tcp.set_no_delay(true)
	var t := 0.0
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and t < 6.0:
		tcp.poll()
		await get_tree().process_frame
		t += get_process_delta_time()
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		disconnect_server()
		return ERR_CONNECTION_ERROR
	return OK


func is_up() -> bool:
	return tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED


func disconnect_server() -> void:
	tcp.disconnect_from_host()
	oid = ""
	pid = ""
	_buf = ""


## Anmelden: noray schickt Code (oid) und Schlüssel (pid). Wartet bis zu 6 s darauf.
func register() -> Error:
	_send("register-host")
	var t := 0.0
	while (oid == "" or pid == "") and t < 6.0 and is_up():
		await get_tree().process_frame
		t += get_process_delta_time()
	return OK if pid != "" else ERR_TIMEOUT


## Eigene Adresse von außen anmelden über einen schon offenen Spiel-Anschluss (ENet des Hosts).
func register_enet(enet: ENetConnection, times := 20) -> void:
	for i in times:
		if pid == "" or enet == null:
			return
		enet.socket_send(address, REGISTRAR_PORT, pid.to_utf8_buffer())
		await get_tree().create_timer(0.1).timeout


## Eigene Adresse anmelden über einen neuen UDP-Anschluss; gibt dessen Port zurück (-1 = ging nicht).
## local_port: denselben Anschluss noch einmal anmelden (Router-Weg auffrischen), 0 = neuen nehmen.
func register_udp(local_port := 0) -> int:
	var udp := PacketPeerUDP.new()
	if udp.bind(local_port) != OK:
		return -1
	udp.set_dest_address(address, REGISTRAR_PORT)
	var port := -1
	var t := 0.0
	while t < 8.0 and port < 0:
		udp.put_packet(pid.to_utf8_buffer())
		await get_tree().create_timer(0.1).timeout
		t += 0.1
		while udp.get_available_packet_count() > 0:
			if udp.get_packet().get_string_from_utf8() == "OK":
				port = udp.get_local_port()
	udp.close()
	return port


func ask_nat(code: String) -> void:
	_send("connect " + code)


func ask_relay(code: String) -> void:
	_send("connect-relay " + code)


## Loch in den Router stechen: ein paar Sekunden lang Pakete an die Gegenseite schicken.
## Mitspieler (eigener UDP-Anschluss): gibt true zurück, wenn etwas zurückkam.
func punch_udp(local_port: int, to_addr: String, to_port: int, secs := 6.0) -> bool:
	var udp := PacketPeerUDP.new()
	if udp.bind(local_port) != OK:
		return false
	udp.set_dest_address(to_addr, to_port)
	var heard := false
	var t := 0.0
	while t < secs:
		udp.put_packet(("$rwx" if heard else "$-w-").to_ascii_buffer())
		while udp.get_available_packet_count() > 0:
			udp.get_packet()
			heard = true
		if heard and t > 1.0:
			break
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	udp.close()
	return heard


## Host: über den ENet-Anschluss Pakete an den Mitspieler schicken (öffnet den Weg im Router).
func punch_enet(enet: ENetConnection, to_addr: String, to_port: int, secs := 8.0) -> void:
	var t := 0.0
	while t < secs:
		if enet == null:
			return
		enet.socket_send(to_addr, to_port, "$rwx".to_ascii_buffer())
		await get_tree().create_timer(0.1).timeout
		t += 0.1


func _send(line: String) -> void:
	if is_up():
		tcp.put_data((line + "\n").to_utf8_buffer())


func _process(_delta: float) -> void:
	if tcp.get_status() == StreamPeerTCP.STATUS_NONE:
		return
	tcp.poll()
	if not is_up():
		return
	var n := tcp.get_available_bytes()
	if n <= 0:
		return
	_buf += tcp.get_utf8_string(n)
	var idx := _buf.rfind("\n")
	if idx < 0:
		return
	var lines := _buf.substr(0, idx).split("\n", false)
	_buf = _buf.substr(idx + 1)
	for line in lines:
		var parts := line.split(" ", false, 1)
		var cmd := parts[0]
		var data := parts[1] if parts.size() > 1 else ""
		match cmd:
			"set-oid":
				oid = data
				got_code.emit(oid)
			"set-pid":
				pid = data
			"connect":
				var hp := data.split(":")
				if hp.size() == 2 and hp[1].is_valid_int():
					connect_nat.emit(hp[0], hp[1].to_int())
			"connect-relay":
				if data.is_valid_int():
					connect_relay.emit(address, data.to_int())
