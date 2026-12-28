#!/bin/bash
# Build only the disposable loopback test tools, outside the checkout.
set -euo pipefail
: "${GITHUB_PATH:?Set GITHUB_PATH to a file for the tool directories}"
root=$(mktemp -d "${RUNNER_TEMP:-/tmp}/mqtt.XXXXXXXX")
cd "$root"
version=2.0.22
curl --fail --silent --show-error --location --retry 3 \
    "https://mosquitto.org/files/source/mosquitto-$version.tar.gz" -o source.tar.gz
echo '2f752589ef7db40260b633fbdb536e9a04b446a315138d64a7ff3c14e2de6b68  source.tar.gz' | shasum -a 256 -c -
tar -xzf source.tar.gz
# Prefer the runner's OpenSSL 3 headers even when another version is linked.
ssl=$(brew --prefix openssl@3)
test -f "$ssl/include/openssl/ssl.h"
cmake -S "mosquitto-$version" -B build -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON -DOPENSSL_ROOT_DIR="$ssl" \
    -DWITH_CJSON=OFF -DWITH_PLUGINS=OFF -DDOCUMENTATION=OFF
cmake --build build --parallel 3 --target mosquitto mosquitto_passwd mosquitto_sub
for tool in src/mosquitto apps/mosquitto_passwd/mosquitto_passwd client/mosquitto_sub; do
    test -x "build/$tool"
    echo "$root/build/${tool%/*}" >> "$GITHUB_PATH"
done
