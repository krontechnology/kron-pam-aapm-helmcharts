# Kron AAPM — Single-Step Install (Umbrella Chart)

Install the agent, the sidecar injector, the aapm-service (optional), and per-namespace account secrets with a single `helm install`.

## Prerequisites

- Helm 3.8+
- A reachable Kubernetes cluster (minikube, k3d, or a real one)
- Access to a PAM Vault (install token + address)

## 1) Clean up any previous install

Remove the umbrella release and any leftover resources:

```bash
# Delete the test pod first so the sidecar injector's webhook does not
# block namespace cleanup
kubectl delete pod test-pod -n test-app --ignore-not-found

# Remove the Helm release
helm uninstall kron-aapm -n kron-pam-aapm

# Namespaces created by the release (both the umbrella ns and target ns)
kubectl delete namespace kron-pam-aapm test-app --ignore-not-found

# Older split releases (if they exist)
helm uninstall kron-aapm-agent -n ns-agent 2>/dev/null
helm uninstall kron-aapm-sidecar -n ns-sidecar 2>/dev/null
kubectl delete namespace ns-agent ns-sidecar --ignore-not-found

# Safety net for any leftover webhook (uninstall normally removes it)
kubectl delete mutatingwebhookconfiguration aapm-sidecar-injector-config --ignore-not-found

# Verify — none of the three greps should return anything
helm list -A | grep -i aapm
kubectl get pods -A | grep -i aapm
kubectl get mutatingwebhookconfiguration | grep -i aapm
```

## 2) Prepare `values.yaml`

Sample file: `./values.yaml` (in this directory).

Fields to fill in:

| Field | Description |
|---|---|
| `kron-aapm-agent.secrets.installToken` | PAM install token |
| `kron-aapm-agent.secrets.address` | PAM vault host (must be reachable from inside pods) |
| `kron-aapm-agent.config.singleconnect.agentName` | Agent name |
| `kron-aapm-sidecar.aapmConnection.agentService` | Agent Service DNS |
| `kron-aapm-sidecar.aapmConnection.directAccessUrl` | PAM direct access URL |
| `clientAccounts.targets[].namespace` | Target namespace where the sidecar will be injected |
| `clientAccounts.targets[].secrets[]` | Account definitions (`userLabel`, `secret`, `token`, `accPath`) |
| `aapm-service.enabled` | Set `true` to also install the aapm-service alongside agent/sidecar |
| `aapm-service.pam.url` | Direct access URL to PAM |
| `aapm-service.client.users[]` | Users served by aapm-service; `secretKey` / `tokenKey` must match keys in `aapmServiceSecrets.clientCredentials` |
| `aapmServiceSecrets.clientCredentials` | Key-value map written into the `aapm-client-credentials` Secret |
| `aapmServiceSecrets.vaultApiKey` | Value written into the `aapm-vault-secret` Secret under `api-key` |

**Reaching the host from inside minikube:** use `host.minikube.internal`, not `localhost` (which is the pod itself).

## 3) Add the chart repository

```bash
helm repo add kron-pam https://krontechnology.github.io/kron-pam-aapm-helmcharts/
helm repo update kron-pam
```

The umbrella chart `kron-pam/kron-aapm` ships its subcharts (`kron-aapm-agent`, `kron-aapm-sidecar`, `aapm-service`) bundled inside its tarball, so no separate `helm dependency update` is needed.

## 4) Install

```bash
helm install kron-aapm kron-pam/kron-aapm --version 1.2.1 \
  --namespace kron-pam-aapm \
  --create-namespace \
  -f ./values.yaml
```

