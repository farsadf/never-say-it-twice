# From hook input fields, the few small values the shell needs, one per line in this order:
# session id, working folder, agent id, tool name, session source.
{ i = index($0, "\t"); F[substr($0, 1, i - 1)] = substr($0, i + 1) }
END {
    n = split("session_id cwd agent_id tool_name source", want, " ")
    for (i = 1; i <= n; i++) { v = jdec(F[want[i]]); gsub(/\n/, " ", v); print v }
}
