#!/bin/bash
# Creates the self-signed code-signing identity "Akouo Self-Signed" in the login keychain.
set -euo pipefail

NAME="Akouo Self-Signed"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
BACKUP="$HOME/akouo-self-signed.p12"
# Use the system LibreSSL: Homebrew OpenSSL 3 makes p12 files `security import` rejects.
OPENSSL=/usr/bin/openssl

identities="$(security find-identity -v -p codesigning || true)"
if grep -q "$NAME" <<<"$identities"; then
  echo "Identity '$NAME' already exists and is trusted; nothing to do."
  exit 0
fi

DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  # Imported earlier but not trusted (trust step failed or was cancelled): only redo trust.
  echo "Certificate '$NAME' exists but is not trusted; running the trust step only."
  security find-certificate -c "$NAME" -p "$KEYCHAIN" > "$DIR/cert.pem"
  security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$DIR/cert.pem"
  echo "Done."
  exit 0
fi

if [ -e "$BACKUP" ]; then
  echo "Refusing to overwrite existing $BACKUP; move it away and rerun." >&2
  exit 1
fi

umask 077
P12_PASS="$($OPENSSL rand -hex 12)"

cat > "$DIR/openssl.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

$OPENSSL req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" -config "$DIR/openssl.cnf"
$OPENSSL pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
  -out "$DIR/akouo.p12" -passout "pass:$P12_PASS"

cp "$DIR/akouo.p12" "$BACKUP"
security import "$DIR/akouo.p12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign
# Trust the certificate for code signing (prompts for your login password).
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$DIR/cert.pem"

echo
echo "Created identity '$NAME'."
echo "WARNING: back up $BACKUP and its password: $P12_PASS"
echo "The SAME identity must sign every future build, otherwise macOS permission"
echo "grants (Microphone, Accessibility) are lost on each update."
echo "Note: the first codesign may ask for keychain access; choose \"Always Allow\"."
