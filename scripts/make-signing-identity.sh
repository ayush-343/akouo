#!/bin/bash
# Creates the self-signed code-signing identity "Akouo Self-Signed" in the login keychain.
set -euo pipefail

NAME="Akouo Self-Signed"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -q "$NAME"; then
  echo "Identity '$NAME' already exists; nothing to do."
  exit 0
fi

DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
P12_PASS="$(openssl rand -hex 12)"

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

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" -config "$DIR/openssl.cnf"
openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
  -out "$DIR/akouo.p12" -passout "pass:$P12_PASS"

security import "$DIR/akouo.p12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign
# Trust the certificate for code signing (prompts for your login password).
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$DIR/cert.pem"

BACKUP="$HOME/akouo-self-signed.p12"
cp "$DIR/akouo.p12" "$BACKUP"
echo
echo "Created identity '$NAME'."
echo "WARNING: back up $BACKUP and its password: $P12_PASS"
echo "The SAME identity must sign every future build, otherwise macOS permission"
echo "grants (Microphone, Accessibility) are lost on each update."
