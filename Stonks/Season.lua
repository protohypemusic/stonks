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
for _, id in ipairs({11404, 15994, 12644}) do faire[id] = true end
ns.Season = {
    cards = cards,
    decks = decks,
    lastBuy = opens - day,                                  -- the card rules need five days to pay off
    sellBy = opens + 4 * day,
    buyAgain = opens + 9 * day,
    faire = faire,
    faireOpens = opens,
    faireEnds = opens + 7 * day,
    watch = {13463, 11370, 248815, 10051, 21151, 12808, 18333, 18332, 248711, 13452, 20424, 14046, 14343, 13464, 7067, 13512, 14344, 250341, 20750, 14256}
}
