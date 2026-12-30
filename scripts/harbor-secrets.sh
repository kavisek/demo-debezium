#!/usr/bin/env bash
# Creates the secrets that argo/apps/harbor.yaml refers to. Existing secrets are
# left alone, so running this again doesn't rotate them.
set -euo pipefail

k() { kubectl --context "$KCTX" -n harbor "$@"; }

# Succeeds if the secret exists, and says so.
has_secret() {
  k get secret "$1" >/dev/null 2>&1 && echo "secret/$1 already exists, skipping"
}

# An overlapping run can create the secret after has_secret checks for it, so
# "already exists" isn't an error here. Any other failure is.
create_secret() {
  local type=$1 name=$2 output
  shift 2
  if output=$(k create secret "$type" "$name" "$@" 2>&1); then
    echo "$output"
  elif [[ $output == *"already exists"* ]]; then
    echo "secret/$name already exists, skipping"
  else
    echo "$output" >&2
    return 1
  fi
}

if ! has_secret harbor-credentials; then
  registry_password=$(openssl rand -hex 16)
  htpasswd=$(docker run --rm httpd:2.4-alpine htpasswd -nbB harbor_registry_user "$registry_password" | tr -d '\r\n')
  test -n "$htpasswd"
  # secretKey must be 16 characters and CSRF_KEY must be 32.
  create_secret generic harbor-credentials \
    --from-literal=HARBOR_ADMIN_PASSWORD="$HARBOR_PASSWORD" \
    --from-literal=secretKey="$(openssl rand -hex 8)" \
    --from-literal=secret="$(openssl rand -hex 8)" \
    --from-literal=CSRF_KEY="$(openssl rand -hex 16)" \
    --from-literal=JOBSERVICE_SECRET="$(openssl rand -hex 8)" \
    --from-literal=REGISTRY_HTTP_SECRET="$(openssl rand -hex 8)" \
    --from-literal=REGISTRY_PASSWD="$registry_password" \
    --from-literal=REGISTRY_HTPASSWD="$htpasswd"
fi

# Key pair that Harbor signs registry tokens with.
if ! has_secret harbor-token; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  # Harbor only reads PKCS #1 keys. OpenSSL 3 and later need -traditional to write
  # one. LibreSSL, the macOS default, doesn't have the flag and writes PKCS #1.
  openssl genrsa -traditional -out "$tmp/tls.key" 4096 2>/dev/null ||
    openssl genrsa -out "$tmp/tls.key" 4096 2>/dev/null
  grep -q 'BEGIN RSA PRIVATE KEY' "$tmp/tls.key" || { echo "OpenSSL didn't write a PKCS #1 key." >&2; exit 1; }
  openssl req -x509 -new -key "$tmp/tls.key" -days 3650 -subj "/CN=harbor-token-ca" -out "$tmp/tls.crt"
  create_secret tls harbor-token --cert="$tmp/tls.crt" --key="$tmp/tls.key"
fi
