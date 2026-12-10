#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || "${1:-}" != *.zip ]]; then
    printf 'Использование: bash %s /путь/к/Project_SDK-game.zip\n' "$0" >&2
    exit 1
fi

if ! command -v zip >/dev/null; then
    printf 'Для сборки архива нужна команда zip.\n' >&2
    exit 1
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
output_dir=$(cd -- "$(dirname -- "$1")" && pwd)
output="$output_dir/$(basename -- "$1")"
staging=$(mktemp -d)
trap 'rm -rf -- "$staging"' EXIT

mkdir -- "$staging/garrysmod"
bash "$script_dir/install-gamemodes.sh" "$staging"

map_archive="$script_dir/../downloads/rp_komsomolsk_kotun.zip"
if [[ -f "$map_archive" ]]; then
    map_path="garrysmod/maps/rp_komsomolsk_kotun.bsp"
    mkdir -p -- "$staging/garrysmod/maps"
    unzip -p "$map_archive" "$map_path" > "$staging/$map_path"
fi

(
    cd -- "$staging"
    zip -qr game.zip garrysmod
)
mv -fT -- "$staging/game.zip" "$output"
printf 'Архив игры: %s\n' "$output"
