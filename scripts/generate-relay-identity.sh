#!/usr/bin/env bash
set -euo pipefail
umask 077

output=${1:-.relay}
mkdir -m 0700 -- "$output"
work=$(mktemp -d "$output/.tmp.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -- "$output/server" "$output/client"

openssl ecparam -name prime256v1 -genkey -noout -out "$work/ca.key"
openssl req -x509 -new -sha256 -key "$work/ca.key" -days 1 \
    -subj /CN=Shine-Whale-Relay-CA \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -out "$work/ca.pem"

for side in server client; do
    case $side in
        server) name=noland-docker-relay.invalid; purpose=serverAuth ;;
        client) name=shine-whale-client; purpose=clientAuth ;;
    esac
    printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=%s\n' \
        "$purpose" > "$work/$side.ext"
    if [[ $side == server ]]; then
        printf 'subjectAltName=DNS:%s\n' "$name" >> "$work/$side.ext"
    fi

    openssl ecparam -name prime256v1 -genkey -noout -out "$work/$side.key"
    openssl req -new -key "$work/$side.key" -subj "/CN=$name" -out "$work/$side.csr"
    openssl x509 -req -sha256 -in "$work/$side.csr" -days 1 \
        -CA "$work/ca.pem" -CAkey "$work/ca.key" -CAcreateserial \
        -extfile "$work/$side.ext" -outform DER -out "$output/$side/certificate"
    openssl pkcs8 -topk8 -nocrypt -in "$work/$side.key" -outform DER \
        -out "$output/$side/private-key"
    openssl x509 -in "$work/ca.pem" -outform DER -out "$output/$side/peer-issuer"
done

cp -- "$output/client/certificate" "$output/server/peer-leaf"
cp -- "$output/server/certificate" "$output/client/peer-leaf"
printf 'Created separate, one-day server and client identities in %s\n' "$output"
