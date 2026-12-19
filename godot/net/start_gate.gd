class_name StartGate
extends RefCounted
## The co-op start gate (host side, pure logic; NetHost drives it, Net replicates its state, StartGateUi shows it).
##
## After the host presses START nothing in the sim runs. Every machine reports in two steps: LOADED (the arena is built) and
## READY (it also warmed up: shaders drawn, frame time settled). Once everyone is READY, or CAP_S seconds went by, a shared
## COUNT_S countdown runs, then the gate opens: the sim starts and every wizard drops from the sky on the same tick. A machine
## that was still not ready at the cap is `late`: its wizard is parked and gets its own drop when it reports READY.

enum Phase { WAIT, COUNT, GO }
enum St { LOADING, LOADED, READY }

const CAP_S := 45.0        # most the gate waits for a slow machine before it starts without it
const COUNT_S := 3.0       # the shared "3, 2, 1"
const SHORT_COUNT_S := 0.4 # everyone but the host left during the wait: no point in a countdown

var cap_s := CAP_S           # (--net-gate-cap=S shortens it for tests)
var phase := Phase.WAIT
var elapsed := 0.0
var count_left := COUNT_S
var state: Dictionary = {}      # slot -> St
var since: Dictionary = {}      # slot -> seconds into the wait when its state last changed
var late: Array = []            # slots that were not ready when the gate opened
var opened_reason := ""         # "all ready" | "timeout" | "everyone else left"

func set_state(slot: int, s: int) -> void:
	if s > int(state.get(slot, St.LOADING)):
		state[slot] = s
		since[slot] = elapsed

func state_of(slot: int) -> int:
	return int(state.get(slot, St.LOADING))

## Slots (of `slots`) that are not READY yet.
func waiting_on(slots: Array) -> Array:
	var out: Array = []
	for s in slots:
		if state_of(s) != St.READY:
			out.append(s)
	return out

## Advances the gate by `dt` seconds. `slots` = the players that must report in (host + connected clients; a disconnect simply
## drops out of the list). Returns true on the step the gate opens (phase becomes GO).
func step(dt: float, slots: Array) -> bool:
	match phase:
		Phase.WAIT:
			elapsed += dt
			var pending := waiting_on(slots)
			if slots.size() <= 1:
				opened_reason = "everyone else left"
				phase = Phase.COUNT
				count_left = SHORT_COUNT_S
			elif pending.is_empty():
				opened_reason = "all ready"
				phase = Phase.COUNT
				count_left = COUNT_S
			elif elapsed >= cap_s:
				opened_reason = "timeout"
				phase = Phase.COUNT
				count_left = COUNT_S
		Phase.COUNT:
			count_left -= dt
			if count_left <= 0.0:
				count_left = 0.0
				late = waiting_on(slots)
				phase = Phase.GO
				return true
	return false

## Seconds the wait has left before the cap forces the start.
func cap_left() -> float:
	return maxf(0.0, cap_s - elapsed)
