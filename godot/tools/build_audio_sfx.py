import subprocess, os, re, sys, shutil
FF=sys.argv[1]; EX=sys.argv[2]; OUT=sys.argv[3]; TMP=sys.argv[4]
os.makedirs(OUT,exist_ok=True); os.makedirs(TMP,exist_ok=True)
P={"ii":"interface-sounds/Audio","im":"impact-sounds/Audio","rpg":"rpg-audio/Audio","da":"digital-audio/Audio","ui":"ui-audio/Audio","sf":"sci-fi-sounds/Audio","ca":"casino-audio/Audio","mj":"music-jingles/Audio"}
OGA=os.path.join(os.path.dirname(EX),"ogaz")
def src(s):
    pk,name=s.split("/",1)
    if pk=="oga":   # CC0 files from OpenGameArt: looked up by file stem anywhere under dl/ogaz
        for r,d,fs in os.walk(OGA):
            for f in fs:
                if os.path.splitext(f)[0]==name and f.lower().endswith((".wav",".ogg")): return os.path.join(r,f)
        raise SystemExit("missing "+s)
    base=os.path.join(EX,P[pk])
    for r,d,fs in os.walk(base):
        for f in fs:
            if f==name+".ogg": return os.path.join(r,f)
    raise SystemExit("missing "+s)
def run(args):
    p=subprocess.run([FF,"-v","error","-y"]+args,capture_output=True,text=True)
    if p.returncode: print(p.stderr); raise SystemExit(1)
    return p.stderr
def meanvol(f):
    p=subprocess.run([FF,"-nostats","-i",f,"-af","volumedetect","-f","null","-"],capture_output=True,text=True)
    m=re.search(r"mean_volume: (-?[\d.]+) dB",p.stderr); return float(m.group(1)) if m else -30.0
TRIM="silenceremove=start_periods=1:start_threshold=-55dB:start_silence=0.01,areverse,silenceremove=start_periods=1:start_threshold=-55dB:start_silence=0.03,areverse"
def finish(tmpwav,outname,target,maxlen=None,fade=0.03):
    f=tmpwav
    t=os.path.join(TMP,"t_"+outname+".wav")
    af=TRIM
    run(["-i",f,"-ac","1","-ar","44100","-af",af]+(["-t",str(maxlen)] if maxlen else [])+[t])
    mv=meanvol(t); g=target-mv
    dur=float(subprocess.run([os.path.join(os.path.dirname(FF),"ffprobe.exe"),"-v","error","-show_entries","format=duration","-of","csv=p=0",t],capture_output=True,text=True).stdout)
    fd=min(fade,dur/4)
    run(["-i",t,"-af",f"volume={g}dB,alimiter=limit=0.89:level=false,afade=t=in:d=0.002,afade=t=out:st={max(dur-fd,0)}:d={fd}","-c:a","libvorbis","-q:a","4",os.path.join(OUT,outname+".ogg")])
def single(name,files,target=-20.0,maxlen=None):
    for i,s in enumerate(files):
        finish(src(s),f"{name}_{i+1}" if len(files)>1 else name,target,maxlen)
def mix(name,parts,target=-20.0,maxlen=None,fade=0.03):
    # parts: (source or tmpfile, delay_s, gain_db)
    ins=[];fl=[]
    for i,pt in enumerate(parts):
        s,d,g=pt[:3]; flt=pt[3] if len(pt)>3 else ""   # optional ffmpeg filter chain for this layer
        ins+=["-i",s if os.path.isabs(s) else src(s)]
        fl.append(f"[{i}:a]aformat=sample_rates=44100:channel_layouts=mono,aresample=44100"+(","+flt if flt else "")+f",volume={g}dB,adelay={int(d*1000)}[a{i}]")
    fl.append("".join(f"[a{i}]" for i in range(len(parts)))+f"amix=inputs={len(parts)}:normalize=0:duration=longest[o]")
    w=os.path.join(TMP,"m_"+name+".wav")
    run(ins+["-filter_complex",";".join(fl),"-map","[o]",w])
    finish(w,name,target,maxlen,fade)
