# kron-aapm-client-lib

Helm **library chart** that encodes the Kron AAPM sidecar-injector
contract for consuming application charts. The app chart declares which
PAM accounts the workload needs; this library renders:

- `Secret aapm-client-secret` with `application.yml` (the injector's
  hard-coded mount contract)
- the pod template annotations the injector watches
  (`aapm-sidecar-injector.kron.com/{inject,inject-mode}`)
- the environment variables the app container reads to locate the
  credentials file written by the injected init container

## Add the dependency

In your application chart's `Chart.yaml`:

```yaml
dependencies:
- name: kron-aapm-client-lib
  version: ~1.0.0
  repository: https://krontechnology.github.io/kron-pam-aapm-helmcharts
```

Then:

```bash
helm dependency update ./<your-chart>
```

## Consumer values schema

```yaml
aapm:
  inject: "true"          # optional, default "true"; "false" opts out
  injectMode: "init"      # optional, default "init"; or "sidecar"
  pollIntervalMs: 30000   # optional, default 30000

  output:                 # optional; defaults to single/dotenv
    mode: single          # single | per-label | per-field | both
    path: /keystore/secrets.env
    format: dotenv        # dotenv | export | json
    includeMetadata: false

  accounts:               # REQUIRED, non-empty
  - userLabel: test_account
    secret: test-secret
    accPath: /TestGroup
  - userLabel: api_account
    secret: api-secret
    accPath: /ApiGroup
  - userLabel: antropic_account
    secret: antropic-secret
    accPath: /AnthropicGroup

  tokens: {}              # map keyed by userLabel; CI-injected
```

## Use in templates

`templates/aapm-wiring.yaml` — one-liner that produces the Secret:

```yaml
{{- include "kron-aapm-client.secret" . }}
```

`templates/deployment.yaml` — inside the pod spec:

```yaml
spec:
  template:
    metadata:
      annotations:
        {{- include "kron-aapm-client.podAnnotations" . | nindent 8 }}
    spec:
      containers:
      - name: app
        env:
          {{- include "kron-aapm-client.appEnvVars" . | nindent 8 }}
```

## Install

```bash
helm install my-app ./my-app-chart \
  -n my-app-ns --create-namespace \
  --set-string "aapm.tokens.test_account=$TEST_ACCOUNT_TOKEN" \
  --set-string "aapm.tokens.api_account=$API_ACCOUNT_TOKEN" \
  --set-string "aapm.tokens.antropic_account=$ANTROPIC_ACCOUNT_TOKEN"
```

A missing token for any declared account fails `helm install` cleanly:

```
aapm.tokens.test_account is required — inject via --set-string from CI
```

## Compatibility

| library version | injector contract (aapm-sidecar) |
| --- | --- |
| 1.0.x | 1.3.0 (cluster-wide, Vault-style; no namespace label) |

## Named templates

- `kron-aapm-client.secret` — the Secret resource
- `kron-aapm-client.podAnnotations` — annotation lines only (no indent)
- `kron-aapm-client.appEnvVars` — env list entries only (no indent)

## No namespace preparation required

The `kron-aapm-sidecar` injector (1.3.0+) registers its webhook cluster-wide
with `failurePolicy: Ignore` by default — the Vault Agent Injector pattern.
The pod annotation emitted by `kron-aapm-client.podAnnotations` is the sole
opt-in signal; operators do not label namespaces, do not run any out-of-band
`kubectl` command, and `helm install --create-namespace` is sufficient.

Strict-mode deployments that want namespace-level opt-in set
`kron-aapm-sidecar.webhook.namespaceOptInLabel=aapm-injection=enabled` on
the injector chart and label their namespaces accordingly.
