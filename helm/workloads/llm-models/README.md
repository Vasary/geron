# Local LLM models

This workload runs one CPU-only `llama.cpp` server behind an internal ClusterIP
Service:

- `jina-v5-small-retrieval` provides embeddings for the Paperless-ngx LLM
  index. It has two parallel slots.

Model files are downloaded by `llama-server` into persistent NVMe-backed
caches. No model endpoint is exposed outside the cluster. LiteLLM is the only
configured client.

## Paperless LiteLLM key

Create a LiteLLM service-account virtual key restricted to these models:

- `gpt-6-luna`
- `jina-v5-small-retrieval`

Store it as `stringData.PAPERLESS_AI_LLM_API_KEY` in
`helm/secrets/paperless.sops.yaml` using SOPS. The Paperless secret references
are optional so a missing key does not prevent Paperless itself from starting;
AI requests will remain unavailable until the key is present. The same key is
injected into Paperless AI, Paperless embeddings, and the Paperless metadata
processor.

Changing the embedding model or its output dimensions requires rebuilding the
Paperless LLM index.
