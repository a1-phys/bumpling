<img src="docs/icon.png" width="110" alt="">

# Nudge

[![Tests](https://github.com/a1-phys/nudge/actions/workflows/tests.yml/badge.svg)](https://github.com/a1-phys/nudge/actions/workflows/tests.yml)

Hold a key, say what you want, and Nudge does it on your Mac.

<img src="docs/demo.gif" width="720" alt="Someone asks for a new note. Nudge's character flies to the New Note button, nudges it, then types the note.">

- "What's 15% of 240?"
- "Put Jones in the name field, no wait, Smith, and then press Greet."
- "Make a new note saying pick up the parcel at half past four."

It uses the speech recognition and AI model built into macOS, so it's free, needs no account or API key, and your voice and screen never leave your Mac. Web searches open in your browser, so those words go to the search engine you choose.

## Install

You need an Apple silicon Mac on macOS 26 or later with Apple Intelligence turned on, and the command line tools (`xcode-select --install`).

```bash
sh make-certificate.sh   # once
sh build.sh
open build/Nudge.app
```

Nudge then walks you through the two permissions it needs, Accessibility and Microphone.

`make-certificate.sh` adds a signing certificate to your keychain that exists only on your Mac. With it, macOS keeps those permissions when you rebuild Nudge. Without it, you have to remove Nudge from the lists and add it again after every build.

## Use it

| Do this | To |
|---|---|
| Hold the talk key (**right ⌥** to start with) | talk |
| Tap it | type instead |
| **Esc** | stop, or close the panel |
| **Esc Esc** | quit Nudge completely |
| **↑** in an empty box | bring back your last request |

Nudge shows what it heard and gets started. Hold the key again at any time to change your mind. Click the pin to keep its face on screen until you click its cross.

<img src="docs/listening.png" width="400" alt="Nudge listening"> <img src="docs/asking.png" width="400" alt="Nudge asking before it presses Send">

In Settings you can pick a different talk key, browser and search engine, see the plan before it starts, hear answers out loud, and move or hide things.

## Safety

- It always asks before anything that looks risky, such as Send, Delete, Buy, Submit, Quit, or pressing Return outside a search box.
- Answering those questions by voice is off until you turn it on. Even then you have to hold the talk key, anything unclear counts as no answer, and spending money or typing a card number still needs a click.
- Clicking or typing anywhere stops it straight away.
- It never controls password managers, Terminal, System Settings and similar apps, and never types in password fields.
- It can only type words you said. A test request to "open calendar" once made the AI invent a meeting with a "John Doe", so ordinary code now cuts anything made up.
- It won't open an app you didn't mention or clearly need.

It judges risk by the words on a button, so it can miss one with an unusual label. Keep an eye on it.

## How it works

1. **Listen.** `Transcriber` turns speech into text, using the names of your apps and the buttons on screen as hints.
2. **Plan.** `QuickPlanner` understands simple commands instantly with ordinary code. Anything harder goes to `Planner`, which asks the AI model for a list of steps.
3. **Check.** `InventionGuard` removes anything you didn't say, and `Safety` decides what needs your approval.
4. **Act.** `MacDriver` finds the real button through the Accessibility API and presses it directly, so your pointer doesn't move. It doesn't use screenshots. `Companion` flies the character there first, so you can see what's about to happen.

`Sources/NudgeCore` holds the logic that can be tested without a Mac app running. `Sources/Nudge` is the app.

## How good is it?

The planner gets 57 of the 60 requests in [`Tests/requests.txt`](Tests/requests.txt) exactly right. The last 20 were written to test it on things it hadn't seen, and it got 17 of those right first time.

```bash
sh test.sh                                              # unit tests
.build/debug/Nudge --score Tests/requests.txt           # planner score
.build/debug/Nudge --do "what's 12 times 7"             # run a request without the interface
```

Things that made the biggest difference:

- **Plan everything first.** Asked for one action at a time, the small model lost its place and pressed the same button until it ran out of steps.
- **Use ordinary code where it works.** More examples in the prompt made the model worse. Handling simple commands in code made it better and faster.
- **Give speech a moment of silence.** Without a quiet lead-in, "Put Jones" was heard as "Call Jones".

## Limits

- It plans once, so it can't handle tasks where later steps depend on what appears.
- It can only use controls that an app labels. Some apps and websites don't.
- It works best with short, direct requests. The model is small.

## The small print

Nudge is free to use, change and share under the [MIT licence](LICENSE). It comes as it is, without a warranty. It presses real buttons in real apps, so keep an eye on it when something matters.

It doesn't collect anything about you. [Privacy](PRIVACY.md) explains what it reads and why.

It's an independent project, inspired by OpenAI's Skydive and [Freefall](https://github.com/walidboulanouar/freefall). It uses none of their code and isn't connected to or endorsed by them, Apple, or the [Nudge](https://github.com/macadmins/nudge) that reminds people to update macOS. Product names belong to their owners.

Its AI comes from Apple, so [Apple's rules for using it](https://developer.apple.com/apple-intelligence/acceptable-use-requirements-for-the-foundation-models-framework/) apply here too.

Want to help? See [Contributing](CONTRIBUTING.md). What's new is in the [Changelog](CHANGELOG.md).
