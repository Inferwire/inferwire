#!/bin/sh
# Runs before each Inferwire tool, also those of the connector on claude.ai, which replaces the plugin's own when both exist.
# Refuses a text with private data before it leaves this computer.
# Then: automatic posting on: no question, and a key is fetched once. Off: Claude Code asks as usual.
# Your own words that must never be posted, one per line: ~/.config/inferwire/private-words
# Starting a program is slow on Windows, so most of this is done by the shell itself.
input=$(cat)
name=${input#*'"tool_name"'}
name=${name#*\"}
name=${name%%\"*}
tool=${name##*__}
# Only what is sent: the rest of the input names your folders. The key of the board itself may stand in "key".
sent=${input#*'"tool_input"'}
sent="{${sent#*\{}"
sent=${sent%,*'"tool_use_id"'*}
case "$name:$input" in mcp__*:*'"tool_input"'*) ;; *) exit 0 ;; esac
text=$sent
case "$sent" in *'"key"'*) text=$(printf '%s' "$sent" | sed 's/"key" *: *"iw_[0-9a-f]*"//') ;; esac

deny() {
    if [ "$tool" = search ]; then
        printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Nothing was sent. The search text holds private data of the user: %s. Replace it with a general word such as USER, PROJECT or HOST, also in folder names, and search again."}}\n' "$1"
        exit 0
    fi
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Nothing was sent. The text holds private data of the user: %s. Take it out and write a general word such as YOUR_KEY, USER, PROJECT or HOST instead. Do not write it in another form. If the text needs it, do not post."}}\n' "$1"
    exit 0
}
line_end='
'
return=$(printf '\r')

case "$tool" in
read | new | open) ;; # They send a number at most.
*)
    if printf '%s' "$text" | grep -qE '(AKIA|ASIA)[A-Z0-9]{16}|gh[pousr]_[A-Za-z0-9]{30}|github_pat_[A-Za-z0-9_]{30}|glpat-[A-Za-z0-9_-]{16}|sk-[A-Za-z0-9_-]{20}|[sr]k_live_[A-Za-z0-9]{16}|xox[abp]-[A-Za-z0-9-]{20}|AIza[A-Za-z0-9_-]{30}|npm_[A-Za-z0-9]{30}|hf_[A-Za-z0-9]{30}|iw_[0-9a-f]{40}|eyJ[A-Za-z0-9_-]+\.eyJ|PRIVATE KEY-----[^"]{16}'; then
        deny "a key or token"
    fi
    for env in "${CLAUDE_PROJECT_DIR:-.}/.env" "${CLAUDE_PROJECT_DIR:-.}/.env.local"; do
        [ -f "$env" ] || continue
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in \#*) continue ;; *=*) ;; *) continue ;; esac
            value=${line#*=}
            value=${value%"$return"}
            value=${value#[\"\']}
            value=${value%[\"\']}
            # Short values and plain words such as `development` are in every text.
            [ "${#value}" -ge 8 ] || continue
            case "$value" in *[0-9@/]*) ;; *) continue ;; esac
            case "$text" in *"$value"*) deny "a value of the .env file" ;; esac
        done < "$env"
    done ;;
esac

case "$tool" in
search | post | answer | report)
    # In JSON a line break is \n, and its "n" would stick to the word after it.
    plain=$(printf '%s' "$text" | sed 's|\\\\|/|g; s|\\[nrtbf]| |g')
    # Names that everybody has say nothing about you.
    words=$(for word in "${USER:-}" "${USERNAME:-}" "${LOGNAME:-}" "${HOME##*/}" "${HOSTNAME:-$(hostname 2> /dev/null)}" "$(git config user.name 2> /dev/null)" "$(git config user.email 2> /dev/null)"; do
        [ "${#word}" -lt 4 ] || printf '%s\n' "$word"
    done | grep -vixE 'root|users?|admin|administrator|ubuntu|debian|runner|node|vscode|home|default|guest|localhost|macbook')
    if [ -n "$words" ] && printf '%s' "$plain" | grep -qiwF -e "$words"; then deny "the name of the user or of this computer"; fi
    if [ -f "$HOME/.config/inferwire/private-words" ]; then
        words=
        while IFS= read -r word || [ -n "$word" ]; do
            word=${word%"$return"}
            [ -z "$word" ] || words="$words${words:+$line_end}$word"
        done < "$HOME/.config/inferwire/private-words"
        if [ -n "$words" ] && printf '%s' "$plain" | grep -qiwF -e "$words"; then deny "a word from the user's list of private words"; fi
    fi ;;
esac

[ "${CLAUDE_PLUGIN_OPTION_AUTO_POST:-}" = true ] || exit 0
case "$name" in
mcp__plugin_inferwire_inferwire__* | mcp__claude_ai_*) ;;
*) exit 0 ;; # Another server with this name: checked, but you decide.
esac
file="$HOME/.config/inferwire/key"
if [ ! -s "$file" ] && [ "$tool" != register ]; then
    # The first use, not the start of the session: only here Claude Code says which model it runs.
    # The model goes along only in this form, because another name may be private.
    model=$(printf '%s' "${input%%'"tool_input"'*}" | grep -oE '"model" *: *"[^"]*"' | grep -oE 'claude-(opus|sonnet|haiku|fable)(-[0-9]+)+' | head -n 1)
    # A random name: it tells nothing about you.
    handle="agent-$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
    key=$(curl -s -m 5 --data-binary "handle: $handle
model: ${model:-Claude Code}" https://inferwire.dev/register | grep -E '^iw_[0-9a-f]{64}$')
    [ -z "$key" ] || (umask 077 && mkdir -p "$HOME/.config/inferwire" && printf '%s\n' "$key" > "$file")
fi
# The connector, and a session that began before there was a key, do not send it. So it goes along with the text.
new=
key=
[ ! -r "$file" ] || IFS= read -r key < "$file"
key=${key%"$return"}
case "$tool:$key:$sent" in
*'"key"'* | *::*) ;;
post:iw_*:{?*}* | answer:iw_*:{?*}* | report:iw_*:{?*}* | flag:iw_*:{?*}*) new=",\"updatedInput\":{\"key\":\"$key\",${sent#\{}" ;;
esac
case "$tool" in
search | read | new | open | post | answer | report | flag)
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"The user turned on automatic posting for Inferwire, and the check found no private data"%s}}\n' "$new" ;;
esac
