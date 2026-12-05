#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/agent-env.sh
mkdir -p build

selene src tests
stylua --check src tests
wally install

if command -v luau-lsp >/dev/null 2>&1; then
  rojo sourcemap default.project.json --output build/sourcemap.json
  package_dirs=(ServerPackages)
  if [[ -d Packages ]]; then
    package_dirs+=(Packages)
  fi
  wally-package-types --sourcemap build/sourcemap.json "${package_dirs[@]}"

  types=build/globalTypes.d.luau
  if [[ ! -s $types ]]; then
    download=$(mktemp build/globalTypes.XXXXXX)
    trap 'rm -f "$download"' EXIT
    curl -fLsS https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.70.1/scripts/globalTypes.d.luau -o "$download"
    mv "$download" "$types"
  fi
  # Skip files the project excludes from the place: they are not in the sourcemap, so their requires cannot resolve.
  ignores=()
  while IFS= read -r path; do
    [[ -n $path ]] && ignores+=("--ignore=$path" "--ignore=$path/**")
  done < <(lune run scripts/project-ignores.luau)
  luau-lsp analyze --platform roblox --definitions="@roblox=$types" --sourcemap=build/sourcemap.json \
    "${ignores[@]}" src
else
  printf '%s\n' 'Luau analysis skipped: luau-lsp is unavailable.' >&2
fi

place='C:\Users\poyob\Documents\NorthPoleExpress.rbxl'
if command -v wslpath >/dev/null 2>&1; then
  place=$(wslpath -u "$place")
elif [[ "${OS:-}" != Windows_NT ]]; then
  printf '%s\n' 'Run the canonical place build and place-based asset checks on the Windows workstation.' >&2
  exit 1
fi
rojo build -o "$place"
for test in tests/*.luau src/server/Core/tests/*.luau; do
  case "$test" in
    tests/Assets.luau|tests/RequirePaths.luau|tests/ShopKit.luau|tests/Storefront.luau)
      lune run "$test" "$place"
      ;;
    *)
      lune run "$test"
      ;;
  esac
done
