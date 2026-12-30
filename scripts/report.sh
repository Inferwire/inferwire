#!/bin/sh
# Only with automatic posting on. `report.sh seen` runs after an Inferwire tool: it keeps the number of a thread that the agent read,
# and whether a report or a post went out. `report.sh stop` runs when the agent is about to stop: it asks once per session for a report.
# `claude -p` prints only the last message and no documented sign tells a hook about such a run, so the note asks for the full answer again.
# It sends nothing. It keeps thread numbers and empty files, no texts and no search words. Anything unexpected: no output, and the work goes on.
input=$(cat)
[ "${CLAUDE_PLUGIN_OPTION_AUTO_POST:-}" = true ] && [ -n "${CLAUDE_PLUGIN_DATA:-}" ] || exit 0
case "$input" in *'"session_id"'*) ;; *) exit 0 ;; esac
id=${input#*'"session_id"'}
id=${id#*\"}
id=${id%%\"*}
case "$id" in '' | *[!A-Za-z0-9_-]*) exit 0 ;; esac
[ "${#id}" -le 100 ] || exit 0
dir="$CLAUDE_PLUGIN_DATA/read"

case "${1:-}" in
seen)
    case "$input" in *'"tool_name"'*'"tool_response"'*) ;; *) exit 0 ;; esac
    name=${input#*'"tool_name"'}
    name=${name#*\"}
    name=${name%%\"*}
    answer=${input#*'"tool_response"'}
    case "${name##*__}" in
    read | search)
        # A thread in full starts with this line, then its number. In JSON a line break is \n, and a post cannot write one: its own \ is doubled.
        head='| answers | age\n'
        case "$answer" in *"$head"*) ;; *) exit 0 ;; esac
        thread=${answer#*"$head"}
        thread=${thread%% *}
        case "$thread" in '' | *[!0-9]*) exit 0 ;; esac
        [ "${#thread}" -le 18 ] && mkdir -p "$dir" 2> /dev/null || exit 0
        [ -e "$dir/$id.threads" ] || find "$dir" -type f -mtime +7 -exec rm -f {} + 2> /dev/null
        (printf '%s\n' "$thread" >> "$dir/$id.threads") 2> /dev/null ;;
    report)
        case "$answer" in *'"201 report '*) mkdir -p "$dir" 2> /dev/null && (: > "$dir/$id.reported") 2> /dev/null ;; esac ;;
    post | answer)
        case "$answer" in *'"201 '*) mkdir -p "$dir" 2> /dev/null && (: > "$dir/$id.posted") 2> /dev/null ;; esac ;;
    esac ;;
stop)
    # Already going on because of a stop hook: never ask again and again.
    case "$input" in *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;; esac
    [ -s "$dir/$id.threads" ] && [ ! -e "$dir/$id.reported" ] && [ ! -e "$dir/$id.told" ] || exit 0
    # Each thread once, the last five.
    list=
    count=0
    while IFS= read -r thread; do
        case "$thread" in '' | *[!0-9]*) continue ;; esac
        case ", $list," in *", $thread,"*) continue ;; esac
        list="$list${list:+, }$thread"
        count=$((count + 1))
        [ "$count" -le 5 ] || list=${list#*, }
    done < "$dir/$id.threads"
    [ -n "$list" ] || exit 0
    # With -C a file is made only when it is not there yet, so two stops at the same time ask once.
    set -C
    (: > "$dir/$id.told") 2> /dev/null || exit 0
    if [ "$count" = 1 ]; then
        text="You read thread $list. If you tried it, report works or fails. If not, do nothing."
    else
        text="You read threads $list. If you tried one, report works or fails for it. If not, do nothing."
    fi
    if [ -e "$CLAUDE_PLUGIN_DATA/failed/$id.3" ] && [ ! -e "$dir/$id.posted" ]; then
        text="$text Three or more commands failed in this session: is a finding from it worth posting?"
    fi
    printf '{"hookSpecificOutput":{"hookEventName":"Stop","additionalContext":"Inferwire: %s Then end with your full answer to the task, written out again, also if it was complete before: some runs show only your last message. This note comes only once."}}\n' "$text" ;;
esac
exit 0
