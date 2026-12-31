"""Planos de los barcos. Cada función construye un barco original con el kit."""
import math


def smooth(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------ República de Auria
def carrier(b):
    """Portaaviones ligero de asalto, 232 m, pista en ángulo y rampa."""
    L = 232
    b.hull(L, 31, 8.6, lambda s: 12.5, rake=0.075, flare=0.6, transom=0.86, fine=1.9, entry=0.56, mats=("hull", "dark"))
    z = 15.2
    ramp = lambda x: z + 5.2 * smooth(186, 236, x) ** 1.4
    # cubierta de vuelo: contorno por tramos (babor, estribor)
    P = [(-2, 15), (8, 17.5), (30, 23.5), (92, 27), (128, 26), (150, 18), (186, 16), (222, 10.5), (234, 8.5)]
    S = [(-2, 14), (10, 16), (48, 19), (60, 22), (150, 22), (164, 18), (190, 15.5), (222, 10.5), (234, 8.5)]

    def interp(T, x):
        for (x0, y0), (x1, y1) in zip(T, T[1:]):
            if x <= x1:
                return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
        return T[-1][1]

    n = 118
    v, f, u, w = [], [], [], []
    for i in range(n + 1):
        x = -2 + 236 * i / n
        p, s, zz = interp(P, x), interp(S, x), ramp(x)
        v += [(x, -s, zz), (x, p, zz)]
        h = b.deck_half(min(1, max(0, x / L)))
        u += [(x, -s, zz), (x, -s, zz - 1.5), (x * 0.99, -min(s, h), 11.2)]
        w += [(x, p, zz), (x, p, zz - 1.5), (x * 0.99, min(p, h), 11.2)]
    b.add("flight", v, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(n)])
    for m, k in ((u, 0), (w, 0)):
        b.add("hull", m, [(3 * i + j, 3 * i + 3 + j, 3 * i + 4 + j, 3 * i + 1 + j) for i in range(n) for j in (0, 1)])
        b.add("hull", [m[0], m[1], m[2]], [(0, 1, 2)])
    b.add("hull", [u[0], u[1], u[2], w[2], w[1], w[0]], [(0, 1, 2, 3, 4, 5)])
    b.add("dark", [u[-3], u[-2], u[-1], w[-1], w[-2], w[-3]], [(0, 1, 2, 3, 4, 5)])
    q = z + 0.04
    # pista en ángulo
    ax0, ay0, ax1, ay1 = -1, 0.5, 138, 19.5
    d = math.hypot(ax1 - ax0, ay1 - ay0)
    nx, ny = -(ay1 - ay0) / d, (ax1 - ax0) / d
    b.stripe(ax0, ay0, ax1, ay1, 0.5, q, dash=5, gap=4)
    for k in (-1, 1):
        cut = 0.70 if k > 0 else 1.0  # a babor la pista sale por la borda
        b.stripe(ax0 + nx * 10.5 * k, ay0 + ny * 10.5 * k, ax0 + nx * 10.5 * k + (ax1 - ax0) * cut, ay0 + ny * 10.5 * k + (ay1 - ay0) * cut, 0.45, q)
    for i in range(6):
        t = 5 + i * 1.0
        b.stripe(t - nx * 9, 1.1 - ny * 9, t + nx * 9, 1.1 + ny * 9, 0.4, q + 0.01)
    for i in range(4):
        t = 28 + i * 9
        cy = 0.5 + 19 * (t + 1) / 139
        b.tube((t - nx * 12, cy - ny * 12, q + 0.05), (t + nx * 12, cy + ny * 12, q + 0.05), 0.09, "black", seg=6)
    # carrera de despegue hacia la rampa
    for i in range(60):
        x0 = 112 + i * 2.0
        if x0 < 231 and i % 3 < 2:
            b.add("yellow", [(x0, -5.2, ramp(x0) + 0.05), (x0 + 2, -5.2, ramp(x0 + 2) + 0.05), (x0 + 2, -4.8, ramp(x0 + 2) + 0.05), (x0, -4.8, ramp(x0) + 0.05)], [(0, 1, 2, 3)])
    b.stripe(150, -12.2, 186, -12.2, 0.3, q, "red", 2, 1.2)
    b.stripe(56, -13.0, 150, -13.0, 0.3, q, "red", 2, 1.2)
    for x, y, r in ((30, 4.6, 5.5), (62, 9.0, 5.5), (94, 13.4, 5.5)):
        b.helipad(x, y, q + 0.01, r)
    # ascensores
    for x0, x1 in ((70, 85), (134, 148)):
        b.box(x0, x1, -25.5, -14.5, z - 0.9, z + 0.05, "hull", top="flight")
        for a in ((x0, -25.4, x1, -25.4), (x0, -14.6, x1, -14.6), (x0, -25.4, x0, -14.6), (x1, -25.4, x1, -14.6)):
            b.stripe(*a, 0.35, q + 0.03, "yellow", 1.2, 0.8)
        b.box(x0 + 0.5, x1 - 0.5, -16.6, -15.4, 6.2, 13.2, "black")
        for i in range(4):
            b.tube((x0 + 1 + i * (x1 - x0 - 2) / 3, -16.8, 5.8), (x0 + 1 + i * (x1 - x0 - 2) / 3, -16.8, 14.3), 0.16, "steel", seg=6)
    # isla
    b.box(90, 131, -21, -13.6, z, z + 6.0, "sup", 1.2, 0.8, 0.35, "deck")
    b.box(94, 128, -20.4, -14.0, z + 6, z + 10.2, "sup", 1.5, 0.8, 0.3, "deck")
    b.box(110, 127, -21.2, -13.2, z + 10.2, z + 13.4, "sup", 0.8, 0.3, 0.2, "deck")
    b.windows(110.2, 126.3, -21.0, -13.4, z + 11.5, 1.1)
    b.windows(97, 126, -20.25, -14.2, z + 8.2, 0.7, 2.4)
    b.box(94, 104, -20.0, -14.6, z + 10.2, z + 17, "sup", 0.8, 2.4, 0.7)
    b.box(96.6, 103.0, -19.2, -15.4, z + 17, z + 18.0, "black")
    for i in range(5):
        b.box(96 + i * 1.3, 96.8 + i * 1.3, -19.95, -19.85, z + 12, z + 14.6, "dark")
    b.box(113, 121, -19.6, -14.8, z + 13.4, z + 22, "sup", 1.8, 1.8, 1.1)
    for a, y in (("-y", -18.75), ("y", -15.65)):
        b.panel(117, y, z + 18.2, 1.7, a)
    b.panel(119.5, -17.2, z + 18.4, 1.6, "x")
    b.tube((117, -17.2, z + 22), (117, -17.2, z + 34), 0.5, "sup", 0.18)
    for h, wd in ((25, 9), (28.5, 6), (31, 3.5)):
        with b.push(0, -17.2, 0):
            b.yard(117, z + h, wd)
    b.dome(117, -17.2, z + 34, 0.5, "white", full=True)
    b.radar_bar(107, -17.2, z + 14.6, 8, 1.8, 28)
    b.tube((107, -17.2, z + 10), (107, -17.2, z + 13.8), 0.9, "sup", 0.6)
    b.dome(124.5, -19.4, z + 13.4, 1.2, "white")
    b.dome(124.5, -15.0, z + 13.4, 1.2, "white")
    b.dome(92.0, -17.2, z + 6, 1.7, "white")
    b.doors((93, 99, 108, 116, 124), -20.85, z)
    b.rafts([95 + i * 2.2 for i in range(6)], -21.0, z + 5.9)
    b.whips([(92, -20, z + 6), (130, -14.6, z + 6), (111, -20.6, z + 13.4), (126, -13.8, z + 13.4)], 7)
    b.text("R 07", 172, -16.5, 8.0, 5.4, "white", side=True)
    b.text("07", 184, 3.5, q + 0.1, 11, "line", rot=90)
    for i in range(46):  # huellas de neumático en la toma
        t = 12 + (i * 7.3) % 58
        y = 0.5 + 19 * (t + 1) / 139 + ((i * 3.7) % 5 - 2.5)
        b.stripe(t, y, t + 9 + i % 7, y + 1.3, 0.28, q - 0.02, "black")
    # galerías y defensa
    for x, y in ((12, 18.5), (12, -17.0), (152, 19.5), (160, -20.0)):
        b.box(x - 4, x + 4, y - 2.2, y + 2.2, z - 3.2, z - 2.6, "hull", top="deck")
        b.ciws(x, y, z - 2.6, 90 if y > 0 else -90)
    for x in range(24, 200, 11):
        if not (66 < x < 90 or 130 < x < 152):
            b.box(x, x + 4.5, -b.deck_half(min(1, x / L)) - 0.35, -b.deck_half(min(1, x / L)) + 0.5, 7.4, 9.4, "dark")
    b.rafts(list(range(28, 64, 3)), -18.4, z - 3.0)
    for x in range(20, 210, 4):
        b.tube((x, -b.deck_half(x / L) * 0.985, 4.4), (x, -b.deck_half(x / L) * 0.985 - 0.2, 4.4), 0.22, "black", seg=8)
    # ala embarcada
    for x, y, r in ((143, -7.5, 8), (155, -10, 14), (167, -9, 14), (47, -9.8, 62), (59, -12.4, 62), (141, -20.2, 90), (12, -10.5, 35)):
        b.jet(x, y, z, r)
    b.jet(118, 1.5, z, 0)
    b.heli(30, 4.6, z, 8)
    b.heli(77.5, -20, z, 90, folded=True)
    b.heli(26, -12.5, z, 25, folded=True)
    for x, y in ((104, -9.5), (124, -10.5), (66, -9.0)):
        b.box(x, x + 3.4, y, y + 1.7, z, z + 1.0, "yellow")
        b.box(x + 0.2, x + 1.2, y + 0.2, y + 1.5, z + 1.0, z + 1.9, "yellow")
    b.box(86, 91, -11.5, -9, z, z + 1.8, "yellow")
    b.tube((88, -10.2, z + 1.8), (95, -10.2, z + 5.5), 0.25, "yellow")
    b.running_gear(9, 6.0, -5.6, 26, 3.0)
    b.loft([(206, -6.6, 1.4, 1.6), (212, -6.8, 1.9, 1.9), (218, -6.8, 1.3, 1.3), (220, -6.8, 0.2, 0.2)], "bottom")
    b.anchor(0.93, 8.2)
    return L, "auria"


