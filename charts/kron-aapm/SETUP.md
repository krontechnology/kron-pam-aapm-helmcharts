# Kron AAPM — Single-Step Install (Umbrella Chart)

Agent + Sidecar Injector + hedef namespace account secret'ları tek `helm install` ile kurulur.

## Ön koşullar

- Helm 3.8+
- Çalışan bir Kubernetes cluster (minikube, k3d, gerçek cluster...)
- PAM Vault'a erişim (install token + adres)

## 1) Mevcut kurulumu temizle

Umbrella release ve bıraktıkları kaynakları kaldır:

```bash
# Test pod'u (sidecar injector'ın oluşturduğu finalizer'lar/webhook sorun çıkarmasın diye önce bu)
kubectl delete pod test-pod -n test-app --ignore-not-found

# Helm release
helm uninstall kron-aapm -n kron-pam-aapm

# Release'in oluşturduğu namespace'ler (hem umbrella ns hem hedef ns'ler)
kubectl delete namespace kron-pam-aapm test-app --ignore-not-found

# Önceki iki ayrı release kaldıysa (ns-agent/ns-sidecar)
helm uninstall kron-aapm-agent -n ns-agent 2>/dev/null
helm uninstall kron-aapm-sidecar -n ns-sidecar 2>/dev/null
kubectl delete namespace ns-agent ns-sidecar --ignore-not-found

# Webhook kalıntısı varsa (helm release düzgün sildiyse gerek yok, güvence için)
kubectl delete mutatingwebhookconfiguration aapm-sidecar-injector-config --ignore-not-found

# Doğrula: hiç aapm pod'u/release'i kalmamalı
helm list -A | grep -i aapm
kubectl get pods -A | grep -i aapm
kubectl get mutatingwebhookconfiguration | grep -i aapm
```

Yukarıdaki üç `grep` komutu çıktı vermemeli.

## 2) values.yaml dosyasını hazırla

Örnek dosya: `./values.yaml` (bu dizinde).

Doldurulması gereken alanlar:

| Alan | Açıklama |
|---|---|
| `kron-aapm-agent.secrets.installToken` | PAM install token |
| `kron-aapm-agent.secrets.address` | PAM vault host (pod'dan erişilebilir) |
| `kron-aapm-agent.config.singleconnect.agentName` | Agent adı |
| `kron-aapm-sidecar.aapmConnection.agentService` | Agent Service DNS'i |
| `kron-aapm-sidecar.aapmConnection.directAccessUrl` | PAM direct access URL |
| `clientAccounts.targets[].namespace` | Sidecar inject edilecek hedef namespace |
| `clientAccounts.targets[].secrets[]` | Hesap tanımları (userLabel, secret, token, accPath) |

**Minikube'de host'a (Mac) erişim için:** `localhost` değil `host.minikube.internal` kullan.

## 3) Subchart'ları çek

```bash
helm dependency update .
```

Bu, `kron-aapm-agent` ve `kron-aapm-sidecar` subchart'larını uzak Helm repo'sundan `charts/` altına indirir.

## 4) Kurulum

```bash
helm install kron-aapm . \
  --namespace kron-pam-aapm \
  --create-namespace \
  -f ./values.yaml
```

Bu tek komut şunları yapar:
- `kron-pam-aapm` namespace'ini oluşturur
- `kron-aapm-agent`'ı kurar (Deployment, Service, Secret)
- `kron-aapm-sidecar-injector`'ı kurar (Deployment, Service, ClusterRole/Binding, MutatingWebhookConfiguration)
- `test-app` namespace'ini `aapm-injection: enabled` label'ı ile oluşturur (webhook namespaceSelector'ün aradığı label)
- `test-app` namespace'inde `aapm-client-secret`'ı oluşturur

## 5) Doğrulama

```bash
# Release ve pod'ları gör
helm list -A
kubectl get pods -A | grep -E "aapm|test-app|NAMESPACE"

# Beklenen pod'lar
# kron-pam-aapm   kron-aapm-kron-aapm-agent-*      Running
# kron-pam-aapm   kron-aapm-kron-aapm-sidecar-*    Running

# Secret ve namespace label doğrulaması
kubectl get secret aapm-client-secret -n test-app
kubectl get namespace test-app --show-labels
```

## 6) Sidecar injection testi

```bash
# Hedef namespace'e test pod'u at
kubectl run test-pod --image=nginx -n test-app

# İki container olmalı: test-pod + aapm-client
kubectl get pod test-pod -n test-app -o jsonpath='{.spec.containers[*].name}'

# aapm-client, vault'tan hesap bilgisini çekip /keystore altına yazar
kubectl exec test-pod -c aapm-client -n test-app -- ls /keystore
kubectl exec test-pod -c aapm-client -n test-app -- cat /keystore/source-test.env
```

Beklenen:
- `/keystore/source-test.env` → `source_test=<vault'tan çekilen parola>`
- `/keystore/config` → `export source_test=<parola>`

## 7) Upgrade / Uninstall

```bash
# values.yaml değiştikten sonra
helm upgrade kron-aapm . \
  -n kron-pam-aapm \
  -f ./values.yaml

# Tamamen kaldır
helm uninstall kron-aapm -n kron-pam-aapm
kubectl delete namespace kron-pam-aapm test-app
```

## Troubleshooting

**Agent pod `CrashLoopBackOff`** → PAM'a bağlanamıyor olabilir
- `kubectl logs -n kron-pam-aapm deploy/kron-aapm-kron-aapm-agent`
- PAM host'u pod'dan erişilebilir mi? (minikube'de `host.minikube.internal`)
- PAM `0.0.0.0`'a bind edilmiş mi, sadece `127.0.0.1`'e değil mi?
- Self-signed sertifika için `kron-aapm-agent.config.singleconnect.sslIgnored: true` ve `hostnameIgnored: true` olmalı

**Test pod'da `aapm-client` container yok** → Injection çalışmamış
- `kubectl get namespace test-app --show-labels` — `aapm-injection=enabled` var mı?
- Webhook'un beklediği label'ı kontrol et: `kubectl get mutatingwebhookconfiguration aapm-sidecar-injector-config -o yaml | grep -A2 namespaceSelector`
- `kubectl get mutatingwebhookconfiguration | grep aapm` — webhook kayıtlı mı?
- Sidecar injector log: `kubectl logs -n kron-pam-aapm deploy/kron-aapm-kron-aapm-sidecar`

**`/keystore` boş** → Sidecar PAM'dan hesap çekemedi
- `kubectl logs test-pod -c aapm-client -n test-app`
- `aapm-client-secret` içeriği doğru mu? `kubectl get secret aapm-client-secret -n test-app -o jsonpath='{.data.application-aapm-client\.yml}' | base64 -d`
- `aapmConnection.agentService` DNS'i pod'dan resolve oluyor mu?
