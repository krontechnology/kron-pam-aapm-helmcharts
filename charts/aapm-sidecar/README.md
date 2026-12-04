# kron-aapm-sidecar Helm Chart

Deploys the AAPM Sidecar Injector on Kubernetes. It consists of two components:

- **aapm-hook** — a Kubernetes mutating admission webhook (Go) that automatically injects the sidecar into pods
- **aapm-client** — a Spring Boot application (`aapm-client` profile) injected as a sidecar that polls the AAPM Agent and writes secrets to a shared `/keystore` volume

### How It Works

```
Pod creation request
        ↓
aapm-hook (MutatingWebhookConfiguration)
        ↓  injects into pods in labeled namespaces
Application Pod
  ├── Main container         ← reads /keystore/{label}.env
  └── aapm-client (sidecar)  ← polls AAPM Agent every 30s, writes to /keystore
        ↓
AAPM Agent
```

The sidecar runs as profile `aapm-client`. It polls the AAPM Agent on a schedule and writes fetched passwords to files in the shared `/keystore` volume so the main application can read them.

## Prerequisites

- Kubernetes 1.19+
- Helm 3.x
- `kron-aapm-agent` deployed and reachable within the cluster
- Access to the `kron-pam` Helm repository (or a local clone of this chart)

## Add the Helm Repository

```bash
helm repo add kron-pam <repo-url>
helm repo update
```

## Installation

### Step 1 — Create the target namespace

Starting with chart 1.3.0 / injector image 1.3.0 the webhook registers
cluster-wide with `failurePolicy: Ignore` by default (Vault Agent Injector
pattern). The pod annotation
`aapm-sidecar-injector.kron.com/inject=true` is the sole opt-in signal; no
namespace label is required and the app chart's `helm install
--create-namespace` is sufficient.

```bash
kubectl create namespace <target_namespace>
```

> **Strict mode (optional):** to require namespace-level opt-in in addition
> to the pod annotation, install the chart with
> `--set webhook.namespaceOptInLabel=aapm-injection=enabled` and label the
> target namespace accordingly:
> ```bash
> kubectl label namespace <target_namespace> aapm-injection=enabled
> ```
> Pre-1.3.0 deployments used this as the default; migrating consumers can
> leave the label in place — the new webhook ignores it.

### Step 2 — Create required resources in the target namespace

The injected sidecar reads its account definitions from `aapm-client-secret` in the **target namespace**. This secret must be created manually for each namespace where injection is needed.

**Create `aapm-client-secret`:**

```bash
cat <<'EOF' > /tmp/application-aapm-client.yml
aapm:
  client:
    poll-interval-ms: 30000
    secrets:
      - userLabel: "account-1"
        secret: "<account-name-1>"
        token: "<token-1>"
        accPath: "/"
      - userLabel: "account-2"
        secret: "<account-name-2>"
        token: "<token-2>"
        accPath: "/"
EOF

kubectl create secret generic aapm-client-secret \
    --namespace <target_namespace> \
    --from-file=application-aapm-client.yml=/tmp/application-aapm-client.yml
```

### Step 3 — Install the chart

Connection parameters (agent address, port, certificates) are set once at chart level and injected into all sidecars automatically.

```bash
helm install kron-aapm-sidecar kron-pam/kron-aapm-sidecar \
    --namespace <namespace_name> \
    --create-namespace \
    --set namespace.name=<namespace_name> \
    --set aapmConnection.agentService="kron-aapm-agent.<agent_namespace>.svc.cluster.local" \
    --set aapmConnection.agentPort=8080 \
    --set aapmConnection.directAccessUrl="https://<your-pam-url>" \
    --set aapmConnection.ignoreCertificate=true \
    --set aapmConnection.ignoreInterceptorCertificate=true
```

> `<namespace_name>` is where the injector runs. `<target_namespace>` is where your app pods run. These can be the same or different namespaces.

---

## Verify Injection

Deploy a test pod in the target namespace and check the written files:

```bash
kubectl run test-pod --image=nginx --namespace <target_namespace>

# List files written by the sidecar
kubectl exec test-pod -c aapm-client -n <target_namespace> -- ls -la /keystore

# Read a secret file
kubectl exec test-pod -c aapm-client -n <target_namespace> -- cat /keystore/account-1.env
```

Expected output in `/keystore`:

```
account-1.env   ← secret_name=password_value
account-2.env
config          ← export secret_name=password_value
```

---

## Opting Out of Injection

By default, all pods in labeled namespaces are injected. To exclude a specific pod, add the annotation:

```yaml
annotations:
  aapm-sidecar-injector.kron.com/inject: "false"
```

The `kron-aapm-agent` deployment already sets this annotation automatically.

---

## Secret Output Format

For each entry in `aapm-client-secret`, the sidecar writes two files inside the shared `/keystore` volume:

| File | Content |
|---|---|
| `/keystore/{userLabel}.env` | `secret_name=password_value` |
| `/keystore/config` | `export secret_name=password_value` |

The main application container can source `/keystore/config` or read individual `.env` files to consume the secrets.

---

## Configuration Reference

| Parameter | Description | Default |
|---|---|---|
| `namespace.name` | Namespace where the injector is deployed | required |
| `aapmConnection.agentService` | In-cluster DNS of the AAPM Agent service | `""` |
| `aapmConnection.agentPort` | AAPM Agent gRPC port | `443` |
| `aapmConnection.directAccessUrl` | Direct PAM URL fallback | `""` |
| `aapmConnection.ignoreCertificate` | Skip certificate verification for agent connection | `false` |
| `aapmConnection.ignoreInterceptorCertificate` | Skip certificate verification for interceptor | `false` |
| `aapmConnection.disableSecureChannel` | Disable secure gRPC channel to agent | `false` |
| `aapmConnection.disableInterceptorSecureRequest` | Disable HTTPS for interceptor requests | `false` |
| `aapmClient.pollIntervalMs` | Default poll interval (ms) — can be overridden per namespace in `aapm-client-secret` | `30000` |
| `image.repository` | Webhook injector image | `krontechnology/aapm-sidecar-injector` |
| `image.tag` | Webhook injector image tag | `"1.2.1"` |
| `sidecarImage.repository` | Sidecar (aapm-client) image | `krontechnology/aapm-client` |
| `sidecarImage.tag` | Sidecar image tag | `"1.2.1"` |
| `service.port` | Webhook service port | `443` |
| `volumeMounts.path` | Shared volume mount path for secrets | `"/keystore"` |
| `replicaCount` | Number of webhook injector replicas | `1` |

---

## Upgrade

To update connection parameters, upgrade the chart and restart the injector. Running pods must be recreated to pick up the new sidecar config:

```bash
helm upgrade kron-aapm-sidecar kron-pam/kron-aapm-sidecar \
    --namespace <namespace_name> \
    --set namespace.name=<namespace_name> \
    --set aapmConnection.agentService="kron-aapm-agent.<agent_namespace>.svc.cluster.local" \
    --set aapmConnection.agentPort=8080 \
    --set aapmConnection.directAccessUrl="https://<your-pam-url>" \
    --set aapmConnection.ignoreCertificate=true \
    --set aapmConnection.ignoreInterceptorCertificate=true

kubectl rollout restart deployment/kron-aapm-sidecar -n <namespace_name>
```

To update account definitions for a namespace, update `aapm-client-secret` in the target namespace — no chart upgrade needed.

## Uninstall

```bash
helm uninstall kron-aapm-sidecar -n <namespace_name>
```

The webhook's `preStop` hook automatically removes the `MutatingWebhookConfiguration` when the pod terminates, so no manual cleanup is needed.
