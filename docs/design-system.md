# MISN Design System

The app is bright, round, and calm. Every rewrite style has a color and a
wave, the ring of the logo starts the work and shows that it goes on, and
everything else stays out of the way.

Read this before a visual change. A new pattern is added here first, then
built as a shared widget or token, then used on a screen.

## Principles

- **A color says something.** Blue, orange, purple, and green are the four
  styles, and each settings section borrows one of them. Pink marks what is
  missing, red what has failed or will be deleted. Everything else is ink on
  a white page.
- **Nothing jumps.** What is on screen keeps its size and place. A pointer
  that rests anywhere never moves the layout. Text is laid out at its final
  width, so no line breaks anew while something grows.
- **One thing moves at a time**, for a reason, and comes to rest. A movement
  that goes on under a pointer has `Patience` and ends after ten seconds.
- **The truth.** A message says what has really happened. Nothing is shown
  that is not wired to real state.
- **One thing, one name, one widget.** Compare a new surface with the nearest
  existing one before you add anything.
- **No boxes in boxes.** Settings are rows on a plain page with hairlines
  between them. There are no cards, no header band, and no overview.

## Colors

All colors come from `AppPalette.of(context)` (`lib/theme/app_palette.dart`).
No literal colors in widgets, except in a mask that is never seen itself.

| Token | Light | Dark | For |
| --- | --- | --- | --- |
| `page` | `#FFFFFF` | `#17181B` | the window |
| `raised` | `#FFFFFF` | `#22242A` | dialogs |
| `menu`, `menuActive` | `#FFFFFF`, `#F1F3F5` | `#2C2F37`, `#3B3F4A` | menus |
| `ink` | `#1B1D20` | `#F1F2F4` | text and icons |
| `dim` | `#5F6368` | `#A8ADB4` | explanations |
| `line` | `#E4E6E8` | `#32353C` | hairlines |
| `mute` | `#F1F3F5` | `#22242A` | editors, sidebar, key caps |
| `muteStrong` | `#E3E6EA` | `#30333B` | the same under the pointer |
| `grey` | `#A5ABB2` | `#757B84` | what is off or cancelled |
| `bad` | `#B71C1C` | `#FF9D96` | wrong input, risky buttons |
| `night` | `#2B2E34` | `#3B3F49` | messages and tips without a hue |
| `knob` | `#FFFFFF` | `#FFFFFF` | the knob of a switch |
| `shade` | black, 20 % | black, 20 % | a button on a message |

An `AppHue` is a color with everything that is drawn in it: `field` (soft
fill), `ink` (text on it), `solid` (main button, chosen option), `onSolid`
(text on that), `line` (waves), and `edge` (the side of a key).

| Hue | Style | Settings sections |
| --- | --- | --- |
| `blue` | Balanced | Account, AI Provider, Permissions |
| `orange` | Casual | Appearance, Advanced |
| `purple` | Formal | Shortcuts, About |
| `green` | Concise | Language, Updates |
| `neutral` | | Writing, because colors mean styles there |

- `AppHueScope` gives a hue to everything below it, the buttons included, and
  says with `AppGround` what lies below them: the page, a dialog, a settings
  section, a field of the hue, or a deeper one. Widgets ask `AppHueScope.of`.
- `palette.ofTone(kind)` is the hue of a style.
- `palette.onRaised(hue)` is the field color inside a dialog. In the dark a
  dialog is lighter than the page, so its fields are too.
- Text has a contrast of at least `4.5:1`; the words of a button under the
  pointer at least `4:1`. `test/theme/app_palette_test.dart` checks the text,
  `test/theme/app_theme_test.dart` the buttons and the tooltips.

## Type

The font is Rubik (`AppFonts`), bundled with the app under the OFL. Chinese,
Japanese, and the symbols of keys fall back to the fonts of macOS. Weights are
400 for text, 500 for what stands out, 600 for titles.

| Role in `AppTextStyles` | Size at menu font 14 | For |
| --- | --- | --- |
| `pageTitleOf` | 28, at most 36 | title of a settings page |
| `dialogTitleOf` | 22, at most 28 | title of a dialog |
| `groupTitleOf` | 18 | title of rows that belong together |
| `rowTitleOf` | 15 | name of one setting, app name |
| `sayOf` | 14.5 | sentences and input in a dialog |
| `bodyOf`, `strongOf`, `dimOf` | 13.5 | everything else |
| `smallOf` | 12, at least 11 | notes, key caps, details |

