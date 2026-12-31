#!/usr/bin/env bash
# Versión web ligera y autocontenida: sirve desde cualquier ruta.
# Uso: build_web.sh [lib/main.dart] [build/play]
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:-lib/main.dart} out=${2:-build/play}
flutter build web --release -t "$target" --no-web-resources-cdn --no-wasm-dry-run
rm -rf "$out" && cp -r build/web "$out" && cd "$out"
sed -i '/<base href/d; /rel="manifest"/d' index.html
sed -i 's#<title>GIMU</title>#&\n  <meta name="claude:search" content="RPG naval 2D de mundo abierto en español, visto desde arriba, sobre el mapa real del Estrecho de Ormuz. Mandas grupos de barcos con órdenes estratégicas y pelean solos, juntos y en el sitio: misiles, radar, aviación, convoyes de grano, ciudades que liberar, comandantes que suben de nivel y encargos.">#' index.html
# Solo se usa el motor CanvasKit.
rm -rf canvaskit/skwasm* canvaskit/wimp* canvaskit/webparagraph canvaskit/*.symbols canvaskit/*/*.symbols manifest.json version.json .last_build_id flutter_service_worker.js assets/NOTICES.Z
du -sh . && find . -type f | wc -l
