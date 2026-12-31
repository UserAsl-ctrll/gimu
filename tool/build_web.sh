#!/usr/bin/env bash
# Versión web ligera y autocontenida: sirve desde cualquier ruta.
# Uso: build_web.sh [lib/main.dart] [build/play]
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:-lib/main.dart} out=${2:-build/play}
flutter build web --release -t "$target" --no-web-resources-cdn --no-wasm-dry-run
rm -rf "$out" && cp -r build/web "$out" && cd "$out"
sed -i '/<base href/d; /rel="manifest"/d' index.html
sed -i 's#<title>GIMU</title>#&\n  <meta name="claude:search" content="Juego de táctica naval 2D en español, visto desde arriba. Mandas una flota de tres barcos sobre el mapa real del Estrecho de Ormuz: patrullas, radar, convoyes de grano, ciudades en miniatura que liberar y decisiones con consecuencias. Combates con fichas de cada barco en perfil y planta, misiles, radar y aviación. Guerra naval, estrategia en tiempo real con pausa.">#' index.html
# Solo se usa el motor CanvasKit.
rm -rf canvaskit/skwasm* canvaskit/wimp* canvaskit/webparagraph canvaskit/*.symbols canvaskit/*/*.symbols manifest.json version.json .last_build_id flutter_service_worker.js assets/NOTICES.Z
du -sh . && find . -type f | wc -l
