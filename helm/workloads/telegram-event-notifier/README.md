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

The endpoint returns `202` after Redpanda Connect persists the event in its
SQLite buffer. Delivery to Telegram continues asynchronously and is retried on
failure.

## Telegram credentials

Edit `helm/secrets/telegram-event-notifier.sops.yaml` with `sops` and set:

- `TELEGRAM_BOT_TOKEN`: token returned by BotFather.
- `TELEGRAM_CHAT_ID`: numeric ID of the forum-enabled supergroup, usually a
  negative number beginning with `-100`.
- `TELEGRAM_MESSAGE_THREAD_ID`: numeric ID of the target topic.
- `EVENT_API_TOKEN`: shared token that event producers send in the
  `X-Event-Token` header. A random 256-bit value is already generated in the
  SOPS secret; decrypt the secret when configuring a producer.

Add the bot to the supergroup and grant it permission to send messages. Send a
message in the target topic and inspect `message.chat.id` and
`message.message_thread_id` from the bot's `getUpdates` response.