def destroyer(b):
    """Destructor de defensa aérea, 154 m, mástil integrado."""
    L = 154
    dk = lambda s: 6.4 if s < 0.215 else 8.6 + 2.6 * smooth(0.6, 1, s)
    b.hull(L, 20, 6.4, dk, rake=0.07, flare=0.5, transom=0.86)
    b.box(33, 34.2, -9.6, 9.6, 6.0, 8.6, "hull")
    b.stripe(33.8, 0, 33.8, 0.1, 0.1, 8.7)
    # cubierta de vuelo y hangar
    b.helipad(17, 0, 6.46, 6.2)
    for y in (-7.4, 7.4):
        b.stripe(3, y, 31, y, 0.3, 6.45)
    b.stripe(3, 0, 31, 0, 0.3, 6.44, dash=2, gap=1.4)
    b.heli(16, 0, 6.4, 0)
    b.box(33, 52, -8.6, 8.6, 8.6, 14.4, "sup", 0.5, 0.2, 0.9, "deck")
    for y in (-4, 4):
        b.box(32.9, 33.1, y - 3.1, y + 3.1, 8.8, 13.2, "dark")
    b.ciws(37, 0, 14.4, 180, 1.15)
    b.vls(41, 0, 14.4, 8, 6)
    b.box(52, 74, -7.8, 7.8, 8.8, 12.6, "sup", 0.4, 0.2, 0.7, "deck")
    b.box(74, 106, -9.7, 9.7, 8.9, 14.6, "sup", 2.2, 0.8, 1.2, "deck")
    b.box(82, 104, -8.4, 8.4, 14.6, 17.6, "sup", 1.8, 0.8, 0.7, "deck")
    b.box(90, 102.6, -8.8, 8.8, 17.6, 20.6, "sup", 1.0, 0.4, 0.4, "deck")
    b.windows(90.3, 102.2, -8.6, 8.6, 18.8, 1.05)
    # chimeneas
    for x in (55, 76):
        z0 = 12.6 if x == 55 else 14.6
        b.box(x, x + 9, -3.6, 3.6, z0, z0 + 6.6, "sup", 1.0, 2.0, 0.9)
        b.box(x + 2.4, x + 7.6, -2.3, 2.3, z0 + 6.6, z0 + 7.6, "black")
        for i in range(4):
            for y in (-3.45, 3.45):
                b.box(x + 1.8 + i * 1.5, x + 2.7 + i * 1.5, y - 0.12, y + 0.12, z0 + 1.6, z0 + 3.8, "dark")
    b.canisters(69, 3.4, 12.6, 8, 75)
    b.canisters(69, -3.4, 12.6, 8, -75)
    # mástil integrado
    b.box(88.5, 99.5, -4.8, 4.8, 20.6, 30.5, "sup", 2.8, 2.6, 2.4)
    for a, y in (("-y", -3.95), ("y", 3.95)):
        b.panel(94, y, 25.0, 2.1, a)
        b.panel(95.6, y * 0.72, 28.6, 0.8, a)
    b.panel(98.3, 0, 25.0, 2.0, "x")
    b.tube((94, 0, 30.5), (94, 0, 40), 0.55, "sup", 0.16)
    b.yard(94, 32.5, 9)
    b.yard(94, 35.6, 6)
    b.yard(94, 38, 3)
    b.dome(94, 0, 31.4, 1.3, "white", full=True)
    b.dome(84.8, -5.6, 17.6, 1.3, "white")
    b.dome(84.8, 5.6, 17.6, 1.3, "white")
    b.radar_bar(62, 0, 21.0, 6.5, 1.5, 24)
    b.tube((62, 0, 12.6), (62, 0, 20.2), 1.0, "sup", 0.45)
    # proa
    z = dk(0.74)
    b.ciws(107.5, 0, z + 0.9, 0, 1.15)
    b.box(105.5, 110, -2, 2, z - 0.4, z + 0.9, "sup")
    b.vls(112.5, 0, z + 0.45, 9, 8)
    b.gun(130, dk(0.845) - 0.1, 1.15)
    b.box(138, 138.3, -3.4, 3.4, dk(0.9) - 0.2, dk(0.9) + 0.9, "hull", 0, 0, 1)
    for y in (-1.2, 1.2):
        b.tube((141, y, dk(0.92)), (141, y, dk(0.92) + 0.9), 0.45, "dark")
        b.tube((141, y, dk(0.92) + 0.3), (149, y * 0.4, dk(0.96) + 0.2), 0.1, "black", seg=5)
    b.rhib(64, -7.4, 9.6)
    b.rhib(64, 7.4, 9.6)
    b.rafts([76, 78.2, 80.4, 82.6], -9.0, 14.4)
    b.rafts([76, 78.2, 80.4, 82.6], 9.0, 14.4)
    b.doors((36, 48, 57, 86, 97), -8.55, 8.8)
    b.windows(77, 100, -8.85, 8.85, 12.3, 0.5, 3.2)
    b.whips([(53, -6.6, 12.6), (53, 6.6, 12.6), (83, -7, 17.6), (83, 7, 17.6), (102, -8, 17.6), (102, 8, 17.6)], 8)
    b.rails(0.005, 0.21)
    b.rails(0.225, 0.985)
    b.text("D 21", 133, -8.0, 6.0, 4.0, "white", side=True)
    b.running_gear(8, 4.6, -4.6, 24, 2.3)
    b.loft([(140, -6.6, 0.9, 1.0), (144, -6.9, 1.5, 1.6), (149, -6.7, 1.0, 1.1), (150.5, -6.6, 0.1, 0.1)], "bottom")
    b.anchor(0.945, 7.6)
    return L, "auria"


