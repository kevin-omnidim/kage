import json, os, queue, re, struct, sys, threading, wave

get = "--get" in sys.argv
os.environ["HF_HUB_OFFLINE"] = "0" if get else "1"
os.environ["TOKENIZERS_PARALLELISM"] = "false"
out = os.fdopen(os.dup(1), "wb")
os.dup2(2, 1)

MODEL = ("mlx-community/chatterbox-turbo-4bit", "c63817725071d7b5269c7b558772d6e8cbf59cec")
SPEAKERS = ("kyutai/tts-voices", "323332d33f997de8394f24a193e1a76df720e01a")
FILES = {
    "michael": "vctk/p360_023_enhanced", "jane": "vctk/p339_023_enhanced", "paul": "vctk/p259_023_enhanced",
    "george": "vctk/p315_023_enhanced", "vera": "vctk/p229_023_enhanced", "charles": "vctk/p254_023_enhanced",
    "eve": "vctk/p361_023_enhanced", "mary": "vctk/p333_023_enhanced", "marius": "voice-donations/Selfie",
    "alba": "alba-mackenna/casual", "peter_yearsley": "voice-zero/peter_yearsley", "caro_davy": "voice-zero/caro_davy",
    "arjun": "vctk/p251_023_enhanced", "kabir": "vctk/p376_023_enhanced", "meera": "vctk/p248_023_enhanced",
}
IDLE = 180
BROKEN = 0xFFFFFFFF

from huggingface_hub import hf_hub_download, snapshot_download

folder = snapshot_download(MODEL[0], revision=MODEL[1])
speaker = lambda name: hf_hub_download(SPEAKERS[0], FILES[name] + ".wav", revision=SPEAKERS[1])
if get:
    for name in FILES: speaker(name)

import mlx.core as mx
import numpy as np
from mlx_audio.tts.utils import load

mx.set_cache_limit(200 * 2**20)
model, known = load(folder), {}
RATE = 24000


LIVELY = os.path.join(os.path.dirname(sys.prefix), "lively")
JOY = "Oh wow, you will not believe this! [laugh] It worked, it actually worked! I am so happy for you, this is going to be amazing!"
lively = lambda name: os.path.join(LIVELY, name + ".wav")


def be(name, tone="plain"):
    glad = tone == "good" and os.path.exists(lively(name))
    if (name, glad) not in known:
        model.prepare_conditionals(lively(name) if glad else speaker(name))
        known[name, glad] = model._conds
    model._conds = known[name, glad]


def pitch(sound):
    found, size = [], RATE // 20
    for at in range(0, len(sound) - 2 * size, size // 2):
        piece = sound[at : at + size]
        if np.abs(piece).max() < 0.05: continue
        like = np.array([np.dot(piece, sound[at + k : at + k + size]) / (np.linalg.norm(piece) * np.linalg.norm(sound[at + k : at + k + size]) + 1e-9) for k in range(RATE // 400, RATE // 70)])
        best = int(np.argmax(like > 0.95 * like.max()))
        if like[best] > 0.7: found.append(RATE / (best + RATE // 400))
    middle = float(np.median(found))
    steps = 12 * np.log2(np.array(found) / middle)
    return middle, float(np.percentile(steps, 90) - np.percentile(steps, 10))


def enliven(name):
    be(name)
    say = lambda text, heat: trim(np.concatenate([np.array(r.audio, dtype=np.float32).reshape(-1) for r in model.generate(text=text, split_pattern=None, temperature=heat)]))
    usual, takes = pitch(say("I had a look at it this morning, and this is what I found.", 0.8))[0], []
    for heat in (0.9, 0.9, 1.0, 1.0):
        if not get and not asked.empty(): return False
        sound = say(JOY, heat)
        middle, moves = pitch(sound)
        if len(sound) > 5.5 * RATE and abs(np.log2(middle / usual)) < 0.42: takes.append((moves, sound))
    if not takes: return True
    os.makedirs(LIVELY, exist_ok=True)
    with wave.open(lively(name) + ".part", "wb") as f:
        f.setparams((1, 2, RATE, 0, "NONE", ""))
        f.writeframes((np.clip(max(takes, key=lambda t: t[0])[1], -1, 1) * 32767).astype("<i2").tobytes())
    os.replace(lively(name) + ".part", lively(name))
    return True


def trim(sound):
    loud = np.flatnonzero(np.abs(sound) > 0.006)
    if not len(loud): raise ValueError("no sound was made")
    return sound[max(0, loud[0] - RATE // 50) : loud[-1] + RATE // 8]


def make(name, text, tone="plain"):
    be(name, tone)
    most = 2.5 + 0.14 * len(re.sub(r"\[\w+\]", "", text))
    for _ in range(2):
        sound = trim(np.concatenate([np.array(r.audio, dtype=np.float32).reshape(-1) for r in model.generate(text=text, split_pattern=None)]))
        if len(sound) / RATE <= most: break
    return (np.clip(sound, -1, 1) * 32767).astype("<i2").tobytes()


def tell(turn, part, data, size=None):
    out.write(struct.pack("<III", turn, part, len(data) if size is None else size) + data)
    out.flush()


if get:
    for name in sys.argv[2:]:
        for _ in range(3):
            if not os.path.exists(lively(name)): enliven(name)
    sys.exit()

asked, newest, later, tried = queue.Queue(), 0, set(), set()


def read():
    global newest
    for line in sys.stdin:
        want = json.loads(line)
        newest = want["turn"]
        asked.put(want)
    os._exit(0)


threading.Thread(target=read, daemon=True).start()
while True:
    try: want = asked.get(timeout=10 if later else IDLE)
    except queue.Empty:
        if not later: os._exit(0)
        name = later.pop()
        try:
            if enliven(name): tried.add(name)
            else: later.add(name)
        except Exception as e:
            tried.add(name)
            print(e, file=sys.stderr)
        continue
    turn = want["turn"]
    for i, part in enumerate(want["parts"]):
        if turn != newest: break
        try:
            if not part["text"]: be(part["voice"], part["tone"]); tell(turn, i, b""); continue
            tell(turn, i, make(part["voice"], part["text"], part["tone"]))
        except Exception as e:
            print(e, file=sys.stderr)
            tell(turn, i, b"", BROKEN)
    later |= {p["voice"] for p in want["parts"] if p["text"] and p["voice"] in FILES and not os.path.exists(lively(p["voice"]))} - tried
