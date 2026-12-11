#!/usr/bin/env bash
set -e

SCRIPT_NAME=$(basename "$0")

if [ "$#" -lt 1 ]; then
    echo "Error: No project directories provided."
    echo "Usage: $SCRIPT_NAME /path/to/project1 [/path/to/project2 ...]"
    exit 1
fi

HOST_GIT_NAME=$(git config --global user.name 2>/dev/null || true)
HOST_GIT_EMAIL=$(git config --global user.email 2>/dev/null || true)

if [ -z "$HOST_GIT_NAME" ] || [ -z "$HOST_GIT_EMAIL" ]; then
    echo "Error: Set global git user.name and user.email on the host first."
    exit 1
fi

CONTAINER_NAME="opencode-active"
CONTAINER_USER="opencode"
VOLUME_NAME="opencode_workspace_cache"

# Ensure required host directories exist before mounting
mkdir -p "$HOME/.config" "$HOME/.local/share/clara" "$HOME/.local/share/pnpm/store"

# 1. Initialize master volume
docker volume create "$VOLUME_NAME" >/dev/null

VALID_PATHS=()
# Base subpaths inside the named volume that must exist
MKDIR_PATHS=(
    "/target/cache/npm" 
    "/target/bin" 
    "/target/clara-config" 
    "/target/clara-data"
    "/target/opencode-config"
    "/target/opencode-data"
)

for PROJECT_DIR in "$@"; do
    REAL_PATH=$(realpath "$PROJECT_DIR" 2>/dev/null || true)

    if [ -z "$REAL_PATH" ] || [ ! -d "$REAL_PATH" ]; then
        echo "Error: Directory '$PROJECT_DIR' does not exist."
        exit 1
    fi

    VALID_PATHS+=("$REAL_PATH")
    P_NAME=$(basename "$REAL_PATH")
    MKDIR_PATHS+=(
        "/target/$P_NAME/node_modules"
        "/target/$P_NAME/worktrees"
    )
done

# 2. Pre-create ALL subdirectories in a single container call with correct permissions
docker run --rm -v "$VOLUME_NAME:/target" node:22-bookworm-slim \
    sh -c "mkdir -p ${MKDIR_PATHS[*]} && chown -R 1000:1000 /target"

# 3. Base mounts array (Shared global state)
DOCKER_MOUNTS=(
    -v "$HOME/.local/share/pnpm:/home/$CONTAINER_USER/.local/share/pnpm"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.npm,volume-subpath=cache/npm"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.local/bin,volume-subpath=bin"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.config/clara,volume-subpath=clara-config"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.local/share/clara,volume-subpath=clara-data"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.config/opencode,volume-subpath=opencode-config"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.local/share/opencode,volume-subpath=opencode-data"
    -v "$HOME/.gitconfig:/home/$CONTAINER_USER/.gitconfig:ro"
)

# 4. Dynamically append project mounts
for REAL_PATH in "${VALID_PATHS[@]}"; do
    PROJECT_NAME=$(basename "$REAL_PATH")
    DOCKER_MOUNTS+=(
        -v "$REAL_PATH:/workspace/$PROJECT_NAME"
        --mount "type=volume,src=$VOLUME_NAME,dst=/workspace/$PROJECT_NAME/node_modules,volume-subpath=$PROJECT_NAME/node_modules"
        --mount "type=volume,src=$VOLUME_NAME,dst=/workspace/${PROJECT_NAME}-worktrees,volume-subpath=$PROJECT_NAME/worktrees"
    )
done

echo "Stopping existing OpenCode container (if any)..."
docker stop "$CONTAINER_NAME" 2>/dev/null || true
docker rm "$CONTAINER_NAME" 2>/dev/null || true

echo "Starting fresh OpenCode container..."
docker run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    --init \
    --user 1000:1000 \
    --net clara \
    --add-host=host.docker.internal:host-gateway \
    "${DOCKER_MOUNTS[@]}" \
    -v "$HOME/.local/share/pnpm/store:/home/$CONTAINER_USER/.local/share/pnpm/store" \
    -e OPENAI_API_KEY="${OPENAI_API_KEY}" \
    -e OLLAMA_BASE_URL="http://host.docker.internal:11434" \
    -e PNPM_CONFIG_STORE_DIR="/home/$CONTAINER_USER/.local/share/pnpm/store" \
    -e CLARA_ORCHESTRATION_TOKEN="${CLARA_ORCHESTRATION_TOKEN}" \
    -e CLARA_WORKSPACE="${CLARA_WORKSPACE:-/workspace/clara}" \
    -e GIT_AUTHOR_NAME="$(git config --global user.name 2>/dev/null || echo 'OpenCode')" \
    -e GIT_AUTHOR_EMAIL="$(git config --global user.email 2>/dev/null || echo 'opencode@local')" \
    -e GIT_COMMITTER_NAME="$(git config --global user.name 2>/dev/null || echo 'OpenCode')" \
    -e GIT_COMMITTER_EMAIL="$(git config --global user.email 2>/dev/null || echo 'opencode@local')" \
    -e PATH="/home/$CONTAINER_USER/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    opencode-node:latest

echo "OpenCode is running with mounted projects:"
for DIR in "${VALID_PATHS[@]}"; do
    echo " - $DIR"
done
