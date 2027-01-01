local _, ns = ...
local L = {}
ns.Logic = L
local floor = math.floor

function L.Money(value)
    local n = floor(math.abs(value) + 0.5)
    local sign = value < 0 and n > 0 and "-" or ""
    local g, s, c = floor(n / 10000), floor(n / 100) % 100, n % 100
    if g >= 100 then return sign .. g .. "g" end
    if g > 0 then return sign .. g .. "g " .. s .. "s" end
    if s > 0 then return sign .. s .. "s " .. c .. "c" end
    return sign .. c .. "c"
end

function L.First(name)
    return name == "warbank" and "Warband bank" or name:match("^%S+") or name
end

-- "Name", or "Name +1" when more characters have some; the biggest holder comes first.
function L.HeldBy(holders)
    local names = {}
    for name in pairs(holders) do names[#names + 1] = name end
    table.sort(names, function(a,b)
        if holders[a] ~= holders[b] then return holders[a] > holders[b] end
        return a < b
    end)
    if not names[1] then return "", names end
    return L.First(names[1]) .. (names[2] and " +" .. (#names - 1) or ""), names
end

-- The price history travels as text ("120,118,0,..."; 0 = nothing listed that day) and is only read when an item matters.
function L.List(text, last)
    local list = {}
    for n in (text or ""):gmatch("[^,]+") do list[#list + 1] = tonumber(n) or 0 end
    if last then while #list > last do table.remove(list, 1) end end
    return list
end
local function median(list)
    table.sort(list)
    local n = #list
    if n == 0 then return nil end
    return n % 2 == 1 and list[(n + 1) / 2] or (list[n / 2] + list[n / 2 + 1]) / 2
end
-- The median of the days from..to counted back from today (1 = today), when enough of them have a price.
local function usual(text, from, to, enough)
    local list, days = {}, L.List(text)
    for j = #days - to + 1, #days - from + 1 do
        if days[j] and days[j] > 0 then list[#list + 1] = days[j] end
    end
    return #list >= enough and median(list) or nil
end

local trade = {[0]=true, [1]=true, [3]=true, [5]=true, [7]=true, [9]=true, [15]=true}
local gear = {[2]=true, [4]=true, [11]=true}              -- weapons, armor and quivers: only the Safe ones made gold on past prices
-- Writs are no buys: over four weeks of past prices the Craftsman's ones made next to nothing and the Sealed ones lost gold. Selling one is fine.
function L.Writ(i) return i.n and (i.n:find("^Craftsman's Writ") or i.n:find("^Sealed .+ Writ$")) and true or false end
-- Could this be a buy at all? A quick test, so most of the price file is never looked at closely.
function L.Cheap(i, price)
    return price <= math.max(i.v, i.e or 0) * 0.98 * 0.95 / 1.1
end
-- 0 is Safe, 1 and 2 Riskier, 3 and up Gamble. A bad record moves an item one grade down, and a Gamble with one is no buy at all.
function L.Points(i)
    local points = i.zs + (i.zh or 0) + (i.p >= 4000 and 1 or 0)
    if i.bad then points = points == 0 and 1 or points < 3 and 3 or 5 end
    return points
end
local months = {"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
function L.Day(at)                                          -- half a day later, so it is the same date in every American and European time zone
    local day = (date or os.date)("*t", at + 43200)
    return months[day.month] .. " " .. day.day
end
-- Darkmoon cards move together, one suit at a time. How far each suit moved in the last three days: the middle one of its eight cards.
local function moved(i)
    local h = L.List(i.H)
    local a, b = h[#h - 3], h[#h]
    return a and a > 0 and b > 0 and b / a or nil
end
function L.Suits(items, season)
    local all, out = {}, {}
    for id, suit in pairs(season.cards) do
        local x = items[id] and not season.decks[id] and moved(items[id])
        if x then
            all[suit] = all[suit] or {}
            table.insert(all[suit], x)
        end
    end
    for suit, list in pairs(all) do if #list >= 5 then out[suit] = median(list) end end
    return out
end
-- What a card is doing, and whether that made it a buy. Tested on 52 days, both factions, at market prices: a card that lags behind its
-- rising suit, or whose listings run low before its price moves, reached 25% more within five days 8 to 9 times in 10. Right before the
-- Faire closed the same buys lost, and so did buying cards that had just jumped.
local SELLS = 40                                            -- the least sale rate, see L.Study
local function card(id, i, season, now)
    local suit, trend = season.cards[id], season.trend and season.trend[season.cards[id]]
    local mine, normal = moved(i), usual(i.Q, 2, 5, 3)
    local function done(text, why) i.doing, i.why = text, why end
    i.suit, i.mv, i.qn = suit, mine and mine - 1, normal
    -- What the player sees is the price now against three days ago. "mine" is today's average, which the rules below were tested with.
    local days = L.List(i.H)
    if mine then i.up = (i.at and i.p or i.v) / days[#days - 3] - 1 end
    if not mine then return done("Too few prices", "Not enough prices yet to say") end
    local pct = floor(math.abs(mine - 1) * 100 + 0.5)
    local many, few = normal and (i.q or 0) >= 1.3 * normal, normal and (i.q or 0) <= 0.75 * normal
    local behind = trend and trend >= 1.08 and mine <= 1.02
    local rising = trend and suit .. " up " .. floor((trend - 1) * 100 + 0.5) .. "%, this one not yet"
    if mine >= 1.4 then return done("Just jumped", "Its average jumped " .. pct .. "% in 3 days. Buying after a jump mostly lost") end
    if many then return done("More listed", "Many more listed than usual, so it may fall") end
    local why = behind and rising or few and mine <= 1.1 and (not trend or trend >= 0.92) and "Running low, price not up yet"
    if why then
        done(behind and "Hasn't risen yet" or "Running low", why)
        if now >= season.lastBuy and now < season.buyAgain then i.why = "No card buys until " .. L.Day(season.buyAgain) .. ": they crash after the Faire" return end
        if season.decks[id] or i.v < 50000 then return end  -- decks and the cheap Portals never passed the test
        -- in 61 real auctions, cards with a lower sale rate than this came back unsold 18 times in 25, the others 13 in 36
        if (i.a or 0) < SELLS then return done("Slow to sell", "Cards that sell this rarely mostly came back unsold") end
        i.b, i.r, i.ok = i.v, floor(i.v * 1.25), 1
        i.g = floor(math.max(1, math.min(3, 0.15 * (i.q or 0), 0.5 * (i.f or 0))))
        return
    end
    if mine >= 1.08 then return done("Rising", "Its average rose " .. pct .. "% in 3 days, along with its suit") end
    if mine <= 0.92 then return done("Falling", "Its average fell " .. pct .. "% in 3 days") end
    done("Steady", "About the same as 3 days ago")
end
-- Cards with a known worth: the price decides, not the trend. On the same 52 days, after the December Faire crash, paying no more than the
-- most was ahead five days later 83 to 100 times in 100. Paying over a quarter more was ahead less than half the time. The prices were
-- chosen looking back at those days, so expect less from new ones.
local trust = {"Speculative", "Medium", "High"}
local function priced(id, i, season, now)
    local worth = season.guide and season.guide[id]
    if not worth then return end
    i.strong, i.most, i.trust, i.sure = worth[1] * 10000, worth[2] * 10000, trust[worth[3]], worth[3]
    i.sold = worth[5] and worth[5] * 10000
    i.b, i.ok, i.r, i.g = i.most, nil, nil, nil
    if i.p > i.most then
        i.doing = i.p <= i.most * 1.15 and "Close" or "Too expensive"
        i.why = (i.p <= i.most * 1.15 and "Almost cheap enough" or "Too expensive now") .. ". Worth up to " .. L.Money(i.most)
        return
    end
    i.doing = i.p <= i.strong and "Strong buy" or "Fair price"
    i.why = i.p <= i.strong and "Strong buy, under " .. L.Money(i.strong) or "Fair price, worth up to " .. L.Money(i.most)
    if now >= season.lastBuy and now < season.buyAgain then i.why = "No card buys until " .. L.Day(season.buyAgain) .. ": they crash after the Faire" return end
    -- ask what it has sold for before, as long as that is not over what was usual in the last two weeks
    i.r, i.ok = floor(math.max(math.min(i.v, i.most) * 1.25, i.v * 0.98, i.sold and math.min(i.sold, i.t or 0) or 0)), 1
    i.g = floor(math.max(1, math.min(worth[4], 0.15 * (i.q or 0), 0.5 * (i.f or 0))))
end
-- How often buys of each grade made money: first what the test found, then corrected by what really happened on this auction house in the
-- last three weeks. The updater counts that again with every price update.
local grades = {{0.82, 0}, {0.62, 0}, {0.51, 0}}
local names = {"Safe", "Riskier", "Gamble"}
function L.Score(text)
    local base, n = {0.82, 0.62, 0.51}, {}
    for x in (text or ""):gmatch("%d+") do n[#n + 1] = tonumber(x) end
    for g = 1, 3 do
        local won, all = n[g * 2 - 1] or 0, (n[g * 2 - 1] or 0) + (n[g * 2] or 0)
        grades[g] = {(won + 40 * base[g]) / (all + 40), all}
    end
end
function L.Grade(i)
    if i.k == "card" then return i.ok and 2 or nil end
    if i.rare then return 3 end
    if not i.zs then return nil end
    local points = L.Points(i)
    return points == 0 and 1 or points < 3 and 2 or 3
end
local function odds(g)
    local n = floor(grades[g][1] * 10 + 0.5)
    return n == 5 and "about half the time" or "about " .. n .. " times in 10"
end
-- Which buy first: the safest grade, then the most gold. On past prices that beat going for the most gold, which lost.
function L.Better(a, b)
    local x, y = L.Grade(a.i) or 4, L.Grade(b.i) or 4
    if x ~= y then return x < y end
    x, y = a.could or L.Worth(a.i), b.could or L.Worth(b.i)
    if x ~= y then return x > y end
    return a.id < b.id
end
-- Does it really sell? In almost 700 real auctions, items with a sale rate of 25 to 40% sold only 4 times in 10, 40 to 60% 7 times, and
-- above that 9 times. A price that bounces back is worth nothing when nobody buys, so 40 is the least.
-- Works out what to pay, what to ask, how many, and the risk. Tested on past prices of one auction house (US PvP, Horde).
function L.Study(id, i, season, now)
    if season.hunt and season.hunt[id] == "rare" then i.rare = 1 end
    if season.cards[id] then
        i.k, i.t = "card", usual(i.H, 2, 15, 7)
        if now < season.faireEnds then i.d = season.sellBy end
        card(id, i, season, now)
        priced(id, i, season, now)
        return i
    end
    local faire, top = season.faire[id], i.v
    i.m = top
    local week = usual(i.H, 1, 4, 3)
    local target = week and math.min(top * 0.98, week)
    local normal = usual(i.Q, 2, 8, 5)
    if target then
        i.b, i.r = floor(target * 0.95 / 1.1), floor(target)
        if normal and (i.q or 0) >= (season.watched[id] and 2 or 1.5) * normal then i.fl = 1 end
        if (i.a or 0) >= SELLS and (i.f or 0) >= 8 and (trade[i.z] or gear[i.z]) and i.v >= 100 then i.ok = 1 end
        if i.p <= target * 0.95 / 1.1 * 1.5 then
            local lows, reached, n = L.List(i.L), false, 0
            for j = #lows - 7, #lows - 1 do
                if lows[j] and lows[j] > 0 then
                    n = n + 1
                    if lows[j] >= target then reached = true end
                end
            end
            if n < 5 or not normal or (i.q or 0) == 0 then i.zs, i.zh = 2, 1
            else
                local share = i.q / normal
                i.zs, i.zh = share < 0.9 and 0 or share < 1.15 and 1 or 2, reached and 0 or 1
            end
        end
        if i.ok and not i.fl and i.p <= i.b and i.p <= top * 0.92 then
            local n, wall = math.max(1, 0.15 * (i.q or 0)), math.min(i.e or i.v, week)
            local spread = wall > i.v and n * (wall - i.v) / (wall - i.p) or 1
            i.g = floor(math.max(1, math.min(n, spread, 0.25 * (i.f or 0))))
        end
    end
    -- Learn from mistakes: when earlier dips of this very item mostly lost money, later ones did too (tested on both factions).
    -- A good record did not make the next buy any safer, so it never raises the grade.
    local won, lost = (i.R or ""):match("^(%d+),(%d+)$")
    if won then
        i.won, i.lost = tonumber(won), tonumber(lost)
        if i.won + i.lost >= 2 and i.won < 0.4 * (i.won + i.lost) then
            i.bad = 1
            if i.zs and L.Points(i) >= 5 then i.ok = nil end
        end
    end
    if L.Writ(i) then i.ok, i.b, i.writ = nil, nil, 1 end
    local g = L.Grade(i)
    if gear[i.z] and i.ok and g ~= 1 then i.ok, i.gear = nil, 1 end
    if g and i.ok and grades[g][2] >= 60 and grades[g][1] < 0.45 then i.ok, i.off = nil, 1 end      -- this grade keeps losing here lately
    i.t = usual(i.H, 2, 15, 7)
    if faire and now < season.faireEnds then i.k, i.d = "faire", season.faireEnds end
    return i
end
-- The price that sets off a sell alert: 30% over the last two weeks and at least 20% over what was paid.
function L.Trigger(i, paid)
    if i.k == "card" and paid then return paid * 1.3 end    -- cards climb before the Faire anyway, so measure from what was paid
    local typical = i.t
    return typical and math.max(typical * 1.3, (paid or 0) * 1.2) or nil
end
-- What to count on when selling: the lowest of today, the week's usual low and the region's average sale.
function L.Sure(i)
    return math.min(i.p, i.w or i.p, usual(i.L, 1, 8, 1) or i.p)
end

function L.BreakEven(paid)
    return math.ceil(paid * 100 / 95)
end

function L.Buy(i)
    return i.ok and i.b and i.v and i.p <= i.b and (i.k == "card" or i.p <= i.v * 0.92)
end
function L.Signal(i, owned, now)
    if owned > 0 then
        if not i.c and i.p * owned < 10000 then return "HOLD", "Small stack" end
        if i.d and now >= i.d - 172800 then
            if now >= i.d then return "SELL", "Sell now. Prices fell hard after the last Faire closed" end
            return "SELL", "Sell before " .. L.Day(i.d) ..
                ", prices fell hard after the last Faire"
        end
        if i.s and i.p >= i.s and L.Odd(i) then return "SELL", "Listed far above the usual " .. L.Money(i.t) .. ", may not sell that high" end
        if i.s and i.p >= i.s then return "SELL", "Hit your sell price" end
        if i.slip and i.c and i.p > L.BreakEven(i.c) then
            return "SELL", "Falling from its high, still in profit"
        end
        return "HOLD", i.s and "Sell alert at " .. L.Money(i.s) or "No sell price yet"
    end
    if i.k == "card" then
        if L.Buy(i) then return "BUY", i.why .. ". Relist up to " .. L.Money(i.r) end
        return "WAIT", i.ok and i.why .. ". Buy under " .. L.Money(i.b) or i.why or "Not enough prices yet to say"
    end
    if i.writ then return "WAIT", "Not worth buying. Writs made next to nothing on past prices" end
    local reason = i.b and "Buy under " .. L.Money(i.b) or "No buy price"
    if i.fl and i.b and i.p <= i.b then return "WAIT", "Many more listed than usual, may fall further" end
    if i.bad and not i.ok and i.b and i.p <= i.b then return "WAIT", "Cheap, but it paid off only " .. i.won .. " of " .. i.won + i.lost .. " times before" end
    if not i.ok and (i.a or 0) < SELLS and i.b and i.p <= i.b then return "WAIT", "Cheap, but these rarely sell" end
    if i.gear and i.b and i.p <= i.b then return "WAIT", "Cheap, but gear is only worth it when the risk is Safe" end
    if i.off and i.b and i.p <= i.b then return "WAIT", "Cheap, but buys this risky keep losing lately" end
    if L.Buy(i) then
        return "BUY", reason .. (i.r and ", relist up to " .. L.Money(i.r) or "")
    end
    return "WAIT", reason
end

-- What one is worth to you. When only a few are listed the cheapest can be many times the usual price, and nobody pays that.
function L.Odd(i) return i.k ~= "card" and (i.q or 0) <= 5 and i.t and i.t > 0 and i.p > i.t * 3 end
function L.Fair(i) return L.Odd(i) and i.t or i.p end
function L.Profit(i, owned)
    if i.c and owned and owned > 0 then return floor(owned * (L.Fair(i) * 0.98 * 0.95 - i.c)) end
    return nil
end

-- Cheap or pricey: the cheapest one now against its usual price in the last two weeks.
function L.Versus(i)
    return i.t and i.t > 0 and i.p / i.t - 1 or nil
end

local rank = {SELL=1, BUY=2, HOLD=3}
function L.Alerts(current, previous)
    local ids = {}
    for id, row in pairs(current) do
        local old = previous and previous[id]
        local sell = row.sig == "SELL"
        if row.sig == "HOLD" then                             -- just bought, or a sell moment has passed
            if old and old.sig ~= "HOLD" and old.sig ~= "LISTED" and old.sig ~= "EQUIPPED" and not row.quiet then ids[#ids + 1] = id end
        elseif (sell or row.sig == "BUY") and not row.quiet and
            (not old or old.quiet or old.sig ~= row.sig or not old.p or
             (sell and row.p * 5 >= old.p * 6) or
             (not sell and row.p * 5 <= old.p * 4)) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids, function(a,b)
        local x, y = rank[current[a].sig], rank[current[b].sig]
        if x == y then return a < b end
        return x < y
    end)
    return ids
end

function L.Copy(source)
    local copy = {}
    for key, value in pairs(source) do copy[key] = value end
    return copy
end

-- The item, with the price just seen at the auction house when that is newer than the file.
function L.Quote(i, quote, ts)
    local copy = L.Copy(i)
    if quote and quote.t > ts then copy.p, copy.at = quote.p, quote.t end
    return copy
end

-- How many to buy: what is likely on offer near this price, and no more than this share (%) of the gold.
function L.Fit(i, gold, share)
    local n = i.g or 1
    if not gold then return n end
    return math.min(n, floor(gold * share / 100 / i.p))
end

function L.Risk(i)
    if i.k == "card" then
        if not i.ok then return nil end
        if i.sure == 1 then return "Gamble", "There were few sales to judge this card by, and cards crash after the Faire", 2 end
        return "Riskier", "Cards like this reached the relist price 8 to 9 times in 10, but they crash after the Faire", 1
    end
    if i.rare then return "Gamble", "Only about one a day sells, and few past dips were seen", 5 end
    if not i.zs then return nil end
    local points, g = L.Points(i), L.Grade(i)
    local tag = names[g]
    local why = {}
    why[1] = i.zs == 0 and "fewer listed than usual" or i.zs == 2 and "more listed than usual" or "about as many listed as usual"
    if i.zh == 1 then why[2] = "rarely reached the relist price this week" end
    if i.p >= 4000 then why[#why + 1] = "costs 40s or more" end
    if i.bad then why[#why + 1] = "it paid off only " .. i.won .. " of the last " .. i.won + i.lost .. " times it got this cheap" end
    if (i.a or 0) >= 60 then why[#why + 1] = "most auctions of it sell" end
    return tag, "Buys like this made money " .. odds(g) .. ": " .. table.concat(why, ", "), points
end
-- Does this fit the risk the player wants? wanted is "All", "No gambles" or "Safe only".
function L.Dares(i, wanted)
    local tag = L.Risk(i)
    return wanted == "All" or tag == "Safe" or wanted == "No gambles" and tag == "Riskier"
end

function L.Worth(i, n)
    return i.r and (i.r * 0.95 - i.p) * (n or i.g or 1) or 0
end

-- The smallest profit worth listing: what the player chose, or with "Any" a little, and less for a character with little gold.
-- What the player chose needs some gold to reach: 5g takes about 100g, 15g about 300g. Below that it shrinks fast, so a poor character still
-- gets tips: 1g 25s with 50g, 9s with 14g.
function L.Least(gold, least)
    local full = (least or 0) * 20
    if not gold or full <= 0 or gold >= full then return least or 0 end
    return math.min(least, math.max(500, floor(least * (gold / full) ^ 2)))
end
-- For buys the bar never drops under 1g: buying and relisting a pile of things for a few silver is not worth the clicks.
-- With less than 25g it is 4% of the gold, so a new character still gets tips: 60s with 15g.
function L.Bar(gold, least)
    if (least or 0) > 0 then return math.max(L.Least(gold, least), math.min(least, 10000, math.max(500, floor((gold or 250000) / 25)))) end
    return L.Floor(gold, least)
end
function L.Floor(gold, least)
    if (least or 0) > 0 then return L.Least(gold, least) end
    return math.max(500, math.min(5000, (gold or 2500000) * 0.002))
end

-- Big buys of ordinary goods won as often as small ones, but their losses were big too: only the Safe ones made gold.
local BIG = 150000
function L.TooBig(i, n)
    return i.k ~= "card" and L.Grade(i) ~= 1 and L.Worth(i, n) >= BIG
end

-- Live deals: something listed right now at least 25% under its usual price, bought out and listed again.
local function normal(i)                                    -- the usual price, from days before today, and never above today's market
    local week = usual(i.H, 1, 4, 3)
    return week and math.min(i.v, week)
end
-- How many to buy at most: a quarter of what the region sells in a day, and never more than 100.
function L.Most(i) return math.max(1, math.min(100, floor(0.25 * (i.f or 0)))) end
-- Is it worth looking at live? "Potential" is what the biggest sensible buy would make at 25% off.
function L.Hunted(i, card, always)
    if i.v < 100 or L.Writ(i) or not always and ((i.a or 0) < (card and 25 or SELLS) or (i.f or 0) < (card and 1 or 8)) then return nil end
    local usually = normal(i)
    return usually and usually * 0.18 * L.Most(i), usually
end
-- levels: {price, how many} pairs, cheapest first, without the player's own. Tries every sensible amount and keeps the one that makes most.
-- What is left after the buy sets the relist price, so nobody is cheaper than you. On past prices such buys could still be sold at a profit one or
-- two days later 94 times in 100, or 83 when far more was listed than usual, so then the player is told to be quick.
function L.Deal(i, levels, gold, share, least)
    local usually = normal(i)
    if not usually or i.bad or L.Writ(i) or not levels[1] or levels[1][1] > usually * 0.75 then return nil end
    local target, most = math.min(i.v * 0.98, usually), L.Most(i)
    local budget = gold and gold * share / 100
    local n, cost, best = 0, 0, nil
    for j, level in ipairs(levels) do
        local p, q = level[1], level[2]
        local take = math.min(q, most - n)
        if budget then take = math.min(take, floor((budget - cost) / p)) end
        if take < 1 or p > target * 0.95 / 1.1 then break end
        n, cost = n + take, cost + take * p
        local after = take < q and p or levels[j + 1] and levels[j + 1][1]
        if not after and levels.more then break end         -- the rest of the list is not here, so the next price is unknown
        local relist = floor(after and math.min(target, after - 1) or target)
        local make = floor(relist * 0.95) * n - cost
        if make > (best and best.could or 0) then best = {n=n, cost=cost, top=p, relist=relist, could=make} end
        if take < q then break end
    end
    if best and best.could >= least and best.could >= best.cost * 0.15 then return best end
end

-- The cheapest way to get a reagent: a vendor, the auction house, or making it from a recipe this character knows.
local function cost(d, quote, known, id, depth)
    local best, how = d.basic[id], "vendor"
    local i = quote(id)
    if i and (not best or i.v < best) then best, how = i.v, "auction" end
    for spell, n in pairs(depth < 3 and known[id] or {}) do
        local sum = 0
        for reagent, count in d.craft[spell]:match("[^:]*$"):gmatch("(%d+) (%d+)") do
            local each = cost(d, quote, known, tonumber(reagent), depth + 1)
            sum = each and sum and sum + each * count
        end
        if sum and (not best or sum / n < best) then best, how = sum / n, "make" end
    end
    return best, how
end

local skills = {[182]="Herbalism", [186]="Mining", [393]="Skinning"}
local GATHERED, KILLS = 40, 60
-- Ways to earn for one character, best first: gather, hunt, craft, or buy from a vendor and sell on.
-- One session is taken as 40 gathered or 60 kills, and never more than a tenth of what sells in a day.
function L.Earn(d, quote, p, share, zone, recipes, least)
    local list, away = {}, d.home[p.side == "Horde" and "Alliance" or "Horde"]
    local horde = p.side == "Horde"
    local bar, low = L.Floor(0, least), (least or 0) > 0 and math.min(50, (p.l or 60) - 10) or 0    -- no low level monsters when it is about real gold
    local function net(i) return math.min(i.p, i.v or i.p) * 0.98 * 0.95 end
    local function add(sig, id, reason, n, each, cost)
        local i = quote(id)
        n = floor(math.min(n, i.f and math.max(1, i.f * 0.1) or 1) + 0.5)
        if cost > 0 and p.g then n = math.min(n, floor(p.g * share / 100 / cost)) end
        local could = floor(n * each)
        if n >= 1 and could >= bar then
            list[#list + 1] = {id=id, i=i, sig=sig, reason=reason, n=n, cost=cost * n, could=could,
                owned=0, up=0, holders={}, listed={}, held="", earn=true}
        end
    end
    local function where(a, b)
        a, b = a and a > 0 and zone(a), b and b > 0 and zone(b)
        return a and (", most in " .. a .. (b and " and " .. b or "")) or ""
    end
    for _, g in ipairs(d.gather) do
        local rank, i = p.k and p.k[g[2]], quote(g[1])
        if i and rank and rank >= g[3] then
            local at = horde and 6 or 4
            add("GATHER", g[1], skills[g[2]] .. " " .. g[3] .. where(g[at], g[at + 1]), GATHERED, net(i), 0)
        end
    end
    local best = {}
    for _, g in ipairs(d.skin) do                            -- item, 393, skill, chance, map, level
        local rank = p.k and p.k[393]
        if rank and rank >= g[3] and (p.l or 60) + 1 >= g[6] and g[6] >= low and not away[g[5]] and (not best[g[1]] or g[4] > best[g[1]][4]) then best[g[1]] = g end
    end
    for id, g in pairs(best) do
        local i = quote(id)
        if i then add("GATHER", id, "Skin beasts around level " .. g[6] .. (zone(g[5]) and ", for example in " .. zone(g[5]) or ""), GATHERED * g[4] / 1000, net(i), 0) end
    end
    best = {}
    for _, g in ipairs(d.drops) do                           -- the best chance among monsters this character can kill
        if p.l and g[2] <= p.l + 1 and g[2] >= low and not away[g[4]] and (not best[g[1]] or g[3] > best[g[1]][3]) then best[g[1]] = g end
    end
    for id, g in pairs(best) do
        local i = quote(id)
        if i then
            add("HUNT", id, floor(g[3] / 10 + 0.5) .. "% drop: " .. (g[5] or "monsters") .. ", level " .. g[2] ..
                (zone(g[4]) and ", " .. zone(g[4]) or ""), KILLS * g[3] / 1000, net(i), 0)
        end
    end
    local known = {}
    for spell, n in pairs(recipes or {}) do
        local fact = d.craft[spell]
        local product, slow = (fact or ""):match("^%d+ (%d+) (%d)")
        if product and slow == "0" then
            product = tonumber(product)
            known[product] = known[product] or {}
            known[product][spell] = n
        end
    end
    for product, spells in pairs(known) do
        local i, top = quote(product), nil
        for spell, made in pairs(i and (i.f or 0) >= 3 and (i.a or 0) >= SELLS and spells or {}) do
            local sum, names = 0, {}
            for reagent, count in d.craft[spell]:match("[^:]*$"):gmatch("(%d+) (%d+)") do
                local each, how = cost(d, quote, known, tonumber(reagent), 0)
                sum = each and sum and sum + each * count
                local r = quote(tonumber(reagent))
                names[#names + 1] = count .. " " .. (r and r.n or C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(tonumber(reagent)) or "item " .. reagent) ..
                    (how == "make" and " (make it)" or how == "vendor" and " (vendor)" or "")
            end
            if sum then
                local each = math.min(net(i), L.Sure(i) * 0.95) * made - sum
                if each >= 30 and each >= sum * 0.1 and (not top or each > top[1]) then top = {each, floor(sum), table.concat(names, ", ")} end
            end
        end
        if top then add("CRAFT", product, "From " .. top[3], 10, top[1], top[2]) end
    end
    local salt, raw = quote(15409), quote(8150)             -- not in the profession window: a leatherworker's tool with a three day cooldown
    if salt and raw and p.k and (p.k[165] or 0) >= 250 then
        add("CRAFT", 15409, "Use a Salt Shaker on 1 Deeprock Salt, once every 3 days", 1, math.min(net(salt), L.Sure(salt) * 0.95) - raw.p, raw.p)
    end
    for _, g in ipairs(d.vend) do                            -- item, price, vendor, map, limited, level of the area, side
        local i = g[7] == (horde and "H" or "A") and quote(g[1]) or nil
        if i and (g[4] > 0 or p.faire) and (p.l or 60) >= g[6] and (i.f or 0) >= 5 and (i.a or 0) >= 40 then
            local each = math.min(net(i), L.Sure(i) * 0.95) - g[2]
            if each > g[2] * 0.1 then
                add("VENDOR", g[1], "Sold by " .. g[3] .. (g[4] == 0 and " at the Darkmoon Faire" or zone(g[4]) and ", " .. zone(g[4]) or "") .. ". " ..
                    (g[5] == 1 and "Only stocks a few at a time" or "Stock may be limited"), g[5] == 1 and 2 or 10, each, g[2])
            end
        end
    end
    table.sort(list, function(a, b)
        if a.could ~= b.could then return a.could > b.could end
        if a.id ~= b.id then return a.id < b.id end
        return a.sig < b.sig
    end)
    local count, kept = {}, {}
    for _, r in ipairs(list) do                             -- at most ten of each kind, so one does not bury the rest
        count[r.sig] = (count[r.sig] or 0) + 1
        if count[r.sig] <= 10 then kept[#kept + 1] = r end
    end
    return kept
end

function L.Age(ts, now)
    local seconds = math.max(0, now - ts)
    if seconds < 3600 then return floor(seconds / 60) .. " min" end
    if seconds < 86400 then return floor(seconds / 3600) .. " h" end
    local days = floor(seconds / 86400)
    return days .. (days == 1 and " day" or " days")
end

function L.Stale(ts, now)
    return now - ts > 7200
end

