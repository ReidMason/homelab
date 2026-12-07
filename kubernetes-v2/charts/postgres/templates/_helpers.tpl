{{- define "postgres.databaseSecretName" -}}
postgres-db-{{ . }}
{{- end }}
