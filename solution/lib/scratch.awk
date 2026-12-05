# The session's scratch folder (NSIT_SCRATCH). Nothing in it outlives the session, and every line is scrubbed.
#
#   shown      what each agent has been shown already: "agent<TAB>entry id"
#   runs       commands that failed in this session, with their key error line
#   pending    what the code keeps at the end of the turn if the agent did not: ready-made input for the store
#   recorded   the memory commands the agent ran in this turn
#   said       the person's messages in this session, scrubbed, one per line, in said_form()

function jot(file, text,   f) { f = ENVIRON["NSIT_SCRATCH"] "/" file; print text >> f; close(f) }

# Has this agent been shown this already? Records it as shown either way.
function seen(what,   key, f, l) {
    if (!SHOWN_READ) {
        f = ENVIRON["NSIT_SCRATCH"] "/shown"; SHOWN_READ = 1
        while ((getline l < f) > 0) SHOWN[l] = 1
        close(f)
    }
    key = ENVIRON["NSIT_AGENT"] "\t" what
    if (key in SHOWN) return 1
    SHOWN[key] = 1; jot("shown", key)
    return 0
}

function oneline(s) { gsub(/[ \t\r\n]+/, " ", s); return trim(s) }

# Text as it is compared with what the person said: ASCII lower case, runs of white space as one space.
function said_form(s) { return oneline(tolower(s)) }
