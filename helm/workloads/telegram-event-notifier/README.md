# Telegram event notifier

Redpanda Connect accepts JSON events over the cluster-internal HTTP service,
persists them in SQLite, and delivers them to a Telegram forum topic.

## Endpoint

```text
POST http://telegram-event-notifier.notifications.svc.cluster.vasary.org:4195/events
X-Event-Token: <EVENT_API_TOKEN>
Content-Type: application/json
```

Example body:

```json
{"correspondents":["Example GmbH"],"event":"correspondents_created"}
```

Paperless producers may provide a ready-to-send `text` for any Paperless event.
The notifier publishes it unchanged and forwards `parse_mode` only when it is
`HTML` or `MarkdownV2`. Events without `text` continue to use the built-in
fallback templates. Producers must escape dynamic values for their selected
Telegram parse mode.

```json
{
  "topic": "paperless",
  "event": "document_processed",
  "text": "<b>✅ Document processed</b>\n<a href=\"https://docs.example/documents/452/details\">Open document</a>",
  "parse_mode": "HTML"
}
```

The endpoint returns `202` after Redpanda Connect persists the event in its
SQLite buffer. Delivery to Telegram continues asynchronously and is retried on
failure.

Requests may authenticate with either `X-Event-Token: <EVENT_API_TOKEN>` or
`Authorization: Bearer <EVENT_API_TOKEN>`. Redpanda Connect exposes incoming
HTTP headers as case-sensitive metadata using canonical HTTP casing, so the
pipeline accepts both canonical and lowercase metadata keys. Missing or invalid
credentials return `401` and are routed only to the synchronous response, never
to the SQLite buffer or Telegram output.

Run the embedded authentication and topic-routing tests with the same Redpanda
Connect version used by the deployment:

```sh
redpanda-connect lint config.yaml
redpanda-connect test config.yaml
```

Safe endpoint checks from inside the cluster, with placeholder credentials:

```sh
curl -i \
  -H 'Content-Type: application/json' \
  -H 'X-Event-Token: invalid-placeholder' \
  -d '{"event":"processor_run_completed","topic":"paperless","processed":0,"failed":0,"skipped":1}' \
  http://telegram-event-notifier.notifications.svc.cluster.vasary.org:4195/events

curl -i \
  -H 'Content-Type: application/json' \
  -H 'X-Event-Token: <EVENT_API_TOKEN>' \
  -d '{"event":"argocd_deployed","application":"test","project":"applications","revision":"test","health":"Healthy"}' \
  http://telegram-event-notifier.notifications.svc.cluster.vasary.org:4195/events
```

The first request must return `401`. The second returns `202` and intentionally
sends a real test notification to the Argo CD topic.

## Telegram credentials

Edit `helm/secrets/telegram-event-notifier.sops.yaml` with `sops` and set:

- `TELEGRAM_BOT_TOKEN`: token returned by BotFather.
- `TELEGRAM_CHAT_ID`: numeric ID of the forum-enabled supergroup, usually a
  negative number beginning with `-100`.
- `TELEGRAM_MESSAGE_THREAD_ID_ARGOCD`: numeric ID of the Argo CD topic.
- `TELEGRAM_MESSAGE_THREAD_ID_PAPERLESS`: numeric ID of the Paperless topic.
- `TELEGRAM_MESSAGE_THREAD_ID_NOTIFICATIONS`: numeric ID of the fallback topic
  for events without a dedicated route.
- `EVENT_API_TOKEN`: shared token that event producers send in the
  `X-Event-Token` header. A random 256-bit value is already generated in the
  SOPS secret; decrypt the secret when configuring a producer.

Add the bot to the supergroup and grant it permission to send messages. Send a
message in the target topic and inspect `message.chat.id` and
`message.message_thread_id` from the bot's `getUpdates` response.

## Topic routing

- Argo CD and Alertmanager lifecycle events are sent to the Argo CD topic.
- Events with `"topic": "paperless"` and known Paperless events are sent to
  the Paperless topic.
- All other events are sent to the notifications topic.

Producers select a logical topic rather than supplying a Telegram thread ID,
so they cannot redirect messages to arbitrary topics.
