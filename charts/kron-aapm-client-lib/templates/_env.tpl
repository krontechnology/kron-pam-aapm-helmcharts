{{- /*
kron-aapm-client.appEnvVars
---------------------------
Environment variables the application container needs to locate and
parse the credentials file written by the injected init container.
Values are derived from .Values.aapm.output and .Values.aapm.accounts
so changing output mode/format in values.yaml automatically updates
the env vars the app reads.

Consumer usage (inside Deployment spec.containers[app].env):

    env:
      {{- include "kron-aapm-client.appEnvVars" . | nindent 8 }}
*/ -}}
{{- define "kron-aapm-client.appEnvVars" -}}
{{- $output := .Values.aapm.output | default dict -}}
{{- $path := $output.path | default "/keystore/secrets.env" -}}
{{- $dir  := regexReplaceAll "/[^/]+$" $path "" -}}
{{- $file := regexReplaceAll "^.*/" $path "" -}}
- name: AAPM_KEYSTORE_DIR
  value: {{ $dir | quote }}
- name: AAPM_KEYSTORE_FILE
  value: {{ $file | quote }}
- name: AAPM_KEYSTORE_MODE
  value: {{ $output.mode | default "single" | upper | replace "-" "_" | quote }}
- name: AAPM_KEYSTORE_FORMAT
  value: {{ $output.format | default "dotenv" | upper | replace "-" "_" | quote }}
- name: AAPM_LABELS
  value: "{{- range $i, $a := .Values.aapm.accounts }}{{- if $i }},{{ end }}{{ $a.userLabel }}{{- end }}"
{{- end -}}
