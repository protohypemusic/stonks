-- The part that goes out of date: watched items, Darkmoon cards and event dates. Change it here and every player gets it with the next update.
local _, ns = ...
local cards, faire = {}, {}
for first, last in pairs({[19257]=19265, [19267]=19275, [19227]=19228, [19230]=19236, [19276]=19284}) do
    for id = first, last do cards[id] = true end
end
for _, id in ipairs({11404, 15994, 12644}) do faire[id] = true end
ns.Season = {
    cards = cards,
    sellBy = 1799384400,                                    -- cards: have them sold before Jan 8, 2027
    buyAgain = 1799989200,                                  -- and buy none until Jan 15
    faire = faire,
    faireOpens = 1799038800,                                -- Jan 4, 2027
    faireEnds = 1799643600,                                 -- Jan 11
    watch = {13463, 11370, 248815, 10051, 21151, 12808, 18333, 18332, 248711, 13452, 20424, 14046, 14343, 13464, 7067, 13512, 14344, 250341, 20750, 14256}
}
