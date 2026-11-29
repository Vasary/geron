# Argo CD lifecycle notifications

This component sends application lifecycle events through the durable Telegram
event notifier.

## Events

- A successful sync that reaches `Healthy` emits an update notification once
  per synced revision. The trigger only considers operations completed during
  the previous 15 minutes, which prevents an initial notification storm when
  the global subscription is first enabled.
- A failed sync emits a failure notification once per attempted revision.
- `Degraded`, `Missing`, or `Unknown` health lasting more than two minutes
  fires `ArgoApplicationUnavailable`.
- When that alert resolves, Alertmanager emits the recovery notification.

`Progressing` is intentionally excluded because it is expected during normal
rollouts.

## Authentication

Both Argo CD Notifications and Alertmanager authenticate to the internal
notifier using the event API token. Copies of the token are stored in:

- `helm/secrets/argocd-notifications.sops.yaml`
- `helm/secrets/alertmanager-telegram-event-notifier.sops.yaml`

These SOPS secrets must be applied with the repository's secret deployment
workflow after they are changed.
