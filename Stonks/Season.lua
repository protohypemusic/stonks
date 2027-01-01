-- The part that goes out of date: watched items, Darkmoon cards and event dates. Change it here and every player gets it with the next update.
local _, ns = ...
local cards, faire, decks = {}, {}, {[19228]=true, [19257]=true, [19267]=true, [19277]=true}
for suit, r in pairs({Warlords={19257, 19265}, Elementals={19267, 19275}, Beasts={19227, 19236}, Portals={19276, 19284}}) do
    for id = r[1], r[2] do if id ~= 19229 then cards[id] = suit end end
end
-- The Faire opens on these days (January, February, March, April 2027) and lasts a week. Cards crashed the day after it closed, so sell on
-- the way in, start no new buys right before it, and look again two days after it.
local opens, day, now = 1799038800, 86400, (GetServerTime or time)()
for _, t in ipairs({1799038800, 1802062800, 1804482000, 1806897600}) do
    if now < opens + 9 * day then break end
    opens = t
end
for _, id in ipairs({11404, 15994, 12644, 19933}) do faire[id] = true end
-- Looked at in every live scan, however little one of them makes at 25% off: cards that came back within days 8 times in 10 (166 dips, both
-- factions), and two rings that sell about once a day ("rare": only 12 dips seen, so one at a time and always a Gamble).
local hunt = {[1980]="rare", [2246]="rare"}
for _, id in ipairs({19259, 19260, 19261, 19263, 19264, 19265, 19230, 19231, 19232, 19233, 19234, 19235, 19236}) do hunt[id] = "card" end
ns.Season = {
    cards = cards,
    hunt = hunt,
    decks = decks,
    lastBuy = opens - day,                                  -- the card rules need five days to pay off
    sellBy = opens + 4 * day,
    buyAgain = opens + 9 * day,
    -- What these cards are worth paying, from a review of their past sales on US PvP (December 31, 2026): a strong buy up to the first
    -- price, never more than the second, how sure that is (3 high, 2 medium,
    -- 1 speculative), how many to hold at most, and the lowest price it really sold for where there were three sales or more. In gold.
    -- Prices move on, so it runs out.
    prices = {till=1802649600, [19258]={35,42,3,3,57}, [19268]={17,21,2,3,30}, [19271]={25,30,2,2}, [19263]={15,18,2,1,28},
        [19275]={28,35,1,2}, [19272]={28,35,1,2}, [19270]={22,27,1,2}, [19269]={28,34,1,2}, [19274]={28,34,1,2}},
    faire = faire,
    faireOpens = opens,
    faireEnds = opens + 7 * day,
    watch = {13463, 11370, 248815, 10051, 21151, 12808, 18333, 18332, 248711, 13452, 20424, 14046, 14343, 13464, 7067, 13512, 14344, 250341, 20750, 14256}
}
