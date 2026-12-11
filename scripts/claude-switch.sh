#!/usr/bin/env bash

SCRIPT_NAME=$(basename "$0")

if [ "$#" -lt 1 ]; then
    echo "Error: No project directories provided."
    echo "Usage: $SCRIPT_NAME /path/to/project1 [/path/to/project2 ...]"
    exit 1
fi

CONTAINER_NAME="claude-active"
CONTAINER_USER=node
VOLUME_NAME="claude_workspace_cache"

# Ensure host directory permissions
mkdir -p "$HOME/.config" "$HOME/.local/share/clara" "$HOME/.local/share/pnpm"
chown -R 1000:1000 "$HOME/.config" "$HOME/.local/share/clara" "$HOME/.local/share/pnpm" 2>/dev/null || true

# 1. Create master volume and pre-create base global directories (npm cache & bin)
docker volume create "$VOLUME_NAME" >/dev/null
docker run --rm \
    -v "$VOLUME_NAME:/target" \
    node:22-bookworm-slim sh -c "mkdir -p /target/cache/npm /target/bin && chown -R 1000:1000 /target"

# Base mounts array (Shared global state across projects)
DOCKER_MOUNTS=(
    -v "$HOME/.local/share/pnpm:/home/$CONTAINER_USER/.local/share/pnpm"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.npm,volume-subpath=cache/npm"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.local/bin,volume-subpath=bin"
)

# 2. Dynamically add project mounts and pre-create per-project subpaths inside the loop
FIRST_PROJECT=""
for PROJECT_DIR in "$@"; do
    REAL_PATH=$(realpath "$PROJECT_DIR" 2>/dev/null)

    if [ ! -d "$REAL_PATH" ]; then
        echo "Error: Directory '$PROJECT_DIR' does not exist."
        exit 1
    fi

    PROJECT_NAME="$(basename "$REAL_PATH")"
    
    # Store the first project name to mount primary clara config/data
    if [ -z "$FIRST_PROJECT" ]; then
        FIRST_PROJECT="$PROJECT_NAME"
    fi

    # Pre-create all required subdirectories inside the volume with correct chown
    docker run --rm \
        -v "$VOLUME_NAME:/target" \
        node:22-bookworm-slim sh -c "mkdir -p '/target/$PROJECT_NAME/node_modules' '/target/$PROJECT_NAME/worktrees' '/target/$PROJECT_NAME/clara-config' '/target/$PROJECT_NAME/clara-data' && chown -R 1000:1000 '/target/$PROJECT_NAME'"

    DOCKER_MOUNTS+=(
        -v "$REAL_PATH:/workspace/$PROJECT_NAME"
        --mount "type=volume,src=$VOLUME_NAME,dst=/workspace/$PROJECT_NAME/node_modules,volume-subpath=$PROJECT_NAME/node_modules"
        --mount "type=volume,src=$VOLUME_NAME,dst=/workspace/${PROJECT_NAME}-worktrees,volume-subpath=$PROJECT_NAME/worktrees"
    )
done

# 3. Mount primary project's clara config & data to user home directory
DOCKER_MOUNTS+=(
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.config/clara,volume-subpath=$FIRST_PROJECT/clara-config"
    --mount "type=volume,src=$VOLUME_NAME,dst=/home/$CONTAINER_USER/.local/share/clara,volume-subpath=$FIRST_PROJECT/clara-data"
)

echo "Stopping existing Claude container (if any)..."
docker stop "$CONTAINER_NAME" 2>/dev/null
docker rm "$CONTAINER_NAME" 2>/dev/null

echo "Starting fresh Claude container..."
docker run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    --init \
    --user 1000:1000 \
    --net clara \
    --add-host=host.docker.internal:host-gateway \
    "${DOCKER_MOUNTS[@]}" \
    -e OLLAMA_BASE_URL="http://host.docker.internal:11434" \
    -e ANTHROPIC_BASE_URL="http://host.docker.internal:11434" \
    -e ANTHROPIC_AUTH_TOKEN="ollama" \
    -e ANTHROPIC_API_KEY="" \
    -e ANTHROPIC_MODEL="huihui_ai/gemma-4-abliterated:e4b" \
    -e PNPM_CONFIG_STORE_DIR="/home/$CONTAINER_USER/.local/share/pnpm/store" \
    -e CLARA_ORCHESTRATION_TOKEN="${CLARA_ORCHESTRATION_TOKEN}" \
    -e CLARA_WORKSPACE="${CLARA_WORKSPACE:-/workspace/clara}" \
    -e GIT_AUTHOR_NAME="$(git config --global user.name)" \
    -e GIT_AUTHOR_EMAIL="$(git config --global user.email)" \
    -e GIT_COMMITTER_NAME="$(git config --global user.name)" \
    -e GIT_COMMITTER_EMAIL="$(git config --global user.email)" \
    -e PATH="/home/$CONTAINER_USER/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    claude-node:latest \
    tail -f /dev/null

echo "Claude is running with mounted projects:"
for DIR in "$@"; do
    echo " - $(realpath "$DIR")"
done