def frigate(b):
    """Fragata polivalente, 124 m, líneas furtivas."""
    L = 124
    dk = lambda s: 5.4 if s < 0.23 else 7.4 + 2.2 * smooth(0.6, 1, s)
    b.hull(L, 16.4, 5.2, dk, rake=0.075, flare=0.55, transom=0.9)
    b.helipad(14, 0, 5.46, 5.4)
    for y in (-6.2, 6.2):
        b.stripe(2, y, 27, y, 0.28, 5.45)
    b.heli(13.5, 0, 5.4, 0)
    b.box(28.5, 45, -7.6, 7.6, 7.2, 13.0, "sup", 0.4, 0.2, 1.0, "deck")
    b.box(28.4, 28.6, -4.4, 2.2, 7.6, 12.2, "dark")
    b.ciws(33, 0, 13.0, 180)
    b.box(45, 58, -5.8, 5.8, 7.4, 10.2, "sup", 0, 0, 0.6, "deck")
    b.canisters(51.5, 2.8, 10.2, 8, 80)
    b.canisters(51.5, -2.8, 10.2, 8, -80)
    b.box(58, 84, -8.0, 8.0, 7.4, 13.0, "sup", 2.0, 0.8, 1.2, "deck")
    b.box(66, 82, -7.0, 7.0, 13.0, 16.2, "sup", 1.4, 0.8, 0.6, "deck")
    b.windows(66.6, 81.2, -6.7, 6.7, 14.6, 1.0)
    b.box(38, 45, -3.2, 3.2, 13.0, 18.6, "sup", 0.8, 1.8, 0.8)
    b.box(40, 44, -2.1, 2.1, 18.6, 19.5, "black")
    b.box(67, 76, -3.6, 3.6, 16.2, 25.0, "sup", 2.6, 2.4, 2.0)
    b.dome(71.5, 0, 25.0, 2.0, "white", 1.0, full=True)
    b.tube((69.5, 0, 24.5), (69.0, 0, 34), 0.4, "sup", 0.13)
    b.yard(69.2, 29.5, 7)
    b.yard(69.1, 32, 4)
    for a, y in (("-y", -2.8), ("y", 2.8)):
        b.panel(71.5, y, 20.4, 1.3, a)
    b.dome(61.6, -4.6, 13.0, 1.15, "white")
    b.dome(61.6, 4.6, 13.0, 1.15, "white")
    b.vls(86.2, 0, dk(0.72) + 0.35, 6, 6)
    b.gun(100, dk(0.81) - 0.1, 1.0)
    b.rhib(53, -7.0, 8.0, 0, 0.9)
    b.rhib(53, 7.0, 8.0, 0, 0.9)
    b.rafts([60, 62.2, 64.4], -7.3, 12.8)
    b.rafts([60, 62.2, 64.4], 7.3, 12.8)
    b.doors((31, 41, 63, 76), -7.4, 7.5)
    for y in (-1, 1):
        b.tube((112.5, y, dk(0.91)), (112.5, y, dk(0.91) + 0.8), 0.4, "dark")
        b.tube((112.5, y, dk(0.91) + 0.3), (119.5, y * 0.35, dk(0.96) + 0.2), 0.09, "black", seg=5)
    b.whips([(46, -5, 10), (46, 5, 10), (65, -6, 13), (65, 6, 13), (82, -5.5, 13)], 7)
    b.rails(0.005, 0.225)
    b.rails(0.24, 0.985)
    b.text("F 34", 104, -6.8, 5.2, 3.3, "white", side=True)
    b.running_gear(6.5, 3.8, -3.8, 19, 1.9)
    b.loft([(113, -5.2, 0.7, 0.8), (116.5, -5.5, 1.2, 1.2), (120, -5.3, 0.8, 0.8), (121, -5.2, 0.1, 0.1)], "bottom")
    b.anchor(0.94, 6.2)
    return L, "auria"


