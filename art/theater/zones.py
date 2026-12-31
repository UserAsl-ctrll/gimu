"""Zonas reales del mapa estratégico. Añadir una zona es añadir una entrada aquí.

box: oeste, sur, este, norte.
seas: renglones, lon, lat, tamaño (rótulos que pinta el juego sobre la carta).
places: nombre, lon, lat, tipo, prioridad (1 siempre, 2 al acercarse), lado del rótulo.
regions: centro, ciudad, puerto (con el rumbo hacia el mar), pista y objetivos militares.
start: posición inicial de la flota.
"""
ZONES = {
    "ormuz": dict(
        title="ESTRECHO DE ORMUZ",
        name="Estrecho de Ormuz",
        box=(54.35, 24.75, 57.95, 27.55),
        seas=[
            (["GOLFO", "PÉRSICO"], 55.02, 25.62, 88),
            (["GOLFO", "DE OMÁN"], 57.30, 25.14, 88),
        ],
        places=[
            ("Bandar Abbas", 56.27, 27.18, "city", 1, "n"),
            ("Dubái", 55.30, 25.26, "city", 1, "w"),
            ("Fuyaira", 56.36, 25.13, "city", 1, "e"),
            ("Jask", 57.77, 25.64, "city", 1, "s"),
            ("Jasab", 56.25, 26.18, "city", 1, "w"),
            ("Ras al-Jaima", 55.94, 25.79, "city", 1, "w"),
            ("Sarja", 55.39, 25.35, "city", 2, "w"),
            ("Yebel Ali", 55.03, 25.00, "city", 2, "w"),
            ("Jor Fakkan", 56.36, 25.34, "city", 2, "e"),
            ("Minab", 57.08, 27.13, "city", 2, "e"),
            ("Bandar Lengeh", 54.88, 26.56, "city", 2, "s"),
            ("Qeshm", 55.80, 26.80, "island", 1, "c"),
            ("Ormuz", 56.46, 27.06, "island", 1, "e"),
            ("Larak", 56.36, 26.86, "island", 1, "e"),
            ("Hengam", 55.88, 26.65, "island", 2, "e"),
            ("Abu Musa", 55.03, 25.87, "island", 1, "e"),
            ("Gran Tunb", 55.30, 26.26, "island", 1, "e"),
            ("Pequeña Tunb", 55.14, 26.24, "island", 2, "w"),
            ("Sirri", 54.53, 25.91, "island", 1, "e"),
            ("Islas Salamah", 56.52, 26.50, "island", 2, "e"),
            ("Farur", 54.51, 26.29, "island", 2, "e"),
        ],
        # ventanas de 36 km: ciudad en miniatura y campo de batalla
        regions={
            "fuyaira": dict(at=(56.43, 25.18), city=(56.335, 25.13), port=(56.362, 25.175, 0), air=(56.325, 25.105, 100), sites=[]),
            "dubai": dict(at=(55.26, 25.29), city=(55.31, 25.24), port=(55.272, 25.272, 225), air=(55.37, 25.25, 30), sites=[]),
            "bandar": dict(
                at=(56.325, 27.115), city=(56.27, 27.195), port=(56.205, 27.143, 90), air=(56.375, 27.205, 0),
                sites=[("radar", 56.325, 27.196), ("battery", 56.215, 27.168), ("battery", 56.462, 27.066), ("depot", 56.41, 27.19), ("port", 56.205, 27.150)],
            ),
            "jasab": dict(
                at=(56.27, 26.24), city=(56.243, 26.172), port=(56.248, 26.197, 270), air=(56.235, 26.160, 0),
                sites=[("battery", 56.212, 26.205), ("depot", 56.268, 26.180), ("port", 56.248, 26.192)],
            ),
            "larak": dict(
                at=(56.32, 26.86), city=(56.375, 26.878), port=(56.352, 26.882, 270), air=None,
                sites=[("radar", 56.365, 26.856), ("battery", 56.335, 26.846), ("depot", 56.392, 26.866), ("port", 56.357, 26.876)],
            ),
            "abumusa": dict(
                at=(55.00, 25.87), city=(55.033, 25.876), port=(55.018, 25.866, 135), air=None,
                sites=[("battery", 55.034, 25.893), ("battery", 55.052, 25.872), ("depot", 55.036, 25.874), ("port", 55.021, 25.868)],
            ),
            "salamah": dict(at=(56.42, 26.385), city=None, port=None, air=None, sites=[]),
            "tunbs": dict(at=(55.24, 26.25), city=None, port=None, air=None, sites=[]),
            "dibba": dict(at=(56.42, 25.66), city=(56.27, 25.61), port=None, air=None, sites=[]),
        },
        start=(56.62, 25.30),
    ),
}
