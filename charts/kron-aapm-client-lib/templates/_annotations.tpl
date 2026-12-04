{{- /*
kron-aapm-client.podAnnotations
-------------------------------
Pod template annotations the aapm-sidecar-injector watches for.
Annotation keys are the injector's hard-coded contract — do not
change without a coordinated bump of the aapm-sidecar chart.

Consumer usage (inside Deployment spec.template.metadata.annotations):

    annotations:
      {{- include "kron-aapm-client.podAnnotations" . | nindent 8 }}

Optional values (defaults applied here):
- .Values.aapm.inject      ("true")   — "false" opts this pod out
- .Values.aapm.injectMode  ("init")   — "init" or "sidecar"
*/ -}}
{{- define "kron-aapm-client.podAnnotations" -}}
aapm-sidecar-injector.kron.com/inject: {{ .Values.aapm.inject | default "true" | quote }}
aapm-sidecar-injector.kron.com/inject-mode: {{ .Values.aapm.injectMode | default "init" | quote }}
{{- end -}}
