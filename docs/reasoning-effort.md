# Reasoning effort

Settings → AI Provider offers None, Low (default), Medium, and High next to
Model. The choice applies to all models and both rewrite entry points. It is
saved locally; missing or unknown saved values use Low. Lower levels favor
speed, while higher levels allow a larger reasoning budget. Providers decide
how to interpret the level, so this is not a latency or quality guarantee.

OpenAI receives `reasoning.effort`. Anthropic receives `output_config.effort`
and uses Low when you choose None. The app applies the same rules to bundled,
discovered and manually added models.

For these two providers, an HTTP 400 or 422 response that explicitly rejects
the chosen effort value triggers a retry at Low. If Low is rejected, or if
the provider rejects the field itself, the app omits the effort setting and
uses the provider's default. This preserves the structured output format
and any previous [speed fallback](request-speed.md). The saved preference
stays unchanged.

After a successful retry, the app remembers the working settings for the
same provider, base URL, model, requested speed and reasoning level until
quit. Each new combination starts with the requested settings.

Chat Completions providers (OpenRouter and custom providers) receive the
top-level `reasoning_effort` field. OpenRouter documents it in its
[parameter reference](https://openrouter.ai/docs/api_reference/parameters).
TokenGuard's top-level contract and observations about rejected `none` values
come from [MT-1087](https://www.notion.so/3dc03d59105281629ca5caf4d3b0e725).

On HTTP 400 or 422, an explicit rejection of `reasoning_effort` or its value
allows a retry with that field omitted. The saved preference stays unchanged.
This uses the provider's default for that request. None is sent as the
explicit value `none` until rejected.

The custom-provider `response_format` fallback shares the same retry budget:
each rejected parameter can be removed once, for at most three requests total.
Either rejection order works without restoring an already removed field.
Model, credentials, context, image attachment, and other options stay intact.
Every chat request carries the JSON-only output instruction, because a provider
can ignore `response_format` without an error.
Authentication, quota, server errors, unrelated validation failures, and
repeated rejection of an already removed field do not trigger another retry.

## Historical latency observations

Acceptance is based on a working, persisted reasoning-level choice with the
Low default, request serialization, bounded compatibility fallback, and
functional tests. Users decide which level suits their model and workflow.
The scope clarification on 2026-09-20 removed the Gemini p50 target and the
separate OpenRouter strict-output routing study from acceptance criteria.
Additional benchmarks are not required for this change.

The original benchmark in MT-1087 remains historical context. Strict
`response_format` stays enabled; its routing behavior is outside this task.

### TokenGuard smoke comparison — 2026-09-20

Six requests used the configured TokenGuard endpoint and the saved
`deepseek-v4.1-flash` model. They alternated omitted `reasoning_effort` and
`low` on the same short synthetic English text and short rewrite instruction.
Strict `response_format` stayed enabled. Both conditions used
`max_tokens: 1024`, a 30-second request deadline, and no retries. No private
user text was sent, and no credentials or response text were recorded.

| Pair | Parameter omitted | `low` |
| --- | ---: | ---: |
| 1 | 2.205 s | 1.674 s |
| 2 | 1.498 s | 2.184 s |
| 3 | 1.740 s | 1.595 s |

All six responses were HTTP 200, finished with `stop`, and contained the four
required nonempty string variants. The sample medians were 1.740 s and
1.674 s respectively. Three observations per condition do not establish a
stable latency improvement or an underlying reasoning budget. Response
semantics were not evaluated by a quality judge.

This historical smoke test used a different model and shorter prompt than
the original benchmark. Its timings do not establish a general latency
guarantee and are not acceptance thresholds.
