class_name PlayerName
extends RefCounted
## Player display names: one sanitiser used by the settings, the lobby field and (again, never trusting the client) the host.

const MAX_LEN := 16

## Strips control characters, newlines and BBCode brackets, collapses runs of spaces, trims, clamps to MAX_LEN.
## Returns "" when nothing usable is left.
static func clean(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c < 32 or c == 127 or (c >= 0x80 and c < 0xA0) or c == 0x200B or c == 0x200E or c == 0x200F or c == 0x202E or c == 0x2028 or c == 0x2029:
			continue
		var ch := raw[i]
		if ch == "[" or ch == "]":
			continue
		if ch == " " and (out == "" or out.ends_with(" ")):
			continue
		out += ch
	out = out.strip_edges()
	if out.length() > MAX_LEN:
		out = out.substr(0, MAX_LEN).strip_edges()
	return out

static func random_default() -> String:
	return "Player%03d" % randi_range(100, 999)

## `want` made unique among `taken` (case-insensitive): "Sam", "Sam (2)", "Sam (3)"; keeps the result within MAX_LEN.
static func unique(want: String, taken: Array) -> String:
	var low: Array = taken.map(func(t): return str(t).to_lower())
	if not low.has(want.to_lower()):
		return want
	var n := 2
	while true:
		var suffix := " (%d)" % n
		var cand := want.substr(0, MAX_LEN - suffix.length()).strip_edges() + suffix
		if not low.has(cand.to_lower()):
			return cand
		n += 1
	return want
