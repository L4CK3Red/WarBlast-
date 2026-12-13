#!/usr/bin/env bash
# Пуш в GitHub вместе со свежим exe.
#   bash tools/push.sh            пуш + замена WarBlast.exe в последнем релизе
#   bash tools/push.sh v1.1       пуш + новый релиз v1.1
#   bash tools/push.sh --build    только сборка и проверка запуска, без GitHub
set -euo pipefail
cd "$(dirname "$0")/.."

# Godot из Steam: берём первую найденную папку, другой путь можно задать переменной GODOT.
if [[ -z "${GODOT:-}" ]]; then
	for dir in /d/Steam /d/SteamLibrary "/c/Program Files (x86)/Steam"; do
		GODOT="$dir/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
		[[ ! -f "$GODOT" ]] || break
	done
fi
EXE="build/WarBlast.exe"
ARG="${1:-}"
fail() { echo "ОШИБКА: $*" >&2; exit 1; }
[[ -f "$GODOT" ]] || fail "не найден Godot, укажи путь в переменной GODOT"

[[ -z "$ARG" || "$ARG" == "--build" || "$ARG" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || fail "непонятный аргумент: $ARG"

# Открытый редактор Godot умеет затирать project.godot старой версией.
for key in 'run/main_scene="res://scenes/main.tscn"' 'Game="*res://scripts/core/game.gd"' 'Sfx="*res://scripts/core/sfx.gd"'; do
	grep -qF "$key" project.godot || fail "в project.godot нет строки: $key"
done

# exe должен соответствовать тому, что уходит в git.
if [[ "$ARG" != "--build" ]]; then
	[[ -z "$(git status --porcelain)" ]] || fail "есть незакоммиченные изменения"
fi

echo "== Сборка"
mkdir -p build
touch build/.gdignore
rm -f "$EXE"
LOG="build/export.log"
"$GODOT" --headless --path . --export-release "Windows" "$EXE" > "$LOG" 2>&1 || { cat "$LOG"; fail "экспорт не удался"; }
! grep -q "SCRIPT ERROR\|Parse Error" "$LOG" || { cat "$LOG"; fail "ошибки в скриптах"; }
[[ -s "$EXE" ]] || { cat "$LOG"; fail "exe не создан"; }

echo "== Проверка запуска"
RUN="build/run.log"
timeout 90 "$EXE" --headless --quit-after 120 -- --autotest > "$RUN" 2>&1 || { cat "$RUN"; fail "exe не запустился"; }
! grep -q "SCRIPT ERROR" "$RUN" || { cat "$RUN"; fail "ошибки при запуске"; }
echo "Собрано: $EXE ($(du -h "$EXE" | cut -f1))"
[[ "$ARG" != "--build" ]] || exit 0

echo "== GitHub"
REPO="$(git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##')"
git push origin HEAD:main
if [[ -n "$ARG" ]]; then
	gh release create "$ARG" "$EXE" --repo "$REPO" --target "$(git rev-parse HEAD)" --title "Пять на пять $ARG" --generate-notes
else
	TAG="$(gh release view --repo "$REPO" --json tagName --jq .tagName)"
	gh release upload "$TAG" "$EXE" --repo "$REPO" --clobber
	echo "exe обновлён в релизе $TAG"
fi
