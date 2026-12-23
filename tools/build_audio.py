# Нарезает и приводит к одному виду звуки -> assets/audio. blender -b --factory-startup -P tools/build_audio.py
import aud, numpy as np, wave, os, shutil, glob
R = 44100
GUN = "_source/audio/firearms/Prepared SFX Library/"
F = "_source/foley/"
OUT = "assets/audio/"
os.makedirs(OUT, exist_ok=True)

def load(p, mono=True):
    s = aud.Sound(os.path.abspath(p))
    if s.specs[0] != R: s = s.resample(R, 2)
    d = s.data().astype(np.float64)
    return d.mean(axis=1) if mono and d.ndim > 1 else d

def save(name, d, peak=0.9, fade=0.08):
    d = d / max(np.abs(d).max(), 1e-6) * peak
    n = min(int(fade * R), len(d)); d[-n:] *= np.linspace(1, 0, n) ** 1.5
    with wave.open(OUT + name + ".wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((d * 32767).astype("<i2").tobytes())

def trim(d, th=0.02):
    i = np.argmax(np.abs(d) > th * np.abs(d).max()); return d[max(i - 60, 0):]

def shots(src, name, count, length):
    d = load(GUN + src); e = np.abs(d); on = []; i = 0; th = e.max() * 0.45
    while i < len(d) and len(on) < count:
        j = np.argmax(e[i:] > th)
        if e[i + j] <= th: break
        on.append(i + j); i += j + int(0.9 * R)
    for k, o in enumerate(on):
        nxt = on[k + 1] - 400 if k + 1 < len(on) else len(d)
        c = d[max(o - 80, 0):min(o + int(length * R), nxt)].copy()
        # Плотнее и громче: хвост поднимаем мягким ограничителем.
        c = np.tanh(c / np.abs(c).max() * 3.2); save(f"{name}_{k + 1}", c, 0.95, 0.35)
    print("ВЫСТРЕЛЫ", name, len(on))

shots("Walther PPQ/X_39P.wav", "shot_pistol", 3, 1.1)
shots("1911/A_42P.wav", "shot_heavy", 3, 1.1)
shots("Nova/O_21P.wav", "shot_shotgun", 3, 1.5)

def many(pat, name, n, length=1.2, peak=0.8):
    fs = sorted(glob.glob(F + pat, recursive=True))[:n]
    for k, f in enumerate(fs): save(f"{name}_{k + 1}", trim(load(f))[:int(length * R)].copy(), peak)
    print("НАБОР", name, len(fs))

many("x_Fantozzi-footsteps/**/*Stone*.ogg", "step", 6, 0.4, 0.5)
Z = "x_sfx_breaking_and_falling/**/"
def pick(p): return p if glob.glob(F + p) else p.replace("**/", "")
many(pick(Z + "*glass_breaking*"), "glass", 5); many(pick(Z + "*wood_breaking*"), "wood_break", 4); many(pick(Z + "*wood_hit*"), "wood_hit", 3)
many(pick(Z + "*metal_hit*"), "metal_hit", 5); many(pick(Z + "*rock_falling*"), "stone_hit", 5, 0.5, 0.6); many(pick(Z + "*metal_falling*"), "metal_fall", 3)
H = "x_independent_nu_ljudbank-hits_and_punches/**/"
many(pick(H + "hit0[1-6]*"), "flesh", 6, 0.5); many(pick(H + "hit2[0-3]*"), "body", 4, 0.8); many(pick(H + "hit3[0-3]*"), "bat", 4, 0.6)
def one(pat, name, length=2.0, peak=0.8):
    f = sorted(glob.glob(F + pat, recursive=True)); save(name, trim(load(f[0]))[:int(length * R)].copy(), peak) if f else print("НЕТ", pat)
one("reload.wav", "reload_pistol"); one("**/Rack.mp3", "rack"); one("**/First Shell.mp3", "shell_1"); one("**/Subsequent Shells.mp3", "shell_2", 0.7); one("singlebullet1.wav", "empty", 0.3)
one("**/explosion.ogg", "explosion", 3.0, 0.95); one("**/door_open.ogg", "door_open"); one("**/slam_03.ogg", "door_slam"); one("**/switch_01.ogg", "ui_click", 0.3, 0.5); one("**/switch_02.ogg", "ui_move", 0.3, 0.35); one("**/dishes_02.ogg", "dishes"); one("**/plop_01.ogg", "pill", 0.5)
h = load(F + "heartbeat_slow_0.wav"); save("heart", trim(h, 0.2)[:int(0.8 * R)].copy(), 0.9)
# Вход и выход из bullet time: низкий провал и обратный подъём.
t = np.linspace(0, 1.1, int(1.1 * R)); rng = np.random.default_rng(3); noise = np.cumsum(rng.normal(size=len(t))); noise -= np.convolve(noise, np.ones(900) / 900, "same"); noise /= np.abs(noise).max()
down = np.sin(2 * np.pi * np.cumsum(170 * np.exp(-t * 3.2) + 34) / R) * np.exp(-t * 2.4) + noise * 0.35 * np.exp(-t * 4)
save("slow_in", down.copy(), 0.8); save("slow_out", (down[::-1] * np.linspace(0.2, 1, len(t)) ** 2)[int(0.4 * R):].copy(), 0.55, 0.05)
b = np.random.default_rng(5).normal(size=int(0.22 * R)); tt = np.linspace(0, 1, len(b)); save("whiz", np.convolve(b, np.ones(9) / 9, "same") * np.exp(-((tt - 0.4) / 0.16) ** 2), 0.5)
for a, b in (("amb_rain_loop_1.ogg", "rain.ogg"), ("rain-gutter-loop_0.mp3", "gutter.mp3"), ("CoffeeBlack.ogg", "music_bar.ogg"), ("Noire_Crime_Time.ogg", "music_noir.ogg")): shutil.copy("_source/audio/" + a, OUT + b)
print("ГОТОВО", len(os.listdir(OUT)))
