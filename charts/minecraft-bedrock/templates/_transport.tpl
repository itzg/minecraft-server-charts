{{/* Validate settings used to generate both SERVER_UDP_PORTS and Service ports. */}}
{{- define "minecraft-bedrock.validateTransport" -}}
{{- if .Values.minecraftServer.transport -}}
{{- range $key := list "TRANSPORT" "SERVER_PORT" "SERVER_UDP_PORTS" -}}
  {{- if hasKey $.Values.extraEnv $key -}}
    {{- fail (printf "Configure %s through minecraftServer, not extraEnv, so the server and Service ports agree" $key) -}}
  {{- end -}}
{{- end -}}
{{- end -}}
{{- if eq .Values.minecraftServer.transport "nethernet" -}}
  {{- $server := .Values.minecraftServer -}}
  {{- $nethernet := .Values.minecraftServer.nethernet -}}
  {{- $start := int $nethernet.udpPortStart -}}
  {{- $end := int $nethernet.udpPortEnd -}}
  {{- if gt $start $end -}}
    {{- fail "minecraftServer.nethernet.udpPortStart must not exceed udpPortEnd" -}}
  {{- end -}}
  {{- if eq .Values.minecraftServer.serviceType "NodePort" -}}
    {{- if not $nethernet.nodePortStart -}}
      {{- fail "minecraftServer.nethernet.nodePortStart is required for a NetherNet NodePort Service" -}}
    {{- end -}}
    {{- if not $nethernet.advertisedAddress -}}
      {{- fail "minecraftServer.nethernet.advertisedAddress is required for a NetherNet NodePort Service" -}}
    {{- end -}}
    {{- if gt (add (int $nethernet.nodePortStart) (sub (int $nethernet.udpPortEnd) (int $nethernet.udpPortStart))) 65535 -}}
      {{- fail "The NetherNet UDP NodePort range must end at or below 65535" -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- end -}}

{{/* Construct the advertised external:internal UDP mapping, including IPv6 literals. */}}
{{- define "minecraft-bedrock.serverUdpPorts" -}}
{{- $nethernet := .Values.minecraftServer.nethernet -}}
{{- $internal := printf "%d-%d" (int $nethernet.udpPortStart) (int $nethernet.udpPortEnd) -}}
{{- $external := $internal -}}
{{- if eq .Values.minecraftServer.serviceType "NodePort" -}}
  {{- $offset := sub (int $nethernet.udpPortEnd) (int $nethernet.udpPortStart) -}}
  {{- $lastNodePort := add (int $nethernet.nodePortStart) $offset -}}
  {{- $external = printf "%d-%d" (int $nethernet.nodePortStart) (int $lastNodePort) -}}
{{- end -}}

{{- if $nethernet.advertisedAddress -}}
  {{- $address := $nethernet.advertisedAddress -}}
  {{- if contains ":" $address -}}
    {{- $address = printf "[%s]" $address -}}
  {{- end -}}
  {{- printf "%s:%s:%s" $address $external $internal -}}
{{- else -}}
  {{- $internal -}}
{{- end -}}
{{- end -}}
