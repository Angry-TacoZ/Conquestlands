"""Generate 16 procedural 44.1 kHz 16-bit mono WAV SFX for Conquestlands."""

from pathlib import Path
import wave
import numpy as np


SR = 44100
ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "game" / "assets" / "audio" / "sfx"


def fft_bandpass(sig: np.ndarray, lo_hz: float, hi_hz: float) -> np.ndarray:
    freqs = np.fft.rfftfreq(len(sig), 1.0 / SR)
    spec = np.fft.rfft(sig)
    mask = (freqs >= lo_hz) & (freqs <= hi_hz)
    spec *= mask
    return np.fft.irfft(spec, n=len(sig))


def write_wav(name: str, samples: np.ndarray, target_peak: float = 0.78) -> tuple[int, float]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    peak = float(np.max(np.abs(samples)))
    if peak > 1e-6:
        samples = samples * (target_peak / peak)
    samples = np.clip(samples, -0.95, 0.95)
    pcm = (samples * 32767.0).astype(np.int16)
    out_path = OUT_DIR / f"{name}.wav"
    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    return len(pcm), float(np.max(np.abs(samples)))


def t_arr(dur: float) -> np.ndarray:
    return np.linspace(0.0, dur, int(SR * dur), endpoint=False, dtype=np.float64)


def env_exp(t: np.ndarray, attack: float, decay: float) -> np.ndarray:
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    d = np.exp(-t / max(decay, 1e-4))
    fade_out = np.clip((t[-1] - t) / 0.01, 0.0, 1.0)
    return a * d * fade_out


def sweep_sine(t: np.ndarray, f_start: float, f_end: float) -> np.ndarray:
    dur = t[-1] + (1.0 / SR)
    freq = f_start + (f_end - f_start) * (t / dur)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase)


def make_swing_whoosh(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.19)
    noise = fft_bandpass(rng.standard_normal(len(t)), 280.0, 1400.0)
    arch = np.sin(np.pi * (t / t[-1])) ** 1.4
    tone = sweep_sine(t, 360.0, 140.0) * 0.25
    return (noise * 1.6 + tone) * arch


def make_chop_wood(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.19)
    body = sweep_sine(t, 165.0, 72.0) * env_exp(t, 0.004, 0.055)
    crack = fft_bandpass(rng.standard_normal(len(t)), 700.0, 2600.0) * env_exp(t, 0.002, 0.028)
    return body * 0.85 + crack * 0.75


def make_mine_stone(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.22)
    clack = sweep_sine(t, 1900.0, 620.0) * env_exp(t, 0.002, 0.025)
    rock = sweep_sine(t, 340.0, 110.0) * env_exp(t, 0.004, 0.065)
    grit = fft_bandpass(rng.standard_normal(len(t)), 900.0, 4200.0) * env_exp(t, 0.002, 0.05)
    return clack * 0.55 + rock * 0.65 + grit * 0.8


def make_mine_ore(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.36)
    ring = (
        np.sin(2 * np.pi * 1180.0 * t) * 0.55
        + np.sin(2 * np.pi * 1840.0 * t) * 0.35
        + np.sin(2 * np.pi * 2760.0 * t) * 0.25
    ) * env_exp(t, 0.002, 0.14)
    grit = fft_bandpass(rng.standard_normal(len(t)), 1200.0, 4500.0) * env_exp(t, 0.002, 0.04)
    return ring + grit * 0.5


def make_harvest_hide(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.22)
    rustle = fft_bandpass(rng.standard_normal(len(t)), 350.0, 1800.0) * env_exp(t, 0.015, 0.075)
    thump = sweep_sine(t, 120.0, 68.0) * env_exp(t, 0.006, 0.045)
    return rustle * 0.9 + thump * 0.45


def make_node_break(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.48)
    boom = sweep_sine(t, 115.0, 38.0) * env_exp(t, 0.008, 0.16)
    crumble = fft_bandpass(rng.standard_normal(len(t)), 180.0, 1800.0) * env_exp(t, 0.01, 0.17)
    return boom * 0.85 + crumble * 0.95


def make_hit_flesh(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.16)
    thud = sweep_sine(t, 155.0, 52.0) * env_exp(t, 0.003, 0.048)
    snap = fft_bandpass(rng.standard_normal(len(t)), 450.0, 2200.0) * env_exp(t, 0.002, 0.025)
    return thud * 0.9 + snap * 0.65


def make_hit_structure(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.24)
    hollow = (sweep_sine(t, 195.0, 72.0) + 0.4 * np.sin(2 * np.pi * 240.0 * t)) * env_exp(t, 0.004, 0.075)
    rattle = fft_bandpass(rng.standard_normal(len(t)), 400.0, 2400.0) * env_exp(t, 0.003, 0.055)
    return hollow * 0.75 + rattle * 0.65


