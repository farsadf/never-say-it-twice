# The values of .env lines on stdin, one per line (for env_setup in common.sh).
{ v = env_value($0); if (length(v) >= 4) print v }
