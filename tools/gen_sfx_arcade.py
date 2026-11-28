#!/usr/bin/env python3
"""ARCADE yan modlarının ses efektleri (sıfırdan sentez, dış kaynak yok). gen_sfx.py'nin yardımcılarını kullanır.

Kullanım: python3 tools/gen_sfx_arcade.py  ->  audio/sfx/{flip,coin,boom,crush,gate}.wav
- flip : Polarity Dash kutup değiştirme (kısa, yukarı/aşağı süzülen mıknatıs vınlaması)
- coin : coin toplama (iki notalı parlak çın)
- boom : bomba patlaması (gürültü patlaması + alçak gümleme)
- crush: Magnet Vortex hurda öğütücü (girdaba çekilen metal tıkırtıları + yükselen vınlama)
- gate : renk kapısından geçiş (kısa parlak süpürme)
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gen_sfx import SR, write, bell, Bandpass  # noqa: E402

random.seed(11)


def flip():
    dur = 0.16
    n = int(SR * dur)
    out, ph = [], 0.0
    for i in range(n):
        t = i / SR
        x = t / dur
        f = 520 + 900 * x * (1 - x) * 2.2
        ph += 2 * math.pi * f / SR
        s = math.sin(ph) * 0.6 + math.sin(ph * 2.01) * 0.25 + (random.random() * 2 - 1) * 0.05
        out.append(s * min(1, t / 0.006) * (1 - x) ** 1.6)
    return out


def coin():
    dur = 0.32
    n = int(SR * dur)
    return [bell(1975.5, i / SR) * 0.8 + bell(2637.0, i / SR - 0.055) for i in range(n)]


def boom():
    dur = 0.9
    n = int(SR * dur)
    out, lp = [], 0.0
    bp = Bandpass(900, 1200)
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.08
        crack = bp(noise) * math.exp(-t * 18) * 1.4
        rumble = lp * 3.0 * math.exp(-t * 4.5)
        thump = math.sin(2 * math.pi * (70 - 30 * t) * t) * math.exp(-t * 6) * 0.9
        out.append((crack + rumble + thump) * min(1, t / 0.003))
    return out


def crush():
    dur = 0.55
    n = int(SR * dur)
    out, ph = [], 0.0
    ticks = sorted(random.uniform(0.0, 0.38) for _ in range(9))
    for i in range(n):
        t = i / SR
        x = t / dur
        f = 180 + 520 * x
        ph += 2 * math.pi * f / SR
        hum = (math.sin(ph) + 0.4 * math.sin(ph * 3)) * 0.35 * math.sin(math.pi * x)
        tk = sum(bell(2400 + 300 * k, t - st) * 0.35 * math.exp(-(t - st) * 30) for k, st in enumerate(ticks) if t >= st)
        out.append(hum + tk)
    return out


def gate():
    dur = 0.22
    n = int(SR * dur)
    out, ph = [], 0.0
    for i in range(n):
        t = i / SR
        x = t / dur
        f = 900 + 1800 * x
        ph += 2 * math.pi * f / SR
        out.append((math.sin(ph) * 0.5 + math.sin(ph * 1.5) * 0.2) * math.sin(math.pi * x) ** 1.5)
    return out


if __name__ == "__main__":
    write("flip", flip(), peak=0.5)
    write("coin", coin(), peak=0.55)
    write("boom", boom(), peak=0.85)
    write("crush", crush(), peak=0.6)
    write("gate", gate(), peak=0.45)
