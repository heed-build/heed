---
navigation_title: What's new and nudges
description: What heed shows after an update, how it points at settings worth a look, when it may do either, and how to turn both off.
---

# What's new and nudges

heed has two nudges of its own. After an update, **New in heed X** lists what changed since the version you last
opened. Every few days, **Settings worth a look** offers a setting that is off until you set it up and adds a lot.
Neither shows while you are busy, and neither brings heed to the front.

## New in heed X

![New in heed 0.37: the features with Show me, then the new settings with their rows](../images/shots/configuration/whats-new.png)

The first time you open heed after an update, it lists:

- the **features** added since the version you last opened, each in one line. **Show me** opens the view, the
  command or the Settings page it is about.
- the **new settings** from those versions, with their real controls. Changing one here is the same as changing it
  in Settings: it is written to `config.toml` and gets the same amber mark and ↺. Advanced settings, and settings set
  per agent, org or repo, are counted rather than shown. You find them on their pages in Settings.
- **Also N settings worth a look · Configure…**, when there are settings worth a look that you have not decided on yet.

**Done** (↩) closes it, and it does not show again for that version. **Not now** (⎋) closes it for now, and it comes
back the next time you launch heed. **Don't show what's new** turns it off (`whats_new = false`).

When you update across several versions, it covers all of them. It skips your very first launch, because the welcome
screen comes first. That launch also starts the clock for the settings nudge, so the first one comes a full cadence
later. A local build that is not a release (`0.1.0-dev`) never shows it on its own.

**Help › What's New in Heed**, or `:whatsnew.show`, opens it at any time. It covers the same versions the last one did.

## Settings worth a look

![A setting worth a look: model calls, with Open in Settings and Set up & test](../images/shots/configuration/nudge-gaps.png)

Only a setting that meets all three conditions is ever nudged: it is **off by default**, turning it on is **a step of
its own** (a login, a choice), and it is **high value**. A setting that is already on (notifications) or that heed's
default already handles (persistent panes use zmx when it is installed) is left to Configure…, which lists every
setting worth deciding. Today that is model calls.

Each setting is a card that says what it gives you, with two buttons. The filled one does the change right there:
**Set up & test** writes the agent and the decider that Settings › Model calls suggests, then tests both (a switch
that is off gets **Turn on**). **Open in Settings** takes you to that setting's row in Settings, scrolled to and
flashed. When no agent is logged in yet, the card says so and only offers Open in Settings.

**Configure…**, from the title bar pill or the top of Settings, goes through every setting worth deciding, with a
profile first (see [Configure…](configure.md)). Deciding on a setting there, even with Keep default, stops heed from
asking about it again. **Not now** (⎋) closes the nudge until the next one. **Don't remind me** turns this nudge off (`gaps = "off"`).

### The title bar pill

![The title bar pill: 3 settings worth a look](../images/shots/configuration/nudge-pill.png)

Between nudges, the title bar shows **N settings worth a look** while any are left. Click it to open Configure…, or
click × to hide it until the next launch. Right-click it for **Don't remind me**, which turns the nudge and the pill
off for good. `:nudges.hide` does the same as ×, and `:nudges.hide always` the same as Don't remind me.

## When a nudge may show

heed shows a nudge only at a safe moment:

- **on launch**, when no other dialog is up (when the resume dialog or While you were away is open, it waits for the
  next safe moment), or
- **while heed is in front and idle**, with its main window focused, nothing typed, clicked or moved for 60 seconds,
  in NORMAL mode.

It never shows:

- while you are typing in a terminal (INSERT), on the `:` line (COMMAND), selecting (VISUAL) or picking a hint;
- over another dialog, overlay or form: resume, While you were away, the welcome screen, Start work, a picker, a
  reader, the help;
- in front of another app. heed never activates itself or raises its window for a nudge. One that comes up while heed
  is behind waits in the window until you look.

Only one nudge shows at a time. What's new comes first, and it also restarts the clock for the settings nudge.

## How often

```toml
[nudges]
whats_new = true                   # after an update, once
gaps = "3d"                        # 3d | weekly | off
```

- `gaps = "3d"` (the default) shows the settings nudge at most once every three days, and `"weekly"` at most once a
  week. It shows only when something is left to look at. `"off"` turns off both the nudge and the title bar pill.
- `whats_new = false` turns off New in heed X. `:whatsnew.show` still opens it.

Settings › Notifications › Nudges sets both. heed keeps the version you last opened and the time of the last nudge in
its own preferences, not in `config.toml`.
