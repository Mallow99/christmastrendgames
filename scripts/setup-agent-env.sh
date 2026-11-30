#!/usr/bin/env bash
# Restore the pinned toolchain, dependencies and project-local agent references.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
source scripts/agent-env.sh
vendor="$root/.agents/vendor"
mkdir -p "$vendor"

# Cloud images can already contain the official releases. Check every pin before reusing them.
check_pins() {
  local bin spec expected actual
  while read -r bin _ spec; do
    [[ "$spec" == *"@"* ]] || continue
    expected="${spec##*@}"
    expected="${expected%\"}"
    command -v "$bin" >/dev/null 2>&1 || return 1
    actual="$("$bin" --version)" || return 1
    [[ "${actual##* }" == "$expected" ]] || return 1
  done < rokit.toml
}

# Cloud VMs share egress IPs where Rokit's unauthenticated api.github.com lookups hit HTTP 403.
# Direct GitHub release URLs with SHA-256 verification work reliably across all Linux x86_64 containers.
install_linux_x86_64_pins() {
  local bin_dir="$vendor/toolchain/bin"
  mkdir -p "$bin_dir"
  local stage
  stage="$(mktemp -d)"
  trap 'rm -rf -- "$stage"' RETURN

  local entry name expected url sha actual
  for entry in \
    "rokit|1.2.0|https://github.com/rojo-rbx/rokit/releases/download/v1.2.0/rokit-1.2.0-linux-x86_64.zip|951a7f3ec3d2a5e021fd1867d32f69f010ee4c2927f644b759578afc59c65fc0" \
    "rojo|7.7.1|https://github.com/rojo-rbx/rojo/releases/download/v7.7.1/rojo-7.7.1-linux-x86_64.zip|00feb4fa0829a1dd72b49df2639da519a352bfe13cadcd83969e2ba2bb5693c4" \
    "wally|0.3.2|https://github.com/UpliftGames/wally/releases/download/v0.3.2/wally-v0.3.2-linux.zip|21fdbb53dfee397fd21ca7fdd208db65cff0f87f0fd045cdb594b951981bd73f" \
    "selene|0.32.0|https://github.com/Kampfkarren/selene/releases/download/0.32.0/selene-0.32.0-linux.zip|d3773393578580074386e69337d35b7acddfbaa9fc38964c07fa3e28436ade9b" \
    "stylua|2.6.0|https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-linux-x86_64.zip|a485f72bbfa22e4642e77a84b5edc2611a5cab7477b34e2e709dd8f78e919895" \
    "luau-lsp|1.70.1|https://github.com/JohnnyMorganz/luau-lsp/releases/download/1.70.1/luau-lsp-linux-x86_64.zip|1a2ea1ae4f98f8946cefd970a4b54853e11ab4775e6932faa7f60cf920346567" \
    "lune|0.11.1|https://github.com/lune-org/lune/releases/download/v0.11.1/lune-0.11.1-linux-x86_64.zip|39859282ce677fce19e6eb45c37596a90a25c324c95b4e7e02d428b6cae294a1" \
    "wally-package-types|1.7.0|https://github.com/JohnnyMorganz/wally-package-types/releases/download/v1.7.0/wally-package-types-linux-x86_64.zip|a8ce418b45a04dec8cce321a4f3583fe20b448e6c2c31c71aa453f590051911b"
  do
    IFS='|' read -r name expected url sha <<< "$entry"
    if [[ -x "$bin_dir/$name" ]]; then
      actual="$("$bin_dir/$name" --version 2>/dev/null || true)"
      if [[ "${actual##* }" == "$expected" ]]; then
        continue
      fi
    fi
    curl -fsSL "$url" -o "$stage/$name.zip"
    (cd "$stage" && printf '%s  %s.zip\n' "$sha" "$name" | sha256sum --check >/dev/null)
    unzip -p "$stage/$name.zip" "$name" > "$stage/$name"
    install -m 0755 "$stage/$name" "$bin_dir/$name"
  done
  source scripts/agent-env.sh
}

if ! check_pins; then
  if [[ "$(uname -sm)" == "Linux x86_64" ]]; then
    install_linux_x86_64_pins
  else
    if ! command -v rokit >/dev/null; then
      curl -fsSL https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
      export PATH="${ROKIT_ROOT:-$HOME/.rokit}/bin:$PATH"
    fi
    rokit trust rojo-rbx/rojo UpliftGames/wally Kampfkarren/selene JohnnyMorganz/StyLua JohnnyMorganz/luau-lsp lune-org/lune JohnnyMorganz/wally-package-types
    rokit install
    export PATH="${ROKIT_ROOT:-$HOME/.rokit}/bin:$PATH"
  fi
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
