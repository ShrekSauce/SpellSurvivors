#!/usr/bin/env python3
"""Records spell-preview clips from the real game and packs them for the game and for the HTML mockups.

    python godot/tools/record_spell_clip.py bolt                # one clip
    python godot/tools/record_spell_clip.py bolt orbit --level 5
    python godot/tools/record_spell_clip.py --pack-only bolt    # re-encode the frames already in scratch_bal/clips/bolt (no Godot run)

Pipeline per spell id (see docs/DECISIONS.md "Spell preview clips"):
  1. godot --write-movie <scratch>/f.png --fixed-fps 30  res://tools/spell_clip.tscn -- --preview-spell=<id>
     (tools/spell_clip.gd: real arena, no HUD, one spell, a steady stream of ghouls; frame-exact whatever the machine load)
  2. drop the warm-up, keep every 2nd frame (15 fps), scale to 320x180
  3. godot/art/previews/<id>.webp   one lossy-WebP sprite sheet (8 columns), the shipped format (loaded by SpellPreview)
     godot/art/previews/<id>.webp.import   "keep" importer: the file ships as is, Godot never re-encodes it
     godot/art/previews/clip_index.gd      generated table (grid size, fps) next to the sheets, from tools/data/spell_clips.json
  4. art/ui_mockups/previews/<id>.webp   animated copy for the HTML mockups (not used by the game; --gifs adds a .gif too)

Needs Pillow (pip install pillow). No ffmpeg: the sheets are plain images, SpellPreview plays them with a shader.
"""
import argparse, json, math, os, shutil, subprocess, sys, time
from pathlib import Path
from PIL import Image

GODOT = os.environ.get("GODOT", r"C:\Users\andre\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe")
HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent                      # godot/
REPO = PROJECT.parent
SCRATCH = REPO / "scratch_bal" / "clips"   # git-ignored
PREVIEWS = PROJECT / "art" / "previews"
MOCKUPS = REPO / "art" / "ui_mockups" / "previews"
INDEX_JSON = HERE / "data" / "spell_clips.json"
REC_FPS = 30        # --fixed-fps of the recording
OUT_FPS = 15        # frames kept per second
FRAME_W, FRAME_H = 320, 180
COLS = 8
WEBP_QUALITY = 88   # sheet quality: ~0.6-1.0 MB a clip (all 16 stay well under the 25 MB budget)

MAKE_GIFS = False   # --gifs
BASE_IDS = ["bolt", "orbit", "nova", "fireball", "chain_spark", "thornline", "spirit_beam", "moon_glaive",
            "tentacle_slap", "garlic", "trail", "delayed_blasts", "mega_bomb", "traps", "ricochet", "time_bomb"]


def record(spell_id: str, level, seconds: float, warmup: float, extra: list[str]) -> Path:
    out = SCRATCH / spell_id
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    cmd = [GODOT, "--path", str(PROJECT), "--position", "-10000,-10000", "--audio-driver", "Dummy",
           "--write-movie", str(out / "f.png").replace("\\", "/"), "--fixed-fps", str(REC_FPS),
           "res://tools/spell_clip.tscn", "--", f"--preview-spell={spell_id}", f"--seconds={seconds}", f"--warmup={warmup}"]
    if level:
        cmd.append(f"--level={level}")
    cmd += extra
    # Other people edit this checkout while clips are recorded: a half-saved script makes the game fail to start. Wait and retry.
    for attempt in range(1, 5):
        shutil.rmtree(out, ignore_errors=True)
        out.mkdir(parents=True)
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=420)
        if "SPELL_CLIP_DONE" in r.stdout and "SCRIPT ERROR" not in r.stdout + r.stderr:
            break
        errs = [l for l in (r.stdout + r.stderr).splitlines() if "ERROR" in l][:4]
        print(f"  attempt {attempt} failed: {errs}")
        time.sleep(45)
    else:
        raise SystemExit(f"recording {spell_id} failed")
    return out


def grab_frames(out: Path, seconds: float, warmup: float) -> list[Image.Image]:
    first = int(round(warmup * REC_FPS)) + 1          # frame files are numbered from 0; the recorder quits at (warmup+seconds)*30
    step = REC_FPS // OUT_FPS
    last = int(round((warmup + seconds) * REC_FPS))
    frames = []
    for n in range(first, last, step):
        p = out / f"f{n:08d}.png"
        if not p.exists():
            break
        im = Image.open(p).convert("RGB")
        frames.append(im.resize((FRAME_W, FRAME_H), Image.LANCZOS))
    if not frames:
        raise SystemExit(f"no frames in {out}")
    return frames


