# Make It Sound Natural

[![Test](https://github.com/make-it-sound-natural/misn-desktop/actions/workflows/test.yml/badge.svg)](https://github.com/make-it-sound-natural/misn-desktop/actions/workflows/test.yml)
[![Stable Release](https://github.com/make-it-sound-natural/misn-desktop/actions/workflows/release-stable.yml/badge.svg)](https://github.com/make-it-sound-natural/misn-desktop/actions/workflows/release-stable.yml)

Make It Sound Natural is a macOS desktop app for rewriting selected text in
other applications. Select text and press a global shortcut: your default style
replaces it, and you can switch to another style right after.

The app is for users who write across many macOS apps and want quick rewrites
in several styles without copying text into a separate chat window.

<p align="center">
  <img
    src="docs/images/demo.gif"
    width="640"
    alt="In TextEdit, a message with mistakes is selected and Command-Shift-K is pressed. A corrected version replaces it, and a bubble offers four styles. Option-3 makes the message formal, and Option-2 makes it casual.">
</p>

<p align="center">
  Recorded in TextEdit at real speed. The keys above the text were added to the
  GIF.
</p>

<p align="center">
  <img
    src="docs/images/rewrite-window.png"
    alt="The app window: a draft message with mistakes and its context at the top, and below them the same message rewritten in four styles, Balanced, Casual, Formal, and Concise">
</p>

## Key concepts

- **Provider**: the AI service used for rewrites. The app supports OpenAI,
  OpenRouter, Anthropic, and custom OpenAI-compatible chat completion APIs.
- **Speed** controls response speed and price for OpenAI and Anthropic.
  See [Request Speed](docs/request-speed.md) for available levels and automatic fallback.
- **API key**: the provider credential. Keys are entered in Settings and stored
  locally in macOS Keychain.
- **Shortcut**: the global keyboard shortcut that captures selected text and
  starts a rewrite.
- **Style**: how a rewrite sounds. The built-in styles are Balanced, Casual,
  Formal, and Concise.
- **Context**: optional background text that helps the model choose tone,
  wording, and target language.
- **Target profile**: saved language or wording guidance used across styles.

## Requirements

- Mac with Apple silicon
- macOS 12 Monterey or later
- Accessibility permission only for the global shortcut, granted in macOS
  System Settings
- A provider's API key only if you do not use MISN
- macOS 14 Sonoma or later and Screen Recording permission, only if screenshot
  context is enabled

## Installation

Download the latest DMG from
[GitHub Releases](https://github.com/make-it-sound-natural/misn-desktop/releases),
open it, and drag the app to Applications.

On first launch, macOS may ask for confirmation because the app uses native
automation APIs. The global shortcut needs Accessibility permission: without it
the shortcut cannot capture and replace selected text. Click **Grant** in
onboarding, drag the app from the small window into the list of System
Settings and turn it on.

## First setup

You can skip both permissions. After onboarding, paste text in Rewrite and
choose **Process**. You need neither an account nor an API key to start.

- **Guest.** A new Mac starts with a trial, currently 10 rewrites. A rewrite
  sends your text via MISN to OpenAI with the American English profile.
  Context, screenshots, API keys and personal prompts stay on this Mac. The
  limit is 3,000 UTF-16 units. Copying another style does not use another
  rewrite.
- **MISN account.** Open **Settings → Account** and choose **Sign in with
  Google**. The system browser opens, and you return to your draft. The free
  account currently includes 10 rewrites in the seven days from the first one,
  shared by all your devices. Signing in ends the trial on this Mac: unused
  trial rewrites are lost, and signing out does not bring them back.
- **Own key.** Open **Settings → AI Provider** and choose **Use your own API
  key** to send requests directly to a provider. The language and the context
  for these rewrites are under **Settings → Language** and
  **Settings → Writing**.

The header shows how many rewrites are left. Click it to open
**Settings → Account**, which also has the reset time and the sign-out.

### Set up a direct provider

1. Open **Settings → AI Provider**.
2. For a built-in provider, add its API key. For Anthropic, use a key
   scoped to one workspace because the app sends no workspace ID.
   For a custom provider, click **Add Provider** and enter its name,
   base URL and API key.
3. For OpenRouter or a custom provider, click **Add Model**, choose the
   provider and enter the model ID.
4. Select a model from the **Model** menu to activate its provider.
5. Choose your rewrite style.
6. Set or confirm the global shortcut.
7. If Accessibility is still missing, open **Settings → Permissions**, click
   **Grant**, drag the app into the list of System Settings and turn it on.

<p align="center">
  <img
    src="docs/images/settings-ai-provider.png"
    width="760"
    alt="The AI Provider page in Settings: the model, reasoning effort, and speed for rewrites, and a list of providers with buttons to set or change their API keys">
</p>

### Automatic model updates

While you use your own key, the app checks [OpenAI's model list](https://developers.openai.com/api/reference/resources/models/methods/list)
and [Anthropic's model list](https://platform.claude.com/docs/en/api/models/list)
independently. It checks at launch and when you open **Settings → AI Provider**
if the last successful check was at least 24 hours ago. It also checks daily
while running and whenever you save a key. Click **Refresh models** beside
**Providers and models** to check now. These requests send no rewrite text.
While MISN rewrites, the app makes none of these checks.

The picker shows the two newest stable versions of each supported family
(Astra, Sol, Terra, Luna, Opus, Sonnet, Haiku and Fable). Your selected model
and manually added models stay available. Hiding one version leaves future
versions visible. Use **Add Model** for other IDs.

If a check fails, the app keeps the last successful list for that provider.
It uses bundled models until the first successful check. OpenRouter and
custom providers use only models you add. If you previously selected
`google/gemini-3-flash-preview` on OpenRouter, it stays selected as a
custom model you can edit or remove.

You can hide every model for a provider without deleting its configuration.
Hiding the active model clears the selection. Choose a model to resume
rewrites.

## Usage

### Rewrite selected text

1. Select text in any editable macOS app.
2. Press the configured rewrite shortcut. A bubble beside the pointer shows
   that the model is working.
3. Your default style replaces the selection, and the bubble opens for a few
   seconds.
4. To take another style, press `⌥1` to `⌥4` or click its number in the
   bubble. If an app does not let its text be replaced again, the text is
   copied, and you can paste it yourself.

<p align="center">
  <img
    src="docs/images/style-bubble.png"
    width="680"
    alt="A rewritten message in a text window, and beside the pointer the bubble with a check mark, the name of the Balanced style, and the keys Option 1 to Option 4 for the four styles">
</p>

The app window keeps all four styles. There you can compare them, see what
each one has changed, and rewrite text that you type or paste in.

### Use context

Add context when the selected text needs background the model cannot infer from
the selection alone. Examples:

- desired audience or formality
- target language or regional English
- product names, terminology, or constraints
- surrounding conversation or document context

### Use App context

App context gives a rewrite the surrounding conversation or document without
typing it. It reads text from the app where you press the shortcut, through the
Accessibility permission the shortcut already needs. Choose the level in
Settings:

- **Off**: nothing is read.
- **Field text**: the text around your selection in the field you edit, plus
  the app name, window title, and field label. New installs start here.
- **Field and nearby text**: also the text shown above the field, such as the
  messages in a chat thread. Installs that already used screenshot context
  start here.

App context and screenshot context are independent: when screenshot context is
on, the screenshot is sent next to App context. Rewrites with a screenshot take
a little longer. *Around Field* takes the column of the active window around
the field you type in, so the text in it stays readable; it needs App context
to know where the field is and takes the whole window otherwise. *Application*
takes the whole active window, *Full Screen* the whole display. Some apps do not expose their text through Accessibility.
There App context adds nothing and only the screenshot is sent, if it is on.

Electron apps such as Slack, Discord, and Notion expose no text until asked.
When a rewrite finds no readable text there, the app turns on that app's
accessibility tree. It stays on until the app quits and can raise that app's CPU
and memory use. That rewrite uses the screenshot, if it is on; later ones can
use App context.

### Configure styles and profiles

Use Settings to change the default style, provider, model, speed, shortcuts,
appearance, App context, screenshot context behavior, and target profiles.
Settings are stored locally on the Mac.

### Window behavior

Closing the main window with the red close button keeps the app running so
global shortcuts continue to work. Reopen the window from the Dock or menu bar
icon. Use Quit from the app menu or menu bar icon to stop the app completely.

## Privacy

API keys are stored in macOS Keychain. Provider, model, shortcut, appearance,
context, and target profile settings are stored locally with app preferences.

As a guest or with a MISN account, your text goes via MISN to OpenAI. The app
stores the guest token or the session in macOS Keychain. Sign out to remove the
session on this Mac. For deletion requests see the
[MISN privacy policy](https://misn.maximtop.dev/privacy).
Diagnostic request records exclude MISN rewrites.

With your own API key, selected text and optional context go directly to
the provider you choose.

With your own key, App context is read from the app where you use the shortcut. Depending
on the mode, it includes the app name, window title, field label, the text
around your selection and, in *Field and nearby text* mode, the text above the
field, which can be other people's messages. Each part has a length cap. It
goes only to the chosen provider, together with the selected text. The app
saves it on this Mac only while **Diagnostic logs** is on in Settings ›
Advanced. App context reads nothing from password fields, or from any app while
a password field is focused. Screenshot context does not have this check: when
it is on, the screenshot is taken in that case too.

See [Privacy Policy](PRIVACY_POLICY.md) for details.

## Documentation

- [Development](DEVELOPMENT.md)
- [Deployment and configuration](DEPLOYMENT.md)
- [LLM agent rules](AGENTS.md)
- [CI/CD setup](docs/ci-cd-setup.md)
- [Design system](docs/design-system.md)

## License

MIT. See [LICENSE](LICENSE).
