local addon, ns = ...
local L, P, UI, Season = ns.Logic, ns.Player, ns.UI, ns.Season
-- Every setting and its starting value. The Settings window and /stonks change them; "Reset" brings these back.
ns.Defaults = {skin="Wall Street", scale=100, alpha=97, w=700, n=10, worn=true,
    ticker=true, lock=true, tickw=760, tickscale=100, speed=45, show="All",
    alerts=true, sound=true, onSELL=true, onBUY=true, onHOLD=true, stay=8, least=50000, fit=true, share=30, risk="All"}
ns.Version = "0.7.2"                                        -- the same as in Stonks.toc, which the game may only read when it starts
ns.Tool = 1                                                 -- the oldest updater this version works with
local events = CreateFrame("Frame")
local db, data, started, ready, warned, neutral
local atBank, nobody, skills = false, {}, nil
local live, pending, seen, dirty = {}, {}, {}, false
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
    return {ts=shelf.ts, R=type(shelf.R) == "string" and shelf.R or nil, items=items}
end

local function age()
    UI.Age(data and data.ts, now())
    if data and not warned and L.Stale(data.ts, now()) then
        warned = true
        say("Prices are over 2 hours old. Type /reload to load newer ones.")
    end
end

-- Is this too small to interrupt the player for? Prices seen at the auction house and hand-picked items get a lower bar,
-- and so do characters with little gold.
local function quiet(i, sig, value, close, gold)
    if sig == "BUY" then
        local n = db.fit and L.Fit(i, gold, db.share) or i.g or 1
        local bar = L.Least(db.fit and gold or nil, db.least)
        if bar <= 0 or bar < db.least then                  -- small tips are fine in a list, but not worth a popup each
            local small = close and 5000 or 20000
            if db.fit and gold then small = math.min(small, math.max(2000, gold * 0.03)) end
            bar = math.max(bar, small)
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

-- What the character being played has on, and what is soulbound and so can never be sold: {item: how many}
local function gear()
    local worn, stuck, bound = {}, {}, {}
    local isBound = C_Item and C_Item.IsBound
    for slot = 1, 19 do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then
            worn[id] = (worn[id] or 0) + 1
            local place = ItemLocation and ItemLocation:CreateFromEquipmentSlot(slot)
            if place and isBound and isBound(place) then stuck[id] = true end
        end
    end
    soulbound(0, 4, bound)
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

-- One item with everything worked out. The result is shared: copy it before changing anything.
local function quote(id)
    local base = data.items[id]
    if not base then return nil end
    local seen = live[id]
    local p = seen and seen.t > data.ts and seen.p or base.p
    local i = studied[id]
    if not i or i.p ~= p then
        i = L.Study(id, L.Quote(base, seen, data.ts), Season, now())
        studied[id] = i
    end
    return i
