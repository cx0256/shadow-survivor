"""Generate original short PCM effects and ambient loop, reproducibly, without external assets."""
import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'assets' / 'audio' / 'combat'
OUT.mkdir(parents=True, exist_ok=True)
RATE = 22050


def write(name, duration, make, edge_fade=True):
    rng = random.Random(513)
    values = []
    total = int(duration * RATE)
    for i in range(total):
        t = i / RATE
        edge = (min(1.0, t / .004) * min(1.0, (duration - t) / .015)) if edge_fade else 1.0
        values.append(int(max(-1.0, min(1.0, make(t, rng))) * edge * 27000))
    with wave.open(str(OUT / (name + '.wav')), 'wb') as output:
        output.setparams((1, 2, RATE, len(values), 'NONE', 'not compressed'))
        output.writeframes(struct.pack('<' + 'h' * len(values), *values))


def chime(t, freqs, step=0.075, decay=11.0):
    acc = 0.0
    for idx, f in enumerate(freqs):
        dt = t - idx * step
        if dt >= 0:
            acc += (math.sin(2 * math.pi * f * dt) + 0.35 * math.sin(4 * math.pi * f * dt)) * math.exp(-dt * decay)
    return acc * 0.5


write('swing', .14, lambda t, r: (r.uniform(-1, 1) * .5 + math.sin(2 * math.pi * (900 * t - 1800 * t * t)) * .12) * math.sin(math.pi * t / .14) ** 1.5)
write('hit', .10, lambda t, r: (math.sin(2 * math.pi * (190 * t - 450 * t * t)) * .65 + r.uniform(-1, 1) * .28) * math.exp(-t * 42))
write('crit', .18, lambda t, r: (math.sin(2 * math.pi * (260 * t - 450 * t * t)) * .55 + r.uniform(-1, 1) * .4) * math.exp(-t * 28))
write('pickup', .08, lambda t, r: (math.sin(2 * math.pi * (680 + 1800 * t) * t) * .55 + math.sin(2 * math.pi * 1360 * t) * .2) * math.exp(-t * 36))
write('dodge', .13, lambda t, r: (r.uniform(-1, 1) * .35 + math.sin(2 * math.pi * (380 * t - 600 * t * t)) * .4) * math.exp(-t * 22))
write('counter', .22, lambda t, r: chime(t, (784, 1175), step=0.03, decay=16))
write('ignite', .30, lambda t, r: (math.sin(2 * math.pi * (110 + 90 * math.exp(-t * 8)) * t) * .65 + r.uniform(-1, 1) * .35) * math.exp(-t * 10))
write('buy', .14, lambda t, r: chime(t, (523.25, 659.25), step=0.045, decay=20))
write('fuse', .24, lambda t, r: chime(t, (440, 587.3, 880), step=0.055, decay=14))
write('evolve', .36, lambda t, r: chime(t, (523.25, 659.25, 783.99, 1046.5), step=0.06, decay=9))
write('boss_warn', .32, lambda t, r: (math.sin(2 * math.pi * 140 * t) * .6 + math.sin(2 * math.pi * 210 * t) * .25) * (0.5 + 0.5 * math.sin(2 * math.pi * 9 * t)) * math.exp(-t * 4))
write('hurt', .18, lambda t, r: (math.sin(2 * math.pi * (150 - 300 * t) * t) * .65 + r.uniform(-1, 1) * .35) * math.exp(-t * 18))
write('win', .45, lambda t, r: chime(t, (523.25, 659.25, 783.99, 1046.5), step=0.085, decay=7))
write('lose', .42, lambda t, r: chime(t, (392.0, 349.2, 293.7, 220.0), step=0.09, decay=6.5))
write('levelup', .34, lambda t, r: chime(t, (587.33, 739.99, 880.0, 1174.66), step=0.052, decay=10.5))
write('lightning', .16, lambda t, r: (r.uniform(-1, 1) * .52 + math.sin(2 * math.pi * (1320 - 2400 * t) * t) * .42) * math.exp(-t * 24))
write('execute', .20, lambda t, r: (math.sin(2 * math.pi * (320 - 520 * t) * t) * .68 + chime(t, (987.77, 1318.5), step=0.025, decay=18) * .45) * math.exp(-t * 14))
write(
    'bgm_loop',
    4.0,
    lambda t, r: (
        math.sin(2 * math.pi * 55 * t) * .22
        + math.sin(2 * math.pi * 82.41 * t) * (.12 + .08 * math.sin(2 * math.pi * 0.5 * t))
        + math.sin(2 * math.pi * 110 * t) * (.07 * max(0.0, math.sin(2 * math.pi * 2.0 * t)))
    ),
    edge_fade=False,
)
print('Generated 18 PCM combat/UI/BGM audio effects')
