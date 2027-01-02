# Changes

## 0.8.19, January 2, 2027
- Stonks never tells you to sell food or drinks: no SELL, no alert, not in the ticker as something to sell. They still count in what your stuff is worth. Potions and cooking materials you cannot eat as they are work as before.

## 0.8.18, January 2, 2027
- Dragging the ticker is smoother: its items stand still and new ones wait until you drop it.

## 0.8.17, January 2, 2027
- Move the ticker with a plain click and drag, no Shift needed. It stays where you drop it. To lock it, turn on "Lock it in place" in the settings.

## 0.8.16, January 2, 2027
- The ticker finds the nearest free spot at the top of the screen: beside, above or below what other addons show there. It also makes room for things that only appear later, like a quest arrow, and remembers its spot. Drag it yourself and it stays where you put it.

## 0.8.15, January 2, 2027
- The ticker no longer covers other addons. It now sits behind them, and as long as you have not dragged it somewhere yourself, it hangs just below anything that is already at the top of the screen.

## 0.8.14, January 1, 2027
- Every item you open in the auction house, to buy or to sell, now gets the price on screen at once: cheapest, profit, signal and how far over its usual price. Before, Stonks kept showing the price of the last hourly update. It says when it saw the price, and remembers it after a /reload until newer prices come in.
- "In 3 days" on cards now compares the price right now with three days ago. Before, it used the average of the whole day, which could say "up 50%" when the price had already dropped back.
- Fewer pointless buy tips for a character with little gold, in every tab, the ticker and the auction scan. They have to make at least 1g, or 4% of your gold if you have less than 25g. Before, that could be a few silver. Set the smallest profit to Any to see them all.

## 0.8.13, January 1, 2027
- The auction scan no longer lists deals that would make less than 1g, also for a character with little gold. Set the smallest profit to Any to see them all.
- The "scan done" alert only counts deals that reach your smallest profit (5g unless you changed it).

## 0.8.12, January 1, 2027
- Something sold while you were offline? Stonks now tells you when you log in, with the bonk. The game does not say what is in your mail before you open it, so Stonks names the item only when it was your one listing.
- Opening your mailbox no longer sets off a sale alert. What sold is still written in the list of alerts.
- The list of alerts no longer keeps old sell advice for things you have none of to sell, like a bag one of your characters is using.

## 0.8.11, January 1, 2027
- A reagent bag that one of your other characters is using no longer gives a sell or hold alert either.

## 0.8.10, January 1, 2027
- Alerts that waited in line are checked again before they show. List an item, and its sell alert is gone, also when it is on screen already.
- A sell alert is told once in six hours instead of again and again when the price hops around. It comes back sooner when the price is 20% higher.
- The reagent bag you are using no longer counts as something to sell. A spare one still does.

## 0.8.9, January 1, 2027
- Buy pop-ups only appear when the buy could make at least the smallest profit in your settings (5g unless you changed it), also on characters with little gold. Smaller buys stay in the Buy tab.
- Buy pop-ups say how many to buy, what that costs and what it could make.

## 0.8.8, January 1, 2027
- No more buy tips for Craftsman's Writs and Sealed Writs. On four weeks of past prices buying them made next to nothing or lost gold. If you own one, Stonks still tells you when to sell.

## 0.8.7, January 1, 2027
- After an update, a card tells you which version is live now and what changed. Type /stonks new to see it again.
- Alerts keep clear of the ticker and the scan bar when they move out of the way.

## 0.8.6, January 1, 2027
- Resizing is smooth. The window follows your mouse when you drag its corner, rows slide in and out, and it settles when you let go. The size buttons in the settings glide to the new size.

## 0.8.5, January 1, 2027
- When something you listed sells, you hear a bonk and see what sold. What sold while you were offline is told when you open your mailbox. You can switch it off under Alerts in the settings, and press Bonk there to hear it.
- Anything you have up on the auction house leaves the ticker, and comes back if it doesn't sell. Stonks now looks up your listings by itself when you open the auction house.
- New alerts: a floating card with the item, the gold in big numbers and a color for what it is about. They find a free spot next to the Stonks window instead of covering it.

## 0.8.4, January 1, 2027
- The auction house scan looks at 15 more items: every Warlords and Beasts card, plus Underworld Band and Myrmidon's Signet. You still only hear about them when one is at least 25% under its usual price and makes enough. The rings sell slowly, so Stonks calls them a gamble and never suggests more than one.
- Gear you are wearing that is bound to you is gone from your portfolio. You can't sell it, so it isn't worth gold.
- Move the mouse over the price chart to see the date and price of each day.

## 0.8.3, December 31, 2026
- New versions now reach you within about half an hour instead of two hours. This needs the new updater, and the updater never replaces itself: download Stonks-Setup.zip from this page, extract it and run Install Stonks once. Your settings and characters stay. The old updater keeps working, only slower.

## 0.8.2, December 31, 2026
- Fixed: the scan stayed paused on the Sell tab after you had listed something. It now waits only while an item is ready to be listed, goes on by itself after a minute at most, and Scan now starts it again unless you are confirming a purchase.
- Cards that rarely sell are no longer a buy, even when their suit is rising. In real auctions most of them came back unsold.
- Cards with a known worth: no more than one or two of the slower ones at a time, and the relist price looks at what the card has really sold for.
- Glowing Scorpid Blood now counts as a Darkmoon Faire item, so Stonks tells you to sell before the Faire closes. It lost about half its price the day after the last one.