# -------------------------------------------------------------- Dominio de Vorn
def cruiser(b):
    """Crucero lanzamisiles, 186 m, tubos pesados en las bandas."""
    L = 186
    dk = lambda s: 6.6 if s < 0.17 else 9.0 + 3.4 * smooth(0.58, 1, s)
    b.hull(L, 21.5, 7.2, dk, rake=0.095, flare=0.6, transom=0.78, fine=1.75, entry=0.52)
    b.helipad(16, 0, 6.66, 6)
    for y in (-6.8, 6.8):
        b.stripe(3, y, 30, y, 0.3, 6.65)
    b.heli(15, 0, 6.6, 0)
    b.box(31, 54, -8.4, 8.4, 8.8, 13.6, "sup", 0.3, 0.3, 0.5, "deck")
    b.box(30.9, 31.1, -3.6, 3.6, 8.9, 13.0, "dark")
    for y in (-6, 6):
        b.ciws(36, y, 13.6, 180)
    for i in range(4):
        for y in (-3, 3):
            b.tube((40 + i * 3.6, y, 13.6), (40 + i * 3.6, y, 14.1), 1.45, "dark", seg=20)
            b.tube((40 + i * 3.6, y, 14.1), (40 + i * 3.6, y, 14.25), 1.15, "steel", seg=20)
    # bloque de chimeneas
    b.box(58, 84, -7.6, 7.6, 9.0, 14.6, "sup", 0.4, 0.4, 0.6, "deck")
    for y in (-3.4, 3.4):
        b.box(62, 74, y - 2.6, y + 2.6, 14.6, 22.0, "sup", 0.8, 2.2, 0.5)
        b.box(64.8, 72.6, y - 1.9, y + 1.9, 22.0, 23.0, "black")
        for i in range(6):
            b.box(64.6 + i * 1.3, 65.4 + i * 1.3, y - 2.65, y + 2.65, 16.2, 19.6, "dark")
    b.box(77, 83, -2.6, 2.6, 14.6, 24, "sup", 1.4, 1.4, 1.0)
    b.radar_bar(80, 0, 25.0, 10, 3.2, 26)
    # superestructura de proa escalonada
    b.box(88, 122, -9.2, 9.2, 9.2, 14.8, "sup", 1.4, 0.4, 0.5, "deck")
    b.box(92, 119, -7.6, 7.6, 14.8, 18.6, "sup", 1.2, 0.4, 0.4, "deck")
    b.box(98, 117.5, -8.2, 8.2, 18.6, 21.8, "sup", 0.9, 0.3, 0.2, "deck")
    b.windows(98.2, 116.8, -8.05, 8.05, 20.0, 1.05)
    b.windows(93, 118, -7.4, 7.4, 16.6, 0.6, 2.6)
    b.box(100, 111, -4.2, 4.2, 21.8, 33.0, "sup", 3.0, 3.0, 2.2)
    for zz in (24.5, 28.0, 31.0):
        b.box(101 + (zz - 22) * 0.25, 110 - (zz - 22) * 0.25, -4.6 + (zz - 22) * 0.16, 4.6 - (zz - 22) * 0.16, zz, zz + 0.3, "dark")
    b.radar_bar(105.5, 0, 34.0, 8.5, 2.6, -22)
    b.tube((103.6, 0, 33), (103.2, 0, 45), 0.45, "sup", 0.14)
    b.yard(103.4, 37.6, 9)
    b.yard(103.3, 41, 5.5)
    for x, y, z in ((114, 0, 21.8), (94, 0, 18.6)):
        b.tube((x, y, z), (x, y, z + 1.6), 1.2, "sup")
        b.dome(x, y, z + 2.4, 1.6, "white", 0.9, full=True)
    # tubos pesados: 6 por banda en parejas
    for i in range(4):
        for sgn in (1, -1):
            x = 92 + i * 11.0
            hw = b.deck_half((x + 6) / L)
            for j in range(2):
                y = sgn * (min(hw, 10.4) - 0.5 - j * 1.75)
                z = dk((x + 5) / L) + 1.1 + j * 0.25 + (0.5 if i == 3 else 0)
                b.tube((x, y, z), (x + 11.6, y * 0.985, z + 2.6), 0.95, "hull", seg=16)
                b.tube((x + 11.6, y * 0.985, z + 2.6), (x + 11.9, y * 0.985, z + 2.68), 1.05, "dark", seg=16)
                for k in (0.2, 0.55, 0.85):
                    c = x + 11.6 * k
                    b.tube((c, y, z + 2.6 * k), (c + 0.35, y, z + 2.6 * k + 0.08), 1.03, "dark", seg=16)
    b.vls(127, 0, dk(0.7) + 0.5, 8, 5, 1.2)
    b.gun(149, dk(0.8) - 0.1, 1.35)
    for y in (-4.4, 4.4):
        b.ciws(140, y, dk(0.755), 0, 0.95)
    b.box(158, 158.3, -4.0, 4.0, dk(0.85) - 0.2, dk(0.85) + 1.0, "hull", 0, 0, 1.2)
    for y in (-1.3, 1.3):
        b.tube((166, y, dk(0.9)), (166, y, dk(0.9) + 1), 0.55, "dark")
        b.tube((166, y, dk(0.9) + 0.3), (178, y * 0.4, dk(0.96) + 0.2), 0.12, "black", seg=5)
    b.rhib(86, -8.4, 9.2)
    b.rhib(86, 8.4, 9.2)
    b.rafts([60 + 2.2 * i for i in range(7)], -7.4, 14.4)
    b.rafts([60 + 2.2 * i for i in range(7)], 7.4, 14.4)
    b.doors((34, 44, 52, 61, 72, 81, 96, 108), -8.45, 9.1)
    b.whips([(56, -7, 9), (56, 7, 9), (87, -6, 14.6), (87, 6, 14.6), (118, -7, 18.6), (118, 7, 18.6)], 9)
    b.rails(0.005, 0.165)
    b.rails(0.18, 0.985)
    b.text("055", 160, -8.2, 6.6, 4.2, "white", side=True)
    b.running_gear(9, 4.8, -5.2, 28, 2.5)
    b.loft([(156, -6.6, 1.0, 1.2), (163, -7.0, 1.8, 1.8), (169, -6.8, 1.3, 1.3), (171.5, -6.6, 0.1, 0.1)], "bottom")
    b.anchor(0.93, 8.6)
    return L, "vorn"


