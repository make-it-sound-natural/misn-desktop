# Request Speed

Speed is a global setting in Settings → AI Provider. It applies to rewrites
from both the main window and global shortcuts.

## Levels and prices

| Level | Price relative to Standard |
| --- | --- |
| Standard | 1× |
| Fast | 2× |
| Ultrafast | 6× |

Faster tiers answer sooner and cost more. Standard is the default, including
when a saved speed value is missing or unknown. Installs that had OpenAI
selected before this setting existed start at Fast once, because their
requests always used that tier (then called `priority`).

## Automatic fallback

The app tries your chosen speed on OpenAI. Anthropic requests start at
Fast when you select Ultrafast. OpenRouter and custom providers always
use Standard. The saved preference stays the same when you switch models.

When a provider explicitly rejects a speed value in an HTTP 400 or 422
response, the app retries one step slower. Ultrafast falls back to Fast,
then Fast falls back to Standard. If the provider rejects the speed field
itself, the app goes straight to Standard.

- OpenAI uses `service_tier` for Fast and Ultrafast.
- Anthropic Fast uses `speed` and the `anthropic-beta` fast-mode header.
- Standard omits those fields and the fast-mode header.

Each retry resends the same text, context and optional screenshot. The
app changes only the settings the provider rejects. If the provider also
rejects [reasoning effort](reasoning-effort.md), the app keeps any speed
change it already made. There are at most five attempts including the
original request. Authentication failures, rate limits, network errors,
unrelated validation errors and server errors do not trigger fallback.

After a successful rewrite, the app remembers the working settings for the
same provider, endpoint, model, speed and reasoning preference until quit.
The picker keeps showing your saved preference.

## Saved GPT model migration

Before the first successful catalog refresh, startup migrates saved built-in
OpenAI model selections to their successors.

| Previous model | Successor |
| --- | --- |
| `gpt-5.4-nano` | `gpt-6-luna` |
| `gpt-5.4-mini` | `gpt-6.1-terra` |
| `gpt-5.4` | `gpt-6.1-sol` |
| `gpt-5.5` | `gpt-6.1-sol` |

Hidden models transfer their hidden state to the successor. A shared
successor is hidden only when all eligible previous models were hidden, and
it stays visible if hiding it would leave no visible model. Custom entries
that duplicate current built-in slugs are removed while their hidden state
is preserved, and hidden previous models do not hide them. Manually added
models carrying previous GPT slugs stay as they are. Each change is logged.
Running the migration again makes no further changes.
