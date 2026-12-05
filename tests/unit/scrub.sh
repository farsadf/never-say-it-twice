# A stored secret scores zero. Every fake below is assembled at run time, so no secret-shaped text sits in the repo.

r32=AbCdEfGhIjKlMnOpQrStUvWxYz012345
pw=hunter2pass
mkdir -p "$T/proj"
printf 'API_TOKEN=%s\nexport DB_URL="postgres%s//admin:%s@db.local/app"\nNODE_ENV=development\nPORT=3000\n' "tok_live_998877" ":" "$pw" > "$T/proj/.env"
scrubbed() { NSIT_ENVFILES="$T/proj/.env" awk -f "$L/json.awk" -f "$L/scrub.awk" -f "$T/scrub.awk"; }
cat > "$T/scrub.awk" <<'XEOF'
BEGIN { scrub_init() } { s = s (NR > 1 ? "\n" : "") $0 } END { printf "%s", scrub(s) }
XEOF

# Why: a value from the project's .env must never be kept, wherever it shows up and however plain it looks,
# while ordinary settings (a port, an environment name) must survive or memories become unreadable.
ok ".env values are removed, plain settings stay" \
   "deploy with [secret removed] on port 3000 in development" \
   "$(printf 'deploy with tok_live_998877 on port 3000 in development' | scrubbed)"

# Why: keys pasted into chat or printed by a failing command have a recognisable shape even when no .env lists them.
ok "key shapes, bearer tokens, url credentials, key blocks" \
   "a [secret removed] b [secret removed] c Bearer [secret removed] d https://[secret removed]@host/x e [secret removed] f [secret removed] g" \
   "$(printf 'a %s b %s c Bearer %s d https%s//bob:%s@host/x e %s f %s g' "sk""-$r32" "gh""p_$r32$r32" "$r32" ":" "$pw" "AK""IA0123456789ABCDEF" "$r32" | scrubbed)"
ok "private key block across lines" "key: [secret removed] end" \
   "$(printf 'key: -----BEGIN RSA PRIV%s KEY-----\nMIIabc\ndef\n-----END RSA PRIV%s KEY----- end' ATE ATE | scrubbed)"
# Why: no list of secret-sounding names, in any language. A short .env value is a secret unless the project's
# tracked files hold the same text: a port or a mode name is there, a password is not.
mkdir -p "$T/tracked"
( cd "$T/tracked" && git init -q && printf 'port: 3000\nmode: development\n' > config.yml && git add config.yml && git commit -q -m init )
printf 'PORT=3000\nNODE_ENV=development\nDB_LÖSEN=%s\n' "kaka42" > "$T/tracked/.env"
ok "a short .env value is removed unless a tracked file holds it too" "port 3000, development, [secret removed]" \
   "$(NSIT_ROOT=$T/tracked; env_setup; printf 'port 3000, development, %s' "kaka42" | awk -f "$L/json.awk" -f "$L/scrub.awk" -f "$T/scrub.awk")"

# Why: scrubbing must not eat what a memory is made of: paths, commands, commit ids, ordinary sentences.
plain='Use `pnpm test` in src/components/UserProfileCard2/index.tsx (commit 3f2a9c1e5b7d4f608192a3b4c5d6e7f8091a2b3c); the token is required: see docs/auth.md'
ok "ordinary text is untouched" "$plain" "$(printf '%s' "$plain" | scrubbed)"