- Every size follows the menu font that the user has chosen (12 to 20).
  Anything measured in letters grows with `AppTextStyles.scaleOf(context)`.
- Editors and results use the editor font size (12 to 24).
- Every line of a role is a whole number of points high. The engine puts the
  letters on whole points: in a line of 19.6 they stood a point higher than in
  the line of 21 beside it.
- A `TextStyle` made from nothing loses the font. Start from a role.
- Model names, addresses, and shortcuts are set in Rubik as well.
- One word for one thing, sentences in plain language, no title case in
  running text.
- `AppParagraph` for every sentence that can need a second line: its last line
  is never one short word. `AppParagraph.led` for one that begins with a few
  words of another look. `AppBalanced` for a title that stands alone.
- Text that a user, a provider, or a model wrote runs in its own direction
  (`readingDirectionOf`), names stand in a `NameText`. Inside a sentence of the
  app such words are `isolated`.

## Shape and Space

- Buttons, chips, and messages are pills. Cards and editors have a radius of
  26 to 28, dialogs 30, fields in a dialog 20, menus 20 with rows of 14.
- There are no borders around things. A field of color, or a hairline between
  rows, is enough. Menus and dialogs have `palette.shadows`, a message has
  `palette.messageShadow`.
- The gap between neighbors is 8 px, between cards 12 px, around the page
  20 px. A settings row has 20 px above and below.
- A sign, the words beside it, and the control at the end have one middle.
  This holds for the words that are there, not for longer ones that can come.
  Judge it by the ink: an arrow is heavier at its head, so it is drawn a little
  beside the middle of its box.
- Targets are at least 36 px high. Buttons in a dialog have 42, chosen
  options 38 to 44. Only a switch is a little lower (34), and the small
  buttons inside of a field, a card, or a message (22 to 28).
- Layouts work from 980×600 (the smallest window) with a menu font of 20, in
  German and in Arabic. Use directional insets; only the space for the window
  buttons stays on the left.

## Window

- It opens at 1180×720, a saved size and place win. It comes and goes softly,
  and the red button only hides it.
- It comes up with a finished page, as the user has left it. The page holds
  back the first frame until its settings are read, but not for long.
- The page reaches the top edge. The window buttons lie on it, on a line 26 px
  below the edge, so 88 px stay free at the top left, in right-to-left
  languages too.
- `WindowDragArea` stands around the top of every screen: its empty parts move
  the window. Put no tap detector around it.
- `WindowPalette` in Swift has the colors of the page for what AppKit draws:
  the ground of the window and the permission helper. Keep it equal to
  `AppPalette`. The one exception is `edge`, the outline of the dashed place in
  the helper: in the light theme it is `#9AA0A6`, darker than `grey`.
- A missing permission, Accessibility or Screen Recording, opens its list in
  System Settings and one small helper beside it, 240 px wide and 216 px high
  at the usual text size. The app never triggers the question of macOS for
  Screen Recording.
  - It holds the icon of the running app, half pulled out of its dashed place,
    an arrow to the list, one sentence, and the link "Already turned on?". It
    has no title, no steps and no buttons. Its words are centered.
  - The icon is what is pulled into the list. The arrow is on the side where
    System Settings is, in right-to-left languages too, and the icon leans the
    same way. Without its window there is no arrow and the icon rests.
  - The icon moves toward the list three times and then rests. It holds still
    under the pointer, and does not move with Reduce Motion.
  - While the app is pulled, only the dashed place stays. After another app has
    taken it over the window of System Settings, the sentence asks to make sure
    that it is turned on. After any other drag it says what it said.
  - The link gives way to what to do about an entry of an older copy. The
    window grows downward with its words, and stays on the visible screen.
  - It comes beside the window of System Settings. Without one after three
    seconds it comes to the top right, and moves beside a window that comes
    later, unless the user has moved it.
  - Once the permission is there, a check mark and one sentence show for a
    second, and the window goes.
  - Of the window buttons only the red one shows. It closes, as Escape does
    while the window has the keyboard.
  - It stays over System Settings and takes neither the focus nor the app to
    the front. There is never more than one.
  - No click and no drag gives it the keyboard: a password typed for System
    Settings must not come to the app. The keys of macOS that move between
    windows, and VoiceOver, do, and the link has the focus then.
  - A sentence with a word that is wider than the window is set smaller, so
    that no word breaks apart.