end
function ns.History(id)
    return data and data.items[id] and L.List(data.items[id].H) or nil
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
-- is almost cheap enough, what sells far over its usual price, then the best sellers. Items added by the player always come along.
local TAPE = 20
local function pick(rows, gold)
    local sells, buys, near, tape, on = {}, {}, {}, {}, {}
    local least = L.Least(gold, db.least)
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
            if r and not on[r.id] then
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
        if rows[id] and not on[id] then on[id], tape[#tape + 1] = true, rows[id] end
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
    local watched, current, rows = {}, {}, {}
    local portfolio, buys, watch = {}, {}, {}
    local worn, stuck, bound = gear()
    if player then
        profile(player)
        if atBank then                                      -- the bank can only be read while it is open, so remember it
            local kept = {}
            soulbound(-1, -1, kept)
            soulbound(5, 13, kept)
            db.bankbound[player] = kept
        end
    end
    local banked = player and db.bankbound[player] or nobody
    local gold = player and db.chars[player].g
    others = others or P.Others(player)
    local own = {h=db.house, t=t, {}, {}, {}}
    local totals = {[""]={value=0,paid=0,profit=0}}
    local function tally(who, i, n)
        local sum = totals[who]
        if not sum then
            sum = {value=0,paid=0,profit=0}
            totals[who] = sum
        end
        sum.value = sum.value + i.p * n
        local g = L.Profit(i, n)
        if g then
            sum.paid = sum.paid + n * i.c
            sum.profit = sum.profit + g
        end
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
            if owned == 0 and up > 0 then sig, reason = "LISTED", "Up on the auction house"
            elseif owned == 0 and on > 0 then
                sig, reason = "EQUIPPED", stuck[id] and "Wearing it. Soulbound, can't be sold"
                    or "Wearing it. Would sell for about " .. L.Money(i.p * 0.98 * 0.95)
            elseif on > 0 then reason = reason .. " (plus one worn)" end
            local deal = sig == "BUY" and reason or nil    -- kept when it is no buy for you, as it may be one for another of your characters
            if sig == "BUY" and L.TooBig(i, L.Fit(i, db.fit and gold or nil, db.share)) then
                sig, reason = "WAIT", "Cheap, but big buys only paid off when Safe"
            elseif sig == "BUY" and not db.mine[id] and (db.least > 0 or not watched[id]) and
                L.Worth(i) < (db.least > 0 and L.Least(db.fit and gold or nil, db.least) or math.min(5000, math.max(500, (gold or 0) * 0.003))) then
                sig, reason = "WAIT", "Cheap, but there is little to earn on it"
            else deal = nil end
            if all > 0 or on > 0 or watched[id] or extra[id] or deal or sig == "BUY" then
                local extra = db.mine[id]
                local cost, gain = i.p * all, L.Profit(i, all)
                local hush, broke = quiet(i, sig, cost, seen and seen.t > data.ts or extra, gold)
                current[id] = {sig=sig, p=i.p, quiet=hush, t=sig == "BUY" and t or nil}
                if sig == "BUY" and old and old.sig == "BUY" and not old.quiet then current[id].quiet = false end   -- told once: gold going up and down is no reason to tell it again
                if broke and old and old.sig == "BUY" then current[id] = old end      -- told already, on a richer character
                local row = {id=id, i=i, owned=all, holders=holders, listed=listed, up=up, places=places, held=L.HeldBy(holders), value=cost,
                    profit=gain, sig=sig, reason=reason, deal=deal, watched=watched[id] ~= nil, mine=db.mine[id] or nil, ts=seen and math.max(seen.t, data.ts) or data.ts}
                if sig == "EQUIPPED" then
                    holders[player] = on
                    row.owned, row.value, row.worn, row.held = on, i.p * on, true, L.First(player)
                    if not stuck[id] and db.worn then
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
        if rows[id].sig == "WAIT" and not rows[id].deal and (not Season.cards[id] or db.mine[id]) then buys[#buys+1] = rows[id] end
    end
    local tape, listed, all = pick(rows, db.fit and gold or nil), {}, {}
    local function list(row)
        if row and not listed[row.id] then listed[row.id], all[#all+1] = true, row end
    end
    for _, row in ipairs(tape) do list(row) end             -- the Market tab: the ticker's picks, then what else stands out, then the watched ones
    for _, id in ipairs(market) do list(rows[id]) end
    for _, id in ipairs(watch) do list(rows[id]) end
    latest = rows
    local deck, order = {}, {BUY=1, SELL=2, HOLD=3, LISTED=4}
    for id in pairs(Season.cards) do if rows[id] then deck[#deck+1] = rows[id] end end
    table.sort(deck, function(a, b)                         -- buys, then yours, then the suit that rises fastest
        local x, y = order[a.sig] or 5, order[b.sig] or 5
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
    for _, id in ipairs(L.Alerts(current, db.last)) do
        wanted[id] = true
        if db["on" .. current[id].sig] then ids[#ids+1] = id end
    end
    for id, row in pairs(current) do                        -- keep the price of the last alert, so a slow climb still counts
        local old = db.last[id]
        if old and old.sig == row.sig and not wanted[id] and not old.quiet then row.p = old.p end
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
local function browse(added, results)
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
            and (not seen[id] or p < seen[id]) then
            seen[id], live[id], changed = p, {p=p,t=t}, true
        end
    end
    if changed then debounce("auction", 0.5) end
end

-- Your own listings, read when the game shows them (the Auctions tab, or TSM looking them up).
local function listings()
    local player, ah = whoami(), C_AuctionHouse
    if not player or not inCity() or not ah or not ah.GetNumOwnedAuctions
        or not ah.GetOwnedAuctionInfo then return end
    local n = {}
    for j = 1, ah.GetNumOwnedAuctions() or 0 do
        local info = ah.GetOwnedAuctionInfo(j)
        local id = info and info.itemKey and info.itemKey.itemID
        if id and info.status ~= 1 then n[id] = (n[id] or 0) + (info.quantity or 1) end    -- 1 means sold
    end
    db.listed[player] = {t=now(), n=n}
    debounce("listings", 0.5)
end

ns.Recompute = recompute
local function chores() UI.Todo(P.Todo(whoami()), L.First(whoami() or "")) end
function Stonks_Toggle()
    if db then UI.Toggle() end
end

-- Each auction house has its own characters, listings, alerts and highs. The others wait in db.shelves, so nothing ever mixes.
local perHouse = {"chars","listed","bankbound","own","mail","recipes","high","last"}
local function shelve(house)
    if db.shelf and db.shelf ~= house then
        local old, new = {}, type(db.shelves[house]) == "table" and db.shelves[house] or {}
        for _, k in ipairs(perHouse) do old[k], db[k] = db[k], type(new[k]) == "table" and new[k] or {} end
        db.shelves[db.shelf], db.shelves[house] = old, nil
    end
    db.shelf = house
end

-- An addon can't look online for a new version, but guildmates may already have it. So Stonks tells the guild's other Stonks its version
-- number, and nothing else. Everyone's updater looks every two hours, so wait that long before saying a /reload will bring it in.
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
    if not new.tried and (now() < new.t + 8100 or now() < loaded + 900) then return end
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

-- The player's realm and faction are only certain once they are in the world.
local function begin(login)
    local house, set
    house, side, set = P.House(db)
    if db.version and db.version ~= ns.Version then say("Updated to " .. ns.Version .. ".") end
    db.version = ns.Version
    db.house = house
    if house then
        db.want[house] = now()                              -- the updater reads this to know which prices to fetch
        db.region = GetCurrentRegion and GetCurrentRegion() == 3 and "eu" or "us"
    end
    if house then shelve(house) end
    data = load(Stonks_Prices, house)
    L.Score(data and data.R)
    Season.trend = data and L.Suits(data.items, Season) or {}
    if not house then missing = side and P.Realm() == "Hardcore" and "There are no prices for Hardcore realms yet" or side and "Which realm type do you play on?" or "Pick a faction first, then /reload"
    elseif not data then
        missing = type(Stonks_Prices) == "table" and "Prices for " .. P.Labels[set] .. " " .. side .. " are not here yet. Type /reload, wait 10 minutes, then /reload again"
            or "No prices yet. Run the Stonks updater, then type /reload"
    end
    P.Init(db, side)
    UI.Resume(whoami(), login)
    UI.House(data and P.Labels[set] .. " " .. side or nil, missing, side and not house and P.Realm() ~= "Hardcore")
    if type(Stonks_Prices) == "table" and (Stonks_Prices.tool or 0) < ns.Tool then
        say("There is a newer Stonks updater. Get it at github.com/protohypemusic/stonks")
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
        for k,v in pairs({watch={},mine={},last={},pos={},sort={},who="",listed={},chars={},bankbound={},queue={},own={},mail={},buys={},recipes={},high={},want={},shelves={},opened={}}) do
            if type(db[k]) ~= type(v) then db[k] = v end
        end
        for k,v in pairs(ns.Defaults) do
            if type(db[k]) ~= type(v) then db[k] = v end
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
            "TRADE_SKILL_LIST_UPDATE"}) do self:RegisterEvent(name) end
    elseif event == "PLAYER_ENTERING_WORLD" and not started then
        started = true
        begin(arg == true)                                  -- a real login, not a /reload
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
    elseif event == "MAIL_INBOX_UPDATE" then
        if P.Inbox(whoami()) then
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
    elseif event == "AUCTION_HOUSE_CLOSED" then neutral = false
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then browse(false)
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then browse(true, arg) end
end)

