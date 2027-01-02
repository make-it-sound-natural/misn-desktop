# Privacy Policy

**Last updated:** January 2027

## Overview

Make It Sound Natural ("the App") is a macOS application that helps you rewrite text using AI. This privacy policy explains how the App handles your data.

## Data Collection and Processing

### MISN account

You can start as a guest, without an account. The first rewrite requests a
random guest token from the MISN service. The app stores it in macOS Keychain,
separately for each environment. For a guest the service keeps a hash of the
token, the number of rewrites used, the time the trial was opened and, once it
has ended, the time it was closed. This record contains no text, email, account
ID or IP address. The service also counts all guest rewrites of a day together,
without a link to a token. When the app requests a guest token, the service uses
your IP address to limit how often tokens are requested from it.

After you sign in, the trial on this Mac is closed. The app keeps a local marker
in Keychain that the trial has ended, also after you sign out. The service does
not link the guest record to your account.

If you choose Google sign-in, the system browser handles authentication.
The MISN service manages your account ID, email, plan, session and quota.
The app stores a separate session token for each environment in macOS
Keychain. The app displays the server's remaining operations and reset time
for the account across devices. Signing out removes the local session and
requests revocation for this Mac only. The app reports any unconfirmed
revocation or pending local deletion.

As a guest and with an account, when you choose Process or press the rewrite
shortcut, the app sends your text and the American English profile ID over
HTTPS to MISN. MISN forwards text to OpenAI to produce four rewrites. The app
omits saved context, screenshots, nearby text, custom instructions and
provider keys. These requests are excluded from local diagnostic request
records. Existing records of requests with your own key stay until you delete
them or newer ones replace them: the app keeps only the last 20.
Signing in does not send the editor draft.

See the [service privacy policy](https://misn.maximtop.dev/privacy) for
account data, guest data and deletion requests. Use the contact process
described there. Keep your email, tokens, input and model output out of public
issues.

### Text data with your own key

When you use the App to rewrite text:

1. **Selected Text**: The text you select and submit for rewriting is sent to your configured AI provider (OpenAI, OpenRouter, Anthropic, or a custom provider you add) for processing.
2. **App context**: Unless you turn it off in Settings, the App also reads text from the app where you press the shortcut and sends it with the selected text. Depending on the mode, this is the app name, window title, field label, the text around your selection, and the text shown above the field, which can include other people's messages. Each part has a length cap. New installs read only the field text; the text above the field is read after you turn it on in onboarding or Settings. If you update from a version where screenshot context was on, the text above the field is read from the first launch without asking; you can turn it off in Settings. Nothing is read from password fields or from any app while a password field is focused.
3. **Screenshot context**: Off by default for new installs; an update keeps whatever you already had, off included. Once you turn it on in onboarding or Settings, the App takes a screenshot every time you run the shortcut and sends it to your configured AI provider together with the selected text, at high detail (not a shrunk, low-resolution preview), so text in the screenshot stays readable to the provider. What the screenshot shows depends on the mode you pick: the active window cropped to the area around the field you're typing in (the whole window when that area can't be found), the whole active window, or the whole active display. The screenshot is independent of App context: it is sent whenever this setting is on, whether App context is on, off, or unable to read the field, and — unlike App context — it is not skipped while a password field is focused. Screenshot context needs macOS 14 or later and Screen Recording permission (see below); without either, no screenshot is taken and the App shows a warning instead.
4. **Processing**: The AI provider processes your text to generate rewritten variants.

### API Keys

- Your API keys (OpenAI, OpenRouter, Anthropic, and/or custom providers) are
	stored locally on your device using macOS Keychain.
- API keys are only used to authenticate requests to their respective services and are never transmitted to any other service.

### Local Storage

The App stores the following data locally on your device:

