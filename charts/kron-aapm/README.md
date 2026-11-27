# kron-aapm (umbrella chart)

Installs **Kron AAPM Agent** and **Kron AAPM Sidecar Injector** together from a single `values.yaml`.

- Subcharts:
  - [`kron-aapm-agent`](../aapm-agent) — the PAM agent that talks to the Vault.
  - [`kron-aapm-sidecar`](../aapm-sidecar) — the mutating webhook that injects the `aapm-client` sidecar into application pods.

Use this chart when a single customer-managed `values.yaml` and one `helm` release are preferred over installing the two charts separately.

## Prerequisites

- Helm 3.8+
- A target cluster namespace (defaults below use `kron-pam-aapm`)
- PAM install token and vault address

## Install

```bash
# 1. Add the repo (once)
helm repo add kron-pam https://krontechnology.github.io/kron-pam-aapm-helmcharts/
helm repo update

# 2. Pull subchart dependencies into charts/ next to Chart.yaml
helm dependency update ./charts/kron-aapm

# 3. Install with your single values file
helm install kron-aapm ./charts/kron-aapm \
  --namespace kron-pam-aapm \
  --create-namespace \
  -f values.yaml
```

> **Release name matters.** The agent's in-cluster Service name is derived from the Helm release name. The default `aapmConnection.agentService` in `values.yaml` assumes the release is installed as `kron-aapm` in namespace `kron-pam-aapm`. If you change either, update that field accordingly.

## values.yaml layout

Each subchart receives values under its own top-level key:

```yaml
kron-aapm-agent:
  # ...forwarded to charts/aapm-agent/values.yaml
kron-aapm-sidecar:
  # ...forwarded to charts/aapm-sidecar/values.yaml
```

The full set of options is in each subchart's own `values.yaml`. The umbrella `values.yaml` only surfaces the fields that are commonly tuned at install time (PAM address, install token, agent service DNS, images). Any field from a subchart's defaults can be overridden by adding it under the matching top-level key.

## Enable / disable a side

Both subcharts are enabled by default. To install just one of them with this chart:

```yaml
kron-aapm-agent:
  enabled: true
kron-aapm-sidecar:
  enabled: false
```

## Upgrade

```bash
helm dependency update ./charts/kron-aapm
helm upgrade kron-aapm ./charts/kron-aapm \
  --namespace kron-pam-aapm \
  -f values.yaml
```

## Uninstall

```bash
helm uninstall kron-aapm -n kron-pam-aapm
```