## 0.8.1, December 31, 2026
- Cards tab: nine Darkmoon cards now have a strong buy price, the most worth paying and how sure that is, from a review of past sales. Above that price Stonks says wait, however fast the card is rising. US PvP realms only for now. Other realms and cards work as before.
- Fixed: the Cards tab gave an error before any prices had arrived.

## 0.8.0, December 31, 2026
- Live deals. Open the auction house in a big city and Stonks checks what sells well, usually 100 to 200 items, again and again while it is open. When something is listed at least 25% under its usual price, it tells you how many to buy, what to pay at most, what to relist them for and what that makes.
- It looks at the real listings: how many there are at each price, and what is left after you buy.
- Live deals have their own Auction tab, with a Scan now button and a bar that shows how far the scan is and how long it still takes. A pop-up tells you when it is done.
- A scan bar shows on screen while the auction house is open. Click it for the Auction tab, or drag it where you like.
- Alerts stay longer and wait while the mouse is on them. Each has two buttons: Open Stonks takes you to what it is about, Dismiss closes it.
- Missed one? The bell at the top keeps the last 50 alerts. Click one to go to what it is about.
- Tidier spacing on every screen.
- The character choice moved to the top of the window.
- Click a deal to find it in the auction house. Stonks never buys anything for you.
- Turn it off in Settings, Alerts.
- The top of the window now shows one number: what your stuff is worth at today's prices. What you paid and made is still shown for each item.
- Fixed: soulbound things of your other characters showed up as something to sell when you use TradeSkillMaster.
- Fixed: the bags you are using were counted as something to sell.
- Fixed: when only a few of something are listed at a silly price, your portfolio no longer counts that as its value.

## 0.7.3, December 31, 2026
- Clearer words on the Cards tab: "Behind its suit" is now "Hasn't risen yet". The other cards of its suit went up, this one didn't.

## 0.7.2, December 31, 2026
- Stonks opens on the character you log in with. Pick another one and every tab shows that one, also after a /reload, until you log in again.

## 0.7.1, December 31, 2026
- Characters with little gold get tips again. The smallest profit to show shrinks by itself when a character can't reach it: 5g needs about 100g.
- The Buy tab says so when nothing is worth buying with that character's gold.

## 0.7.0, December 31, 2026
- New Cards tab for Darkmoon cards: how each suit moved in 3 days, which cards lag behind or are running low, which just jumped, and when to sell before the Faire ends.
- Card buys now follow those patterns, tested on 52 days of prices. No new card buys from the day before the Faire until two days after it.
- Stonks is about real gold now: tips under 5g are hidden. Settings, Buying, Smallest profit to show changes that, and Any brings the small ones back.
- Tips of 15g or more on other goods are only shown when the risk is Safe. The riskier ones lost as much as they made.
- Low level monsters and beasts are left out of the Earn tab.

## 0.6.2, December 31, 2026
- Checked against almost 700 real auctions: things that rarely sell are no longer suggested, however cheap they look. The suggested relist prices matched what buyers really paid.
- The Earn tab tells leatherworkers about Refined Deeprock Salt, one every 3 days with a Salt Shaker.

## 0.6.1, December 31, 2026
- The Buy tab now also suggests weapons, armor and quivers, but only when the risk is Safe. On past prices the riskier ones lost gold.

## 0.6.0, December 31, 2026
- Learns from mistakes: every item has its own track record, worked out again with each price update. Items that kept losing money after a dip get a worse risk grade, or are no longer suggested.
- Keeps score: how often Safe, Riskier and Gamble buys really paid off on your auction house in the last weeks. A grade that keeps losing is no longer suggested.
- The ticker picks its 20 items by itself, again with every price update: what to sell, the best buys, what is almost cheap enough, and what is pricey right now. Items you added always come along.
- Prices now say "24% under usual" or "31% over usual" instead of up or down since yesterday.
- The Buy tab starts with the safest buys. On past prices, going for the biggest possible profit lost gold.
- The Watchlist is now the Market: what stands out today, the best sellers, and a search over every item.
- The track record and the score need the new updater: run Install Stonks from the new Stonks-Setup.zip once.

## 0.5.1, December 31, 2026
- "New version out!" with a Reload button, when a guildmate already has a newer Stonks.
- A checklist under the window shows what each character still has to open once: bank, mailbox and professions.
- Fixed: the dots in the walkthrough did not light up, and some text was cut off.

## 0.5.0, December 31, 2026
- A short walkthrough the first time you play with Stonks. See it again with the ? in the window or `/stonks tour`.

## 0.4.2, December 31, 2026
- Pick your realm type with a button, in the installer and in the game.
- Fixed: the Portfolio kept showing the last character you picked after you logged in on another one.

## 0.4.1, December 31, 2026
- Fixed: Stonks did not recognise the realm type and showed no prices.

## 0.4.0, December 31, 2026
First version anyone can use.
- Works for every faction, realm type and region. Reads your own characters in game.
- Installer, with automatic prices and updates.
- Says when an item is in the bank or the mail.
- No more popup when the mouse is over an item.
- Knows what you paid from your auction mail, and your recipes from your profession windows.
- "Since yesterday" now compares like with like. Before, most items looked as if they had gone up.
- Cheap flips for characters with little gold now show up in Buy.
