# LiteLLM proxy

## ChatGPT subscription models

The following models use the ChatGPT subscription connected to the LiteLLM
proxy:

- `gpt-6-luna` routes to `chatgpt/gpt-6-luna`.
- `gpt-6.2-sol` routes to `chatgpt/gpt-6.2-sol`.
- `gpt-5.6-sol` routes to `chatgpt/gpt-5.6-sol`.
- `gpt-6.1-sol` routes to `chatgpt/gpt-6.1-sol`.
- `gpt-6.1-terra` routes to `chatgpt/gpt-6.1-terra`.
- `gpt-6-sol` routes to `chatgpt/gpt-6-sol`.
- `gpt-6-astra` routes to `chatgpt/gpt-6-astra`.
- `gpt-5.6-terra` routes to `chatgpt/gpt-5.6-terra`.
- `gpt-5.6-luna` routes to `chatgpt/gpt-5.6-luna`.

LiteLLM authenticates with the ChatGPT OAuth device flow. It stores the
generated `auth.json` on the `llm-proxy-chatgpt-credentials` PVC and refreshes
the credential in place. No ChatGPT password is stored in Git or Kubernetes.
A separate LiteLLM virtual key controls access to the gateway and must allow
the required model aliases.

LiteLLM uses the dedicated `llm-proxy-redis` instance managed by Redis
Operator for shared router and coordination state. Response caching is not
enabled. The Redis password is stored in the encrypted `llm-proxy-secrets`
Secret.

The `chatgpt-subscription` credential is declared in `config.yaml`; all
subscription-backed models reference it through `litellm_credential_name`. It
appears in the LiteLLM Credentials page as config-owned and is intentionally
read-only in the UI. The credential contains only the path to `auth.json`, not
the OAuth tokens.

The proxy cannot run the interactive device flow from an HTTP worker. Perform
the initial login once in a separate process inside the running pod:

```sh
kubectl -n llm-proxy exec -it deploy/llm-proxy -- \
  python -c 'from litellm.llms.chatgpt.authenticator import Authenticator; Authenticator().get_access_token()'
```

The command prints `https://auth.openai.com/codex/device` and a short-lived
device code. Open the URL, enter the code, and sign in to the ChatGPT account
whose subscription should back these models. Keep the command running until it
exits successfully; it writes `auth.json` directly to the mounted PVC.

Verify that the credential was saved without displaying its contents:

```sh
kubectl -n llm-proxy exec deploy/llm-proxy -- \
  sh -c 'test -s /var/lib/litellm/chatgpt/auth.json && echo authenticated || echo login-required'
```

To connect a different account, explicitly remove the generated file, rerun
the login command above, and restart the deployment so no in-memory token from
the previous account remains:

```sh
kubectl -n llm-proxy exec deploy/llm-proxy -- \
  rm /var/lib/litellm/chatgpt/auth.json
kubectl -n llm-proxy exec -it deploy/llm-proxy -- \
  python -c 'from litellm.llms.chatgpt.authenticator import Authenticator; Authenticator().get_access_token()'
kubectl -n llm-proxy rollout restart deployment/llm-proxy
```

The removal is an explicit administrative operation. Argo CD does not manage
the generated credential file.

Clients use the regular LiteLLM Responses endpoint and do not need a ChatGPT
login of their own:

```toml
model = "gpt-6-luna"
model_provider = "litellm"

[model_providers.litellm]
name = "LiteLLM"
base_url = "https://llm-proxy.vasary.org/v1"
wire_api = "responses"
supports_websockets = false
env_key = "LITELLM_API_KEY"
```

Do not commit the generated ChatGPT credential or a LiteLLM virtual key.
