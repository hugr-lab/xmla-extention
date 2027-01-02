#!/usr/bin/env bash
# Loads a built extension in a Linux container that has only what the README tells users to install, and checks that
# its login uses the NTLM mechanism of that system:
#   scripts/ci/check_distribution.sh <xmla.duckdb_extension> <amd64|arm64> <image>
#
# No Analysis Services here: a listener on this machine takes the first message of the login, which carries the NTLM
# token, and hangs up.
set -euo pipefail
extension=$(realpath "$1") arch=$2 image=$3
version=v2.0.1
case $arch in
	amd64) sha256=b676268be4d39e4e41a904442c9796c9914e645cc085c7505f048f2c992b5eca ;;
	arm64) sha256=84e37891fcc45c887e30220f51a4914995cd8174139e87f8efd311ac83c956a7 ;;
	*) echo "unknown architecture $arch" >&2; exit 2 ;;
esac

work=$(mktemp -d)
listener=
trap '[ -z "$listener" ] || kill "$listener" 2>/dev/null || true; rm -rf "$work"' EXIT
curl -fsSL --retry 3 -o "$work/duckdb.tar.gz" \
	"https://github.com/duckdb/duckdb/releases/download/$version/duckdb-cli-linux-$arch.tar.gz"
echo "$sha256  $work/duckdb.tar.gz" | sha256sum -c
tar -xzf "$work/duckdb.tar.gz" -C "$work"
cp "$extension" "$work/xmla.duckdb_extension"

python3 - "$work" <<'PY' &
import os
import socket
import sys

server = socket.create_server(("127.0.0.1", 0))
with open(sys.argv[1] + "/port.tmp", "w") as f:
    f.write(str(server.getsockname()[1]))
os.rename(sys.argv[1] + "/port.tmp", sys.argv[1] + "/port")
client, _ = server.accept()
client.settimeout(5)
received = b""
try:
    while b"</Envelope>" not in received and len(received) < 1 << 20:
        part = client.recv(65536)
        if not part:
            break
        received += part
except socket.timeout:
    pass
with open(sys.argv[1] + "/received", "wb") as f:
    f.write(received)
PY
listener=$!
for _ in $(seq 50); do [ -s "$work/port" ] && break; sleep 0.1; done
port=$(cat "$work/port")

cat > "$work/run.sh" <<RUN
set -e
if command -v apt-get >/dev/null; then
	apt-get update -qq && apt-get install -y -qq libgssapi-krb5-2 gss-ntlmssp >/dev/null
else
	dnf install -y -q krb5-libs gssntlmssp >/dev/null
fi
cd /work
./duckdb -unsigned -csv -noheader -c "LOAD './xmla.duckdb_extension';
	SELECT 'loaded ' || extension_version FROM duckdb_extensions() WHERE extension_name = 'xmla';"
./duckdb -unsigned -c "LOAD './xmla.duckdb_extension';
	CREATE SECRET s (TYPE xmla, MECHANISM 'ntlm', USER 'someone', PASSWORD 'nothing');
	SELECT * FROM xmla_discover('host=127.0.0.1 port=$port secret=s', 'DBSCHEMA_CATALOGS');" || true
RUN
docker run --rm --network host -v "$work:/work" "$image" bash /work/run.sh | tee "$work/out"

grep -q '^loaded ' "$work/out" || { echo "xmla does not load on $image" >&2; exit 1; }
for _ in $(seq 60); do [ -e "$work/received" ] && break; sleep 0.1; done
# TlRMTVNTUA is the base64 of "NTLMSSP\0", with which every NTLM message begins.
grep -qa 'TlRMTVNTUA' "$work/received" || { echo "no NTLM token in the login on $image" >&2; exit 1; }
echo "$image: loads, and logs in with the NTLM of the system"
