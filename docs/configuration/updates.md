---
navigation_title: Updates
description: How Heed updates itself, what it checks and when, and how to turn it off.
---

# Updates

Heed updates itself. Once a day it reads the list of releases on GitHub (an appcast attached to the latest
release), and when there is a newer version it says so in the status bar, quietly: a small accent dot and the word
`update` at the right end of the bar (and at the right of Zen's status line). Nothing opens by itself and
nothing takes focus. Hover it for the version (`Heed 0.54.27 is ready to install · click to update`), and click it to see
what changed since the version you have, release by release, and to install. Installing replaces the
app and opens it again. `:update`, or **Heed › Check for Updates…**, looks right away and always opens the update
window, even when nothing is new.

![The status bar with an update waiting: a dot and the word update at the right end](../images/shots/sessions/status-update-available.png)

While it installs the dot pulses and the word is `updating` (with Reduce Motion the dot keeps still). If the download or
the install fails the word is `update failed`, in red; hover it for the reason and click to try again.

![The status bar while updating](../images/shots/sessions/status-update-installing.png)

![The status bar after a failed update](../images/shots/sessions/status-update-failed.png)

When the bar is short of room the word goes first and the dot last, after everything else in the bar, and under 720 pt
the dot stands beside the mode pill. Remind Me Later in the update window keeps the dot; Skip This Version removes it.

Panes keep running through an update only with [persistent panes](../sessions/zmx.md); without them, updating is
quitting.

![The update window: Heed 0.43.0 is available, the release notes of each release since yours, and Skip This Version, Remind Me Later and Install Update](../images/shots/configuration/updates-prompt.png)

## What is checked

An update is installed only if all of these hold:

- the appcast itself is signed with Heed's update key;
- the download is signed with the same key (an EdDSA signature in the appcast), checked before it is unpacked;
- the app inside is signed with Heed's Developer ID and notarized by Apple, as every release is.

A changed file on GitHub, or anything between you and it, fails the first two checks and nothing is installed. Heed
uses [Sparkle](https://sparkle-project.org) for all of this, the updater most Mac apps outside the App Store use.

## Settings

```toml
[updates]
check = true                       # look for a new version once a day
install = "ask"                    # ask | auto
```

- `check = false`: Heed never looks on its own. `:update` still does.
- `install = "auto"`: a new version downloads in the background and is installed when you quit Heed.

Settings › Updates sets both.

![Settings › Updates: Check for updates and how updates install](../images/shots/configuration/updates-settings.png)

After an update, the first time you open heed it shows **New in heed X**: the features and new settings since the
version you had. See [What's new and nudges](whats-new.md).

## Homebrew

The cask says Heed updates itself, so `brew upgrade` leaves it alone; `brew upgrade --greedy heed` still upgrades it
through Homebrew. Either way works.

## Builds from source

A build from source (`mise run bundle`) never checks for updates, and `:update` says so: only release builds carry
the update key.