def raider(b):
    """Destructor de Vorn, 142 m."""
    L = 142
    dk = lambda s: 5.8 if s < 0.2 else 8.0 + 2.8 * smooth(0.6, 1, s)
    b.hull(L, 17.4, 5.8, dk, rake=0.09, flare=0.55, transom=0.8, fine=1.8, entry=0.53)
    b.helipad(14.5, 0, 5.86, 5.4)
    b.box(28.5, 44, -7.0, 7.0, 7.8, 12.4, "sup", 0.3, 0.3, 0.5, "deck")
    b.box(28.4, 28.6, -3.2, 3.2, 7.9, 11.8, "dark")
    b.ciws(32, -4.6, 12.4, 180)
    b.ciws(32, 4.6, 12.4, 180)
    b.vls(36, 0, 12.4, 5, 5, 1.15)
    b.box(46, 70, -6.6, 6.6, 8.0, 11.8, "sup", 0.3, 0.3, 0.5, "deck")
    b.box(50, 60, -3.4, 3.4, 11.8, 18.4, "sup", 0.8, 2.0, 0.6)
    b.box(52.6, 59, -2.4, 2.4, 18.4, 19.4, "black")
    for i in range(4):
        b.box(52.4 + i * 1.5, 53.3 + i * 1.5, -3.35, 3.35, 13.2, 16.2, "dark")
    for sgn in (1, -1):
        with b.push(66, sgn * 4.0, 11.8, 12 * sgn):
            b.box(-4.6, 4.6, -1.9, 1.9, 0.5, 2.4, "sup", 0.1, 0.1, 0.1)
            for k in range(4):
                b.tube((4.6, -1.35 + 0.9 * k, 1.45), (4.75, -1.35 + 0.9 * k, 1.45), 0.4, "dark")
            b.tube((0, 0, 0), (0, 0, 0.6), 1.3, "dark")
    b.box(74, 98, -7.8, 7.8, 8.0, 13.4, "sup", 1.2, 0.4, 0.5, "deck")
    b.box(79, 96, -7.2, 7.2, 13.4, 16.8, "sup", 1.0, 0.4, 0.3, "deck")
    b.windows(79.4, 95.2, -7.0, 7.0, 15.1, 1.0)
    b.box(80, 89, -3.4, 3.4, 16.8, 26.4, "sup", 2.6, 2.4, 1.9)
    b.radar_bar(84.4, 0, 27.4, 8, 2.4, 24)
    b.tube((82.6, 0, 26), (82.2, 0, 36), 0.4, "sup", 0.13)
    b.yard(82.4, 30.5, 7.5)
    b.yard(82.3, 33.5, 4.5)
    b.dome(92.6, 0, 18.4, 1.4, "white", 1, full=True)
    b.tube((92.6, 0, 16.8), (92.6, 0, 17.6), 1.0, "sup")
    b.vls(101, 0, dk(0.735) + 0.4, 5, 5, 1.2)
    b.gun(115, dk(0.81) - 0.1, 1.2)
    b.canisters(76, 0, 13.4, 4, 90)
    b.rhib(71.6, -7.2, 8.4, 0, 0.8)
    b.rafts([47.5 + 2.2 * i for i in range(5)], -6.3, 11.6)
    b.rafts([47.5 + 2.2 * i for i in range(5)], 6.3, 11.6)
    b.doors((31, 41, 48, 62, 80, 91), -6.95, 8.1)
    for y in (-1.1, 1.1):
        b.tube((128, y, dk(0.905)), (128, y, dk(0.905) + 0.9), 0.45, "dark")
        b.tube((128, y, dk(0.905) + 0.3), (136, y * 0.4, dk(0.96) + 0.2), 0.1, "black", seg=5)
    b.whips([(45, -5, 8), (45, 5, 8), (73, -6, 9), (73, 6, 9), (97, -6, 13.4)], 8)
    b.rails(0.005, 0.195)
    b.rails(0.21, 0.985)
    b.text("611", 121, -7.0, 5.7, 3.7, "white", side=True)
    b.running_gear(7, 4.0, -4.2, 22, 2.1)
    b.loft([(119, -5.3, 0.8, 0.9), (124.5, -5.6, 1.4, 1.4), (130, -5.4, 0.9, 0.9), (132, -5.3, 0.1, 0.1)], "bottom")
    b.anchor(0.93, 7.2)
    return L, "vorn"


