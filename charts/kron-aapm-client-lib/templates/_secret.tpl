{{- /*
kron-aapm-client.secret
-----------------------
Renders the Secret `aapm-client-secret` in the release namespace.
Name and key (`application.yml`) are the injector's hard-coded contract
from charts/aapm-sidecar/templates/configmap.yaml — do not change
without a coordinated bump of the aapm-sidecar chart.

Consumer usage (templates/aapm-wiring.yaml):

    {{- include "kron-aapm-client.secret" . }}

Required values:
- .Values.aapm.accounts   (non-empty list)
- .Values.aapm.tokens     (map keyed by userLabel; CI-injected)

Optional values (defaults applied here):
- .Values.aapm.pollIntervalMs  (30000)
- .Values.aapm.output.mode     ("single")
- .Values.aapm.output.path     ("/keystore/secrets.env")
- .Values.aapm.output.format   ("dotenv")
- .Values.aapm.output.includeMetadata  (false)
*/ -}}
{{- define "kron-aapm-client.secret" -}}
{{- $output := .Values.aapm.output | default dict -}}
{{- if not .Values.aapm.accounts -}}
{{- fail "aapm.accounts is required and must list at least one account" -}}
{{- end -}}
apiVersion: v1
kind: Secret
metadata:
  name: aapm-client-secret
  namespace: {{ .Release.Namespace }}
  labels:
    app.kubernetes.io/managed-by: {{ .Release.Service }}
    app.kubernetes.io/instance: {{ .Release.Name }}
    kron.com/component: aapm-client
type: Opaque
stringData:
  # Profile-less application.yml so Spring loads it under BOTH profiles
  # the injector may activate (aapm-client / aapm-init).
  application.yml: |
    aapm:
      client:
        poll-interval-ms: {{ .Values.aapm.pollIntervalMs | default 30000 }}
        output:
          mode: {{ $output.mode | default "single" }}
          path: {{ $output.path | default "/keystore/secrets.env" | quote }}
          format: {{ $output.format | default "dotenv" }}
          include-metadata: {{ $output.includeMetadata | default false }}
        accounts:
          {{- $tokens := .Values.aapm.tokens | default dict }}
          {{- range .Values.aapm.accounts }}
          {{- $tok := index $tokens .userLabel | default "" }}
          - userLabel: {{ .userLabel | quote }}
            secret:    {{ .secret | quote }}
            accPath:   {{ .accPath | quote }}
            token:     {{ required (printf "aapm.tokens.%s is required — inject via --set-string from CI" .userLabel) $tok | quote }}
          {{- end }}
{{- end -}}
