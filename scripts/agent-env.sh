#!/usr/bin/env bash
# Source from Bash to use either the provisioned cloud tools or a local Rokit install.
toolchain_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.agents/vendor/toolchain"
if [[ -x "$toolchain_dir/bin/rokit" ]]; then
  export ROKIT_ROOT="$toolchain_dir/rokit"
  export PATH="$toolchain_dir/bin:$PATH"
else
  export PATH="${ROKIT_ROOT:-$HOME/.rokit}/bin:$PATH"
fi
if [[ -f "$toolchain_dir/wally/config/git/config" ]]; then
  export XDG_CACHE_HOME="$toolchain_dir/wally/cache"
  export XDG_CONFIG_HOME="$toolchain_dir/wally/config"
fi
unset toolchain_dir