def pack(spell_id: str, frames: list[Image.Image]) -> dict:
    n = len(frames)
    rows = math.ceil(n / COLS)
    sheet = Image.new("RGB", (COLS * FRAME_W, rows * FRAME_H), (0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % COLS) * FRAME_W, (i // COLS) * FRAME_H))
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    path = PREVIEWS / f"{spell_id}.webp"
    sheet.save(path, "WEBP", quality=WEBP_QUALITY, method=6)
    (PREVIEWS / f"{spell_id}.webp.import").write_text('[remap]\n\nimporter="keep"\n')
    MOCKUPS.mkdir(parents=True, exist_ok=True)
    ms = int(round(1000 / OUT_FPS))
    frames[0].save(MOCKUPS / f"{spell_id}.webp", "WEBP", save_all=True, append_images=frames[1:], duration=ms, loop=0, quality=80, method=4)
    if MAKE_GIFS:   # ~2 MB a clip: off by default, animated WebP plays in every current browser
        frames[0].save(MOCKUPS / f"{spell_id}.gif", save_all=True, append_images=frames[1:], duration=ms, loop=0, optimize=True)
    meta = {"cols": COLS, "rows": rows, "frames": n, "fps": OUT_FPS, "w": FRAME_W, "h": FRAME_H, "bytes": path.stat().st_size}
    print(f"  {spell_id}: {n} frames, {path.stat().st_size / 1024:.0f} KB sheet, mockup webp {(MOCKUPS / (spell_id + '.webp')).stat().st_size / 1024:.0f} KB")
    return meta


CLIP_CFG = HERE / "data" / "clip_cfg"   # optional per-spell <id>.json: {"cfg": {...recorder overrides}, "line": "..."}
LOCK = INDEX_JSON.with_suffix(".lock")


def default_line(sid: str) -> str:
    """The stage line of a clip with no hand-written one: tools/data/clip_cfg/<id>.json "line", else the .tres blurb."""
    p = CLIP_CFG / f"{sid}.json"
    if p.exists():
        line = json.loads(p.read_text()).get("line", "")
        if line:
            return line
    for folder in ("fusions", "evolutions"):
        t = PROJECT / "content" / folder / f"{sid}.tres"
        if t.exists():
            for row in t.read_text(encoding="utf-8").splitlines():
                if row.startswith("blurb = "):
                    return row[len("blurb = "):].strip().strip('"')
    return ""


def write_index(index: dict) -> None:
    """Merges `index` into the index on disk under a lock file, so several recorders can run at once (parallel batches)."""
    INDEX_JSON.parent.mkdir(parents=True, exist_ok=True)
    for _ in range(600):
        try:
            fd = os.open(LOCK, os.O_CREAT | os.O_EXCL)
            os.close(fd)
            break
        except FileExistsError:
            time.sleep(0.1)
    try:
        disk = json.loads(INDEX_JSON.read_text()) if INDEX_JSON.exists() else {}
        mine = set(index)   # only the clips of this call get a default line (others are left as their recorder wrote them)
        for sid, m in index.items():
            disk[sid] = {**disk.get(sid, {}), **m}
        for sid, m in disk.items():
            if sid in mine and not m.get("line"):
                line = default_line(sid)
                if line:
                    m["line"] = line
        index.clear()
        index.update(disk)
        INDEX_JSON.write_text(json.dumps(index, indent=1, sort_keys=True))
        _write_clip_index(index)
    finally:
        try:
            os.remove(LOCK)
        except FileNotFoundError:
            pass


def _write_clip_index(index: dict) -> None:
    lines = ["class_name SpellClipIndex",
             "extends RefCounted",
             "## GENERATED by tools/record_spell_clip.py (source: tools/data/spell_clips.json). Do not edit by hand.",
             "## spell id -> sprite sheet art/previews/<id>.webp: `cols` x `rows` grid of `w` x `h` frames, `frames` of them, played at `fps`.",
             "## `line` is the one short sentence the preview stage shows under the clip (edit it in tools/data/spell_clips.json, then run --reindex).",
             "const CLIPS := {"]
    for sid in sorted(index):
        m = index[sid]
        line = str(m.get("line", "")).replace('"', "'")
        lines.append(f'\t"{sid}": {{"cols": {m["cols"]}, "rows": {m["rows"]}, "frames": {m["frames"]}, "fps": {m["fps"]}, "w": {m["w"]}, "h": {m["h"]}, "line": "{line}"}},')
    lines.append("}")
    (PREVIEWS / "clip_index.gd").write_text("\n".join(lines) + "\n")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--level", type=int, default=0, help="spell level (default: tools/spell_clip.gd CFG)")
    ap.add_argument("--seconds", type=float, default=5.0)
    ap.add_argument("--warmup", type=float, default=3.0)
    ap.add_argument("--gifs", action="store_true", help="also write art/ui_mockups/previews/<id>.gif (about 2 MB each)")
    ap.add_argument("--reindex", action="store_true", help="only rewrite art/previews/clip_index.gd from tools/data/spell_clips.json (after editing a line)")
    ap.add_argument("--pack-only", action="store_true", help="re-encode frames already recorded under scratch_bal/clips/<id>")
    ap.add_argument("--extra", nargs="*", default=[], help="more recorder flags, e.g. --cam-dist=10")
    a = ap.parse_args()
    global MAKE_GIFS
    MAKE_GIFS = a.gifs
    ids = a.ids or BASE_IDS
    index = json.loads(INDEX_JSON.read_text()) if INDEX_JSON.exists() else {}
    if a.reindex:
        write_index(index)
        print("clip_index.gd rewritten,", len(index), "clips")
        return
    for sid in ids:
        print(f"== {sid}")
        out = SCRATCH / sid if a.pack_only else record(sid, a.level, a.seconds, a.warmup, a.extra)
        index[sid] = {**index.get(sid, {}), **pack(sid, grab_frames(out, a.seconds, a.warmup))}   # keeps the hand-written "line"
        write_index({sid: index[sid]})   # after every clip (merged into the file on disk): an interrupted run keeps what is done
    index = json.loads(INDEX_JSON.read_text())
    total = sum(m["bytes"] for m in index.values())
    print(f"clips: {len(index)}, sheets total {total / 1048576:.1f} MB")


if __name__ == "__main__":
    main()
