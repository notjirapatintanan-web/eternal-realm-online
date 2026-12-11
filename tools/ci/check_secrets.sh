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
[ $status -eq 0 ] && echo "Secret check passed."
exit $status
