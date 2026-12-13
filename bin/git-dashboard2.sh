#!/usr/bin/env bash

SESSION_NAME="git-dashboard"

PANEL_A="\033[1;35mChanges (3)\033[0m"
PANEL_B="\033[1;35mCommits (10)\033[0m"
PANEL_C="\033[1;35mWorktrees (All)\033[0m"

# Kill existing session if running to ensure a clean grid
tmux kill-session -t $SESSION_NAME 2>/dev/null

# 1. Create the initial session -> Row 1 (Empty interactive terminal at top)
tmux new-session -d -s $SESSION_NAME -c "#{pane_current_path}"
PANE_TOP_SHELL=$(tmux display-message -p '#D')

# 2. Split vertically to create Row 2 (Diff stats)
tmux split-window -v -c "#{pane_current_path}"
PANE_DIFF=$(tmux display-message -p '#D')

# 3. Split vertically to create Row 3 (Git log graph)
tmux split-window -v -c "#{pane_current_path}"
PANE_LOG=$(tmux display-message -p '#D')

# 4. Split vertically to create Row 4 (Worktree list) with a compact height
tmux split-window -v -l 5 -c "#{pane_current_path}"
PANE_WORKTREE=$(tmux display-message -p '#D')

# Equalize heights for top 3 rows (leaves bottom worktree compact)
tmux select-layout even-vertical 2>/dev/null || true

# 5. Assign commands to the lower 3 panes (Top pane stays empty for shell commands)
#
# Shared expression to find the latest modified worktree branch
# Escaped so watch evaluates it on every 5-second loop

# 1. Update Diff Pane ($PANE_DIFF)
cmd_diff="watch -t -n 5 -c 'echo \"$PANEL_A\" && wt_paths=\$(git worktree list --porcelain | grep \"^worktree\" | cut -d\" \" -f2 | xargs ls -td) && newest_path=\$(echo \"\$wt_paths\" | head -n 1) && oldest_path=\$(echo \"\$wt_paths\" | tail -n 1) && newest_branch=\$(git -C \"\$newest_path\" branch --show-current) && oldest_branch=\$(git -C \"\$oldest_path\" branch --show-current) && echo \"Base:   \$oldest_branch \nActive: \$newest_branch\" && echo && git -c color.ui=always diff \"\$oldest_branch..\$newest_branch\" --stat'"

tmux send-keys -t "$PANE_DIFF" "$cmd_diff" C-m

# 2. Update Log Pane ($PANE_LOG)
cmd_log="watch -t -n 5 -c 'echo \"$PANEL_B\" && branch=\$(git worktree list --porcelain | grep \"^worktree\" | cut -d\" \" -f2 | xargs ls -td | head -n 1 | xargs -I {} git -C {} branch --show-current) && echo \"Branch: \$branch\" && echo && git -c color.ui=always log -n 10 --graph --oneline --decorate \"\$branch\"'"

tmux send-keys -t "$PANE_LOG" "$cmd_log" C-m

cmd_trees="watch -t -n 5 -c 'echo \"$PANEL_C\" && git worktree list --porcelain | grep \"^worktree\" | cut -d\" \" -f2 | xargs ls -td | while read -r p; do git -C \"\$p\" branch --show-current; done | awk \"NF {a[NR]=\\\$0} END {for(i=1;i<=NR;i++) {if(i==NR) print \\\"\033[32m\\\" a[i] \\\"\033[0m\\\"; else print \\\"\033[38;5;208m\\\" a[i] \\\"\033[0m\\\"}}\"'"

tmux send-keys -t "$PANE_WORKTREE" "$cmd_trees" C-m

# Explicitly focus the top empty terminal pane so you can immediately type
tmux select-pane -t "$PANE_TOP_SHELL"

# Attach to session
tmux attach-session -t $SESSION_NAME