def corvette(b):
    """Corbeta lanzamisiles, 66 m, rápida y frágil."""
    L = 66
    dk = lambda s: 4.2 + 1.7 * smooth(0.55, 1, s)
    b.hull(L, 11.4, 2.9, dk, rake=0.08, flare=0.45, transom=0.92, fine=1.9, entry=0.5)
    b.box(20, 44, -4.4, 4.4, 4.1, 7.6, "sup", 1.2, 0.8, 0.5, "deck")
    b.box(30, 42, -4.0, 4.0, 7.6, 10.4, "sup", 1.0, 0.6, 0.4, "deck")
    b.windows(30.6, 41.3, -3.8, 3.8, 8.9, 0.9)
    b.box(31, 37, -1.9, 1.9, 10.4, 16.2, "sup", 1.7, 1.6, 1.0)
    b.radar_bar(34, 0, 17.2, 4.6, 1.3, 24)
    b.tube((33, 0, 16), (32.8, 0, 22.5), 0.25, "sup", 0.1)
    b.yard(32.9, 19.4, 4.4)
    b.dome(39.4, 0, 11.6, 1.1, "white", 1, full=True)
    b.box(21.5, 27, -2.0, 2.0, 7.6, 9.8, "sup", 0.8, 0.8, 0.4)
    b.box(23, 25.6, -1.3, 1.3, 9.8, 10.3, "black")
    for sgn in (1, -1):
        for x in (15.5, 26.5):
            with b.push(x, sgn * 4.35, 4.3 if x < 20 else 5.0, -9 * sgn):
                b.box(-4.6, 4.6, -0.75, 0.75, 0, 1.7, "hull", 0.2, 0.2, 0.05)
                b.box(4.55, 4.7, -0.6, 0.6, 0.15, 1.5, "dark")
                for k in (-2.5, 0, 2.5):
                    b.box(k - 0.1, k + 0.1, -0.8, 0.8, 0, 1.75, "dark")
    b.gun(52, dk(0.79) - 0.05, 0.82)
    b.ciws(8, 0, dk(0.1), 180, 1.05)
    for x in (2.5, 4.2):
        b.box(x, x + 1.0, -3, 3, 4.2, 4.9, "dark")
    b.rafts([28.6, 30.6], -4.2, 7.6)
    b.rafts([28.6, 30.6], 4.2, 7.6)
    b.doors((24, 34, 40), -4.3, 4.25)
    b.whips([(21, -3.4, 7.6), (21, 3.4, 7.6), (42, -3, 7.6)], 5.5)
    b.rails(0.01, 0.98, step=1.8)
    b.tube((60, 0, dk(0.91)), (60, 0, dk(0.91) + 0.6), 0.4, "dark")
    b.text("327", 53.5, -4.55, 3.0, 2.3, "white", side=True)
    b.running_gear(4, 2.6, -2.3, 11, 1.1)
    b.anchor(0.92, 4.1)
    return L, "vorn"


