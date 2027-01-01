# Stonks

An auction house addon for **World of Warcraft: Forever**. It shows live prices on a stock ticker, keeps track of what you own on all your characters, and tells you when to buy, sell or hold.

![The Stonks window](docs/stonks.png)

**This is a test version.** Expect rough edges, and please [report what breaks](https://github.com/protohypemusic/stonks/issues).

## Install (Windows)

1. Download **Stonks-Setup.zip** from the [latest release](https://github.com/protohypemusic/stonks/releases/latest).
2. Right-click it and choose **Extract All**.
3. Open the folder and double-click **Install Stonks**. If Windows shows a blue "protected your PC" screen, that is because the file isn't signed: click **More info**, then **Run anyway**.
4. Click your realm type: PvP, PvE, Roleplay or Roleplay PvP.
5. Restart WoW and type `/stonks`.

The first time, a short walkthrough shows you around. New prices and new versions arrive by themselves. Type `/reload` in game to load newer prices.

To get the most out of it, do these once on each character: open your bank, your mailbox and your profession windows. Stonks then knows what you have, what you paid and what you can make. If you use TradeSkillMaster, it reads your other characters from there.

## What it does

- **Portfolio**: what you own, what it is worth and your profit. Says when something is in the bank or the mail.
- **Buy**: items selling well under their usual price, how many to buy for the gold you have, and a risk tag.
- **Market**: what is far over or under its usual price, the best sellers, items worth following, and a search over every item. Shows how often each one bounced back after getting cheap. Add your own with `/stonks add` and an item link.
- **Live deals**: while the auction house is open in a big city, Stonks looks for things listed at least 25% under their usual price and says how many to buy, what to pay, what to relist them for and what that makes. The Auction tab shows how far the scan is, and Scan now starts another. It only looks. You do the buying.
- **Cards**: every Darkmoon card, what nine of the best are worth paying (US PvP realms), how its suit moved in 3 days, which ones lag behind or just jumped, and when to sell before the Faire ends.
- **Earn**: ways to make gold with your level, skills and recipes, also with no gold to start with.
- **Alerts**: pop-ups with Open Stonks and Dismiss buttons. The bell keeps the last 50, in case you missed one.
- **Settings**: the gear button. Sizes, colors, ticker, alerts, budget and risk.

Prices are for the big city auction houses. The neutral ones, such as Booty Bay, have their own prices.

## How good are the tips?

The rules were tested on seven weeks of past prices from one auction house (US PvP, Horde). In weeks that were not used to choose the rules, buys tagged **Safe** made money 82% of the time, **Riskier** 62% and **Gamble** 51%. On US PvP Alliance, which was not used to choose them either, Safe won 81%. Other auction houses may behave differently, and nothing is certain. Don't bet gold you need.

The rules were also checked against almost 700 real auctions. The relist prices matched what buyers paid, and things with a low sale rate mostly came back unsold, so those are not suggested.

Stonks shows tips that could make 5g or more. From 15g up, tips on ordinary goods are only shown when they are Safe, because the riskier ones lost as much as they made. You can change the 5g in Settings, and characters with less than about 100g see smaller tips by themselves.

**Darkmoon cards** have rules of their own, tested on 52 days and both factions. A card that lagged behind its rising suit, or was running low before its price moved, reached 25% more within five days 8 to 9 times in 10. In the week the December Faire closed the same buys mostly lost, so Stonks stops suggesting cards the day before a Faire opens and starts again two days after it closes. Only one such crash has been seen so far, so be careful.

Stonks also keeps a record of each item: how often it bounced back after getting cheap. The updater works it out again from the last seven weeks with every price update. Items that mostly lost money get a worse grade, because in the test they kept losing. A good record does not raise the grade, because that did not help.

## What the updater does

An addon can't go online, so a small script does it: [`updater/stonks.ps1`](updater/stonks.ps1). You can read all of it.

- Windows starts it every 10 minutes. Most times it only looks at the clock. It fetches prices once an hour while you play and every three hours otherwise. It looks for a new version of the addon every 20 minutes.
- It writes to its own folder, `Stonks Updater` in your user folder, and to `Interface\AddOns\Stonks`. Nowhere else.
- It reads one of your saved files, `Stonks.lua`, to see which realm type and faction you play. **Your characters, gold and items never leave your computer.**
- It downloads prices from Umbral Market and new addon versions from this page. It never updates itself; the addon tells you if you need a newer one.

In the game, Stonks tells the Stonks of your guildmates its version number, so you hear about new versions. It shares nothing else.

To stop it, run **Uninstall Stonks updater** from the setup folder.

## Commands

| | |
|---|---|
| `/stonks` | open or close the window |
| `/stonks tour` | the walkthrough again |
| `/stonks settings` | settings |
| `/stonks add` or `remove` | an item link or ID on your watchlist |
| `/stonks ticker`, `sound`, `alerts` | turn these on or off |

## Credits

**[Data by Umbral Market](https://umbralmarket.com/forever).** All auction prices come from them.

Uses data from [ForeverDB](https://github.com/foreverfraddons/forever-db), the open World of Warcraft: Forever database. See [CREDITS.md](CREDITS.md) for everything else.

Code: GPL-3.0. Not affiliated with Blizzard Entertainment.
