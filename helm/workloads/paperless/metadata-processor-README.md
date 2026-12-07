# Paperless metadata processor

The processor is configured to run every five minutes using the `gpt-6-luna`
model exposed by LiteLLM, but the CronJob remains suspended until it is
explicitly enabled. Each run uses `--apply`, so accepted metadata is written
back to Paperless.

Runtime connections use cluster-internal endpoints:

- Paperless: `http://paperless.paperless.svc.cluster.vasary.org`
- LiteLLM: `http://llm-proxy.llm-proxy.svc.cluster.vasary.org/v1`
- Event notifier: `http://telegram-event-notifier.notifications.svc.cluster.vasary.org:4195/events`

Runtime credentials are stored in
`helm/secrets/paperless-metadata-processor.sops.yaml`. The application JSON is
stored in `helm/secrets/paperless-metadata-config.sops.yaml`, and private image
pull credentials are stored in `helm/secrets/paperless-metadata-ghcr.sops.yaml`.
The LiteLLM key is shared with Paperless AI and embeddings through
`paperless-secrets/PAPERLESS_AI_LLM_API_KEY`; the CronJob exposes that value as
`LITELLM_API_KEY` to the processor.

## Event notifier contract

The application can emit Paperless events with:

```http
POST ${EVENT_NOTIFIER_URL}
Content-Type: application/json
X-Event-Token: ${EVENT_NOTIFIER_TOKEN}
```

```json
{
  "topic": "paperless",
  "event": "document_processed",
  "document_id": 123,
  "title": "Invoice"
}
```

An HTTP `202` means the event is durably queued. Notification failures must not
fail or roll back document processing. Use a short HTTP timeout and never log
`EVENT_NOTIFIER_TOKEN`.
