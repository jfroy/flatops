---
# Ship service logs (containerd, kubelet, machined, ...) off-node. Talos keeps
# only 1 MiB per service in memory, which Kata pods fill in minutes.
# Destination: Vector relay to VictoriaLogs (kubernetes/apps/observability/vector).
machine:
  logging:
    destinations:
      - endpoint: tcp://10.10.10.12:5140
        format: json_lines
        extraTags:
          node: {{ .Node.Host }}
# Kernel logs: add a KmsgLogConfig to the same endpoint once on Talos 1.15,
# which adds extraTags to it (without a node tag, lines can't be told apart).
