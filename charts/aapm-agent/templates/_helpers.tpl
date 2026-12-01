{{/*
Expand the name of the chart.
*/}}
{{- define "kron-aapm-agent.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "kron-aapm-agent.fullname" -}}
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
Create chart name and version as used by the chart label.
*/}}
{{- define "kron-aapm-agent.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "kron-aapm-agent.labels" -}}
helm.sh/chart: {{ include "kron-aapm-agent.chart" . }}
{{ include "kron-aapm-agent.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "kron-aapm-agent.selectorLabels" -}}
app.kubernetes.io/name: {{ include "kron-aapm-agent.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Cluster-unique deterministic hash. Seed: kube-system namespace UID + release
name + release namespace. Same across upgrades (so credential cache derived
from machineId stays decryptable), different across clusters (even when the
release/namespace names collide). Falls back to just release+namespace if
lookup returns nothing (helm template --dry-run without a cluster).
*/}}
{{- define "kron-aapm-agent.clusterHash" -}}
{{- $uid := "" -}}
{{- with (lookup "v1" "Namespace" "" "kube-system") -}}
{{- $uid = .metadata.uid -}}
{{- end -}}
{{- printf "%s-%s-%s" .Release.Name .Release.Namespace $uid | sha256sum | trunc 12 -}}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "kron-aapm-agent.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "kron-aapm-agent.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}
