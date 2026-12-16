class_name WaveTable
extends Resource
## Spawn Director v2 data: one WaveRow per run minute (0..20). Designers tune waves here.
## Rule (WaveDirector): every row.interval, if alive < quota spawn groups until the quota is met,
## otherwise (and not far above it) spawn one group of each listed type. The quota may dip after a spike.

@export var rows: Array[WaveRow] = []

func row_index(t: float) -> int:
	return clampi(int(t / 60.0), 0, rows.size() - 1)

func row_at(t: float) -> WaveRow:
	return rows[row_index(t)]

## Alive quota at run time t (linear inside a row when it has `minimum_end`).
func minimum_at(t: float) -> int:
	var r := row_at(t)
	if r.minimum_end < 0:
		return r.minimum
	var u := clampf((t - row_index(t) * 60.0) / 60.0, 0.0, 1.0)
	return roundi(lerpf(r.minimum, r.minimum_end, u))
