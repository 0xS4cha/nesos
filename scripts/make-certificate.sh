#!/usr/bin/env bash
# Creates the certificate that signs releases, once, in the login keychain.
# macOS ties permissions to it: users keep theirs from one version to the next.
set -euo pipefail

name="Nesos Release"
if security find-certificate -c "$name" >/dev/null 2>&1; then
    echo "\"$name\" already exists. Replacing it would make every user grant permissions again." >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
cat > "$work/config" <<CONFIG
[req]
distinguished_name = subject
x509_extensions = extensions
prompt = no
[subject]
CN = $name
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONFIG
password=$(/usr/bin/openssl rand -hex 24)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 9125 -config "$work/config" -keyout "$work/key" -out "$work/certificate" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$name" -inkey "$work/key" -in "$work/certificate" -out "$work/identity.p12" -passout "pass:$password"
security import "$work/identity.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$password" -T /usr/bin/codesign >/dev/null
echo "Created \"$name\". Export it from Keychain Access and keep the copy somewhere safe."