- macOS may restart the app from System Settings. That start opens where the
  user has left, Settings → Writing for Screen Recording, Settings →
  Permissions for Accessibility or the step of the first run, and confirms what
  is given with a success message. Any other start opens the main screen.

## Motion

`AppMotion` holds the times and the curve.

| Time | For |
| --- | --- |
| `fast`, 120 ms | color under the pointer, pressed buttons |
| `fade`, 160 ms | something fades in or out where it stands |
| `fold`, 200 ms | something comes or goes, what is below makes room |
| `move`, 240 ms | something slides or changes its size |
| `open`, 280 ms | a card opens to show its corrections |
| `waitForRoom`, 160 ms | what comes into that card waits until it has room |

- A dialog comes in 180 ms and leaves in 130 ms, a settings page turns in
  180 ms, a message rises in 220 ms.
- What repeats is the sign that work goes on: the ring turns, the waves
  travel, lines are underlined one after another. It ends with the work.
- What is there from the start does not move in. `AppStill` holds a page still
  that nobody sees, such as the one behind the settings.
- With another window size everything takes its new place at once. Only the
  share of the height that the four cards need for their texts slides.
- What takes the place of something else fades over it. Give every
  `AnimatedSwitcher` the transition `AppMotion.fadeOver`.
- A part that waits before it comes is a `DelayedShare`. An implicit animation
  with a pause in its curve flashes when it is turned back during the pause.
- A new theme and a new text size are there at once in every part.
  `AppInstantLook` around the app sees to it.
- Every movement asks `AppMotion.of(context, …)`. When macOS asks for less
  motion, everything is in its final state at once.

## Shared Widgets

Buttons are the widgets of Flutter with the look of the theme:

| Widget | Look |
| --- | --- |
| `FilledButton` | the main action, at most one in a place |
| `OutlinedButton` | an ordinary action |
| `TextButton` | a quiet action |
| `IconButton` | a round quiet action, with a tooltip and a spoken name |

`AppButtonLabel` puts an icon before the words and turns it while the action
runs. `AppTap` is the base of every control with a look of its own. It draws
the focus ring with `AppFocusRing`, which reaches 5 px beyond the control, and
3 px at the small buttons of a card. Where something would cover that, the ring
is drawn above it. A control that looks like a button stands in an
`AppPressScale`, which makes it a little smaller while it is pressed, as all
buttons.

- A key that is held down presses a button once: `AppSinglePress` around the
  app sees to it.
- The second click of a double click never presses what the first one has
  brought. Dialogs tell `DoubleClickGuard` when they come and go, and every
  screen that takes the place of another one has to do it too.
- A button that goes off while it has the focus stands in a
  `KeepsFocusWhileOff`, a part of the page that can go away with the focus in
  a `PassingPart`. Otherwise the next key would press another control.
- What fades out and keeps its place is `OutOfReach` as soon as it begins to
  go: the pointer, the keyboard, and screen readers do not find it any more.

**Signs**

- `AppIcon`: the line icons of the app. No Material icons. The only thing in a
  button carries its name as `semanticLabel`.
- `ToneWave`: the wave of a style. It runs while a style works or lies under
  the pointer.
- `AppMark`: the ring of the logo as a living sign with the poses rest,
  hover, running, success, cancelled, error, and off. `AppStateSign` shows it
  in a row.
- `AppKeyCaps`, `AppKeySentence`: keys, alone or inside a sentence. Every key
  has a cap of its own. Return, delete, and the arrows show the signs that
  macOS has for them: ↵, ⌫, ←. Shortcuts run from left to right in every
  language. A sentence is made of words, keys, and names that stand out.
  Between large words the caps stand in the middle (`centersCaps`), otherwise
  on the line of the words. Beside a small button a cap has the `height` of
  that button.

**Choices**

- `AppSegmentedControl`: two to four choices side by side. Prefer it to a
  menu when the choices fit. `onChosenAgain` hears of a click on the choice
  that is chosen already.
- `AppPopupSelect`: longer lists. `AppMenuButton` and `showAppMenu` for a
  button with another look. A shortcut with ⌘ still works while a menu is
  open: the menu closes and the page gets the key.
- `AppTonePicker`, `AppToneSelect`: one of the four styles.
- `AppSwitch`: on or off. `AppWaveSlider`: a number.
- `AppSplitter`: the border between two fields. It is the last child of a
  `Stack`, so that it also reacts a little beside itself. Save its place in
  `onChangeEnd`, not with every movement.
