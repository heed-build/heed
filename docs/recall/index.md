---
navigation_title: Recall
description: Ask your history and browse what heed remembered of it, one org at a time, with answers that cite their facts.
---

# Recall

Recall is where you ask your history. `gr` opens it, between Goals and Insights. It reads what heed remembered from your
sessions: the decisions with why they were made and what was rejected, the components they touch, and the follow-ups
nobody picked up. Heed writes to it by itself, from the session record. Nobody curates it, and agents can read it but not
write to it.

![Recall: a question answered from the facts it cites, and the Evidence behind the first one](../images/shots/recall/ask.png)

## Ask

An empty Ask is one centred prompt: the heading, a sentence about what to ask, the box and up to three example questions, in the middle of the page. The Evidence column is hidden until there is something to cite. On the first question the box moves down to the foot of the chat, the examples go and the Evidence column opens (with Reduce Motion on, nothing travels: the two layouts crossfade).

![An empty Ask: the prompt, the box and example questions, centred](../images/shots/recall/ask-empty.png)

`i` opens the ask box, `↩` asks, `⎋` leaves it. The answer is written by your agent from the facts heed found, and every
claim carries a number that points at one of them. The Evidence column on the right of the same page shows that fact as a card, with **Sources** (the other facts the answer stands on) under it and **Open session** and **Outdated or wrong?** at the foot, locked when they cannot apply. The box rings blue while you type. The card holds: the
decision, why it was made, the option that was rejected, when it held, what it touches, where it may go (private or public, with its org) and how sure heed is (settled when a
merged pull request or your own words back it, seen once otherwise).
`j` and `k` page through the facts. A number the facts do not contain is dropped from the answer, and a question that finds
nothing says so without asking a model.

The chips under an answer ask the obvious next question. **Outdated or wrong?** is the only correction: `X`, then `X`
again, removes the decision from this org's memory, and what was built from it with it.

`c` narrows questions to one component; the component shows as a token in the box, and `x` clears it.

![Ask, narrowed to a component](../images/shots/recall/ask-scoped.png)

## Orgs, and what a model sees

Recall opens on one org, and `]o` and `[o` switch. An org's memory is its own file, and every read goes through one filter
on the org and on the origin of each fact (private or public, from the repo's visibility, most restrictive wins).

**Only <org>** is on by default (`O` turns it off). While it is on, no other org's memory is opened or searched, not even
its public facts. Off, the public facts of your other orgs are added to the lists and the answers, and labelled with their
org. A private fact of another org is never read, whatever the switch says. The filter runs before a model sees any text:
the agent gets only the rows it returned, fenced as data, in an empty folder, and is refused every tool.

![With Only off, a public fact of another org is added and labelled](../images/shots/recall/ask-other-orgs.png)

## Browse knowledge

The home asks "What do you want to remember?", offers questions to start from, counts the standing decisions, what changed
this week and what is worth revisiting, shows a "Remember when" decision (`a` for another) and the components by how much
happens in them.

![Recall's home](../images/shots/recall/home.png)

**Knowledge** lists the components, the decisions that still stand and the gotchas (heed does not derive gotchas yet).
A component's page holds its decisions (replaced ones last, struck through), its open loose ends and the components it
works with. `r` renames it and `m` merges it into another; the old name stays as an alias, so history is not split.

![A component's page](../images/shots/recall/component.png)

## Lenses

- **Never tackled** lists follow-ups, open review threads and "later" notes that no session closed, oldest first, with what
  has happened in that component since. `d` says one was not needed; `s` opens its session.
- **Worth revisiting** lists decisions and loose ends older than 90 days that nothing has touched since.
- **Changed this week** lists what was decided or replaced in the last 7 days.
- **How you work** shows the habits heed noticed, read-only. `w` opens the repo's [How we work](../sessions/how-we-work.md) tab,
  where they are edited.

![Never tackled](../images/shots/recall/never-tackled.png)

## Keys

| Key | Does |
|---|---|
| `gr` | Open Recall |
| `i` | Ask |
| `]s` `[s` | Next, previous page of the sidebar |
| `]o` `[o` | Next, previous org |
| `O` | Only this org, on or off |
| `c` `x` | Narrow questions to the component, clear it |
| `↩` | Open the component or decision |
| `X` | Outdated or wrong? (twice) |
| `r` `m` | Rename, merge a component |
| `1` `2` `3` | Ask a follow-up |
