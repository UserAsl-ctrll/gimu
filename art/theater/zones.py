"""Zonas reales del mapa estratégico. Añadir una zona es añadir una entrada aquí.

box: oeste, sur, este, norte.
seas: texto, inicio, fin, tamaño, curvatura (rótulos impresos en la carta).
places: nombre, lon, lat, tipo, prioridad (1 siempre, 2 al acercarse), lado del rótulo.
lanes: rutas marítimas; export.py comprueba que ninguna cruce tierra.
fleet: posición y rumbo inicial de la flota.
"""
ZONES = {
    "ormuz": dict(
        title="ESTRECHO DE ORMUZ",
        name="Estrecho de Ormuz",
        box=(54.35, 24.75, 57.95, 27.55),
        seas=[
            ("GOLFO PÉRSICO", (54.52, 25.58), (55.72, 26.08), 92, 0.04),
            ("GOLFO DE OMÁN", (56.62, 25.44), (57.70, 25.08), 92, -0.05),
        ],
        places=[
            ("IRÁN", 55.55, 27.25, "country", 1, "c"),
            ("EMIRATOS ÁRABES UNIDOS", 55.62, 25.03, "country", 1, "c"),
            ("OMÁN", 56.27, 26.02, "country", 1, "c"),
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
            ("Farur", 54.51, 26.29, "island", 2, "e"),
        ],
        lanes=[
            # entrada y salida del Golfo, por los canales separados reales (aprox.)
            [(57.95, 25.00), (57.25, 25.45), (56.90, 26.05), (56.74, 26.42), (56.46, 26.63), (56.00, 26.50), (55.30, 26.40), (54.35, 26.12)],
            [(54.35, 26.02), (54.90, 26.07), (55.30, 26.15), (56.00, 26.42), (56.50, 26.56), (56.68, 26.36), (56.77, 26.05), (57.08, 25.40), (57.75, 24.75)],
            [(56.90, 26.05), (56.70, 26.60), (56.58, 26.92), (56.38, 26.97), (56.22, 27.08)],
            [(55.60, 26.27), (55.32, 25.95), (55.22, 25.55), (55.02, 25.09)],
            [(57.08, 25.40), (56.75, 25.22), (56.42, 25.17)],
        ],
        fleet=(56.62, 25.78, 12),
    ),
}
