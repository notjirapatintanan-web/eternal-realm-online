#!/usr/bin/env bash
# Fails if a Supabase secret/service-role key (or a .env file) is committed.
# Publishable keys (sb_publishable_...) are allowed: they are meant for the client.
set -euo pipefail
cd "$(dirname "$0")/../.."
status=0
if git ls-files | grep -E '(^|/)\.env($|\.)' | grep -v '\.env\.example$'; then
  echo "ERROR: .env file is tracked by git"; status=1
fi
# sb_secret_ keys, and legacy JWT keys whose payload says role=service_role.
if git grep -nE 'sb_secret_[A-Za-z0-9_-]{10,}' -- . ':!tools/ci/check_secrets.sh'; then
  echo "ERROR: Supabase secret key committed"; status=1
fi
while IFS= read -r tok; do
  payload=$(printf '%s' "$tok" | cut -d. -f2 | tr '_-' '/+')
  while [ $(( ${#payload} % 4 )) -ne 0 ]; do payload="${payload}="; done
  if printf '%s' "$payload" | base64 -d 2>/dev/null | grep -q '"service_role"'; then
    echo "ERROR: service_role JWT committed"; status=1
  fi
done < <(git grep -hoE 'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}' -- . || true)
# Other credentials: private keys, GitHub / AWS / Google / Stripe tokens, Supabase DB URLs with a password.
if git grep -nIE -- '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|sk_live_[0-9A-Za-z]{20,}|postgres(ql)?://[^:/ ]+:[^@/ ]{6,}@' -- . ':!tools/ci/check_secrets.sh'; then
  echo "ERROR: credential committed (private key / access token / database password)"; status=1
fi
# Credential files that must never be tracked.
if git ls-files | grep -Ei '(^|/)(id_rsa|id_ed25519|.*\.pem|.*\.p12|.*\.pfx|.*\.keystore|credentials\.json|service[-_]account.*\.json|secrets?\.(json|ya?ml|toml))$'; then
  echo "ERROR: credential file is tracked by git"; status=1
fi
[ $status -eq 0 ] && echo "Secret check passed."
exit $status