- **Settings**: Your preferences (keyboard shortcuts, default style, custom prompts)
- **API Keys**: Your OpenAI, OpenRouter, Anthropic, and/or custom provider API keys (stored in macOS Keychain)
- **Context**: Optional context text you provide for better corrections (stored in the App's local settings and kept between launches until you change or clear it)
- **Diagnostic logs**: Off by default. You can turn them on in Settings ›
  Advanced, in any build. While they are on, the App saves a record of each
  of your last 20 direct-provider rewrite requests on this Mac, under
  `~/Library/Logs/Make It Sound Natural/requests/`: the selected text, the
  instructions sent with it, the text read from the app you type in (which
  can include other people's messages), the screenshot when one was sent,
  and the model's answers and, when the request failed, the error message,
  which can be your provider's error text. API keys are never saved, and
  the records are not sent anywhere. While the setting is on, the App also keeps an app
  log, `app.log` and the previous `app.1.log`, about 1 MB each, in
  `~/Library/Logs/Make It Sound Natural/`. It lists what the App did:
  steps, timings, text lengths, HTTP statuses and error codes, provider
  and model names, and the names of the apps the shortcut ran in. It never
  holds your text, text read from other apps, the model's answers or API
  keys. Turning the setting off keeps the files; **Delete logs** in
  Settings › Advanced removes the app log together with the request
  records. A developer can also turn request recording on in debug builds
  with an environment variable.

With your own API key, requests go directly to the selected provider.

## Third-Party Services

The App supports multiple AI providers. Depending on your configuration, your text may be processed by one of the following services:

### OpenAI

When using OpenAI as your AI provider:

- Your text is sent to OpenAI's Responses API with `store: false`, which
  turns off response storage. OpenAI's abuse-monitoring retention still
  applies.
- OpenAI processes the text according to their [Privacy Policy](https://openai.com/policies/privacy-policy)
- OpenAI's [API Data Usage Policy](https://openai.com/policies/api-data-usage-policies) applies

**Data Retention by OpenAI:**

- **Training**: OpenAI does **not** use API data for training models by default
- **Storage**: OpenAI **does store** your prompts and responses for abuse monitoring purposes
- **Retention period**: Data is typically retained for 30 days. A U.S. court order required OpenAI to preserve API data indefinitely; that obligation ended on September 26, 2025, and OpenAI still keeps a limited set of API data from April–September 2025 for the case ([OpenAI's update](https://openai.com/index/response-to-nyt-data-demands/))
- **Zero Data Retention**: Available only to approved enterprise/business accounts upon application to OpenAI

### OpenRouter

When using OpenRouter as your AI provider:

- Your text is sent to OpenRouter's servers
- OpenRouter may route your request to various underlying AI models
- OpenRouter processes data according to their [Privacy Policy](https://openrouter.ai/privacy)
- OpenRouter's [Terms of Service](https://openrouter.ai/terms) applies

**Data Retention by OpenRouter:**

- **Storage**: OpenRouter does **not** store prompts or responses by default — only metadata (token counts, latency)
- **Prompt logging**: Available as an opt-in feature in your OpenRouter account settings
- **Zero Data Retention**: Available to all users. When enabled, requests only route to providers that do not retain or train on your data
- **Training**: Depends on the underlying model provider; OpenRouter allows you to configure settings to avoid providers that train on user data

### Anthropic

When using Anthropic as your AI provider:

- Your text is sent to Anthropic's servers
- Anthropic's [Privacy Policy](https://www.anthropic.com/legal/privacy)
  describes how Anthropic handles personal data

**Data Retention by Anthropic:**

Anthropic's Privacy Center lists the Anthropic API among its commercial
products and states the following for them:

- **Training**: Anthropic does **not** use inputs or outputs from its
  commercial products to train models by default, unless you report feedback
  to Anthropic or otherwise allow it
  ([source](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training))
- **Retention period**: Anthropic deletes API inputs and outputs on its backend
  within 30 days of receipt or generation. They are kept longer when you use a
  service with longer retention under your control, when you and Anthropic
  agreed otherwise, to enforce Anthropic's Usage Policy, or to comply with the
  law
  ([source](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data))
- **Usage Policy violations**: When Anthropic's automated trust and safety
  systems flag a request as violating its Usage Policy, Anthropic keeps the
  inputs and outputs for up to 2 years and trust and safety classification
  scores for up to 7 years
  ([source](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data))

**Privacy Recommendation**: If data privacy is a priority, OpenRouter with Zero Data Retention enabled offers stronger privacy guarantees out of the box compared to standard OpenAI API access.

**Important**: By using this App, you agree to the terms of service and privacy policy of your configured AI provider.

## Accessibility Permissions

The App requests accessibility permissions to:

- Read selected text from any application
- With your own API key, read App context: text around the selection and, in the mode that includes it, nearby text in the same window
- Ask Electron apps (Slack, Discord, Notion, and similar) to expose their text to Accessibility when App context finds none
- Paste corrected text back into the original application
- Register global keyboard shortcuts

These permissions are used solely for the App's core functionality. No data is collected or transmitted through these features beyond the text processing described above.

## Screen Recording Permission

Screenshot context applies only to rewrites using your own key.

The App requests Screen Recording permission the first time you turn on screenshot context in onboarding or Settings, so it can capture the screenshot described above. Screenshot context needs macOS 14 or later; on an older macOS, or if you don't grant the permission, no screenshot is captured and the App shows a warning instead.

This permission is used solely to capture the screenshot sent with your request, as described above. No data is collected or transmitted through it beyond that.

## Auto-Updates

The App uses Sparkle for automatic updates. When checking for updates:

- The App contacts GitHub to check for new versions
- No personal data is transmitted during update checks
- Only anonymous version information is used to determine if an update is available

## Data Security

- All communication with AI providers (OpenAI, OpenRouter, Anthropic, and custom providers) uses HTTPS encryption
- Your API keys are stored in macOS Keychain and never shared
- No analytics or tracking services are used

## Children's Privacy

This App is not intended for use by children under the age of 13. We do not knowingly collect personal information from children.

## Changes to This Policy

We may update this privacy policy from time to time. Changes will be posted in the App's repository and reflected in the "Last updated" date above.

## Contact

If you have questions about this privacy policy, please open an issue on the [GitHub repository](https://github.com/make-it-sound-natural/misn-desktop).

## Your Rights

Depending on your jurisdiction, you may have rights regarding your personal data including:

- The right to access your data
- The right to delete your data
- The right to data portability

For the MISN account, follow the deletion procedure above. You can clear local data by:

1. Signing out in **Settings › Account**, which removes the session from
   Keychain
2. Removing your API key from the App settings
3. Choosing **Delete logs** in **Settings › Advanced**
4. Uninstalling the App
5. Deleting any local preferences (stored in ~/Library/Preferences/)

The guest token and the marker that the trial has ended stay in macOS Keychain
after these steps.
