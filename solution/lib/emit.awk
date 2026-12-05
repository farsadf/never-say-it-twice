# Wraps the text on stdin as a hook answer that adds it to the session's context. NSIT_EVENT names the event.
{ s = s (NR > 1 ? "\n" : "") $0 }
END {
    if (s != "") printf "{\"hookSpecificOutput\":{\"hookEventName\":\"%s\",\"additionalContext\":\"%s\"}}\n", ENVIRON["NSIT_EVENT"], jenc(cut(s, 9500))
}
