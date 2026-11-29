# LiteLLM proxy

## ChatGPT subscription models

The `luna` and `sol` model aliases use the ChatGPT subscription connected to
the LiteLLM proxy:

- `luna` routes to `chatgpt/gpt-6-luna`.
- `sol` routes to `chatgpt/gpt-6.2-sol`.

LiteLLM authenticates with the ChatGPT OAuth device flow. It stores the
generated `auth.json` on the `llm-proxy-chatgpt-credentials` PVC and refreshes
the credential in place. No ChatGPT password is stored in Git or Kubernetes.
A separate LiteLLM virtual key controls access to the gateway and must allow
the `luna` and `sol` aliases.

The `chatgpt-subscription` credential is declared in `config.yaml`; both model
aliases reference it through `litellm_credential_name`. It appears in the
LiteLLM Credentials page as config-owned and is intentionally read-only in the
UI. The credential contains only the path to `auth.json`, not the OAuth tokens.

On the first startup without `auth.json`, LiteLLM prints a verification URL and
device code in its pod logs. Open the URL, enter the code, and sign in to the
ChatGPT account whose subscription should back these models. The startup probe
allows up to ten minutes to complete the device flow.

To replace an expired or unwanted account, remove `auth.json` from the mounted
credential volume and restart the deployment. LiteLLM will start a fresh
device flow. Treat deletion as an explicit administrative operation; Argo CD
does not manage the generated credential file.

Clients use the regular LiteLLM Responses endpoint and do not need a ChatGPT
login of their own:

```toml
model = "luna"
model_provider = "litellm"

[model_providers.litellm]
name = "LiteLLM"
base_url = "https://llm-proxy.vasary.org/v1"
wire_api = "responses"
supports_websockets = false
env_key = "LITELLM_API_KEY"
```

Do not commit the generated ChatGPT credential or a LiteLLM virtual key.
