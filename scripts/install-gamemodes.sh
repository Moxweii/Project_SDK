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
menu_source="$repo_root/materials/project_sdk/menu"
menu_images=("$menu_source/factory.jpg" "$menu_source/square.jpg" "$menu_source/forest.jpg")
portraits_source="$repo_root/materials/project_sdk/characters"
portraits=("$portraits_source/human.jpg" "$portraits_source/tailed.jpg")
portraits_destination="$1/garrysmod/materials/project_sdk/characters"
interface_vignette="$repo_root/materials/project_sdk/ui/vignette.png"
interface_destination="$1/garrysmod/materials/project_sdk/ui"
weather_source="$repo_root/materials/project_sdk/weather"
weather_materials=("$weather_source/drift_snow.vmt" "$weather_source/drift_snow.vtf"
    "$weather_source/vapor.vmt" "$weather_source/vapor.vtf" "$weather_source/frost.png"
    "$weather_source/bootprint.vmt" "$weather_source/bootprint.vtf"
    "$weather_source/tailgroove.vmt" "$weather_source/tailgroove.vtf")
weather_destination="$1/garrysmod/materials/project_sdk/weather"
fonts_source="$repo_root/resource/fonts"
menu_font=("$fonts_source/PressStart2P-Regular.ttf" "$fonts_source/OFL-PressStart2P.txt"
    "$fonts_source/IBMPlexMono-Medium.ttf" "$fonts_source/OFL-IBMPlexMono.txt")
fonts_destination="$1/garrysmod/resource/fonts"
intro_audio="$repo_root/sound/project_sdk/entry.mp3"
audio_destination="$1/garrysmod/sound/project_sdk"
terminal_audio=("$repo_root/sound/project_sdk/scavhud/hum.wav" "$repo_root/sound/project_sdk/scavhud/tape.wav" "$repo_root/sound/project_sdk/scavhud/heartbeat.wav")
radio_audio=("$repo_root/sound/project_sdk/radio/"*.wav)
kotun_mounts="lua/autorun/server/sv_wagtail_kotun_mounts.lua"

for path in helix.txt LICENSE.txt gamemode/init.lua gamemode/cl_init.lua gamemode/shared.lua \
    gamemode/core/sh_util.lua gamemode/core/sh_data.lua gamemode/core/derma/cl_character.lua; do
    if [[ ! -f "$helix_dir/$path" || ! -r "$helix_dir/$path" || ! -s "$helix_dir/$path" ]]; then
        printf 'Helix неполный: отсутствует, недоступен или пуст gamemodes/helix/%s.\n' "$path" >&2
        printf 'Скачайте свежую версию репозитория или готовую игровую сборку с Helix.\n' >&2
        exit 1
    fi
done

for path in project_sdk.txt gamemode/init.lua gamemode/cl_init.lua schema/sh_schema.lua schema/sh_species.lua schema/sh_weather.lua schema/sh_profile.lua schema/sh_mainmenu.lua \
    schema/cl_menu_pages.lua schema/cl_character_dossiers.lua schema/cl_entry_cinematic.lua \
    schema/libs/cl_inventory_theme.lua schema/libs/cl_service_theme.lua schema/libs/sh_station_screen.lua schema/libs/cl_station_screen.lua \
    schema/sh_traits.lua schema/cl_traits.lua schema/cl_spawnitems.lua schema/sv_spawnitems.lua schema/libs/sh_wagtail_money.lua; do
    if [[ ! -f "$schema_dir/$path" || ! -r "$schema_dir/$path" || ! -s "$schema_dir/$path" ]]; then
        printf 'Схема неполная: отсутствует, недоступен или пуст gamemodes/project_sdk/%s.\n' "$path" >&2
        exit 1
    fi
done

for path in sh_plugin.lua cl_hud.lua cl_menu.lua cl_context.lua cl_inventory.lua sv_medical.lua sh_medical.lua sh_survival.lua sv_survival.lua sh_chips.lua sh_chip.lua sh_races.lua sh_extraction.lua sv_extraction.lua cl_extraction.lua cl_fonts.lua cl_theme.lua sh_terminal.lua sv_terminal.lua cl_terminal.lua attributes/sh_medical.lua; do
    if [[ ! -r "$schema_dir/schema/plugins/scavhud/$path" || ! -s "$schema_dir/schema/plugins/scavhud/$path" ]]; then
        printf 'Плагин ScavHUD неполный: %s.\n' "$path" >&2
        exit 1
    fi
done

