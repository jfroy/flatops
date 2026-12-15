---
# Ship service logs (containerd, kubelet, machined, ...) off-node. Talos keeps
# only 1 MiB per service in memory, which Kata pods fill in minutes.
# Destination: VictoriaLogs syslog listener (kubernetes/apps/observability/victoria/logs).
machine:
  logging:
    destinations:
      - endpoint: tcp://10.10.10.12:5140
        format: json_lines
        extraTags:
          node: {{ .Node.Host }}
# Kernel logs: add a KmsgLogConfig to the same endpoint once on Talos 1.15,
# which adds extraTags to it (without a node tag, lines can't be told apart).
