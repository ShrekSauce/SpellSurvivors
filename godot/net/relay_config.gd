class_name RelayConfig
extends RefCounted
## Where the online relay lives. Set DEFAULT_URL to your deployed Worker (docs/ONLINE.md), or override per run with
## `--relay=ws://127.0.0.1:8787` (dev, local `wrangler dev`) or the project setting `spellsurvivors/net/relay_url`.

## <<< Put your Worker's address here after `npx wrangler deploy` (it prints it). wss:// = TLS. >>>
const DEFAULT_URL := "wss://spell-survivors-relay.andre-a12.workers.dev"
## Must equal PROTOCOL in relay/src/index.js. Bump both when the relay wire format changes.
const PROTOCOL := 1
const SETTING := "spellsurvivors/net/relay_url"

## Base URL as ws:// or wss:// (no trailing slash).
static func ws_url() -> String:
	var u := DEFAULT_URL
	if ProjectSettings.has_setting(SETTING):
		u = str(ProjectSettings.get_setting(SETTING))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			u = a.substr(8)
	u = u.strip_edges().trim_suffix("/")
	if u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif not u.begins_with("ws://") and not u.begins_with("wss://"):
		u = "wss://" + u
	return u

## The same address for HTTP requests (room creation).
static func http_url() -> String:
	var u := ws_url()
	return ("http://" + u.substr(5)) if u.begins_with("ws://") else ("https://" + u.substr(6))

static func is_placeholder() -> bool:
	return ws_url().contains("CHANGE-ME")

const CODE_ALPHABET := "BCDFGHJKMNPQRSTVWXZ23456789"
const CODE_LEN := 5

## `text` as a room code ("" if it is not shaped like one): 5 characters of the room alphabet, spaces and dashes ignored.
static func parse_room_code(text: String) -> String:
	var c := text.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if c.length() != CODE_LEN:
		return ""
	for ch in c:
		if CODE_ALPHABET.find(ch) < 0:
			return ""
	return c
