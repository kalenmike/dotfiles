#!/usr/bin/env bash

# 1. Fetch i3 tree
# 2. Grab the app class and window title for scratchpad windows
# 3. Format as: "ID | [AppClass] Window Title"
# 4. Pipe to Rofi

SELECTED=$(i3-msg -t get_tree | jq -r '
  recurse(.nodes[], .floating_nodes[])
  | select(.name == "__i3_scratch")
  | recurse(.nodes[], .floating_nodes[])
  | select(.window != null)
  | "\(.id) | [\(.window_properties.class // "Unknown")] \(.name)"
' | rofi -dmenu -i -p "Scratchpad")

if [ -n "$SELECTED" ]; then
    # Extract the i3 node ID (everything before the first delimiter)
    WINDOW_ID=$(echo "$SELECTED" | awk -F' \| ' '{print $1}')

    # Focus and bring the window to the active workspace
    i3-msg "[con_id=\"$WINDOW_ID\"] focus"
fi
