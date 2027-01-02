local addon, ns = ...
local L, P, UI, Season = ns.Logic, ns.Player, ns.UI, ns.Season
-- Every setting and its starting value. The Settings window and /stonks change them; "Reset" brings these back.
ns.Defaults = {skin="Wall Street", scale=100, alpha=97, w=700, n=10, worn=true,
    ticker=true, lock=false, tickw=760, tickscale=100, speed=45, show="All",
    alerts=true, sound=true, onSELL=true, onBUY=true, onHOLD=true, onSOLD=true, stay=12, least=50000, scan=true, fit=true, share=30, risk="All"}
ns.Version = "0.8.19"                                        -- the same as in Stonks.toc, which the game may only read when it starts
ns.Tool = 1                                                 -- the oldest updater this version works with
local events = CreateFrame("Frame")
local db, data, started, ready, warned, neutral
local atBank, nobody, skills = false, {}, nil
local live, pending, seen, dirty = {}, {}, {}, false
local deals, scan = {}, nil                                 -- what is cheap at the auction house right now, while it is open
local now = GetServerTime or time
local function say(msg) print("|cff35d67fStonks|r " .. msg) end

-- The price file holds one or more auction houses, each as a function, so only the one in use takes up memory.
local function load(file, house)
    if type(file) ~= "table" or type(file.houses) ~= "table" then return nil end
    local region = GetCurrentRegion and GetCurrentRegion()
    if region and file.region and file.region ~= (region == 3 and "eu" or "us") then return nil end
    local shelf = house and file.houses[house]
    if type(shelf) ~= "table" or type(shelf.ts) ~= "number" or type(shelf.items) ~= "function" then return nil end
    local ok, items = pcall(shelf.items)
    if not ok or type(items) ~= "table" then return nil end
    for id, i in pairs(items) do
        if type(id) ~= "number" or type(i) ~= "table" or type(i.n) ~= "string" or type(i.p) ~= "number" or type(i.v) ~= "number" then return nil end
    end
    return {ts=shelf.ts, d=type(shelf.d) == "number" and shelf.d or nil, R=type(shelf.R) == "string" and shelf.R or nil, items=items}
end

local function age()
    UI.Age(data and data.ts, now())
    if data and not warned and L.Stale(data.ts, now()) then
        warned = true
        say("Prices are over 2 hours old. Type /reload to load newer ones.")
    end
end

-- Is this too small to interrupt the player for? A buy has to make the smallest profit the player chose, also on a character with little gold:
-- there the lists go lower, pop-ups don't. With "Any" chosen, prices seen at the auction house and hand-picked items get a lower bar.
local function quiet(i, sig, value, close, gold)
    if sig == "BUY" then
        local n = db.fit and L.Fit(i, gold, db.share) or i.g or 1
        local bar = db.least
        if bar <= 0 then                                    -- small tips are fine in a list, but not worth a popup each
            local small = close and 5000 or 20000
            if db.fit and gold then small = math.min(small, math.max(2000, gold * 0.03)) end
            bar = small
        end
        return n < 1 or L.Worth(i, n) < bar or not L.Dares(i, db.risk), n < 1
    end
    return sig == "HOLD" and value < 10000
end

local whoami = P.Name
local side, others, missing
local studied = {}                                          -- items already worked out, until the prices change

