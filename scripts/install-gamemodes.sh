#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! -d "${1:-}/garrysmod" ]]; then
    printf 'Использование: bash %s /путь/к/серверу-gmod\n' "$0" >&2
    printf 'В указанной папке должен быть каталог garrysmod.\n' >&2
    exit 1
fi

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
helix_dir="$repo_root/gamemodes/helix"
schema_dir="$repo_root/gamemodes/project_sdk"
destination="$1/garrysmod/gamemodes"
menu_materials="$1/garrysmod/materials/project_sdk/menu"

if [[ ! -f "$helix_dir/helix.txt" ]]; then
    printf 'Скачайте Helix командой git submodule update --init --recursive в корне репозитория.\n' >&2
    exit 1
fi

mkdir -p -- "$destination/helix" "$destination/project_sdk" "$menu_materials"
cp -R -- "$helix_dir/helix.txt" "$helix_dir/LICENSE.txt" "$helix_dir/gamemode" \
    "$helix_dir/entities" "$helix_dir/plugins" "$destination/helix/"
cp -R -- "$schema_dir/project_sdk.txt" "$schema_dir/gamemode" "$schema_dir/schema" \
    "$destination/project_sdk/"
cp -- "$repo_root/materials/project_sdk/menu/"*.jpg "$menu_materials/"

printf 'Режим project_sdk и Helix установлены в %s\n' "$destination"
