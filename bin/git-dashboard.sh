#!/usr/bin/env bash

SESSION_NAME="git-dashboard"

# Kill existing session if running to ensure a clean grid
tmux kill-session -t $SESSION_NAME 2>/dev/null

# 1. Create session (Top-Left pane) and capture its unique ID
tmux new-session -d -s $SESSION_NAME -c "#{pane_current_path}"
PANE_DIFF=$(tmux display-message -p '#D')

# 2. Split vertically downwards with a smaller height (-l 5 lines) for the bottom row
tmux split-window -v -l 5 -c "#{pane_current_path}"
PANE_WORKTREE=$(tmux display-message -p '#D')

# 3. Move back up to the Top-Left pane and split it horizontally for the Top-Right pane
tmux select-pane -t "$PANE_DIFF"
tmux split-window -h -c "#{pane_current_path}"
PANE_LOG=$(tmux display-message -p '#D')

# 4. Assign commands to their guaranteed unique pane IDs:
tmux send-keys -t "$PANE_DIFF" 'watch -t -n 5 -c "git -c color.ui=always diff HEAD --stat"' C-m
tmux send-keys -t "$PANE_LOG" 'watch -t -n 5 -c "git -c color.ui=always log -n 25 --graph --oneline --decorate --all"' C-m
tmux send-keys -t "$PANE_WORKTREE" 'watch -t -n 5 -c "git -c color.ui=always worktree list"' C-m

# Attach to the session
tmux attach-session -t $SESSION_NAME
