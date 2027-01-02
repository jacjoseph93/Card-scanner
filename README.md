# Jazka Scanner

A simple iPhone app for scanning raw (ungraded) Pokémon cards. Point the camera at a card and it names it, prices it and adds it to your list. Cards worth keeping are flagged, even when they look basic.

- **English, Japanese and Chinese.** 51,000 cards are built in. Japanese and Chinese cards show the English name too.
- **Reads on the phone.** Photos are never uploaded. Only the card's ID goes out, to look up its price.
- **Trading (practice for now).** Post a card, match with someone, then organise a meet-up or swap by tracked post with a printed address label. The people in it are pretend until Jazka has an online service to join real ones up.
- **Your collection.** Flick through it like Cover Flow, browse by set or series, see what it is worth, and export a spreadsheet.

## What it can't do yet

- Many Japanese and Chinese cards have no market price to look up, including about 12,800 that TCGdex does not list yet. They are catalogued without one.
- Only about 900 Simplified Chinese cards are in the database. Others can be saved with what was read off the card.
- It can't tell a normal card from a reverse holo by looking. When the finish changes the price, it asks you to check.

## Building

On a Mac, open `Jazka.xcodeproj` in Xcode and follow [START HERE.txt](START%20HERE.txt). Every push to `main` also tests the card logic on Linux, and builds the whole app when GitHub has a Mac free (see the Actions tab).

To pick up new sets, rebuild the card list:

```
git clone --depth 1 https://github.com/tcgdex/cards-database /tmp/tcgdex
bun tools/build-cards.ts /tmp/tcgdex App/Resources
```

Getting it onto the App Store: [docs/APP-STORE.md](docs/APP-STORE.md).

## Credits

Card list and prices: [TCGdex](https://tcgdex.dev) (MIT), with market figures from TCGplayer and Cardmarket. Exchange rates: [Frankfurter](https://frankfurter.dev). Chinese character table: [OpenCC](https://github.com/BYVoid/OpenCC) (Apache 2.0).

Unofficial. Not made, endorsed or supported by Nintendo, Creatures, GAME FREAK or The Pokémon Company.
