#!/usr/bin/env bash
# Creates a self-signed code-signing identity "BrowserPicker Local" in the login keychain.
# Local use only: it gives the app a stable identity across rebuilds, nothing more.
set -euo pipefail

NAME="${1:-BrowserPicker Local}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "'$NAME' already exists in the login keychain"
    exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"

cat > ssl.cnf <<EOF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
EOF

openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 3650 -config ssl.cnf >/dev/null 2>&1
pw="$(openssl rand -hex 8)"
# macOS `security import` cannot read the AES-based PKCS12 that OpenSSL 3 writes by default.
openssl pkcs12 -export -inkey key.pem -in cert.pem -out id.p12 -passout "pass:$pw" \
    -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
security import id.p12 -k "$KEYCHAIN" -P "$pw" -T /usr/bin/codesign
echo "created '$NAME'"