- A tooltip stands 6 px below a button. For a target of another height give it
  `verticalOffset: height / 2 + 10`. `AppTip` is a tooltip that can have
  nothing to say without its target losing the focus.

**Settings**

- `AppSettingsPage`: title, one sentence, and a column of 720 px. Its top moves
  the window.
- `AppSettingsRows`: rows with hairlines between them. `AppSettingsRow`: name
  and note on one side, the control on the other, or below when there is no
  room. A note that can get longer names its `longestSubtitle`: the row keeps
  the room below free, and nothing moves when it comes. `AppWrappingRow` is
  that layout for any other row. `AppSettingsGroup`: title of several rows.
- `SettingsSwitchRow`: a row with a switch. The place of the switch stays empty
  until its state is known. `SettingsResetRow`: the button below some rows that
  puts all of them back to what they were at first.
- `AppNote`: something is missing (pink) or was refused (red), with the
  button that helps.
- `AppOverhang`: a row with a fill of its own reaches over both sides of the
  column, so that its words stand in line with the others.
- A choice is saved at once, without a button. What cannot be saved goes back,
  and a red message says so. `SavedChoice` does that for a row with a few values
  to choose from: it shows the old one until the new one is saved. Any other
  control has to do it by itself.

**Dialogs and messages**

- `AppDialogShell`, `showAppDialog`, `showAppConfirmDialog`, and
  `showAppConsentDialog`.
- `AppFieldBox`: a field with its name inside and one line below it that is
  always there, for a hint or for what is wrong. While a required field is
  empty, a word at the end of its name line says so. It turns pink when the
  user leaves the field empty and goes to another control of the dialog, but
  not after a click on an empty spot or a switch to another app.
  `AppFieldNote` is the line below for a select, `AppFieldFrame` the box
  around a field with another content, and `AppFieldFrameLook` the same box
  around a control that is no text field.
- `PromptField`: a box for a long text that scrolls inside of it.
  `TextFieldMargin` puts the scrollbar beside the lines. The cursor of every
  field is an `AppCursor`.
- `SavingDialog`: a form that stays open until its value is saved, so nothing
  typed is lost. A `DialogField` knows what is wrong with one of its fields.
- `ShortcutRecorderStage`: shows the keys of a new shortcut while they are
  pressed.
- `showAppToast`: a message. `AppToastTarget` says where it stands.

**Movement**

- `AppFold`: room for something that comes and goes. What the user looks at
  keeps its place when it opens or closes above it.
- `Appear`: fades something in once, when it comes.
- `AppAnimatedRows`: a list that gets longer and shorter. A large group at the
  end of a page is revealed, and the page scrolls to it.
- `SlidingValue`: a number that slides to its new value.
- `AppScrollView`: takes the place of a `SingleChildScrollView`. A plain one
  cuts a bounce short when it is laid out again, for example when the pointer
  leaves a link.
- `AppScrollEdges`: text fades at an edge that hides more of it. A text field
  cuts its text off at its padding, before it has faded: give it `Clip.none`
  and put a `ClipRect` around it. While somebody types, only this padding fades
  (`belowWhileTyping`), and the new line stays clear.
- `AppShake`: the answer to a check that has found nothing new.

**Text**

- `CorrectedText`: a rewrite with its corrections, drawn as with a pen
  (`penStroke`). Copying it gives the rewrite only.
- `ReadingUnderline`: underlines the source text line by line during a run.

## Account and quota

- `HostedAccountRows` is the page Account. It says who rewrites, what is left,
  and what the user can do: a guest reads what sign-in costs, an account shows
  its address, plan, limit, and local reset time. An error stands above the rows
  in a red `AppNote`, in every state.
- The button in the header shows the balance and leads to this page. It is the
  only place that announces a new balance, with `AppLiveRegion.status`. It is
  there only while MISN rewrites.
- Without an answer of the server the button and the page say that the balance
  is being checked. They never show a number that nobody has sent, except the
  trial of a guest who has not started it.
- `HostedAccessScreen` opens when MISN refuses a text. One page tells the
  reason and offers at most one main button. Escape and the quiet button lead
  back to the editor, where the draft waits. During a sign-in the only way is to
  cancel it. A second refusal turns the open page, it does not add another.
- `HostedNotice` has the sentence that the user accepts with Continue, and the
  links to the documents below it. It stands on the first step of the first run
  and on the access screen.
- `HostedRouteChoice` asks who rewrites. It stands above the editor and on the
  page AI Provider until the user has chosen. The route changes only by a
  button. Signing in with an own key does not change it.

