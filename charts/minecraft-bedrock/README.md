# Minecraft Bedrock

Deploys one Bedrock server and a Service. Requires Kubernetes with `apps/v1`,
512 MiB RAM, and a provisioner or existing PVC for persistent storage.

## Install

Read the [EULA](https://account.mojang.com/documents/minecraft_eula), then save
`values.yaml`:

```yaml
minecraftServer:
  eula: "TRUE"
  transport: nethernet
  serviceType: NodePort
  nodePort: 31234
  nethernet:
    advertisedAddress: "192.0.2.10"
    nodePortStart: 31240
persistence:
  dataDir:
    enabled: true
extraEnv:
  ALLOW_LIST_USERS: "YourGamertag:YOUR_XUID"
```

Replace the address with a reachable node IP and supply your
[allowlist](https://github.com/itzg/docker-minecraft-bedrock-server#allowlist).
Connect to port `31234`; allow TCP `31234` and UDP `31240–31255` through firewalls.
Choose available NodePorts within your cluster's range.

```shell
helm repo add itzg https://itzg.github.io/minecraft-server-charts/
helm install minecraft-bedrock itzg/minecraft-bedrock -f values.yaml --wait
```

## Networking

An empty `minecraftServer.transport` preserves legacy UDP ports, environment,
and probes. Current Bedrock releases need explicit `nethernet`; use `raknet`
only with compatible older servers. Pin `minecraftServer.version` to retain
an older binary; pinning `image.tag` alone still downloads `LATEST`.

NetherNet needs image `2026.9.1+`. Existing probes auto-detect its protocol.
The chart generates TCP signaling, UDP gameplay ports, and `SERVER_UDP_PORTS`.

| Setting under `minecraftServer` | Default | Purpose |
| --- | --- | --- |
| `transport` | `""` | Legacy behavior, `nethernet`, or `raknet` |
| `serverPort` | `19132` | NetherNet TCP signaling or legacy UDP |
| `nethernet.udpPortStart` / `udpPortEnd` | `19140` / `19155` | Inclusive gameplay range |
| `nethernet.advertisedAddress` | `""` | Reachable IP; unbracketed IPv6 works |
| `nethernet.nodePortStart` | unset | First consecutive UDP NodePort |

- **NodePort:** requires an advertised address and UDP NodePort range. The example
  advertises `192.0.2.10:31240-31255:19140-19155`.
- **LoadBalancer:** set `serviceType: LoadBalancer`, omit both NodePort settings,
  and advertise the ingress IP. Reserve it separately or update values after
  allocation. Mixed TCP/UDP Services are stable in Kubernetes 1.26+; check provider support.
- **ClusterIP:** default Service type. An empty advertised address requires
  clients to reach pod IPs. HTTP Ingress and `kubectl port-forward` cannot carry UDP.
- **Public IP:** image `2026.10.0+` resolves `<public_ip>`, `<public_ipv4>`, or
  `<public_ipv6>` at startup. This discovers egress IPs, not load-balancer ingress.

Check signaling with `curl http://ADDRESS:PORT/v1/join`; join from Minecraft to
verify gameplay. A first connection may prompt for trust. See the image's
[NetherNet guide](https://github.com/itzg/docker-minecraft-bedrock-server#nethernet).

## Upgrade

Edit your maintained values file: select NetherNet, add its network settings,
and remove conflicting `extraEnv.TRANSPORT`, `SERVER_PORT`, and `SERVER_UDP_PORTS`.
Keep `minecraftServer.serverPort`, release name, namespace, world, and storage settings.

```shell
helm upgrade minecraft-bedrock itzg/minecraft-bedrock -f values.yaml --wait
```

See [values.yaml](values.yaml) for all settings. Uninstall with
`helm uninstall minecraft-bedrock`.

## Storage and backups

Persistence defaults to disabled; pod removal loses `/data`.
Set `persistence.dataDir.enabled: true`; optionally supply `existingClaim`.

Back up with `kubectl cp` after pausing saves:

```shell
kubectl attach -n NAMESPACE POD -it
save hold
save query
# Detach: Ctrl-P, Ctrl-Q
kubectl cp NAMESPACE/POD:/data ./backup
kubectl attach -n NAMESPACE POD -it
save resume
# Detach: Ctrl-P, Ctrl-Q
```
