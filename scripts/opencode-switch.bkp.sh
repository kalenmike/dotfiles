#!/usr/bin/env bash

# Dynamically capture how the script was invoked (script name or symlink/alias)
SCRIPT_NAME=$(basename "$0")

# Usage: ./script.sh /path/to/project1 [/path/to/project2 ...]
if [ "$#" -lt 1 ]; then
    echo "Error: No project directories provided."
    echo "Usage: $SCRIPT_NAME /path/to/project1 [/path/to/project2 ...]"
    exit 1
fi

CONTAINER_NAME="opencode-active"
# EXTERNAL_HOST="127.0.0.1"
# EXTERNAL_PORT="4096"
CONTAINER_USER=opencode

# Build Docker mount flags dynamically across all passed paths
VOLUME_MOUNTS=()

for PROJECT_DIR in "$@"; do
    REAL_PATH=$(realpath "$PROJECT_DIR" 2>/dev/null)

    if [ ! -d "$REAL_PATH" ]; then
        echo "Error: Directory '$PROJECT_DIR' does not exist."
        exit 1
    fi

    PROJECT_NAME="$(basename "$REAL_PATH")"
    VOLUME_NAME="opencode_node_modules_${PROJECT_NAME//[^a-zA-Z0-9_.-]/_}"

    # Define and ensure host worktrees directory exists (e.g., /path/to/project-worktrees)
    WORKTREE_HOST_DIR="${REAL_PATH}-worktrees"
    if [ ! -d "$WORKTREE_HOST_DIR" ]; then
        echo "Creating host worktree directory: $WORKTREE_HOST_DIR"
        mkdir -p "$WORKTREE_HOST_DIR"
    fi

    echo "Ensuring volume permissions for $VOLUME_NAME..."
    docker volume create "$VOLUME_NAME" >/dev/null
    docker run --rm \
        -v "$VOLUME_NAME:/target" \
        alpine sh -c "chown -R 1000:1000 /target" 2>/dev/null

    # Add project root and its isolated node_modules volume to mounts array
    VOLUME_MOUNTS+=(
        -v "$REAL_PATH:/workspace/$PROJECT_NAME"
        -v "$VOLUME_NAME:/workspace/$PROJECT_NAME/node_modules"
        -v "$WORKTREE_HOST_DIR:/workspace/${PROJECT_NAME}-worktrees"
    )
done

docker volume create opencode_npm_cache >/dev/null
docker run --rm \
    -v opencode_npm_cache:/target \
    alpine sh -c "chown -R 1000:1000 /target" 2>/dev/null

mkdir -p "$HOME/.config" "$HOME/.config/opencode" "$HOME/.local/share/clara" "$HOME/.local/share/opencode" "$HOME/.local/share/pnpm/store"
chown -R 1000:1000 "$HOME/.config" "$HOME/.local/share/clara" "$HOME/.config/opencode" "$HOME/.local/share/opencode" "$HOME/.local/share/pnpm" 2>/dev/null || true

echo "Stopping existing OpenCode container (if any)..."
docker stop "$CONTAINER_NAME" 2>/dev/null
docker rm "$CONTAINER_NAME" 2>/dev/null

echo "Starting fresh OpenCode container..."
docker run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    --init \
    --user 1000:1000 \
    --net clara \
    # -p "$EXTERNAL_HOST:$EXTERNAL_PORT:8080" \
    --add-host=host.docker.internal:host-gateway \
    "${VOLUME_MOUNTS[@]}" \
    -v opencode_npm_cache:/home/$CONTAINER_USER/.npm \
    -v "$HOME/.local/share/pnpm/store:/home/$CONTAINER_USER/.local/share/pnpm/store" \
    -v "$HOME/.config/opencode:/home/$CONTAINER_USER/.config/opencode" \
    -v "$HOME/.local/share/opencode:/home/$CONTAINER_USER/.local/share/opencode" \
    -v "$HOME/.local/share/clara:/home/$CONTAINER_USER/.local/share/clara" \
    -v "$HOME/Documents/research:/workspace/research" \
    -e OPENAI_API_KEY="${OPENAI_API_KEY}" \
    -e OLLAMA_BASE_URL="http://host.docker.internal:11434" \
    -e PNPM_CONFIG_STORE_DIR="/home/$CONTAINER_USER/.local/share/pnpm/store" \
    -e CLARA_ORCHESTRATION_URL=http://orchestrator:8789 \
    -e CLARA_ORCHESTRATION_TOKEN="${CLARA_ORCHESTRATION_TOKEN}" \
    -e CLARA_WORKSPACE="${CLARA_WORKSPACE:-/workspace/clara}" \
    -e GIT_AUTHOR_NAME="$(git config --global user.name)" \
    -e GIT_AUTHOR_EMAIL="$(git config --global user.email)" \
    -e GIT_COMMITTER_NAME="$(git config --global user.name)" \
    -e GIT_COMMITTER_EMAIL="$(git config --global user.email)" \
    opencode-node:2.2.5

    # --security-opt=no-new-privileges \
    
echo "OpenCode is running with mounted projects:"
for DIR in "$@"; do
    echo " - $(realpath "$DIR")"
done
# echo "Listening on: http://$EXTERNAL_HOST:$EXTERNAL_PORT"
