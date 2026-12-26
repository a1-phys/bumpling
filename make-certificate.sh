#!/bin/sh
# Makes a signing certificate that exists only on this Mac, so macOS keeps Bumpling's permissions when you rebuild it.
# Run it once. To undo it, delete "Bumpling Local Signing" in Keychain Access.
set -e
name="Bumpling Local Signing"
if security find-certificate -c "$name" >/dev/null 2>&1; then
    echo "You already have it."
    exit
fi

folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
cat >"$folder/config" <<CONFIG
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = $name
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONFIG
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$folder/config" \
    -keyout "$folder/key.pem" -out "$folder/cert.pem" 2>/dev/null
password=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl pkcs12 -export -inkey "$folder/key.pem" -in "$folder/cert.pem" -out "$folder/identity.p12" -passout "pass:$password"
# Only codesign may use the key.
security import "$folder/identity.p12" -P "$password" -T /usr/bin/codesign
echo "Made \"$name\"."