def make_structure_destroy(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.55)
    boom = sweep_sine(t, 130.0, 32.0) * env_exp(t, 0.006, 0.22)
    crash = fft_bandpass(rng.standard_normal(len(t)), 220.0, 3200.0) * env_exp(t, 0.01, 0.20)
    return boom * 0.9 + crash * 1.0


def make_bow_release(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.22)
    twang = (sweep_sine(t, 260.0, 155.0) + 0.35 * sweep_sine(t, 520.0, 310.0)) * env_exp(t, 0.003, 0.07)
    zip_air = fft_bandpass(rng.standard_normal(len(t)), 1400.0, 4800.0) * env_exp(t, 0.004, 0.045)
    return twang * 0.7 + zip_air * 0.5


def make_build_place(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.26)
    s1 = sweep_sine(t, 140.0, 75.0) * env_exp(t, 0.004, 0.055)
    t_shift = np.maximum(0.0, t - 0.085)
    mask2 = (t >= 0.085).astype(np.float64)
    s2 = sweep_sine(t, 175.0, 92.0) * env_exp(t_shift, 0.004, 0.065) * mask2
    clack = fft_bandpass(rng.standard_normal(len(t)), 500.0, 1900.0) * env_exp(t, 0.003, 0.03)
    return s1 * 0.7 + s2 * 0.8 + clack * 0.4


def make_smelt_bronze(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.45)
    hiss = fft_bandpass(rng.standard_normal(len(t)), 900.0, 5200.0) * env_exp(t, 0.02, 0.16)
    chime = (
        np.sin(2 * np.pi * 660.0 * t) * 0.5
        + np.sin(2 * np.pi * 990.0 * t) * 0.4
        + np.sin(2 * np.pi * 1320.0 * t) * 0.3
    ) * env_exp(t, 0.008, 0.18)
    return hiss * 0.55 + chime * 0.75


def make_horn(notes_hz: list[float], dur: float) -> np.ndarray:
    t = t_arr(dur)
    out = np.zeros_like(t)
    seg = dur / len(notes_hz)
    for idx, f in enumerate(notes_hz):
        t0 = idx * seg
        t1 = (idx + 1) * seg
        mask = ((t >= t0) & (t < t1)).astype(np.float64)
        lt = np.maximum(0.0, t - t0)
        env = np.clip(lt / 0.02, 0.0, 1.0) * np.exp(-lt / (seg * 0.65)) * mask
        brass = (
            np.sin(2 * np.pi * f * t) * 0.6
            + np.sin(2 * np.pi * f * 2.0 * t) * 0.32
            + np.sin(2 * np.pi * f * 3.0 * t) * 0.16
        )
        out += brass * env
    fade_end = np.clip((dur - t) / 0.02, 0.0, 1.0)
    return out * fade_end


def make_footstep(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.11)
    thud = sweep_sine(t, 110.0, 52.0) * env_exp(t, 0.004, 0.028)
    rustle = fft_bandpass(rng.standard_normal(len(t)), 350.0, 1500.0) * env_exp(t, 0.004, 0.025)
    return thud * 0.75 + rustle * 0.55


def make_ui_click(rng: np.random.Generator) -> np.ndarray:
    t = t_arr(0.065)
    tick = sweep_sine(t, 1050.0, 620.0) * env_exp(t, 0.001, 0.014)
    return tick


def main() -> None:
    rng = np.random.default_rng(42)
    generators = {
        "swing_whoosh": lambda: make_swing_whoosh(rng),
        "chop_wood": lambda: make_chop_wood(rng),
        "mine_stone": lambda: make_mine_stone(rng),
        "mine_ore": lambda: make_mine_ore(rng),
        "harvest_hide": lambda: make_harvest_hide(rng),
        "node_break": lambda: make_node_break(rng),
        "hit_flesh": lambda: make_hit_flesh(rng),
        "hit_structure": lambda: make_hit_structure(rng),
        "structure_destroy": lambda: make_structure_destroy(rng),
        "bow_release": lambda: make_bow_release(rng),
        "build_place": lambda: make_build_place(rng),
        "smelt_bronze": lambda: make_smelt_bronze(rng),
        "node_claim": lambda: make_horn([261.63, 392.00], 0.62),
        "node_steal": lambda: make_horn([293.66, 349.23, 440.00], 0.72),
        "footstep": lambda: make_footstep(rng),
        "ui_click": lambda: make_ui_click(rng),
    }

    for name, fn in generators.items():
        samples = fn()
        frames, peak = write_wav(name, samples)
        assert frames > 0 and 0.15 <= peak <= 0.95, f"Bad WAV {name}: frames={frames} peak={peak}"
        print(f"Generated {name}.wav ({frames} frames, peak={peak:.2f})")

    print(f"All {len(generators)} SFX WAV files written to {OUT_DIR}")


if __name__ == "__main__":
    main()