for path in sh_plugin.lua sh_config.lua sv_plugin.lua cl_plugin.lua \
    entities/entities/ix_city78_registry/shared.lua entities/entities/ix_city78_registry/init.lua \
    entities/entities/ix_city78_registry/cl_init.lua; do
    if [[ ! -r "$schema_dir/schema/plugins/city78_registry/$path" || ! -s "$schema_dir/schema/plugins/city78_registry/$path" ]]; then
        printf 'Ведомственный реестр неполный: %s.\n' "$path" >&2
        exit 1
    fi
done

for path in staff_roster/sh_catalog.lua \
    city78_services/sh_plugin.lua city78_services/sh_config.lua city78_services/sh_food.lua city78_services/sv_core.lua \
    city78_services/sh_exploration.lua city78_services/sv_exploration.lua city78_services/sv_offices.lua \
    city78_services/sv_civic.lua city78_services/sv_housing.lua city78_services/sv_queues.lua city78_services/sv_coldwave.lua \
    city78_services/sv_archive.lua city78_services/cl_archive.lua \
    city78_services/sh_broadcast.lua city78_services/sv_broadcast.lua city78_services/cl_broadcast.lua city78_services/sv_station_news.lua \
    wagtail_item_spawner/sh_plugin.lua wagtail_item_spawner/sv_spawner.lua wagtail_item_spawner/cl_spawner.lua \
    city78_services/sv_services.lua city78_services/sv_world.lua city78_services/sv_terminal_choices.lua \
    city78_services/cl_panel.lua city78_services/cl_station.lua city78_services/cl_guide.lua \
    city78_services/sh_kotun_search.lua city78_services/sv_kotun_search.lua \
    city78_winter/sh_plugin.lua city78_winter/sv_plugin.lua city78_winter/cl_plugin.lua city78_winter/cl_weather.lua \
    city78_winter/sh_tracks.lua city78_winter/sv_tracks.lua city78_winter/cl_tracks.lua \
    city78_social/sh_plugin.lua city78_social/sv_plugin.lua city78_social/cl_plugin.lua; do
    if [[ ! -r "$schema_dir/schema/plugins/$path" || ! -s "$schema_dir/schema/plugins/$path" ]]; then
        printf 'Плагин Project Wagtail неполный: %s.\n' "$path" >&2
        exit 1
    fi
done

for image in "${menu_images[@]}" "${portraits[@]}" "$interface_vignette" "${weather_materials[@]}"; do
    if [[ ! -f "$image" || ! -r "$image" || ! -s "$image" ]]; then
        printf 'Иллюстрация меню отсутствует, недоступна или пуста: %s\n' "$image" >&2
        exit 1
    fi
done

for path in "${menu_font[@]}"; do
    if [[ ! -f "$path" || ! -r "$path" || ! -s "$path" ]]; then
        printf 'Шрифт меню неполный: отсутствует, недоступен или пуст %s.\n' "$path" >&2
        exit 1
    fi
done

for path in "$intro_audio" "${terminal_audio[@]}" "${radio_audio[@]}"; do
    if [[ ! -r "$path" || ! -s "$path" ]]; then
        printf 'Звук отсутствует, недоступен или пуст: %s.\n' "$path" >&2
        exit 1
    fi
done

mkdir -p -- "$destination/helix" "$destination/project_sdk" "$menu_materials" "$portraits_destination" \
    "$interface_destination" "$fonts_destination" "$audio_destination/scavhud" "$audio_destination/radio" "$weather_destination"
cp -R -- "$helix_dir/helix.txt" "$helix_dir/LICENSE.txt" "$helix_dir/gamemode" \
    "$helix_dir/entities" "$helix_dir/plugins" "$destination/helix/"
cp -R -- "$schema_dir/project_sdk.txt" "$schema_dir/gamemode" "$schema_dir/schema" \
    "$destination/project_sdk/"
cp -- "${menu_images[@]}" "$menu_materials/"
cp -- "${portraits[@]}" "$portraits_destination/"
cp -- "$interface_vignette" "$interface_destination/"
cp -- "${weather_materials[@]}" "$weather_destination/"
cp -- "${menu_font[@]}" "$fonts_destination/"
cp -- "$intro_audio" "$audio_destination/"
cp -- "${terminal_audio[@]}" "$audio_destination/scavhud/"
cp -- "${radio_audio[@]}" "$audio_destination/radio/"
install -D -m 644 -- "$repo_root/$kotun_mounts" "$1/garrysmod/$kotun_mounts"

printf 'Режим project_sdk и Helix установлены в %s\n' "$destination"
