{{/*
Expand the name of the chart.
*/}}
{{- define "kron-aapm-sidecar.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "kron-aapm-sidecar.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Resolve the namespace every resource in this chart lives in.

`.Values.namespace.name` overrides the release namespace when the install
wants to put the injector somewhere other than where the Helm release
tracks ownership (rare — only when the umbrella chart or an operator
hands the sidecar chart an explicit target).

Empty / unset -> falls back to the release namespace, which is what
`helm install --namespace <ns>` (or the umbrella's own `-n`) sets. This
avoids the historical trap where `namespace.name: ""` produced an empty
`subjects[0].namespace` in the ClusterRoleBinding.
*/}}
{{- define "kron-aapm-sidecar.namespace" -}}
{{- default .Release.Namespace .Values.namespace.name -}}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "kron-aapm-sidecar.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "kron-aapm-sidecar.labels" -}}
helm.sh/chart: {{ include "kron-aapm-sidecar.chart" . }}
{{ include "kron-aapm-sidecar.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "kron-aapm-sidecar.selectorLabels" -}}
app.kubernetes.io/name: {{ include "kron-aapm-sidecar.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "kron-aapm-sidecar.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "kron-aapm-sidecar.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}
