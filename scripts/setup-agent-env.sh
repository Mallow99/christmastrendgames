#!/usr/bin/env bash
# Restore the pinned toolchain, dependencies and project-local agent references.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
source scripts/agent-env.sh
vendor="$root/.agents/vendor"
mkdir -p "$vendor"

if ! command -v rokit >/dev/null; then
  curl -fsSL https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
fi

# Older managed Linux images preinstall six releases and cannot fetch through Rokit's HTTP client.
if [[ -x "$vendor/toolchain/bin/rokit" && ! -x "$vendor/toolchain/bin/wally-package-types" && "$(uname -sm)" == "Linux x86_64" ]]; then
  stage="$(mktemp -d)"
  trap 'rm -rf -- "$stage"' EXIT
  curl -fsSL https://github.com/JohnnyMorganz/wally-package-types/releases/download/v1.7.0/wally-package-types-linux-x86_64.zip -o "$stage/types.zip"
  (cd "$stage" && printf '%s  types.zip\n' a8ce418b45a04dec8cce321a4f3583fe20b448e6c2c31c71aa453f590051911b | sha256sum --check)
  unzip -p "$stage/types.zip" wally-package-types > "$stage/wally-package-types"
  install -m 0755 "$stage/wally-package-types" "$vendor/toolchain/bin/wally-package-types"
fi

# Cloud images can already contain the official releases. Check every pin before reusing them.
check_pins() {
  local bin spec expected actual
  while read -r bin _ spec; do
    [[ "$spec" == *"@"* ]] || continue
    expected="${spec##*@}"
    expected="${expected%\"}"
    actual="$("$bin" --version)" || return 1
    [[ "${actual##* }" == "$expected" ]] || return 1
  done < rokit.toml
}
if [[ ! -x "$vendor/toolchain/bin/rokit" ]] || ! check_pins; then
  rokit trust rojo-rbx/rojo UpliftGames/wally Kampfkarren/selene JohnnyMorganz/StyLua JohnnyMorganz/luau-lsp lune-org/lune JohnnyMorganz/wally-package-types
  rokit install
  export PATH="${ROKIT_ROOT:-$HOME/.rokit}/bin:$PATH"
fi
check_pins

clone() {
  local repo="$1" dest="$vendor/${1##*/}"
  if [[ -e "$dest" ]]; then
    local origin
    origin="$(git -C "$dest" remote get-url origin)"
    [[ "${origin%.git}" == "https://github.com/$repo" ]] || { echo "Unexpected origin for $dest" >&2; return 1; }
    git -C "$dest" rev-parse --verify HEAD >/dev/null
  else
    git clone --depth 1 "https://github.com/$repo.git" "$dest"
  fi
}
clone EL4CTEO/roblox-skills
clone TabooHarmony/roblox-brain
clone Frxctured/roblox-vfxmith
clone Roblox/creator-docs

# The main pack owns shared names. The design pack's additional guidance stays available in vendor.
mkdir -p .agents/skills
for skill in "$vendor"/roblox-skills/skills/* "$vendor"/roblox-brain/skills/design/*; do
  [[ -f "$skill/SKILL.md" ]] || continue
  target=".agents/skills/${skill##*/}"
  if [[ ! -e "$target" && ! -L "$target" ]]; then
    ln -s "../vendor/${skill#"$vendor/"}" "$target"
  fi
done

if [[ -f wally.toml ]]; then
  wally install
fi
for bin in rokit rojo wally selene stylua luau-lsp lune wally-package-types; do
  printf '%-20s' "$bin"
  "$bin" --version
done
echo "Setup complete. In a new Bash shell, run: source scripts/agent-env.sh"