def gen(name,filt,dur,target=-20.0):
    w=os.path.join(TMP,"g_"+name+".wav")
    run(["-f","lavfi","-i",filt,"-t",str(dur),w]); finish(w,name,target)

S=single
def var(name, variants, target=-24.0, maxlen=None, fade=0.03):
    """Each entry of `variants` is a list of layers (source, delay_s, gain_db, ffmpeg filter); built as name_1..n."""
    for i,parts in enumerate(variants):
        mix(name if len(variants)==1 else f"{name}_{i+1}", parts, target, maxlen, fade)
T="asetpts=PTS-STARTPTS"
def cut(a,b): return f"atrim={a}:{b},{T}"
def pitch(r): return f"asetrate=44100*{r},aresample=44100"
def tail(st,d): return f"afade=t=out:st={st}:d={d}"
# ---- UI (press / confirm / back / error only, no hover)
S("ui_click",["ui/click2","ui/click3"],-21)
S("ui_back",["ii/back_001","ii/back_003"],-22)
S("ui_confirm",["ii/confirmation_001","ii/confirmation_003"],-21)
S("ui_error",["ii/error_004","ii/error_002"],-21)
S("ui_buy",["rpg/handleCoins","rpg/handleCoins2"],-21,0.6)
S("ui_refund",["ca/chips-handle-2"],-22,0.6)
S("ui_open",["ii/open_001"],-24)
S("ui_close",["ii/close_002"],-24)
S("ui_toggle",["ii/toggle_001"],-23)
S("ui_select_wizard",["ii/select_006"],-21)
S("lobby_join",["ii/maximize_004"],-22)
S("lobby_leave",["ii/minimize_004"],-22)
S("lobby_ready",["ii/switch_003"],-22)
mix("ui_unlock",[("mj/jingles_STEEL15",0,0),("mj/jingles_SAX10",0.5,-3)],-19)
S("card_select",["ca/card-place-2","ca/card-place-3"],-21)
S("reroll",["ca/card-shuffle"],-22,1.0)
S("banish",["ii/glitch_003"],-22,0.5)
S("skip",["ii/scroll_002"],-24,0.3)
mix("chest_open",[("rpg/metalLatch",0,0),("rpg/creak2",0.12,-6),("da/powerUp6",0.4,-8)],-19)
S("reel_tick",["ii/tick_001","ii/tick_004"],-24)
S("reel_thunk",["im/impactWood_heavy_001","im/impactPlank_medium_001"],-18)
mix("coin_shower",[("rpg/handleCoins",0,0),("rpg/handleCoins2",0.25,-1),("ca/chips-handle-1",0.5,-2),("rpg/handleCoins",0.8,-2),("ca/chips-handle-3",1.1,-3),("rpg/handleCoins2",1.4,-4)],-22,2.2)
S("fanfare_0",["mj/jingles_PIZZI16"],-19)
S("fanfare_1",["mj/jingles_STEEL15"],-19)
mix("fanfare_2",[("mj/jingles_STEEL10",0,0),("mj/jingles_SAX10",0.55,0),("da/powerUp11",0.1,-10)],-18)
mix("fanfare_3",[("mj/jingles_PIZZI10",0,0),("mj/jingles_STEEL15",0.5,0),("mj/jingles_SAX10",0.95,0),("mj/jingles_SAX02",1.5,0),("da/powerUp12",0.2,-9),("im/impactBell_heavy_001",1.5,-6)],-17)
# ---- spells: body (low-mid thump / whoosh) + character + short tail, no synth lasers
# Magic Bolt: soft airy whoosh / crystalline chime on hit
var("cast_bolt",[[("oga/"+w,0,0,"highpass=f=250,lowpass=f=4500,"+cut(0,0.24)+","+tail(0.12,0.12)),("oga/magic1",0.02,-10,"highpass=f=1800,"+cut(0,0.3)+","+tail(0.15,0.15))] for w in ("swish-7","swish-9","swish-4")],-27)
var("hit_bolt",[[("im/impactSoft_medium_00%d"%k,0,0,"lowpass=f=520"),("ii/glass_00%d"%g,0,-3,"highpass=f=1500,"+cut(0,0.28)+","+tail(0.12,0.16)),("im/impactGlass_light_00%d"%k,0,-10,"highpass=f=2500")] for k,g in ((0,4),(1,3),(2,5))],-26)
# Arcane Orbit: low humming swish per pass / dull magical thud on hit
var("cast_orbit",[[("oga/swish-3",0,0,pitch(0.75)+",lowpass=f=1100,highpass=f=120"),("oga/magic1",0,-12,"lowpass=f=900,"+cut(0,0.35)+","+tail(0.15,0.2))]],-27,0.45)
var("hit_orbit",[[("im/impactSoft_heavy_00%d"%k,0,0,"lowpass=f=420,"+cut(0,0.22)+","+tail(0.1,0.12)),("oga/magic1",0,-10,pitch(0.7)+",lowpass=f=1500,"+cut(0,0.26)+","+tail(0.1,0.16))] for k in (0,1,2)],-26)
# Frost Nova: ice crack / shatter + cold whoosh
var("cast_nova",[[("oga/"+ice,0,-3,"highpass=f=1500,"+cut(0,0.4)+","+tail(0.2,0.2)),("oga/swish-8",0,0,pitch(0.7)+",lowpass=f=3000,highpass=f=150"),("im/impactPlate_heavy_00%d"%k,0,-6,"lowpass=f=300,"+cut(0,0.3))] for k,ice in ((0,"LedasLuzta2"),(1,"LedasLuzta"))],-24,0.6)
# Fireball: fwoosh ignition / deep boom with crackle
var("cast_fireball",[[("oga/LEGIT_FIR_Fire_Staff 4-Audio",0,0,cut(0,0.5)+",highpass=f=150,"+tail(0.3,0.2)),("oga/swish-9",0,-4,pitch(0.8)+",lowpass=f=3500")],[("oga/LEGIT_FIR_Fire_Staff 13-Audio",0,0,cut(0,0.5)+",highpass=f=150,"+tail(0.3,0.2)),("oga/swish-3",0,-4,pitch(0.85)+",lowpass=f=3500")]],-26,0.5)
var("hit_fireball",[[("sf/lowFrequency_explosion_000",0,0,"lowpass=f=220,"+cut(0,0.7)+","+tail(0.4,0.3)),("oga/fireball",0,-3,cut(0,0.7)+",highpass=f=200,"+tail(0.4,0.3)),("oga/firecrack",0.05,-6,cut(a,a+0.5)+",highpass=f=1200")] for a in (2.48,0.83)],-22,0.9)
# Chain Spark: dry electric crackle / snap with a low thud
var("cast_chain",[[("oga/firecrack",0,0,cut(a,a+0.22)+",highpass=f=2500,"+pitch(1.25)),("im/impactMetal_light_00%d"%k,0,-2,"highpass=f=3000,"+cut(0,0.1)),("sf/lowFrequency_explosion_001",0,-11,"lowpass=f=160,"+cut(0,0.25)+","+tail(0.1,0.15))] for k,a in ((1,2.48),(2,0.83),(0,1.53))],-26,0.35)
# Thornline: woody creak / whip + leafy rustle; thorn stab on hit
var("cast_thorn",[[("rpg/creak1",0,-2,cut(0,0.3)+",highpass=f=200,"+tail(0.18,0.12)),("oga/swish-12",0.02,-3,""),("oga/cloth",0.05,-8,"highpass=f=2000,"+cut(0,0.25))],[("rpg/creak3",0,-2,cut(0,0.3)+",highpass=f=200,"+tail(0.18,0.12)),("oga/swish-10",0.02,-3,""),("oga/cloth-heavy",0.05,-9,"highpass=f=2000,"+cut(0,0.25))]],-27,0.4)
var("hit_thorn",[[("im/impactWood_light_00%d"%k,0,0,"highpass=f=200"),("rpg/knifeSlice2",0,-6,cut(0,0.12)),("im/impactSoft_medium_00%d"%k,0,-3,"lowpass=f=400")] for k in (0,1,2)],-26)
# Spirit Beam: airy swell with a low body
var("cast_beam",[[("oga/spell",0,0,cut(0,0.8)+",highpass=f=200,afade=t=in:d=0.1,"+tail(0.5,0.3)),("oga/swish-5",0,-6,pitch(0.7)+",lowpass=f=2500"),("im/impactSoft_heavy_000",0,-6,"lowpass=f=200,"+cut(0,0.4))]],-26,0.8)
# Moon Glaive: blade slice / metal clink with a thunk
var("cast_glaive",[[("rpg/knifeSlice",0,-1,"highpass=f=300,"+cut(0,0.3)),("oga/swish-1",0,0,"highpass=f=300")],[("rpg/knifeSlice2",0,-1,"highpass=f=300,"+cut(0,0.3)),("oga/swish-2",0,0,"highpass=f=300")]],-27,0.35)
var("hit_glaive",[[("im/impactMetal_light_00%d"%k,0,-2,"highpass=f=500"),("im/impactPunch_medium_00%d"%k,0,0,"lowpass=f=450,"+cut(0,0.2))] for k in (0,1,2)],-26)
# Wisp Familiar: soft bubbly puff / small pop
var("cast_wisp",[[("oga/bubble",0,-1,"highpass=f=250,"+cut(0,0.3)),("oga/swish-2",0,-6,"highpass=f=300,lowpass=f=3000")]],-28,0.35)
var("hit_wisp",[[("oga/bubble2",0,0,pitch(1.3)+","+cut(0,0.2)),("im/impactSoft_medium_000",0,-3,"lowpass=f=500")]],-28)
# evolved spells add this low layer on top of the (pitched down) parent sounds
var("cast_evo",[[("sf/lowFrequency_explosion_001",0,0,"lowpass=f=180,"+cut(0,0.5)+","+tail(0.25,0.25)),("im/impactPlate_heavy_000",0,-6,"lowpass=f=300,"+cut(0,0.3))]],-24,0.5)
# ---- combat (meaty thud / squish / bone clack, not blips)
var("enemy_hit",[[("im/impactSoft_medium_00%d"%k,0,0,"lowpass=f=700"),("im/impactWood_light_00%d"%k,0,-4,"highpass=f=1200,"+cut(0,0.1))] for k in (0,1,2)],-30)
var("enemy_die",[[("oga/bubble3",0,-2,pitch(0.75)+",lowpass=f=2500,"+cut(0,0.3)),("im/impactSoft_heavy_00%d"%k,0,0,"lowpass=f=500,"+cut(0,0.25)),("im/impactWood_light_00%d"%k,0.03,-8,"highpass=f=1500,"+cut(0,0.1))] for k in (0,1,2)],-27)
var("enemy_die_elite",[[("im/impactPunch_heavy_003",0,0,"lowpass=f=900"),("oga/bubble",0,-3,pitch(0.7)+",lowpass=f=2500,"+cut(0,0.4)),("im/impactMetal_light_002",0,-8,"highpass=f=1200")],[("im/impactPlate_heavy_002",0,0,"lowpass=f=900"),("oga/bubble2",0,-3,pitch(0.7)+",lowpass=f=2500,"+cut(0,0.4)),("im/impactWood_medium_002",0,-6,"highpass=f=1000")]],-21)
S("player_hurt",["im/impactPunch_heavy_000","im/impactPunch_heavy_001","im/impactPunch_heavy_002"],-17)
mix("player_death",[("sf/lowFrequency_explosion_001",0,0),("da/lowDown",0.1,-4)],-17)
S("downed",["da/zapThreeToneDown"],-19)
S("revive",["da/zapThreeToneUp"],-19)
S("bled_out",["da/lowDown"],-19)
S("second_wind",["da/powerUp12"],-19)
S("bomb",["sf/explosionCrunch_002"],-18)
mix("freeze",[("im/impactGlass_heavy_001",0,0),("oga/freeze",0,-4,cut(0,1.0)+","+tail(0.6,0.4))],-20)
# ---- pickups / progress
mix("pickup_soft",[("ii/pluck_002",0,0,"lowpass=f=3500")],-28)   # the ONE sound for gold and XP gems
S("heal",["da/powerUp2"],-23)
S("spell_gained",["da/pepSound2"],-21)
mix("levelup",[("mj/jingles_STEEL15",0,0),("mj/jingles_PIZZI16",0,-4),("da/powerUp11",0.05,-14)],-19,0.75,0.2)
mix("fusion",[("sf/forceField_000",0,-2),("mj/jingles_STEEL15",0.1,0),("da/powerUp9",0.25,-6),("sf/lowFrequency_explosion_001",0,-5,"lowpass=f=200,"+cut(0,0.5))],-18,1.0,0.15)
mix("evolution",[("sf/lowFrequency_explosion_000",0,-3,"lowpass=f=250"),("mj/jingles_SAX02",0.2,0),("da/powerUp12",0.3,-6),("im/impactBell_heavy_000",0.8,-6)],-17,1.5,0.25)
# ---- bosses / events
mix("boss_spawn",[("im/impactBell_heavy_000",0,0),("sf/lowFrequency_explosion_000",0,-4)],-16)
S("elite_spawn",["im/impactBell_heavy_002"],-21)
S("boss_warn",["da/lowThreeTone"],-18)
S("wave_warn",["da/threeTone2"],-21)
S("haz_boss",["sf/explosionCrunch_003","sf/explosionCrunch_004"],-21,1.0)
mix("boss_phase",[("sf/lowFrequency_explosion_001",0,0),("im/impactBell_heavy_001",0.05,-3)],-16)
mix("boss_defeated",[("im/impactBell_heavy_000",0,0),("mj/jingles_STEEL10",0.3,0),("mj/jingles_SAX02",0.8,0),("sf/explosionCrunch_000",0,-6)],-16)
S("shrine",["da/powerUp6"],-22)
S("curse",["sf/slime_001"],-21,1.2)
S("obj_start",["im/impactBell_heavy_004"],-21)
S("obj_fail",["ii/error_006"],-22)
mix("obj_win",[("mj/jingles_STEEL15",0,0),("da/powerUp7",0.1,-8)],-19)
w=os.path.join(TMP,"hb.wav")
run(["-f","lavfi","-i","aevalsrc='0.9*sin(2*PI*52*t)*exp(-14*t)+0.6*sin(2*PI*52*(t-0.26))*exp(-14*(t-0.26))*gte(t,0.26)':s=44100:d=0.9",w])
finish(w,"heartbeat",-19)
mix("stinger_win",[("mj/jingles_PIZZI10",0,0),("mj/jingles_STEEL15",0.6,0),("mj/jingles_SAX10",1.1,0),("mj/jingles_SAX02",1.65,0),("da/powerUp12",0.3,-8),("im/impactBell_heavy_001",2.0,-4)],-17)
mix("stinger_defeat",[("mj/jingles_PIZZI11",0,0),("mj/jingles_STEEL14",0.7,0),("mj/jingles_SAX01",1.4,-2),("da/lowDown",1.6,-6)],-19)
print("done")