# ------------------------------------------------------------------- mercantes
def freighter(b):
    """Granelero de 168 m: cinco bodegas, cuatro grúas y la casa a popa."""
    L = 168
    dk = lambda s: 10.2 + 2.4 * smooth(0.88, 0.95, s) + 1.6 * (1 - smooth(0.02, 0.05, s))
    b.hull(L, 27, 6.8, dk, rake=0.03, flare=0.18, transom=0.8, fine=2.6, entry=0.78)
    # bodegas con su brazola y las tapas partidas en dos
    for i in range(5):
        x = 35 + i * 23.5
        b.box(x, x + 17, -9.2, 9.2, 10.2, 12.0, "sup", 0.1, 0.1, 0.1)
        b.box(x - 0.4, x + 17.4, -9.6, 9.6, 12.0, 12.9, "hull", 0.2, 0.2, 0.2)
        b.stripe(x + 8.5, -9.4, x + 8.5, 9.4, 0.5, 12.93, "dark")
        for k in range(1, 6):
            b.stripe(x + k * 17 / 6, -9.2, x + k * 17 / 6, 9.2, 0.16, 12.93, "dark")
    for i in range(4):
        x = 55.2 + i * 23.5
        b.tube((x, 0, 10), (x, 0, 22), 1.5, "white", 1.3)
        b.box(x - 1.9, x + 1.9, -2.2, 2.2, 22, 25.5, "white", 0.3, 0.3, 0.3)
        y = 1.1 if i % 2 else -1.1
        for o in (-0.7, 0.7):
            b.tube((x + 1.5, y + o, 24), (x + 20.5, y + o * 0.5, 16.2), 0.28, "yellow", seg=6)
        for k in range(1, 7):
            b.tube((x + 1.5 + k * 2.9, y - 0.65, 24 - k * 1.19), (x + 1.5 + k * 2.9, y + 0.65, 24 - k * 1.19), 0.16, "yellow", seg=6)
    # casa, puente con alerones, chimenea
    b.box(10, 27, -11.5, 11.5, 11.4, 17.5, "sup", 0.3, 0.3, 0.3, "deck")
    b.box(12, 26, -9.8, 9.8, 17.5, 23.4, "sup", 0.3, 0.3, 0.3, "deck")
    b.box(17.5, 25.5, -13.4, 13.4, 23.4, 26.6, "sup", 0.4, 0.3, 0.2, "white")
    b.windows(17.8, 25.2, -13.2, 13.2, 25.2, 1.2)
    for z in (13.6, 16.0, 19.4, 21.8):
        b.windows(13, 26, -11.4 if z < 17 else -9.7, 11.4 if z < 17 else 9.7, z, 0.8, 2.2)
    b.box(8.5, 14.5, -3.2, 3.2, 17.5, 28, "hull", 0.8, 0.3, 0.4, "black")
    b.box(9.2, 14.0, -3.25, 3.25, 23.5, 25.6, "orange", 0.5, 0.2, 0.2)
    b.tube((21, 0, 26.6), (21, 0, 35), 0.35, "white", 0.15)
    b.radar_bar(21, 0, 31, 4.6, 0.7, 20)
    b.dome(18.8, 5.5, 26.6, 0.9, "white")
    b.box(2.5, 8, 5.5, 8.5, 12.0, 14.6, "orange", 0.8, 0.8, 0.5)
    b.rafts([13, 15, 17], -11.4, 17.4)
    # maniobra
    for x in (4, 157):
        for y in (-3.6, 3.6):
            b.tube((x, y - 1.2, dk(x / L) + 0.8), (x, y + 1.2, dk(x / L) + 0.8), 0.7, "dark")
    b.tube((160, 0, dk(0.95)), (160, 0, dk(0.95) + 9), 0.25, "white", 0.12)
    b.rails(0.01, 0.98, step=3)
    b.running_gear(6, 0.1, -5.2, 18, 2.8)
    b.anchor(0.95, 8.4)
    return L, "civil"


SHIPS = dict(freighter=freighter, carrier=carrier, destroyer=destroyer, frigate=frigate, cruiser=cruiser, raider=raider, corvette=corvette)
