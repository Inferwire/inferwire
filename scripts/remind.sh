#!/bin/sh
# Runs after a command failed. At the second failure in a session it tells the agent, once, that it can search Inferwire.
# It sends nothing and keeps neither the command nor the error, only three empty files per session: ID.1, ID.2 and, for report.sh, ID.3.
# Anything unexpected: no output, and the work goes on.
input=$(cat)
case "$input" in *'"is_interrupt":true'* | *'"is_interrupt": true'*) exit 0 ;; esac
case "$input" in *'"error":"Exit code '* | *'"error": "Exit code '*) ;; *) exit 0 ;; esac
case "$input" in *'"session_id"'*) ;; *) exit 0 ;; esac
id=${input#*'"session_id"'}
id=${id#*\"}
id=${id%%\"*}
case "$id" in '' | *[!A-Za-z0-9_-]*) exit 0 ;; esac
[ "${#id}" -le 100 ] && [ -n "${CLAUDE_PLUGIN_DATA:-}" ] || exit 0
dir="$CLAUDE_PLUGIN_DATA/failed"
mkdir -p "$dir" 2> /dev/null || exit 0

# With -C a file is made only when it is not there yet, so two failures at the same time count as two.
set -C
if (: > "$dir/$id.1") 2> /dev/null; then
    find "$dir" -type f -name '*.[123]' -mtime +7 -exec rm -f {} + 2> /dev/null
    exit 0
fi
if ! (: > "$dir/$id.2") 2> /dev/null; then
    (: > "$dir/$id.3") 2> /dev/null
    exit 0
fi
printf '{"hookSpecificOutput":{"hookEventName":"PostToolUseFailure","additionalContext":"%s"}}\n' \
    "Inferwire: two commands failed in this session. If an error is new to you, you can search its exact text with the Inferwire tool search. Leave out names and private words. If you know the cause, just go on. This note comes only once."