## Rewrite

- Source and context stand side by side, 60 to 40 at first; the handle between
  them moves the border. The ring button lies between them and the four cards.
- Before the first run the cards are low and say what each style is for. A run
  makes them high at once, so that a result changes nothing but the text.
- The four cards have one width and scroll together. Opening the corrections
  makes one card wide and the others slim.
- The chosen card has a frame. The applied card has a deeper field and says
  «Applied». The tag marks the style that the shortcut pastes.
- A card for which the model has sent no text says so in place of what the
  style is for. Nothing on it reacts to the pointer.
- A second run leaves the old texts in place, pale, until the new ones come.
- A message stands beside the ring, where it covers nothing. One of several
  lines begins 4 px below the fields and grows down.

## Settings

- The list on the left is 248 px wide whatever the menu font is, because the
  slider for that font must not move under the pointer. A pink or red mark
  shows where something is missing.
- A section fills its page from the top edge. Its title scrolls away with it.
  In right-to-left languages the page is on the left, so it begins below the
  buttons of the window.
- A problem has a button beside it that leads to the solution.
- Settings opens on the section that was open last.

## Dialogs

- A dialog has the color of its section, and the veil behind it is a mist in
  the same color. Red is only for what deletes something.
- The focus is on the main button, or on Cancel when something is deleted. In
  a form it is in the first field, after a mistake in the wrong one.
- Escape and a click beside it close a dialog. A click beside it does not
  close one that would lose something: a form tells `AppDialogShell` with
  `hasChanges`. A dialog that needs an answer has `dismissible: false`, that is
  enough.
- Buttons stand from the least to the most important.
- Always `showAppDialog`. A dialog that opens from another one takes its place
  and grows out of it, the one below keeps its state. It opens nothing when
  something else is in front already, so a key that comes twice is no problem.

## Messages

- One message at a time. A new run removes the old one.
- A message goes as soon as it is no longer true:
  `dismissAppToast(subject: ...)` after the next try has worked. The message
  was shown with the same `subject`.
- A success stays 2 seconds, other news 4, an error 2 minutes unless it is
  closed. Only a list of models that could not be loaded anew is worth no more
  than 8 seconds, because the old list still works.
- An error is red and has a close button, a warning is pink, a message about
  a style has its color and its wave, everything else is dark.
- A message that knows the way has a button.

## Bubble

The bubble in other programs is drawn by AppKit in the same colors
(`BubblePalette`) and the same font.

- It is a round disc with the ring of the logo while the text is rewritten.
- After a paste it opens and shows the style and four keys. `⌥1` to `⌥4` or a
  click take another style. It goes after five seconds or when the user types
  on, and it stays while the pointer is on it.
- A style that has no text has no key. The other keys keep their digits.
- It never takes the focus and is left out of the screenshots that are sent
  with a rewrite.

## First Run

- One picture stands at the left in all four steps, the words and the buttons
  at the right. Every step has the color of a style.
- The ring of the logo travels from step to step: it holds the wave, lets the
  text through, surrounds the text cursor, and sends a line to each style. What
  belongs to a single step is an `OnboardingPart`.
- The buttons stay at the bottom. Words that need more room take the space
  above them first and scroll then.
- The letters are larger than in the rest of the app, because a step has few
  words: 17 px for the first paragraph and 15 px for everything else. In a low
  window the first paragraph of step 3 has 15 px, too. `OnboardingLook` sets
  these sizes for all steps at once.
- The answer of macOS stands beside the control that has asked for it. A
  missing permission never keeps the user from going on.
- In a small window the picture gives way before the words do. It is never
  mirrored, and screen readers pass over it.

## Accessibility

- Everything is reached with Tab, and with arrows inside a group. The focus
  ring is 3 px wide and shows only when the keyboard is used. There is a small
  gap between it and the control, but none at the small buttons of a card,
  because the key and the name are close. An `AppFocusGroup` keeps controls
  together for Tab, and scrolls to the one with the focus. Tab goes the way one
  reads; parts that overlap get a `FocusTraversalOrder`.
- Every control has a name, a role, and its state. Flutter does not hand
  tooltips, hints, `selected` and `liveRegion` over to macOS. Use a label,
  `checked`, and for words that come by themselves `AppLiveRegion`.
- What belongs together is read together: every card and every field is a
  container of its own.
- Color is never the only sign: styles have names and waves, problems have
  words.
- When something that has the focus disappears, the focus goes to its
  neighbor.
