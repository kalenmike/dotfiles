#!/usr/bin/env bash
set -euo pipefail

get_crontab() {
    crontab -l 2>/dev/null || true
}

list_jobs() {
    local current
    current="$(get_crontab)"
    if [[ -z "$current" ]]; then
        echo "No cron jobs configured."
    else
        echo "$current"
    fi
}

# Usage: add_job "<schedule>" "<command>" [tag]
add_job() {
    local schedule="$1"
    local command="$2"
    local tag="${3:-}"
    local entry="${schedule} ${command}"

    if [[ -n "$tag" ]]; then
        entry="${entry} # ${tag}"
    fi

    local current
    current="$(get_crontab)"

    if printf '%s\n' "$current" | grep -Fxq "$entry"; then
        echo "Job already exists: $entry"
        return 0
    fi

    {
        [[ -n "$current" ]] && printf '%s\n' "$current"
        printf '%s\n' "$entry"
    } | crontab -

    echo "Added: $entry"
}

# Usage: remove_job "<tag_or_pattern>"
remove_job() {
    local pattern="$1"
    local current filtered

    current="$(get_crontab)"
    if [[ -z "$current" ]]; then
        echo "No cron jobs to remove."
        return 0
    fi

    filtered="$(printf '%s\n' "$current" | grep -Fv "$pattern" || true)"
    if [[ -z "$filtered" ]]; then
        crontab -r 2>/dev/null || true
    else
        printf '%s\n' "$filtered" | crontab -
    fi

    echo "Removed jobs matching: $pattern"
}

# Built-in preset: two daily guinea pig notifications (1:30 PM and 2:30 PM)
# Passes arguments directly to notify-send
insert_guinea_pig_jobs() {
    local msg_1330="${1:-Feed Guinea pigs: 1:30 PM alert}"
    local msg_1430="${2:-Clear Guinea pig Tray: 2:30 PM alert}"

    add_job "30 13 * * *" "notify-send \"$msg_1330\"" "guinea-pigs-1330"
    add_job "30 14 * * *" "notify-send \"$msg_1430\"" "guinea-pigs-1430"
}

usage() {
    cat <<'EOF'
Usage:
  ./manage_cron.sh list
  ./manage_cron.sh add "<schedule>" "<command>" [tag]
  ./manage_cron.sh remove "<tag_or_pattern>"
  ./manage_cron.sh guinea-pigs ["1330 notify-send args"] ["1430 notify-send args"]

Examples:
  ./manage_cron.sh guinea-pigs "Guinea Pigs" "Time for veggies!" "Guinea Pigs" "Afternoon check!"
  ./manage_cron.sh remove "guinea-pigs"
  ./manage_cron.sh add "0 18 * * *" 'notify-send "Evening" "Check water"' "evening-notify"
EOF
}

case "${1:-}" in
list)
    list_jobs
    ;;
add)
    [[ $# -ge 3 ]] || {
        usage
        exit 1
    }
    add_job "$2" "$3" "${4:-}"
    ;;
remove)
    [[ $# -eq 2 ]] || {
        usage
        exit 1
    }
    remove_job "$2"
    ;;
guinea-pigs)
    insert_guinea_pig_jobs "${2:-}" "${3:-}"
    ;;
*)
    usage
    exit 1
    ;;
esac
