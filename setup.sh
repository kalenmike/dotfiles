#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="./mise"
BASE_FILE="${CONFIG_DIR}/mise.toml"
APPLY=0
EXTRA_ARGS=()

for arg in "$@"; do
    if [[ "$arg" == "--apply" ]]; then
        APPLY=1
    else
        EXTRA_ARGS+=("$arg")
    fi
done

if [[ ! -f "$BASE_FILE" ]]; then
    echo "Error: base config not found at $BASE_FILE" >&2
    exit 1
fi

shopt -s nullglob
env_files=("${CONFIG_DIR}"/mise.*.toml)
shopt -u nullglob

# Pull sub-modules
git submodule update --init --recursive

devices=()
for file in "${env_files[@]}"; do
    name="$(basename "$file")"
    # Skip *.local.toml files from the device menu
    if [[ "$name" == *.local.toml ]]; then
        continue
    fi
    device="${name#mise.}"
    device="${device%.toml}"
    if [[ -n "$device" ]]; then
        devices+=("$device")
    fi
done

if [[ ${#devices[@]} -eq 0 ]]; then
    echo "Error: no mise.<device>.toml files found in $CONFIG_DIR" >&2
    exit 1
fi

echo "Available devices:"
PS3="Select a device number: "
select chosen_device in "${devices[@]}"; do
    if [[ -n "${chosen_device:-}" ]]; then
        break
    fi
    echo "Invalid selection. Try again." >&2
done

if [[ ${#EXTRA_ARGS[@]} -eq 0 ]]; then
    if [[ "$APPLY" -eq 1 ]]; then
        mise_cmd=(bootstrap --force-dotfiles)
    else
        mise_cmd=(bootstrap --dry-run --force-dotfiles)
    fi
else
    mise_cmd=("${EXTRA_ARGS[@]}")
    if [[ "$APPLY" -eq 0 ]]; then
        mise_cmd+=(--dry-run)
    fi
fi

echo "Mode:   $([[ "$APPLY" -eq 1 ]] && echo "APPLY" || echo "DRY-RUN (pass --apply to run)")"
echo "Env:    ${chosen_device}"
echo "Dir:    $(realpath "$CONFIG_DIR")"
echo "Cmd:    MISE_ENV=${chosen_device} mise ${mise_cmd[*]}"

MISE_ENV="${chosen_device}" mise --cd "$CONFIG_DIR" "${mise_cmd[@]}"

if [[ "$APPLY" -eq 1 ]]; then
    # Link fip shim
    ln -sf $(pwd)/bin/other/osc52.sh ~/.local/bin/fip

    # Install fonts
    ./bin/install-jetbrains.sh
fi
