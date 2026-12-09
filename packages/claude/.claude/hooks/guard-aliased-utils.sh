#!/usr/bin/env bash
# PreToolUse (Bash) and Stop hook: blocks calls of the utilities the user's
# interactive shell aliases (packages/bash/.bash_aliases: grep is rg -p, find
# is fd, rm is trash, cp/mv/ln prompt) unless `env` or `command` precedes
# them, and `env` before any other command, in a Bash command or in a shell
# code block of the final reply.
utils='grep|find|rm|cp|mv|ln|ls|mkdir'
position='(^|[|;&({`]|\$\(|\b(then|do|else|xargs|sudo|time|exec)[[:space:]])'
prompt='([$][[:space:]]+)?'
pattern="${position}[[:space:]]*${prompt}(${utils})"'([[:space:]]|$)'

# The text of the replies since the user's last prompt, read from the
# transcript's end so the cost does not grow with the session.
reply_text() {
    tac "$1" | jq -rn '
        [label $out | inputs
            | if .type == "user" and (.message.content | type) == "string"
            then break $out
            elif .type == "assistant"
            then [.message.content[]? | select(.type == "text") | .text]
                | select(length > 0) | join("\n")
            else empty end]
        | reverse | join("\n")'
}

# The lines inside ```bash, ```sh, ```shell, ```zsh and ```console fences.
shell_blocks() {
    awk '
        /^[[:space:]]*```+[[:space:]]*(bash|sh|shell|zsh|console)[[:space:]]*$/ { inside = 1; next }
        /^[[:space:]]*```+[[:space:]]*$/ { inside = 0; next }
        inside'
}

input="$(cat)"
case "$(jq -r '.hook_event_name' <<< "$input")" in
    PreToolUse)
        text="$(jq -r '.tool_input.command // empty' <<< "$input")"
        fix='Run it again with env before each one (env grep, env cp, ...).'
        ;;
    Stop)
        [[ "$(jq -r '.stop_hook_active' <<< "$input")" == true ]] && exit 0
        text="$(reply_text "$(jq -r '.transcript_path' <<< "$input")" | shell_blocks)"
        fix='The user runs these in that shell: rewrite the reply with env before each one.'
        ;;
    *) exit 0 ;;
esac

if matches="$(grep -E -- "$pattern" <<< "$text")"; then
    echo "These lines call a utility the user's shell aliases" \
        "(${utils//|/, }):" >&2
    echo "$matches" >&2
    echo "$fix" >&2
    exit 2
fi

prefixed="${position}[[:space:]]*${prompt}env[[:space:]]+[^-[:space:]=][^[:space:]=]*([[:space:]]|$)"
if matches="$(grep -oE -- "$prefixed" <<< "$text" | grep -vE -- "env[[:space:]]+(${utils})([[:space:]]|$)")"; then
    echo "These put env before a command the user's shell does not alias" \
        "(only ${utils//|/, } are):" >&2
    echo "$matches" >&2
    echo 'Drop that env.' >&2
    exit 2
fi
exit 0
