# Getting Jazka onto the App Store

You don't need a Mac. GitHub builds the app, and the rest happens in a web browser.

## 1. Join the Apple Developer Program

Enrol at https://developer.apple.com/programs. It is a paid yearly membership in your own name, and Apple checks your identity, so allow a couple of days.

## 2. Register the app

1. At https://developer.apple.com/account/resources/identifiers add an **App ID** with the bundle ID `com.jacjoseph.jazka`.
2. At https://appstoreconnect.apple.com choose **Apps, +, New App**. Pick iOS and that bundle ID.
3. Choose a name. Leave "Pokémon" out of the name and the icon: it is someone else's trademark, and Apple rejects apps for it. You can say in the description that the app reads Pokémon cards.

## 3. Let GitHub upload for you

1. In App Store Connect open **Users and Access, Integrations, App Store Connect API** and make a key with **Admin** access. Download the `.p8` file. Apple only lets you download it once.
2. In this repository open **Settings, Secrets and variables, Actions** and add four secrets. Type them there yourself. Never put them in a chat, a file or a commit.

| Secret | What goes in it |
|---|---|
| `APPLE_TEAM_ID` | The Team ID on your developer account's Membership page |
| `ASC_KEY_ID` | The key's Key ID |
| `ASC_ISSUER_ID` | The Issuer ID shown above the list of keys |
| `ASC_KEY` | Everything inside the `.p8` file, including the BEGIN and END lines |

## 4. Try it on your phone

In the **Actions** tab run **Send to TestFlight**. When it finishes, the build shows up in App Store Connect under TestFlight. Add yourself as a tester and install it with Apple's TestFlight app. Scan a good pile of cards before going further.

## 5. Submit it

In App Store Connect fill in the listing, then press **Add for Review**.

- **Privacy policy:** https://github.com/jacjoseph93/Card-scanner/blob/main/PRIVACY.md
- **App privacy:** Data Not Collected.
- **Category:** Utilities.
- **Description idea:** "Scan raw Pokémon cards in English, Japanese or Chinese. See what each one is worth, keep a list of what you have, and spot the plain-looking cards worth keeping. Unofficial and not affiliated with The Pokémon Company."

## Before you submit: trading

The Trade tab runs in practice mode, with pretend people. Apple turns down apps with unfinished features, so either connect it to an online service first, or hide the tab for the first release. Once real people can post and message each other, Apple also expects a way to report and block them, and the privacy answers above change because addresses and messages are collected.

## Before you charge money for it

The prices come from TCGplayer and Cardmarket through TCGdex, which is free but doesn't publish terms for commercial use. Ask them first, or switch to a paid price service that licenses commercial use.
