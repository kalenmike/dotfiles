#!/usr/bin/env bash
set -euo pipefail

echo "=== True Zombie Processes (STAT starts with Z or <defunct>) ==="
zombies=$(ps -eo pid=,ppid=,stat=,comm=,args= | awk '$0 !~ /awk/ && ($3 ~ /^Z/ || $0 ~ /<defunct>/)')
if [[ -n "$zombies" ]]; then
    printf "%-8s %-8s %-8s %-20s %s\n" "PID" "PPID" "STAT" "COMM" "ARGS"
    echo "$zombies"
else
    echo "None found."
fi

echo ""
echo "=== Orphaned MCP / Browser Processes (PPID = 1) ==="
orphans=$(ps -eo pid=,ppid=,stat=,args= | awk '$2 == 1 && $0 ~ /(chrome-devtools-mcp|puppeteer_dev_chrome_profile)/ && $0 !~ /awk/')
if [[ -n "$orphans" ]]; then
    printf "%-8s %-8s %-8s %s\n" "PID" "PPID" "STAT" "ARGS"
    echo "$orphans"
else
    echo "None found."
fi
