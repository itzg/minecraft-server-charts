#!/usr/bin/env bash
# Run directly or through ct lint --additional-commands.
set -euo pipefail
chart=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

render() {
  helm template transport-test "$chart" --set minecraftServer.eula=TRUE "$@"
}
contains() {
  grep -Fq -- "$1" "$2" || { echo "Missing $1 in $2" >&2; exit 1; }
}

# Unset transport preserves legacy ports, probes, and environment overrides.
render > "$tmp/legacy"
contains 'protocol: UDP' "$tmp/legacy"
if grep -Eq 'protocol: TCP|name: (TRANSPORT|SERVER_UDP_PORTS)|--protocol' "$tmp/legacy"; then
  echo 'Legacy behavior changed' >&2
  exit 1
fi
render --set extraEnv.TRANSPORT=raknet --set extraEnv.SERVER_UDP_PORTS=legacy > "$tmp/overrides"
contains 'value: "legacy"' "$tmp/overrides"
render --set minecraftServer.transport=raknet > "$tmp/raknet"
contains 'value: "raknet"' "$tmp/raknet"

# Compare every external/internal UDP mapping, including both endpoints.
render -f "$chart/ci/nethernet-nodeport-values.yaml" > "$tmp/nodeport"
contains 'value: "192.0.2.10:31240-31243:20000-20003"' "$tmp/nodeport"
sed -n '/^  ports:/,/^  selector:/p' "$tmp/nodeport" > "$tmp/ports"
diff -u "$tmp/ports" - <<'EXPECTED'
  ports:
  - name: minecraft
    port: 19132
    targetPort: minecraft
    nodePort: 31234
    protocol: TCP
  - name: minecraft-20000
    port: 20000
    targetPort: 20000
    protocol: UDP
    nodePort: 31240
  - name: minecraft-20001
    port: 20001
    targetPort: 20001
    protocol: UDP
    nodePort: 31241
  - name: minecraft-20002
    port: 20002
    targetPort: 20002
    protocol: UDP
    nodePort: 31242
  - name: minecraft-20003
    port: 20003
    targetPort: 20003
    protocol: UDP
    nodePort: 31243
  selector:
EXPECTED

# Keep LoadBalancer coverage independent of CI's IP allocator.
render --set minecraftServer.transport=nethernet,minecraftServer.serviceType=LoadBalancer \
  --set minecraftServer.nethernet.advertisedAddress=192.0.2.20 > "$tmp/loadbalancer"
contains 'type: LoadBalancer' "$tmp/loadbalancer"
contains 'value: "192.0.2.20:19140-19155:19140-19155"' "$tmp/loadbalancer"

# The image resolves placeholders; Helm only brackets literal IPv6 addresses.
for address in '<public_ip>' '<public_ipv4>' '<public_ipv6>' '2001:db8::1'; do
  render -f "$chart/ci/nethernet-nodeport-values.yaml" \
    --set-string "minecraftServer.nethernet.advertisedAddress=$address" > "$tmp/address"
  if [[ "$address" == *:* ]]; then address="[$address]"; fi
  contains "value: \"$address:31240-31243:20000-20003\"" "$tmp/address"
done

# TCP and UDP may share a port number. This checks rendering, not upgrade patches.
render --set minecraftServer.transport=nethernet \
  --set minecraftServer.nethernet.udpPortStart=19132 \
  --set minecraftServer.nethernet.udpPortEnd=19132 > "$tmp/overlap"
contains 'value: "19132-19132"' "$tmp/overlap"
contains 'protocol: TCP' "$tmp/overlap"
contains 'protocol: UDP' "$tmp/overlap"

# Check rejection without depending on Helm's error wording.
for setting in \
  minecraftServer.transport=typo \
  minecraftServer.nethernet.udpPortStart=0 \
  minecraftServer.nethernet.udpPortEnd=65536 \
  minecraftServer.nethernet.udpPortStart=19156 \
  minecraftServer.nethernet.udpPortStart=19140.5 \
  minecraftServer.serviceType=NodePort \
  minecraftServer.serviceType=NodePort,minecraftServer.nethernet.nodePortStart=31240 \
  minecraftServer.serviceType=NodePort,minecraftServer.nethernet.nodePortStart=65530,minecraftServer.nethernet.advertisedAddress=192.0.2.10 \
  extraEnv.TRANSPORT=raknet \
  extraEnv.SERVER_PORT=19133 \
  extraEnv.SERVER_UDP_PORTS=20000-20003; do
  if render --set minecraftServer.transport=nethernet --set "$setting" > "$tmp/invalid" 2>&1; then
    echo "Expected rejection: $setting" >&2
    exit 1
  fi
done
echo 'PASS: Bedrock transport rendering'
