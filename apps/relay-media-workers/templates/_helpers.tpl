{{- define "media.image" -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" .Values.image.digest) -}}
{{- fail "image.digest must be set to a sha256 digest (relay-media-workers CI on main prints it); tags are never deployed" -}}
{{- end -}}
{{ .Values.image.repository }}@{{ .Values.image.digest }}
{{- end }}

{{/* Settings every WorkflowTemplate shares. Pods get no ServiceAccount token: only Argo's wait container
does (executor.serviceAccountName), to record the step's result. */}}
{{- define "media.workflowSpec" -}}
serviceAccountName: argo-workflow
automountServiceAccountToken: false
executor:
  serviceAccountName: argo-workflow
{{- with .Values.imagePullSecrets }}
imagePullSecrets: {{- toYaml . | nindent 2 }}
{{- end }}
onExit: report
# relay-api's reconciler reads a finished workflow whose callback was lost, so keep it for a day.
ttlStrategy: {secondsAfterCompletion: 86400}
podGC: {strategy: OnPodSuccess}
securityContext: {runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532, fsGroup: 65532, seccompProfile: {type: RuntimeDefault}}
volumes:
  - name: work
    emptyDir: {sizeLimit: {{ .Values.scratchSizeLimit }}}
{{- end }}

{{/* One relay-media-audio step: (dict "root" . "size" "encode" "args" (list ...) "s3" true). Parameters
reach the binary as separate arguments or environment values; there is no shell. */}}
{{- define "media.container" -}}
{{- $v := .root.Values -}}
container:
  image: {{ include "media.image" .root }}
  imagePullPolicy: {{ $v.image.pullPolicy }}
  command: [/usr/local/bin/relay-media-audio]
  args: {{- toYaml .args | nindent 4 }}
  env:
    - {name: TMPDIR, value: /work}
    - {name: RELAY_JOB_ID, value: "{{ "{{workflow.parameters.job_id}}" }}"}
    - {name: RELAY_JOB_ATTEMPT, value: "{{ "{{workflow.parameters.attempt}}" }}"}
    - {name: RELAY_CALLBACK_URL, value: "{{ "{{workflow.parameters.callback_url}}" }}"}
    - {name: RELAY_CALLBACK_KEY, value: "{{ "{{workflow.parameters.callback_key}}" }}"}
    - {name: RELAY_CALLBACK_EXPIRES, value: "{{ "{{workflow.parameters.callback_expires}}" }}"}
    {{- if .s3 }}
    - {name: RELAY_S3_ENDPOINT, value: {{ $v.s3.endpoint | quote }}}
    - {name: RELAY_S3_REGION, value: {{ $v.s3.region | quote }}}
    - {name: RELAY_S3_BUCKET, value: {{ $v.s3.bucket | quote }}}
    - {name: RELAY_S3_PATH_STYLE, value: {{ $v.s3.pathStyle | quote }}}
    - {name: RELAY_S3_ACCESS_KEY_ID, valueFrom: {secretKeyRef: {name: {{ $v.s3.secretName }}, key: access_key_id}}}
    - {name: RELAY_S3_SECRET_ACCESS_KEY, valueFrom: {secretKeyRef: {name: {{ $v.s3.secretName }}, key: secret_access_key}}}
    {{- end }}
  volumeMounts:
    - {name: work, mountPath: /work}
  resources: {{- toYaml (index $v.resources .size) | nindent 4 }}
  securityContext: {allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: {drop: [ALL]}}
{{- end }}

{{/* Retry everything except unusable input (exit code 3). */}}
{{- define "media.retry" -}}
retryStrategy:
  limit: "2"
  retryPolicy: Always
  expression: lastRetry.exitCode != "3"
  backoff: {duration: 5s, factor: "2"}
{{- end }}