-- Adds up the soulbound items in these bags.
local function soulbound(first, last, into)
    local bags = C_Container
    if not bags or not bags.GetContainerNumSlots or not bags.GetContainerItemInfo then return end
    for bag = first, last do
        for slot = 1, bags.GetContainerNumSlots(bag) or 0 do
            local info = bags.GetContainerItemInfo(bag, slot)
            if info and info.isBound and info.itemID then
                into[info.itemID] = (into[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
end

-- Darkmoon cards you hold: remember the highest going price, and warn once it has slipped a fifth from there, two updates in a row.
local function slipping(id, i, paid)
    if i.k ~= "card" or not paid then return false end
    local h = db.high[id]
    if type(h) ~= "table" then
        h = {top=0, slow=0, ts=0}
        db.high[id] = h
        local days = L.List(i.H, math.max(1, math.ceil((now() - P.Since(id)) / 86400)))
        for _, v in ipairs(days) do h.top = math.max(h.top, v) end     -- the highs since it was bought
    end
    if h.ts ~= data.ts then
        local going = math.min(i.e or i.v, i.v)
        h.ts, h.top = data.ts, math.max(h.top, going)
        local low = going <= h.top * 0.8 and (h.top >= paid * 1.2 or going <= paid * 0.8)
        h.slow = low and h.slow + 1 or 0
    end
    return h.slow >= 2
end

local BAGS = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or 4       -- the last bag you carry: the reagent bag has a slot of its own
-- What the character being played has on, and what is soulbound and so can never be sold: {item: how many}
local function gear()
    local worn, stuck, bound = {}, {}, {}
    local isBound = C_Item and C_Item.IsBound
    for slot = 1, 19 do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then
            worn[id] = (worn[id] or 0) + 1
            local place = ItemLocation and ItemLocation:CreateFromEquipmentSlot(slot)
            -- putting on "binds when equipped" gear binds it, so those two kinds (1 picked up, 2 equipped) can never be sold once worn
            local ok, kind = pcall(function() return select(14, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)) end)
            if place and isBound and isBound(place) or ok and (kind == 1 or kind == 2) then stuck[id] = true end
        end
    end
    soulbound(0, BAGS, bound)
    local slotOf = C_Container and C_Container.ContainerIDToInventoryID
    for bag = 1, BAGS do                                     -- the bags in use are counted by the game too, but they are not for sale
        local ok, slot = pcall(slotOf or type, bag)
        local id = ok and type(slot) == "number" and GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then bound[id] = (bound[id] or 0) + 1 end
    end
    return worn, stuck, bound
end

-- Gold, level and skills of the character being played, kept for when you look from another one.
local function profile(player)
    local p = {g=GetMoney and GetMoney() or nil, l=UnitLevel and UnitLevel("player") or nil, k={}, h=db.house}
    if GetProfessions and GetProfessionInfo then
        local all = {GetProfessions()}
        for j = 1, 6 do                                     -- a missing profession leaves a gap
            if all[j] then
                local _, _, rank, _, _, _, line = GetProfessionInfo(all[j])
                if line and rank then p.k[line] = rank end
            end
        end
    end
    db.chars[player] = p
end

-- Food and drinks are for eating, so nothing ever says to sell those. The game knows which they are: consumables of the kind "Food & Drink".
local meals = {}
local function food(id)
    if meals[id] == nil then
        local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if not instant then return false end
        local class, kind = select(6, instant(id))
        if class == nil then return false end
        meals[id] = class == 0 and kind == 5
    end
    return meals[id]
end
-- One item with everything worked out. The result is shared: copy it before changing anything.
local function quote(id)
    local base = data.items[id]
    if not base then return nil end
    local seen = live[id]
    local p = seen and seen.t > data.ts and seen.p or base.p
    local i = studied[id]
    if not i or i.p ~= p or i.at ~= (seen and seen.t > data.ts and seen.t or nil) then
        i = L.Study(id, L.Quote(base, seen, data.ts), Season, now())
        studied[id] = i
    end
    return i
end
function ns.History(id)
    return data and data.items[id] and L.List(data.items[id].H) or nil
end
-- The date of the day that was so many days before the newest one. Updater 4 notes which day that is. With an older one it is certain except in
-- the first hours after midnight (UTC), because it fetches the daily values only every five hours.
function ns.Date(back)
    if not data then return "" end
    local last = data.d or math.floor((data.ts - 18000) / 86400) * 86400
    local sure = data.d or math.floor(data.ts / 86400) * 86400 == last
    return (sure and "" or "About ") .. L.Day(last - back * 86400)
end
local function zone(map)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name
end
function ns.Earn(p)
    p.side, p.faire = side, now() >= Season.faireOpens and now() < Season.faireEnds
    return L.Earn(ns.Facts, quote, p, db.fit and db.share or 100, zone, db.recipes[p.name], L.Least(db.fit and p.g or nil, db.least))
end
-- One line about the cards: when to be out, and how each suit moved in three days.
function ns.Cards()
    if not data then return "" end
    local t, text, parts = now(), nil, {}
    if t < Season.sellBy then
        local n = math.floor((Season.sellBy - t) / 86400)
        text = "Sell cards by " .. L.Day(Season.sellBy - 86400) .. (n > 1 and ", " .. n .. " days left" or ", almost no time left")
    elseif t < Season.buyAgain then text = "Sell what you have. Don't buy before " .. L.Day(Season.buyAgain)
    else text = "Next Faire not known yet" end
    for _, suit in ipairs({"Warlords", "Elementals", "Beasts", "Portals"}) do
        local x = Season.trend and Season.trend[suit]
        if x then parts[#parts + 1] = suit .. (" %+d%%"):format(math.floor((x - 1) * 100 + 0.5)) end
    end
    return text .. (parts[1] and ". Last 3 days: " .. table.concat(parts, ", ") or "")
end

function ns.Scored() return data and data.R ~= nil end
-- What stands out today, picked from every item once per price file: far over or under the usual price, and where most gold changes hands.
local market, latest = {}, {}
local worked = false                                        -- nothing is known before the first look
-- What an item is right now, for alerts that waited in line: nil when it is none of your business any more, false when nothing is known yet.
function ns.Now(id)
    if not worked then return false end
    return latest[id]
end
-- A sell alert that was never shown doesn't count as told.
function ns.Untell(id)
    local told = db.tips and db.tips[whoami() or ""]
    if told then told[id] = nil end
end
local function movers()
    if market.of == data and market.least == db.least then return market end
    local all = {}
    market = {of=data, least=db.least, over={}, rest={}}
    for id, i in pairs(data.items) do
        if (i.f or 0) >= 20 and i.v >= (db.least > 0 and 10000 or 500) and (i.a or 0) >= 40 and i.H and not Season.cards[id] then
            local x = L.Versus(quote(id))
            if x then all[#all + 1] = {id=id, gold=i.f * i.v, over=x, under=-x} end
        end
    end
    local picked = {}
    local function take(n, key, fits)
        table.sort(all, function(a, b)
            if a[key] ~= b[key] then return a[key] > b[key] end
            return a.id < b.id
        end)
        for _, x in ipairs(all) do
            if n == 0 then break end
            if not picked[x.id] and fits(x) then
                picked[x.id], n = true, n - 1
                market[#market + 1] = x.id
                if key == "over" then market.over[#market.over + 1] = x.id elseif key == "gold" then market.rest[#market.rest + 1] = x.id end
            end
        end
    end
    take(12, "over", function(x) return x.over >= 0.3 and x.over < 1 end)      -- more than that is a sold-out item, not a price
    take(12, "under", function(x) return x.under >= 0.1 end)
    take(24, "gold", function() return true end)
    return market
end
-- The ticker's 20 items, chosen again with every price update and every look at the auction house: what you should sell, the best buys, what
-- is almost cheap enough, what sells far over its usual price, then the best sellers. Items added by the player come along too. Nothing that
-- you or your other characters have up on the auction house: that one is taken care of.
local TAPE = 20
local function pick(rows, gold)
    local sells, buys, near, tape, on = {}, {}, {}, {}, {}
    local least = db.least > 0 and L.Bar(gold, db.least) or 0
    for _, r in pairs(rows) do
        local i = r.i
        if r.sig == "SELL" and not r.worn then sells[#sells + 1] = r
        elseif r.sig == "BUY" then
            local n = L.Fit(i, gold, db.share)
            if L.Dares(i, db.risk) and n >= 1 and (L.Worth(i, n) >= least or r.mine) then buys[#buys + 1] = r end
        elseif r.owned == 0 and i.ok and i.k ~= "card" and not i.fl and not i.bad and i.b and i.p > i.b and i.p <= i.b * 1.15 and L.Grade(i) and (least <= 0 or L.Worth(i) >= least and not L.TooBig(i)) then near[#near + 1] = r end
    end
    table.sort(sells, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    table.sort(buys, L.Better)
    table.sort(near, L.Better)
    local function add(list, most)
        for _, r in ipairs(list) do
            if most == 0 or #tape >= TAPE then return end
            if type(r) == "number" then r = rows[r] end
            if r and not on[r.id] and r.up == 0 then
                on[r.id], most = true, most - 1
                tape[#tape + 1] = r
            end
        end
    end
    add(sells, 6)
    add(buys, 8)
    add(near, 4)
    add(market.over, 4)
    add(buys, TAPE)
    add(near, TAPE)
    add(market.rest, TAPE)
    for _, id in ipairs(db.watch) do
        if rows[id] and not on[id] and rows[id].up == 0 then on[id], tape[#tape + 1] = true, rows[id] end
    end
    return tape
end
-- Any item by name, the best sellers first.
function ns.Find(text)
    text = text:lower()
    local found, list = {}, {}
    if not data then return list end
    for id, i in pairs(data.items) do
        if i.n:lower():find(text, 1, true) then found[#found + 1] = id end
    end
    table.sort(found, function(a, b)
        local x, y = data.items[a].f or 0, data.items[b].f or 0
        if x ~= y then return x > y end
        return a < b
    end)
    for j = 1, math.min(#found, 60) do
        local id = found[j]
        local i = quote(id)
        local sig, reason = L.Signal(i, 0, now())
        list[j] = latest[id] or {id=id, i=i, owned=0, up=0, value=0, holders={}, listed={}, places={}, held="", sig=sig, reason=reason, ts=data.ts}
    end
    return list
end

local function recompute()
    if not ready or not data then return end
    if InCombatLockdown() then dirty = true return end      -- counting every item waits until the fight is over
    dirty = false
    local t, player = now(), whoami()
    local count = player and ((C_Item and C_Item.GetItemCount) or GetItemCount)
    local watched, current, rows, small = {}, {}, {}, {}
    local portfolio, buys, watch = {}, {}, {}
    local worn, stuck, bound = gear()
    if player then
        profile(player)
        if atBank then                                      -- the bank can only be read while it is open, so remember it
            local kept = {}
            soulbound(-1, -1, kept)
            soulbound(BAGS + 1, 13, kept)
            db.bankbound[player] = kept
        end
    end
    local banked = player and db.bankbound[player] or nobody
    local gold = player and db.chars[player].g
    others = others or P.Others(player, data.items)
    local own = {h=db.house, t=t, v=1, {}, {}, {}}      -- v: the reagent bag in use is left out
    local totals = {[""]={value=0}}
    local function tally(who, i, n)
        local sum = totals[who]
        if not sum then
            sum = {value=0}
            totals[who] = sum
        end
        sum.value = sum.value + L.Fair(i) * n
    end
    local function include(ids)
        for _, id in ipairs(ids) do
            if data.items[id] and not watched[id] then
                watch[#watch + 1] = id
                watched[id] = #watch
            end
        end
    end
    include(Season.watch)
    include(Season.list)
    include(db.watch)
    local extra = {}
    for _, id in ipairs(movers()) do extra[id] = true end
    for id, base in pairs(data.items) do
        local have, on = count and count(id, true) or 0, worn[id] or 0
        local seen = live[id]
        local price = seen and seen.t > data.ts and seen.p or base.p
        local mail, up = player and P.Mail(player, id) or 0, player and P.Listed(player, id) or 0
        -- Most of the file is neither owned, watched nor a buy; leave those before building anything.
        if have > 0 or on > 0 or mail > 0 or up > 0 or others[id] or watched[id] or extra[id] or L.Cheap(base, price) and L.Buy(quote(id)) then
            local i = L.Copy(quote(id))
            local holders, listed, places, owned = {}, {}, {}, 0
            local function put(name, bag, bank, post, sale)
                local n = bag + bank + post
                if n + sale <= 0 then return end
                holders[name], owned = n + sale, owned + n
                if sale > 0 then listed[name] = sale end
                places[name] = {bag, bank, post}
            end
            if have > 0 or mail > 0 or up > 0 then
                local bag = have > 0 and count(id) or 0
                local bank = have - bag                     -- what is worn or soulbound can't be listed
                bag = math.max(0, bag - on - (bound[id] or 0))
                bank = math.max(0, bank - (banked[id] or 0))
                put(player, bag, bank, mail, up)
                own[1][id], own[2][id], own[3][id] = bag > 0 and bag or nil, bank > 0 and bank or nil, mail > 0 and mail or nil
            end
            for name, a in pairs(others[id] or nobody) do
                put(name, a[1], a[2], a[3], a[4])
                up = up + a[4]
            end
            local all = owned + up
            if stuck[id] then on = 0 end                    -- counted above, but from here on it is as if you don't have it: it is not worth any gold
            if all + on > 0 then
                i.c = P.Paid(id, all + on)
                i.s = L.Trigger(i, i.c)
                if slipping(id, i, i.c) then i.slip = 1 end
            end
            for name, n in pairs(holders) do tally(name, i, n) end
            if all > 0 then tally("", i, all) end
            local sig, reason = L.Signal(i, owned, t)
            local old = db.last[id]
            if sig == "HOLD" and old and old.sig == "SELL" and i.s and i.p >= i.s * 0.95 then
                sig, reason = "SELL", "Just under your sell price"          -- so a price hovering there does not flip back and forth
            end
            local meal = owned > 0 and food(id)
            if meal then sig, reason = "HOLD", "Food or drink, yours to use" end
            if owned == 0 and up > 0 then sig, reason = "LISTED", "Up on the auction house"
            elseif owned == 0 and on > 0 then
                sig, reason = "EQUIPPED", "Wearing it. Would sell for about " .. L.Money(L.Fair(i) * 0.98 * 0.95)
            elseif on > 0 then reason = reason .. " (plus one worn)" end
            local deal = sig == "BUY" and reason or nil    -- kept when it is no buy for you, as it may be one for another of your characters
            if sig == "BUY" and L.TooBig(i, L.Fit(i, db.fit and gold or nil, db.share)) then
                sig, reason = "WAIT", "Cheap, but big buys only paid off when Safe"
            elseif sig == "BUY" and not db.mine[id] and (db.least > 0 or not watched[id]) and
                L.Worth(i) < (db.least > 0 and L.Bar(db.fit and gold or nil, db.least) or math.min(5000, math.max(500, (gold or 0) * 0.003))) then
                sig, reason = "WAIT", "Cheap, but there is little to earn on it"
            else deal = nil end
            if all > 0 or on > 0 or watched[id] or extra[id] or deal or sig == "BUY" then
                local extra = db.mine[id]
                local cost, gain = L.Fair(i) * all, L.Profit(i, all)
                local hush, broke = quiet(i, sig, cost, seen and seen.t > data.ts or extra, gold)
                hush = hush or meal
                current[id] = {sig=sig, p=i.p, quiet=hush, t=sig == "BUY" and t or nil}
                small[id] = sig == "BUY" and hush or nil
                if sig == "BUY" and old and old.sig == "BUY" and not old.quiet then current[id].quiet = false end   -- told once: gold going up and down is no reason to tell it again
                if broke and old and old.sig == "BUY" then current[id] = old end      -- told already, on a richer character
                local row = {id=id, i=i, food=meal or nil, owned=all, holders=holders, listed=listed, up=up, places=places, held=L.HeldBy(holders), value=cost,
                    profit=gain, sig=sig, reason=reason, deal=deal, watched=watched[id] ~= nil, mine=db.mine[id] or nil, ts=seen and math.max(seen.t, data.ts) or data.ts}
                if sig == "BUY" then                        -- how many, for how much, and what that could make: for the pop-up
                    local n = math.max(1, L.Fit(i, db.fit and gold or nil, db.share))
                    row.tip = {n, n * i.p, math.floor(L.Worth(i, n))}
                end
                if sig == "EQUIPPED" then
                    holders[player] = on
                    row.owned, row.value, row.worn, row.held = on, L.Fair(i) * on, true, L.First(player)
                    if db.worn then
                        row.profit = L.Profit(i, on)
                        tally(player, i, on)
                        tally("", i, on)
                    end
                end
                rows[id] = row
                if row.owned > 0 and (row.value >= 10000 or i.c and row.value >= 2000) and (db.worn or not row.worn) then portfolio[#portfolio+1] = row end
                if sig == "BUY" or deal then buys[#buys+1] = row end
            end
        end
    end
    table.sort(portfolio, function(a,b)
        if (a.sig == "SELL") ~= (b.sig == "SELL") then return a.sig == "SELL" end
        if (a.worn or false) ~= (b.worn or false) then return not a.worn end
        if a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    for _, id in ipairs(watch) do
        if rows[id].sig == "WAIT" and not rows[id].deal and not rows[id].i.writ and (not Season.cards[id] or db.mine[id]) then buys[#buys+1] = rows[id] end
    end
    local tape, listed, all = pick(rows, db.fit and gold or nil), {}, {}
    local function list(row)
        if row and not listed[row.id] then listed[row.id], all[#all+1] = true, row end
    end
    for _, row in ipairs(tape) do list(row) end             -- the Market tab: the ticker's picks, then what else stands out, then the watched ones
    for _, id in ipairs(market) do list(rows[id]) end
    for _, id in ipairs(watch) do list(rows[id]) end
    latest, worked = rows, true
    local deck, order = {}, {BUY=1, SELL=2, HOLD=3, LISTED=4}
    for id in pairs(Season.cards) do if rows[id] then deck[#deck+1] = rows[id] end end
    table.sort(deck, function(a, b)                         -- buys, then yours, then the nearest to a good price, then the suit that rises fastest
        local x, y = order[a.sig] or 5, order[b.sig] or 5
        if x ~= y then return x < y end
        x, y = a.i.most and a.i.p / a.i.most or 1e9, b.i.most and b.i.p / b.i.most or 1e9
        if x ~= y then return x < y end
        x, y = Season.trend[a.i.suit] or 0, Season.trend[b.i.suit] or 0
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    if player then db.own[player] = own end                 -- for when you look from another character
    local profiles = {}
    for name, p in pairs(db.chars) do
        if type(p) == "table" and (p.h == nil or p.h == db.house) then
            profiles[name] = L.Copy(p)
            profiles[name].name = name
        end
    end
    for name, g in pairs(P.Gold()) do
        profiles[name] = profiles[name] or {name=name}
        if name ~= player then profiles[name].g = g end
    end
    UI.Update({portfolio, buys, all, {}, deck}, tape, totals, player, profiles)
    age()
    for id, old in pairs(db.last) do                        -- a buy that comes and goes within six hours is told once
        if old.sig == "BUY" and old.t and t - old.t < 21600 and (not current[id] or current[id].sig == "WAIT") then current[id] = old end
    end
    local ids, wanted = {}, {}
    db.tips = db.tips or {}
    local told = db.tips[player or ""] or {}                -- sell tips this character got in the last six hours
    db.tips[player or ""] = told
    for _, all in pairs(db.tips) do
        for id, x in pairs(all) do if t - x.t > 21600 then all[id] = nil end end
    end
    for _, id in ipairs(L.Alerts(current, db.last)) do
        wanted[id] = true
        local now, x = current[id], told[id]
        if now.sig == "SELL" and rows[id].listed[player or ""] then small[id] = true      -- some of it is up already: you know
        elseif now.sig == "SELL" and x and now.p * 5 < x.p * 6 then small[id], now.p = true, x.p      -- told: a price that hops around is no news, 20% more is
        elseif now.sig == "HOLD" and x then                 -- a real fall is worth telling, and then so is the way back up
            if now.p >= x.p * 0.7 then small[id] = true else told[id] = nil end
        elseif now.sig == "SELL" and db.onSELL and db.alerts then told[id] = {t=t, p=now.p} end
        if db["on" .. current[id].sig] and not small[id] then ids[#ids+1] = id end
    end
    for id, row in pairs(current) do                        -- keep the price of the last alert, so a slow climb still counts
        local old = db.last[id]
        if old and old.sig == row.sig and not wanted[id] and not old.quiet then row.p = old.p end
    end
    for j = #ids, 1, -1 do                                  -- a live deal was told with exact numbers already
        if current[ids[j]].sig == "BUY" and deals[ids[j]] then table.remove(ids, j) end
    end
    if db.alerts then UI.Batch(ids, rows) end
    db.last = current
end

local function debounce(key, delay)
    if not ready then return end
    if pending[key] then pending[key]:Cancel() end
    pending[key] = C_Timer.NewTimer(delay, function()
        pending[key] = nil
        recompute()
    end)
end

-- Prices are those of the big cities; the neutral auction houses (Booty Bay and so on) have their own.
local cities = {[1453]=true, [1455]=true, [1457]=true, [1454]=true, [1456]=true, [1458]=true}
local function inCity()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    return map and cities[map]
end
local function browse(added, results, ours, echo)
    if not data then return end
    if not inCity() then
        if not neutral then
            say("This may be a neutral auction house, where prices differ. Showing city prices.")
            neutral = true
        end
        return
    end
    if not added and C_AuctionHouse and C_AuctionHouse.GetBrowseResults then
        results = C_AuctionHouse.GetBrowseResults()
    end
    if type(results) ~= "table" then return end
    if not added then seen = {} end                         -- a new search: its prices replace older ones, up or down
    local t, changed = now(), false
    for _, result in ipairs(results) do
        local key = result.itemKey
        local id = key and key.itemID
        local p = result.minPrice
        if id and data.items[id] and p and p > 0 and (result.totalQuantity or 0) > 0
            and (key.itemSuffix or 0) == 0 and (key.battlePetSpeciesID or 0) == 0
            and (not seen[id] or p < seen[id])
            and not (echo and live[id] and live[id].x and t - live[id].t < 600) then      -- the old list again: the listings seen since then know better
            seen[id], live[id], changed = p, {p=p,t=t}, true
        end
    end
    if changed and not ours then debounce("auction", 0.5) end   -- our own check tells everything at once, when it is done
end

-- Your own listings, read when the game shows them (the Auctions tab, or TSM looking them up).
local function listings()
    local player, ah = whoami(), C_AuctionHouse
    if not player or not inCity() or not ah or not ah.GetNumOwnedAuctions
        or not ah.GetOwnedAuctionInfo then return end
    local n, a, gone, t = {}, {}, nil, now()
    for j = 1, ah.GetNumOwnedAuctions() or 0 do
        local info = ah.GetOwnedAuctionInfo(j)
        local id = info and info.itemKey and info.itemKey.itemID
        if id and info.status == 1 then gone = true         -- sold, and its gold is still on its way
        elseif id then
            n[id] = (n[id] or 0) + (info.quantity or 1)
            if info.auctionID then a[info.auctionID] = {id, info.quantity or 1, info.buyoutAmount, info.timeLeftSeconds and t + info.timeLeftSeconds or nil} end
        end
    end
    db.listed[player] = {t=t, n=n, a=a, s=gone}
    debounce("listings", 0.5)
end

-- Something of yours sold. The game says so wherever you are, in up to two ways for the same sale, so each way is counted and only the
-- longest count is told. What sold while you were offline is told at login (letters).
local heard, pattern = {}, nil
-- At login the game knows who your unread letters are from, not what is in them. More from the auction house than when this character left
-- means something happened meanwhile. Letters that were already waiting then are no news.
local arriving = false
local function letters(last)
    local player = whoami()
    local n = player and P.Letters()
    if not n then return end
    local old = db.post[player]
    if arriving then
        if type(old) == "number" and n > old then
            local what = P.Away(player)
            if what then
                local i = what.id and data and data.items[what.id]
                what.name = i and i.n or what.id and C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(what.id) or nil
                UI.Away(what)
            end
        elseif not last then return end
        arriving = false
    end
    db.post[player] = n
end
local function sold(name, auction, way)
    local player = whoami()
    if type(name) ~= "string" or not player then return end
    name = strtrim((name:match("%[(.-)%]") or name):gsub("%s*%(%d+%)$", ""))
    local h, t = heard[name], GetTime()
    if not h or t - h.t > 5 then
        h = {told=0}
        heard[name] = h
    end
    h.t, h[way] = t, (h[way] or 0) + 1
    if h[way] <= h.told then return end
    h.told, arriving = h[way], false
    local mine = type(db.listed[player]) == "table" and db.listed[player] or nobody
    local entry, id = auction and mine.a and mine.a[auction], nil
    if entry then id = entry[1]
    elseif data then
        for j, i in pairs(data.items) do if i.n == name and (not id or mine.n and mine.n[j]) then id = j end end
    end
    if id and mine.n and mine.n[id] and (entry and entry[2] or mine.n[id]) == 1 then       -- of a stack it may be only a part: the next look at your listings tells
        mine.n[id] = mine.n[id] > 1 and mine.n[id] - 1 or nil
        if entry then mine.a[auction] = nil end
    end
    if scan then scan.mine = t + 2 end
    P.Told(player, name)
    UI.Sold({{id=id, name=name, n=1, gold=entry and entry[2] == 1 and entry[3] and entry[3] > 0 and entry[3] * 0.95 or nil}})
    debounce("sold", 1)
end
local function hidden(text) return issecretvalue and issecretvalue(text) end      -- the game keeps some chat from addons
local function told(text)
    if not ERR_AUCTION_SOLD_S or hidden(text) or type(text) ~= "string" then return end
    pattern = pattern or "^" .. ERR_AUCTION_SOLD_S:gsub("%%s", "\1"):gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)") .. "$"
    local name = text:match(pattern)
    if name then sold(name, nil, "chat") end
end
local function notified(what, text, auction)
    local kinds = Enum and Enum.AuctionHouseNotification
    if hidden(text) or what ~= (kinds and kinds.AuctionSold or 4) then return end
    sold(text, auction, "note")
end

-- Live deals. While the auction house is open, Stonks asks the game for the cheapest price of what sells well, a hundred items in one search,
-- and for each that looks cheap, how many are listed at each price. It only looks: buying is the player's own click.
-- The game takes one search at a time and has one results list, so a search of the player's (or of another addon) always goes first: Stonks
-- waits until it has been quiet for a while, never replaces a list the player asked for, and stays out while something is being bought or sold.
local HUNT, EVERY, REST = 300, 60, 15
local function visible(part) return type(part) == "table" and part.IsVisible and part:IsVisible() and true or false end
-- Is an item waiting to be listed? The Sell tab stays open after something was posted, so the tab alone says nothing. nil: can't tell.
local function placed(part)
    local item = type(part.GetItem) == "function" and part or type(part.ItemDisplay) == "table" and part.ItemDisplay
    local ask = item and (item.GetItem or item.GetItemLocation)
    if type(ask) ~= "function" then return nil end
    local ok, what = pcall(ask, item)
    if ok then return what ~= nil and what ~= false end
end
-- "buy" or "sell" while the player is busy with that. Nobody is busy for ever: after a minute on the same page, or when they press Scan now,
-- the scan goes on. Only the question "are you sure you want to buy this" always holds it.
local function buying()
    local f, what = AuctionHouseFrame, nil
    if type(f) == "table" and f.IsShown and f:IsShown() then
        if visible(f.BuyDialog) then return "buy" end
        if visible(f.CommoditiesBuyFrame) or visible(f.ItemBuyFrame) then what = "buy" end
        for _, name in ipairs({"CommoditiesSellFrame", "ItemSellFrame"}) do
            if visible(f[name]) and placed(f[name]) ~= false then what = "sell" end
        end
    end
    if not scan then return what end
    if what ~= scan.held then scan.held, scan.since, scan.force = what, GetTime(), nil end
    if what and (scan.force or GetTime() - scan.since >= 60) then return nil end
    return what
end
local function purse()
    local gold = db.fit and GetMoney and GetMoney() or nil
    return gold, L.Bar(gold, db.least)
end
-- What one of these could make, and its usual price. Nothing when it is not worth a look. "always": the hand-picked ones in Season.hunt.
local function hunted(id)
    local always = Season.hunt[id]
    if always == "rare" and db.risk ~= "All" then return nil end
    local worth, usually = L.Hunted(data.items[id], Season.cards[id], always)
    return worth, usually, always
end
-- What to look at: everything that sells and could make enough with this much gold, the biggest movers first.
local function targets()
    local gold, least = purse()
    local list, near = {}, now() >= Season.lastBuy and now() < Season.buyAgain
    for id, i in pairs(data.items) do
        local card = Season.cards[id]
        if not (card and (near or Season.decks[id])) then
            local worth, usually, always = hunted(id)
            if worth and (always or worth >= least) and (not gold or usually * 0.75 <= gold * db.share / 100) then
                list[#list + 1] = {id=id, by=always and 1e15 + i.v or i.f * i.v}
            end
        end
    end
    table.sort(list, function(a, b)
        if a.by ~= b.by then return a.by > b.by end
        return a.id < b.id
    end)
    local ids = {}
    for j = 1, math.min(#list, HUNT) do ids[j] = list[j].id end
    return ids
end
local function key(id)
    return scan.keys[id] or C_AuctionHouse.MakeItemKey(id)
end
local function sorts() return {{sortOrder=Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0, reverseSort=false}} end
local function look(id)                                     -- wants the listings of this item, once
    if scan and not scan.wanted[id] then
        scan.wanted[id] = true
        scan.depth[#scan.depth + 1] = id
    end
end
-- The answer for one item: is it a deal, and is it news?
local function judge(id, levels)
    local gold, least = purse()
    local i = L.Copy(quote(id))
    if levels[1] then i.p = levels[1][1] end
    local old, deal = deals[id], L.Deal(i, levels, gold, db.share, least)
    if deal then
        deal.id, deal.i, deal.t = id, i, now()
        local told = scan.told[id]
        if deal.could >= db.least and (not told or deal.could >= told * 1.5) then deal.fresh, scan.told[id] = true, deal.could end
    end
    deals[id] = deal
    if deal or old then UI.Deals(deal and deal.fresh and deal or nil) end
end
local function finish()                                     -- a round is done: now the new prices may change the lists
    scan.checked, scan.rounds, scan.share, scan.running = now(), scan.rounds + 1, 1, false
    if scan.tell then                                       -- the first round, or one the player asked for: say that it is done
        scan.tell = false
        local n, minor = 0, 0                               -- those under the player's smallest profit are listed, but no news
        for _, d in pairs(deals) do if d.could >= db.least then n = n + 1 else minor = minor + 1 end end
        UI.Scanned(scan.count or 0, n, minor)
    end
    debounce("auction", 0.5)
    UI.Deals()
end
local function step()
    if not scan or not db.scan or InCombatLockdown() then return end
    local A, t = C_AuctionHouse, GetTime()
    if scan.ask then
        if t - scan.ask.t < 6 then return end               -- no answer: another search took its place
        if scan.ask.list then scan.lost = scan.lost + 1 end
        if scan.lost >= 3 then scan.theirs = true end       -- these searches don't get through, so go item by item
        scan.ask, scan.queue = nil, {}
    end
    if scan.again then                                      -- the player pressed Scan now: a whole round, whatever list is on screen
        scan.again, scan.theirs, scan.lost, scan.queue, scan.depth, scan.wanted = false, false, 0, {}, {}, {}
        scan.quiet, scan.swept, scan.busy, scan.tell = 0, t - EVERY, false, true
    end
    if t < scan.quiet or buying() or A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
    local id = #scan.queue == 0 and table.remove(scan.depth, 1)     -- all the prices first, then a closer look at the cheap ones
    if id then
        scan.wanted[id] = nil
        scan.deep = (scan.deep or 0) + 1
        scan.ask = {id=id, t=t}
        A.SendSearchQuery(key(id), sorts(), false)
        return
    end
    if scan.busy and #scan.queue == 0 then
        scan.busy = false
        finish()
    end
    if not scan.theirs then
        if #scan.queue == 0 and t - scan.swept >= EVERY then
            local ids = targets()
            scan.count, scan.swept, scan.busy = #ids, t, true
            scan.running, scan.share, scan.deep, scan.lists = true, 0, 0, math.ceil(#ids / 100)
            for j = 1, #ids, 100 do
                local part = {}
                for k = j, math.min(#ids, j + 99) do part[#part + 1] = ids[k] end
                scan.queue[#scan.queue + 1] = part
            end
            for old in pairs(deals) do look(old) end        -- still there?
        end
        local part = table.remove(scan.queue, 1)
        if not part then return end
        local keys, mine = {}, {}
        for j, x in ipairs(part) do keys[j], mine[x] = key(x), true end
        scan.ask = {list=mine, t=t}
        A.SearchForItemKeys(keys, sorts())
    elseif t - scan.turn >= 2 then                          -- the list on screen is the player's: go through the best items one by one
        scan.turn = t
        if scan.at >= #scan.slow then
            scan.slow, scan.at = targets(), 0
            scan.running, scan.share, scan.count = true, 0, math.min(60, #scan.slow)
        end
        scan.at = scan.at + 1
        if scan.slow[scan.at] then look(scan.slow[scan.at]) end
        if scan.at == math.min(60, #scan.slow) then scan.at, scan.count = #scan.slow, scan.at finish() end
    end
end
-- How far this round is, from 0 to 1, and about how many seconds are left. It never runs backwards.
local function progress()
    local share, left
    if scan.theirs then
        local all = math.max(1, math.min(60, #scan.slow))
        share, left = scan.at / all, (all - scan.at) * 2.1
    else
        local lists = scan.lists or 1
        local waiting = #scan.queue + (scan.ask and scan.ask.list and 1 or 0)
        local deep = #scan.depth + (scan.ask and scan.ask.id and 1 or 0)
        share = 0.6 * (1 - waiting / lists) + (waiting == 0 and 0.4 * (deep == 0 and 1 or 1 - deep / (deep + (scan.deep or 0))) or 0)
        left = waiting * 2 + deep * 1.4
    end
    scan.share = math.max(scan.share or 0, math.min(share, 0.99))
    return scan.share, left
end
-- What the Auction tab shows: a line, how full the bar is (nil for none), a short text at the right, and whether Scan now can be pressed.
function ns.Scan()
    if not scan then
        return neutral and "No scan here. Use the auction house of a big city." or "Open the auction house in a big city. The scan starts by itself.", nil, "", false
    end
    if not db.scan then return "The scan is off. Scan now turns it on.", nil, "", true end
    local n = 0
    for _ in pairs(deals) do n = n + 1 end
    if InCombatLockdown() then return "Paused while you fight", scan.share, "", false end
    local busy = buying()
    if busy then return "Paused while you " .. busy .. ". Goes on by itself, or press Scan now", scan.share, "", true end
    if scan.again then return "Starting...", 0, "0%", false end
    if scan.running then
        local share, left = progress()
        if GetTime() < scan.quiet then return "Paused, another search goes first", share, math.floor(share * 100) .. "%", true end
        return "Checking " .. (scan.count or 0) .. " items" .. (n > 0 and ", " .. n .. (n == 1 and " deal" or " deals") .. " so far" or ""), share,
            math.floor(share * 100) .. "%, about " .. math.max(1, math.ceil(left)) .. " sec left", false
    end
    if scan.rounds == 0 then return "Starting...", 0, "0%", false end
    local wait = scan.theirs and 0 or math.max(0, math.ceil(EVERY - (GetTime() - scan.swept)))
    return "Checked " .. (scan.count or 0) .. " items at " .. date("%H:%M", scan.checked) .. ". " .. (n == 0 and "No deals right now." or n == 1 and "1 deal." or n .. " deals."),
        1, wait > 0 and "Next check in " .. wait .. " sec" or "", true
end
function ns.ScanNow()
    if not scan then return end
    db.scan, scan.again, scan.force = true, true, true
    UI.Beacon(true)
end
-- Asks the game for your own listings: when the auction house opens, and a moment after you list or cancel something, so the ticker follows.
local function askMine()
    local A, t = C_AuctionHouse, GetTime()
    if not scan or not scan.mine or t < scan.mine or InCombatLockdown() or not A.QueryOwnedAuctions or visible(AuctionHouseFrame and AuctionHouseFrame.BuyDialog)
        or A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return false end
    scan.mine = nil
    pcall(A.QueryOwnedAuctions, {})
    return true
end

local function stopScan()
    if scan and scan.ticker then scan.ticker:Cancel() end
    scan, deals = nil, {}
    UI.Deals()
    UI.Beacon(false)
end
local function startScan()
    local A = C_AuctionHouse
    if scan or not data or not ready or not inCity() or not A or not A.SearchForItemKeys or not A.SendSearchQuery or not A.MakeItemKey then return end
    local t = GetTime()
    scan = {keys={}, wanted={}, depth={}, queue={}, slow={}, told={}, tell=true, at=0, turn=0, lost=0, rounds=0, quiet=t + 1.5, opened=t, swept=t - EVERY, mine=t + 0.5}
    scan.ticker = C_Timer.NewTicker(0.7, function()
        if not askMine() then step() end
        UI.Progress()
    end)
    UI.Deals()
    UI.Beacon(db.scan)
end
-- A list of results came in. Ours holds only items we asked for; any other is the player's.
local function results(list)
    if not scan then return false end
    local mine = scan.ask and scan.ask.list
    for _, r in ipairs(type(list) == "table" and list or {}) do
        local id = r.itemKey and r.itemKey.itemID
        if mine and not mine[id] then mine = nil break end
    end
    if not (scan.ask and scan.ask.list) and scan.echo and type(list) == "table" and #list == scan.echo.n
        and (#list == 0 or (list[1].itemKey and list[1].itemKey.itemID) == scan.echo.id) then return true, true end      -- the game reports the list on screen again with every item we look at
    if not mine then
        if GetTime() - scan.opened > 1.5 then               -- the window loads your favorites by itself when it opens
            scan.theirs, scan.quiet, scan.queue = true, GetTime() + REST, {}
        end
        if scan.ask and scan.ask.list then scan.ask = nil end
        if type(list) == "table" then scan.echo = {n=#list, id=list[1] and list[1].itemKey and list[1].itemKey.itemID} end
        return false
    end
    for _, r in ipairs(list) do
        local id, p = r.itemKey.itemID, r.minPrice
        if (r.itemKey.itemSuffix or 0) == 0 then
            scan.keys[id] = r.itemKey
            local _, usually = hunted(id)
            if p and p > 0 and (r.totalQuantity or 0) > 0 and usually and p <= usually * 0.75 then look(id) end
        end
    end
    local A = C_AuctionHouse
    if A.HasFullBrowseResults and not A.HasFullBrowseResults() and A.RequestMoreBrowseResults then
        scan.ask.t = GetTime()
        A.RequestMoreBrowseResults()
        return true
    end
    scan.ask, scan.lost = nil, 0
    scan.echo = {n=#list, id=list[1] and list[1].itemKey.itemID}
    return true
end
-- One item's listings came in, for us or for the player. Either way they are worth a look.
local function listed(item)
    if not scan or not data then return end
    local A, commodity = C_AuctionHouse, type(item) ~= "table"
    local id = commodity and item or item.itemID
    local ours = scan.ask and scan.ask.id == id
    if ours then scan.last, scan.lastAt = id, GetTime() end
    -- the game tells most answers twice, and the second one is still ours
    if not ours and not (scan.last == id and GetTime() - scan.lastAt < 8) then scan.quiet = math.max(scan.quiet, GetTime() + REST) end
    local full, levels = true, {}
    if commodity then
        for j = 1, math.min(A.GetNumCommoditySearchResults(id) or 0, 200) do
            local r = A.GetCommoditySearchResultInfo(id, j)
            local n = r and (r.quantity or 1) - (tonumber(r.numOwnerItems) or 0) or 0
            if n > 0 and (r.unitPrice or 0) > 0 then levels[#levels + 1] = {r.unitPrice, n} end
        end
        full = not A.HasFullCommoditySearchResults or A.HasFullCommoditySearchResults(id)
    else
        for j = 1, math.min(A.GetNumItemSearchResults(item) or 0, 200) do
            local r = A.GetItemSearchResultInfo(item, j)
            local own = r and r.containsOwnerItem
            local n = r and (r.quantity or 1) - (own and 1 or 0) or 0
            if own and (tonumber(r.totalNumberOfOwners) or 1) <= (r.containsAccountItem and 2 or 1) then n = 0 end
            if n > 0 and (r.buyoutAmount or 0) > 0 then levels[#levels + 1] = {r.buyoutAmount, n} end
        end
        full = not A.HasFullItemSearchResults or A.HasFullItemSearchResults(item)
    end
    if #levels == 0 and not full then return end            -- still on its way
    levels.more = not full
    local first = levels[1] and levels[1][1]
    table.sort(levels, function(a, b) return a[1] < b[1] end)
    if ours then scan.ask = nil end
    local plain = commodity or (item.itemSuffix or 0) == 0 and (item.battlePetSpeciesID or 0) == 0
    if data.items[id] and plain and inCity() and (deals[id] or hunted(id)) and not Season.decks[id]
        and not (Season.cards[id] and now() >= Season.lastBuy and now() < Season.buyAgain) then judge(id, levels) end
    -- The cheapest one on screen is the price, whatever the item and whoever asked. Only a cut off list that starts with a dearer one may miss it.
    if data.items[id] and plain and levels[1] and (full or first == levels[1][1]) and inCity() then
        local p, old = levels[1][1], quote(id).p
        live[id] = {p=p, t=now(), x=true}
        if p ~= old and not ours then debounce("auction", 0.5) end
    end
end
-- Shows an item in the auction house, as if its name was typed there. Only from the player's own click.
function ns.ShowListings(id)
    local A, i = C_AuctionHouse, data and data.items[id]
    if not scan or not i or not A.SendBrowseQuery or buying() then return end
    if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
    scan.theirs, scan.quiet, scan.ask, scan.queue = true, GetTime() + REST, nil, {}
    A.SendBrowseQuery({searchString=C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or i.n, sorts=sorts(), filters={}, itemClassFilters={}})
end
function ns.Deals() return deals, whoami() end
ns.Recompute = recompute
local function chores() UI.Todo(P.Todo(whoami()), L.First(whoami() or "")) end
function Stonks_Toggle()
    if db then UI.Toggle() end
end

-- Each auction house has its own characters, listings, alerts and highs. The others wait in db.shelves, so nothing ever mixes.
local perHouse = {"chars","listed","bankbound","own","mail","recipes","high","last","live"}
local function shelve(house)
    if db.shelf and db.shelf ~= house then
        local old, new = {}, type(db.shelves[house]) == "table" and db.shelves[house] or {}
        for _, k in ipairs(perHouse) do old[k], db[k] = db[k], type(new[k]) == "table" and new[k] or {} end
        db.shelves[db.shelf], db.shelves[house] = old, nil
    end
    db.shelf = house
end

-- An addon can't look online for a new version, but guildmates may already have it. So Stonks tells the guild's other Stonks its version
-- number, and nothing else. The updater looks every 20 minutes, before number 3 every two hours, so wait that long before saying a /reload
-- will bring it in.
local function quick() return type(Stonks_Prices) == "table" and (tonumber(Stonks_Prices.tool) or 0) >= 3 end
-- What changed, newest first, one short line for each version. Players see the last three they did not have yet after an update.
ns.Changes = {
    {"0.8.19", "Never says to sell your food and drinks."},
    {"0.8.18", "Dragging the ticker is smoother."},
    {"0.8.17", "Just click and drag to move the ticker."},
    {"0.8.16", "The ticker finds a free spot by itself."},
    {"0.8.15", "The ticker no longer covers your other addons."},
    {"0.8.14", "Prices update as you look at the auction house."},
    {"0.8.13", "The auction scan skips deals that make under 1g."},
    {"0.8.12", "Sold while you were away? You hear it at login."},
    {"0.8.11", "Bags your other characters use stay quiet too."},
    {"0.8.10", "No sell alerts for listed items or bags in use."},
    {"0.8.9", "Buy pop-ups only for real profit, 5g or more."},
    {"0.8.8", "No more buy tips for Writs: they made no gold."},
    {"0.8.7", "You now see what changed after each update."},
    {"0.8.6", "Resizing is smooth: drag the bottom right corner."},
    {"0.8.5", "You hear a bonk when something you listed sells."},
    {"0.8.4", "Mouse over the price graph to see the date."},
}
local PREFIX, loaded, spoke, reply = "Stonks", 0, 0, nil
local function number(v)
    local a, b, c = tostring(v):match("^(%d%d?)%.(%d%d?)%.(%d%d?)$")
    return a and a * 10000 + b * 100 + c
end
local function speak()
    reply = nil
    if not (IsInGuild and IsInGuild() and C_ChatInfo and C_ChatInfo.SendAddonMessage) or now() - spoke < 600 then return end
    spoke = now()
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, ns.Version, "GUILD")
end
local function newer()
    local new = db.newer
    if type(new) ~= "table" or type(new.t) ~= "number" or (number(new.v) or 0) <= number(ns.Version) or now() - new.t > 604800 then
        db.newer = nil                                      -- have it, or it was never real
        return UI.Newer(nil)
    end
    if not new.tried and (now() < new.t + (quick() and 2100 or 8100) or now() < loaded + 900) then return end
    if InCombatLockdown() then return end                   -- asked again within five minutes
    local state = new.tried and "stuck" or "ready"
    UI.Newer(new.v, state, new.told ~= state)
    new.told = state
end
local function hear(prefix, msg, channel)
    if prefix ~= PREFIX or channel ~= "GUILD" then return end
    local theirs, mine = number(msg), number(ns.Version)
    if not theirs then return end
    if theirs < mine then                                   -- one answer is enough, so wait a moment for someone else's
        if not reply then reply = C_Timer.NewTimer(math.random(2, 15), speak) end
        return
    end
    if reply then reply:Cancel() reply = nil end
    if theirs > mine and theirs > (type(db.newer) == "table" and number(db.newer.v) or 0) then db.newer = {v=msg, t=now()} end
end

-- The card that says a new version is live. Never in a fight, and not on top of the walkthrough.
local function arrive(had)
    local list = {}
    for _,c in ipairs(ns.Changes) do
        if #list < 3 and number(c[1]) > (number(had) or 0) then list[#list+1] = c[2] end
    end
    UI.Arrived(ns.Version,list)
end
local function fresh()
    if db.fresh == nil then return end
    if InCombatLockdown() or not db.toured then return C_Timer.After(10,fresh) end
    local had = db.fresh
    db.fresh = nil
    arrive(had)
end

-- The player's realm and faction are only certain once they are in the world.
local waiting = false
local function begin(login)
    local house, set
    house, side, set = P.House(db)
    if db.version and (number(db.version) or 0) < number(ns.Version) then
        db.fresh = db.version
        say("Updated to " .. ns.Version .. ".")
    end
    if db.fresh and not waiting then
        waiting = true
        C_Timer.After(3,fresh)
    end
    db.version = ns.Version
    db.house = house
    if house then
        db.want[house] = now()                              -- the updater reads this to know which prices to fetch
        db.region = GetCurrentRegion and GetCurrentRegion() == 3 and "eu" or "us"
    end
    if house then shelve(house) end
    Season.guide = (house == "A-horde" or house == "A-alliance") and db.region == "us" and now() < Season.prices.till and Season.prices or nil
    data = load(Stonks_Prices, house)
    L.Score(data and data.R)
    live = db.live                                          -- what was seen at the auction house outlives a /reload, until the price file is newer
    for id, x in pairs(live) do
        if type(x) ~= "table" or not x.p or not x.t or data and x.t <= data.ts or now() - x.t > 43200 then live[id] = nil end
    end
    Season.trend = data and L.Suits(data.items, Season) or {}
    if not house then missing = side and P.Realm() == "Hardcore" and "There are no prices for Hardcore realms yet" or side and "Which realm type do you play on?" or "Pick a faction first, then /reload"
    elseif not data then
        missing = type(Stonks_Prices) == "table" and "Prices for " .. P.Labels[set] .. " " .. side .. " are not here yet. Type /reload, wait 10 minutes, then /reload again"
            or "No prices yet. Run the Stonks updater, then type /reload"
    end
    P.Init(db, side)
    UI.Resume(whoami(), login)
    C_Timer.After(4, function() UI.Aside(true) end)         -- by now the other addons are on screen
    C_Timer.NewTicker(4, function() UI.Aside() end)         -- and some things only show up later, like an arrow for a quest
    UI.House(data and P.Labels[set] .. " " .. side or nil, missing, side and not house and P.Realm() ~= "Hardcore")
    if type(Stonks_Prices) == "table" and (Stonks_Prices.tool or 0) < ns.Tool then
        say("There is a newer Stonks updater. Get it at github.com/protohypemusic/stonks")
    elseif type(Stonks_Prices) == "table" and not quick() and db.toldTool ~= 3 then
        db.toldTool = 3                                     -- said once: the old one keeps working
        say("New versions can reach you in half an hour instead of two. Run the new Stonks setup once: github.com/protohypemusic/stonks")
    end
end

local function slash(msg)
    local cmd, arg = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then UI.Toggle()
    elseif cmd == "ticker" or cmd == "alerts" or cmd == "sound" then
        db[cmd] = not db[cmd]
        UI.Settings()
        say(cmd .. (db[cmd] and " on" or " off"))
    elseif cmd == "settings" or cmd == "config" or cmd == "options" then UI.Options()
    elseif cmd == "tour" then UI.Tour()
    elseif cmd == "version" then say("You have version " .. ns.Version .. ".")
    elseif cmd == "new" then arrive("0.0.0")                 -- what changed lately
    elseif cmd == "notice" then UI.Newer("9.9.9", "ready", true)      -- to see what the message looks like
    elseif cmd == "reset" then UI.Reset()
    elseif cmd == "realm" then
        if not ({pvp=1, pve=1, rp=1, rppvp=1})[arg:lower()] then return say("/stonks realm pvp, pve, rp or rppvp") end
        db.realm = arg:lower()
        say("Saved. Type /reload now, wait 10 minutes, then /reload again.")
    elseif cmd == "add" or cmd == "remove" then
        local id = tonumber(arg:match("item:(%d+)") or arg:match("^%d+$"))
        local i = data and data.items[id]
        if not i then return say("Item not found in the price file. Try an item link or ID.") end
        for j, saved in ipairs(db.watch) do
            if saved == id then table.remove(db.watch, j) break end
        end
        db.mine[id] = cmd == "add" or nil
        if cmd == "add" then db.watch[#db.watch+1] = id end
        say(i.n .. (cmd == "add" and " added to your list." or " removed from your list. Built-in items stay visible."))
        recompute()
    else
        say("/stonks or /bbx, then: tour | settings | ticker | sound | alerts | version | reset | help")
        say("/stonks add <item link or ID> or /stonks remove <item link or ID>")
    end
end

events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg, msg, channel)
    if event == "ADDON_LOADED" then
        if arg ~= addon then return end
        self:UnregisterEvent(event)
        db = type(StonksDB) == "table" and StonksDB or {}
        StonksDB = db
        if not db.freed then db.freed, db.lock = true, false end      -- once: the ticker used to come locked, from now on only if the player wants it
        for k,v in pairs({watch={},mine={},last={},live={},pos={},sort={},who="",listed={},chars={},bankbound={},queue={},own={},mail={},buys={},recipes={},high={},want={},shelves={},opened={},news={},sold={},told={},post={},senders={}}) do
            if type(db[k]) ~= type(v) then db[k] = v end
        end
        for k,v in pairs(ns.Defaults) do
            if type(db[k]) ~= type(v) then db[k] = v end
        end
        if not db.longer then                               -- alerts used to leave after 8 seconds, which was easy to miss
            db.longer = true
            if db.stay == 8 then db.stay = 12 end
        end
        Season.watched, Season.list = {}, {}
        for _, id in ipairs(Season.watch) do Season.watched[id] = true end
        for _, set in ipairs({Season.cards, Season.faire}) do
            for id in pairs(set) do Season.list[#Season.list+1] = id end
        end
        table.sort(Season.list)
        UI.Init(db)
        SLASH_STONKS1, SLASH_STONKS2 = "/stonks", "/bbx"
        SlashCmdList.STONKS = slash
        for _, name in ipairs({"PLAYER_ENTERING_WORLD","BAG_UPDATE_DELAYED","PLAYER_MONEY",
            "PLAYER_EQUIPMENT_CHANGED","PLAYER_LEVEL_UP","BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYER_REGEN_ENABLED",
            "PLAYER_REGEN_DISABLED","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
            "AUCTION_HOUSE_BROWSE_RESULTS_ADDED","OWNED_AUCTIONS_UPDATED","MAIL_INBOX_UPDATE","TRADE_SKILL_SHOW",
            "TRADE_SKILL_LIST_UPDATE","AUCTION_HOUSE_SHOW","COMMODITY_SEARCH_RESULTS_UPDATED","ITEM_SEARCH_RESULTS_UPDATED",
            "COMMODITY_PRICE_UPDATED","COMMODITY_PURCHASE_SUCCEEDED","AUCTION_HOUSE_AUCTION_CREATED","AUCTION_CANCELED",
            "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION","CHAT_MSG_SYSTEM","UPDATE_PENDING_MAIL","MAIL_SHOW","MAIL_CLOSED"}) do pcall(self.RegisterEvent, self, name) end
    elseif event == "PLAYER_ENTERING_WORLD" and not started then
        started = true
        begin(arg == true)                                  -- a real login, not a /reload
        arriving = arg == true
        for _, s in ipairs({1, 3, 6, 12}) do C_Timer.After(s, function() letters() end) end     -- the game may need a moment to know about the mail
        C_Timer.After(20, function() letters(true) end)
        C_Timer.After(6, function()
            ready = true
            recompute()
            chores()
            UI.Welcome()
            C_Timer.NewTicker(300, function() age() newer() chores() end)
            loaded = now()
            newer()
            if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix and pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) then
                self:RegisterEvent("CHAT_MSG_ADDON")
                speak()
            end
        end)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_MONEY" or event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "PLAYER_LEVEL_UP" then debounce("bags", 1)
    elseif event == "CHAT_MSG_ADDON" then pcall(hear, arg, msg, channel)
    elseif event == "BANKFRAME_OPENED" then
        atBank = true
        P.Opened(whoami(), "bank")
        chores()
        debounce("bags", 1)
    elseif event == "BANKFRAME_CLOSED" then atBank = false
    elseif event == "PLAYER_REGEN_ENABLED" then
        UI.Combat(false)
        if dirty then recompute() end
    elseif event == "PLAYER_REGEN_DISABLED" then UI.Combat(true)
    elseif event == "OWNED_AUCTIONS_UPDATED" then listings()
    elseif event == "UPDATE_PENDING_MAIL" then letters()
    elseif event == "MAIL_SHOW" then
        arriving = false
        UI.Mailbox()
    elseif event == "MAIL_CLOSED" then C_Timer.After(1, function() letters() end)
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" or event == "AUCTION_CANCELED" then
        local mine = db.listed[whoami() or ""]
        if mine and event == "AUCTION_HOUSE_AUCTION_CREATED" then mine.open = true end      -- until the list is read again
        if scan then scan.mine = GetTime() + 3 end          -- after the last one, when a whole bag is listed
    elseif event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then notified(arg, msg, channel)
    elseif event == "CHAT_MSG_SYSTEM" then told(arg)
    elseif event == "MAIL_INBOX_UPDATE" then
        local read, away = P.Inbox(whoami())
        if read then
            if away then UI.Collected(away) end
            debounce("mail", 0.5)
            chores()
        end
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        if skills then skills:Cancel() end                  -- the list settles a moment after the window opens
        skills = C_Timer.NewTimer(1, function()
            skills = nil
            if InCombatLockdown() then return end
            if P.Recipes(whoami()) then debounce("recipes", 0.5) end
            chores()
        end)
    elseif event == "AUCTION_HOUSE_SHOW" then startScan()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        neutral = false
        stopScan()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        browse(false, nil, results(C_AuctionHouse and C_AuctionHouse.GetBrowseResults and C_AuctionHouse.GetBrowseResults()))
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then browse(true, arg, results(arg))
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if arg then listed(arg) end
    elseif event == "COMMODITY_PRICE_UPDATED" or event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if scan then scan.quiet = GetTime() + 5 end
    end
end)

