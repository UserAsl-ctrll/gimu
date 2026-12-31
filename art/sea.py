"""Genera el mar en mosaico, en el azul del mapa. Uso: python art/sea.py"""
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).parent.parent / "assets" / "world"


def main(n=768, size=520.0):
    """Mar estadístico (espectro de Phillips): periódico, así encaja sin costuras."""
    for idx, (wind, seed, chop) in enumerate((((13, 5), 1, 1.0), ((6, -8), 2, 1.0))):
        r = np.random.default_rng(seed)
        k = np.fft.fftfreq(n, size / n) * 2 * np.pi
        KX, KY = np.meshgrid(k, k)
        K = np.hypot(KX, KY)
        K[0, 0] = 1
        V = math.hypot(*wind)
        Lw = V * V / 9.81
        c = (KX * wind[0] + KY * wind[1]) / (K * V)
        P = np.exp(-1 / (K * Lw) ** 2) / K**4 * (0.15 + c**2) * np.exp(-((K * 0.55) ** 2))
        P[0, 0] = 0
        H = np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * np.sqrt(P)).real
        H /= H.std()
        gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) * 0.9
        gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) * 0.9
        nz = 1 / np.sqrt(1 + gx**2 + gy**2)
        s = np.array([-0.55, -0.5, 0.67])
        lam = np.clip((-gx * s[0] - gy * s[1] + s[2]) * nz, 0, 1)
        spec = np.clip((-gx * -0.36 - gy * -0.33 + 0.87) * nz, 0, 1) ** 60
        rgb = lambda h: np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])
        if idx == 0:
            # Poco contraste a propósito: el agua es fondo, y lo claro se reserva para barcos y espuma.
            t = np.clip((lam - 0.35) / 0.6, 0, 1)[..., None]
            img = rgb("#151c4b") * (1 - t) + rgb("#28336f") * t
            img = img + (spec * 0.05)[..., None]
            Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(OUT / "sea.webp", quality=88)
        else:
            a = np.clip((lam - 0.62) * 0.9 + spec * 0.35, 0, 0.6)
            img = np.dstack([np.full((n, n), 0.68), np.full((n, n), 0.75), np.full((n, n), 0.97), a])
            Image.fromarray((img * 255).astype(np.uint8)).save(OUT / "glint.webp", quality=80)


def wake():
    """Estela: espuma revuelta en el centro y dos crestas claras a los lados. Se repite a lo largo."""
    w, h = 128, 512
    x = np.abs(np.linspace(-1, 1, w))[None, :]
    rng = np.random.default_rng(5)

    def noise(sx, sy):
        n = gaussian_filter(rng.normal(size=(h, w)), (sy, sx), mode=("wrap", "nearest"))
        return (n - n.min()) / (n.max() - n.min())

    churn = noise(3, 7) * 0.6 + noise(1.6, 3) * 0.4
    churn = np.clip((churn - 0.36) * 3.0, 0, 1)
    core = np.exp(-((x / 0.42) ** 2)) * (0.3 + 0.7 * churn)
    crest = np.exp(-(((x - 0.72) / 0.12) ** 2)) * (0.15 + 0.6 * np.clip((noise(2, 14) - 0.35) * 3, 0, 1))
    a = np.clip(core + crest * 0.55, 0, 1) * np.clip((1 - x) * 6, 0, 1)
    rgba = np.dstack([np.full((h, w, 3), 255, np.uint8), (a * 255).astype(np.uint8)])
    Image.fromarray(rgba, "RGBA").save(OUT / "wake.webp", quality=85)


if __name__ == "__main__":
    main()
    wake()
