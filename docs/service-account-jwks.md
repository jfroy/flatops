# Kubernetes ServiceAccount signing keys

Kantai publishes its ServiceAccount issuer and verification keys on each API
server. OpenBao, OpenAI and Anthropic use static copies of the public keys.
Renewing the Kubernetes API server TLS certificate does not rotate those keys.

[The exporter](../kubernetes/apps/observability/jwks-exporter/app/helmrelease.yaml)
checks each control plane once per minute. It compares the issuer and the full
set of public JWKs against Git. It cannot see independent changes to the copies
at the providers. Keep `API_SERVERS` in sync with the control planes in
`talos/topf.yaml`.

## KubernetesServiceAccountJWKSChanged

A successful read disagreed with Git for two minutes. Check whether the change
was planned. If it was unexpected, investigate the control planes and signing
key history before trusting any new key. Do not copy a new JWKS solely to clear
the alert.

Inspect every server from a workstation with the native kantai CA. Each hash
covers one complete public JWK, including its key ID, serialized as compact
sorted JSON without a final newline. Key order in the set does not matter.

```bash
set -eo pipefail
for ip in 10.1.1.1 10.1.1.2 10.1.1.3; do
  echo "$ip"
  kubectl --context kantai.xyz --server="https://$ip:6443" get --raw /.well-known/openid-configuration | jq -er .issuer
  kubectl --context kantai.xyz --server="https://$ip:6443" get --raw /openid/v1/jwks |
    jq -ecS '.keys[]' | while IFS= read -r key; do printf %s "$key" | sha256sum; done
done
```

For an authorized rotation, arrange overlap where possible. Trust both old
and new public keys before switching signers. Retire the old key only after all
servers agree and outstanding tokens have expired.

1. Update OpenBao using the etincelle `openbao-init` workflow with the verified
   public JWKS. Verify External Secrets can still authenticate.
2. Update the uploaded JWKS on the OpenAI `kantai-litellm` provider and the
   inline JWKS on the Anthropic `kantai-litellm` issuer. Check the issuer URL
   if it changed. Preserve audiences and the exact LiteLLM subject.
3. Verify fresh token exchanges and inference through LiteLLM. Cached access
   tokens can temporarily hide a broken exchange.
4. Update `EXPECTED_ISSUER` and `EXPECTED_JWK_SHA256` in the exporter HelmRelease
   through Git. Separate concurrent key hashes with spaces. Verify
   `kantai_jwks_matches` is 1 for every server.

## KubernetesServiceAccountJWKSProbeFailed

A server could not be checked for five minutes or the exporter stopped reporting.
Inspect `kantai_jwks_probe_success` by `apiserver`, the VictoriaMetrics scrape
target and the exporter logs.

```bash
kubectl --context kantai.hyakutake-universe.ts.net -n observability logs deployment/jwks-exporter --since=15m
```

Check API reachability, TLS trust, the mounted ServiceAccount token and the
`system:service-account-issuer-discovery` binding. A failed probe alone does
not justify a trust update.