This single command:
- Creates the `kron-pam-aapm` namespace
- Installs `kron-aapm-agent` (Deployment, Service, Secret)
- Installs `kron-aapm-sidecar-injector` (Deployment, Service, ClusterRole/Binding, MutatingWebhookConfiguration)
- If `aapm-service.enabled: true`: installs `aapm-service` (Deployment, Service, ServiceAccount) and creates `aapm-client-credentials` + `aapm-vault-secret` Secrets
- Creates the `test-app` namespace with the `aapm-injection: enabled` label (what the webhook's `namespaceSelector` matches)
- Creates `aapm-client-secret` inside the `test-app` namespace

## 5) Verify

```bash
# Release and pods
helm list -A
kubectl get pods -A | grep -E "aapm|test-app|NAMESPACE"

# Expected pods:
# kron-pam-aapm   kron-aapm-kron-aapm-agent-*      Running
# kron-pam-aapm   kron-aapm-kron-aapm-sidecar-*    Running

# Secret and namespace label
kubectl get secret aapm-client-secret -n test-app
kubectl get namespace test-app --show-labels
```

## 6) Optional canary reader (`testReader`)

Setting `testReader.enabled: true` in `values.yaml` makes the umbrella chart deploy a small Python pod that proves the sidecar is working end-to-end. It reads `/keystore/<userLabel>.env` every `intervalSeconds` and logs one of three states — `first-read`, `same`, `changed`. The password itself is never logged.

```yaml
testReader:
  enabled: true
  namespace: test-app          # must match a clientAccounts.targets[].namespace
  userLabel: source-test       # must match that target's secrets[].userLabel
  intervalSeconds: 60
```

Watch it live and trigger a rotation in PAM to see `state=changed`:

```bash
kubectl logs -n test-app deploy/aapm-test-reader -c app -f
```

> **First-install race.** The sidecar injector registers its `MutatingWebhookConfiguration` at runtime (not from the Helm chart), so on the very first `helm install` the `aapm-test-reader` pod may be created before the webhook is registered — it then runs as `1/1` with no sidecar, and the log keeps printing `FAIL ... not found yet`. Force a recreation once:
>
> ```bash
> kubectl delete pod -n test-app -l app=aapm-test-reader
> ```
>
> The ReplicaSet brings up a new pod; this time the webhook is already registered and the sidecar is injected (`2/2 Running`, log shows `state=first-read` within a few seconds). Subsequent `helm upgrade`s don't hit this race because the MWC persists.

## 7) Manual sidecar injection test

```bash
# Create a test pod in the target namespace
kubectl run test-pod --image=nginx -n test-app

# Expect two containers: test-pod and aapm-client
kubectl get pod test-pod -n test-app -o jsonpath='{.spec.containers[*].name}'

# aapm-client pulls the account from the vault and writes it under /keystore
kubectl exec test-pod -c aapm-client -n test-app -- ls /keystore
kubectl exec test-pod -c aapm-client -n test-app -- cat /keystore/source-test.env
```

Expected:
- `/keystore/source-test.env` → `source_test=<password pulled from the vault>`
- `/keystore/config` → `export source_test=<password>`

## 8) Upgrade / Uninstall

```bash
# After editing values.yaml
helm upgrade kron-aapm kron-pam/kron-aapm --version 1.2.1 \
  -n kron-pam-aapm \
  -f ./values.yaml

# Remove everything
helm uninstall kron-aapm -n kron-pam-aapm
kubectl delete namespace kron-pam-aapm test-app
```

## Troubleshooting

**Agent pod stuck in `CrashLoopBackOff`** → cannot reach the PAM Vault
- `kubectl logs -n kron-pam-aapm deploy/kron-aapm-kron-aapm-agent`
- Is the PAM host reachable from inside a pod? (use `host.minikube.internal` on minikube)
- Is PAM bound to `0.0.0.0`, not only `127.0.0.1`?
- For self-signed certificates, set `kron-aapm-agent.config.singleconnect.sslIgnored: true` and `hostnameIgnored: true`

**No `aapm-client` container in the test pod** → injection did not run
- `kubectl get namespace test-app --show-labels` — is `aapm-injection=enabled` there?
- Check what label the webhook expects: `kubectl get mutatingwebhookconfiguration aapm-sidecar-injector-config -o yaml | grep -A2 namespaceSelector`
- `kubectl get mutatingwebhookconfiguration | grep aapm` — is the webhook registered?
- Injector logs: `kubectl logs -n kron-pam-aapm deploy/kron-aapm-kron-aapm-sidecar`

**`/keystore` is empty** → the sidecar could not fetch accounts from PAM
- `kubectl logs test-pod -c aapm-client -n test-app`
- Is the secret content correct? `kubectl get secret aapm-client-secret -n test-app -o jsonpath='{.data.application-aapm-client\.yml}' | base64 -d`
- Does `aapmConnection.agentService` DNS resolve from inside the pod?
