class_name JoinCode
extends RefCounted
## Join codes: an IPv4 address and port packed into 48 bits and written as 10 Crockford base-32 characters
## ("XXXXX-XXXXX": no I, L, O or U, so it reads aloud and survives typos of 0/O and 1/I). LAN or a forwarded port;
## a relay (Steam) comes later.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

static func encode(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var v := 0
	for p in parts:
		v = (v << 8) | (int(p) & 255)
	v = (v << 16) | (port & 65535)
	var out := ""
	for i in 10:
		out = ALPHABET[v & 31] + out
		v >>= 5
	return out.substr(0, 5) + "-" + out.substr(5)

## Returns [ip, port] or [] if `code` is not a valid code. Lenient: case, dashes and spaces are ignored; O->0, I/L->1.
static func decode(code: String) -> Array:
	var c := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	c = c.replace("O", "0").replace("I", "1").replace("L", "1")
	if c.length() != 10:
		return []
	var v := 0
	for ch in c:
		var d := ALPHABET.find(ch)
		if d < 0:
			return []
		v = (v << 5) | d
	var port := v & 65535
	v >>= 16
	var ip := "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]
	return [ip, port]

## Parses what a player typed into JOIN: a code, "1.2.3.4", "1.2.3.4:port" or a host name. Returns [address, port].
static func parse(text: String, default_port: int) -> Array:
	var t := text.strip_edges()
	if t == "":
		return []
	var dec := decode(t)
	if not dec.is_empty() and not t.contains("."):
		return dec
	if t.count(":") == 1:
		var hp := t.split(":")
		return [hp[0], int(hp[1])]
	return [t, default_port]

## The machine's LAN IPv4 (192.168.x / 10.x / 172.16-31.x), else the first non-loopback IPv4, else 127.0.0.1.
static func local_ip() -> String:
	var fallback := ""
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10."):
			return a
		if a.begins_with("172."):
			var second := int(a.split(".")[1])
			if second >= 16 and second <= 31:
				return a
		if fallback == "":
			fallback = a
	return fallback if fallback != "" else "127.0.0.1"
