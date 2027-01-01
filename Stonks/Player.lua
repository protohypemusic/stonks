-- Everything about the player comes from their own game: bags, bank, mail, listings, recipes and what they paid.
-- It stays in their own saved file and is never sent anywhere. When TradeSkillMaster is installed its records fill in the
-- other characters and older purchases; they are only read, never changed.
local _, ns = ...
local P = {}
ns.Player = P
local now = GetServerTime or time
local db, tsm

function P.Name()
    local player, surname = UnitName("player")
    if player and surname and surname ~= "" then player = player .. " " .. surname end   -- WoW Forever returns the surname separately
    return player
end

-- Which auction house this character uses, as "A-horde". Players in WoW Forever are grouped by the rules they picked, so ask the
-- game for those; the realm's name is only a fallback. TSM files its records under the same labels.
function P.Realm()
    local rules, active = Enum and Enum.GameRule, C_GameRules and C_GameRules.IsGameRuleActive
    if rules and active and rules.PvPRuleset and rules.RPRuleset then
        if rules.HardcoreRuleset and active(rules.HardcoreRuleset) then return "Hardcore" end
        local role, pvp = active(rules.RPRuleset), active(rules.PvPRuleset)
        return role and pvp and "Roleplay PvP" or role and "Roleplay" or pvp and "PvP" or "Normal"
    end
    return GetRealmName()
end
local letters = {pvp="A", pve="B", rp="D", rppvp="E"}
P.Labels = {A="PvP", B="PvE", D="Roleplay", E="Roleplay PvP"}
function P.Set(realm)
    realm = (realm or ""):lower()
    local role = realm:find("role") or realm:find("rp")
    if realm:find("pvp") then return role and "E" or "A" end
    if role then return "D" end
    return (realm:find("pve") or realm:find("normal")) and "B" or nil
end
function P.House(settings)
    db = settings
    local side = UnitFactionGroup("player")
    if side ~= "Alliance" and side ~= "Horde" then return nil end
    local set = P.Set(P.Realm()) or letters[db.realm or ""]
    return set and set .. "-" .. side:lower() or nil, side, set
end

-- TSM's records for this realm and faction: {item: {name: count}} in bags, bank, mail and listed, gold, and purchases.
local function readTSM(side)
    local save, realm = TradeSkillMasterDB, P.Realm()
    local r = {bag={}, bank={}, mail={}, ah={}, gold={}, buys={}, last=0}
    if type(save) ~= "table" then return r end
    local kinds = {bagQuantity="bag", bankQuantity="bank", mailQuantity="mail", auctionQuantity="ah"}
    local function add(into, name, list)
        for item, n in pairs(list) do
            local id = tonumber(type(item) == "string" and item:match("^i:(%d+)$"))
            if id and type(n) == "number" and n > 0 then
                into[id] = into[id] or {}
                into[id][name] = (into[id][name] or 0) + n
            end
        end
    end
    for key, value in pairs(save) do
        if type(key) == "string" then
            local name, faction, where, what = key:match("^s@(.-) %- (%a+) %- (.-)@internalData@(%a+)$")
            if name and faction == side and where == realm then
                if kinds[what] and type(value) == "table" then add(r[kinds[what]], name, value)
                elseif what == "money" and type(value) == "number" then r.gold[name] = value end
            elseif key == "g@ @internalData@warbankQuantity" and type(value) == "table" then add(r.bank, "warbank", value)
            elseif key == "r@" .. realm .. "@internalData@csvBuys" and type(value) == "string" then
                for line in value:gmatch("[^\n]+") do
                    local id, n, each, t = line:match("^i:(%d+),%d+,(%d+),(%d+),[^,]*,[^,]*,(%d+),Auction")
                    if id then
                        id, t = tonumber(id), tonumber(t)
                        r.buys[id] = r.buys[id] or {}
                        table.insert(r.buys[id], {t=t, n=tonumber(n), each=tonumber(each)})
                        r.last = math.max(r.last, t)
                    end
                end
            end
        end
    end
    return r
end

function P.Init(settings, side)
    db = settings
    if side then
        local ok, found = pcall(readTSM, side)
        tsm = ok and found or nil
    end
    tsm = tsm or {bag={}, bank={}, mail={}, ah={}, gold={}, buys={}, last=0}
    local old = now() - 120 * 86400
    for j = #db.buys, 1, -1 do
        local b = db.buys[j]
        if type(b) ~= "table" or type(b.t) ~= "number" or b.t < old or j <= #db.buys - 1500 then table.remove(db.buys, j) end
    end
    P.Changed()
end

-- Purchases by item, newest first. TSM's list ends when the game last saved it; newer ones come from our own.
local bought = {}
function P.Changed()
    bought = {}
    for id, list in pairs(tsm.buys) do
        bought[id] = {}
        for _, b in ipairs(list) do table.insert(bought[id], b) end
    end
    for _, b in ipairs(db.buys) do
        if b.t > tsm.last and b.h == db.house then
            bought[b.id] = bought[b.id] or {}
            table.insert(bought[b.id], b)
        end
    end
    for _, list in pairs(bought) do table.sort(list, function(a, b) return a.t > b.t end) end
end
-- The average price of the newest ones, as many as are still held.
function P.Paid(id, held)
    local left, total, got = held, 0, 0
    for _, b in ipairs(bought[id] or {}) do
        if left <= 0 then break end
        local n = math.min(b.n, left)
        left, got, total = left - n, got + n, total + n * b.each
    end
    return got > 0 and total / got or nil
end

function P.Since(id)
    return bought[id] and bought[id][1] and bought[id][1].t or now()
end

-- What the other characters have of everything: {item: {name: {bag, bank, mail, listed}}}. Built once per login.
function P.Others(player, items)
    local all = {}
    local function put(id, name, slot, n)
        if name == player or n <= 0 then return end
        all[id] = all[id] or {}
        local a = all[id][name] or {0, 0, 0, 0}
        all[id][name] = a
        a[slot] = a[slot] + n
    end
    -- Our own count comes first: TSM's also holds soulbound things, which can never be sold. TSM fills in who we have not seen yet.
    local seen = {}
    for name, own in pairs(db.own) do
        if type(own) == "table" and own.h == db.house then
            seen[name] = true
            for slot = 1, 3 do
                for id, n in pairs(own[slot] or {}) do
                    local i = slot == 1 and not own.v and items and items[id]
                    -- before 0.8.10 a reagent bag in use was written down as one to sell; that lasts until the character logs in again
                    if i and i.z == 1 and (i.n or ""):find("Reagent Bag") then n = n - 1 end
                    put(id, name, slot, n)
                end
            end
            for id in pairs(db.listed[name] and db.listed[name].n or {}) do put(id, name, 4, P.Listed(name, id)) end
        end
    end
    for slot, kind in ipairs({"bag", "bank", "mail", "ah"}) do
        for id, names in pairs(tsm[kind]) do
            for name, n in pairs(names) do
                if not seen[name] or slot == 4 and not db.listed[name] then put(id, name, slot, n) end
            end
        end
    end
    return all
end
function P.Gold() return tsm.gold end
function P.Mail(player, id)
    local seen = db.mail[player]
    if seen then return seen[id] or 0 end
    return tsm.mail[id] and tsm.mail[id][player] or 0
end
function P.Listed(player, id)
    local seen = db.listed[player]
    if seen and seen.n then return now() - seen.t < 172800 and seen.n[id] or 0 end      -- no auction runs longer than two days
    return tsm.ah[id] and tsm.ah[id][player] or 0
end

local function t0(t) return now() - (t or 0) end           -- how long ago
-- The open mailbox: what is waiting in it, and what auctions won cost. A purchase is known by its item, price and expiry,
-- so the same mail is never counted twice. Sales that were not told when they happened come back as a list, once each, for the alert list.
function P.Inbox(player)
    if not player or not GetInboxNumItems or not GetInboxHeaderInfo then return false end
    local waiting, wins, sales = {}, {}, {}
    for j = 1, GetInboxNumItems() or 0 do
        local _, _, from, _, _, cod, daysLeft, itemCount = GetInboxHeaderInfo(j)
        local first, total = nil, 0
        if itemCount and itemCount > 0 and (cod or 0) == 0 then
            for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local _, id, _, n = GetInboxItem(j, a)
                if id and n and n > 0 then
                    waiting[id] = (waiting[id] or 0) + n
                    first = first or id
                    if id == first then total = total + n end
                end
            end
        end
        if GetInboxInvoiceInfo then
            local kind, name, _, bid, _, _, cut = GetInboxInvoiceInfo(j)
            if kind and type(from) == "string" and not (issecretvalue and issecretvalue(from)) then db.senders[from] = true end     -- what the auction house is called here
            if kind == "seller" and type(name) == "string" and bid and bid > 0 then
                sales[#sales+1] = {m=name:gsub("%s*%(%d+%)$", ""), b=bid, g=bid-(cut or 0), x=math.floor(now() + (daysLeft or 30) * 86400)}
            end
            if first and kind == "buyer" and bid and bid > 0 and total > 0 then
                wins[#wins+1] = {id=first, n=total, bid=bid, each=bid/total, x=math.floor(now() + (daysLeft or 30) * 86400)}
            end
        end
    end
    db.mail[player] = waiting
    P.Opened(player, "mail")
    local used, added = {}, false
    for _, w in ipairs(wins) do
        local known
        for j = #db.buys, math.max(1, #db.buys - 400), -1 do
            local b = db.buys[j]
            if not used[j] and b.who == player and b.id == w.id and b.bid == w.bid
                and b.x and math.abs(b.x - w.x) < 300 then known = j break end
        end
        if known then used[known] = true
        else
            w.who, w.h = player, db.house
            w.t = math.min(now(), w.x - 30 * 86400)         -- mail from the auction house keeps for 30 days
            db.buys[#db.buys+1] = w
            used[#db.buys] = true
            added = true
        end
    end
    if added then P.Changed() end
    return true, P.Sales(player, sales)
end
-- Unread letters from the auction house, as far as the game tells away from a mailbox: it only names the latest three senders.
-- Nil when it does not say.
function P.Letters()
    if not HasNewMail or not GetLatestThreeSenders then return nil end
    local some = HasNewMail()
    if issecretvalue and issecretvalue(some) then return nil end
    if not some then return 0 end
    local n = 0
    for _, from in pairs({GetLatestThreeSenders()}) do
        if issecretvalue and issecretvalue(from) then return nil end
        if type(from) == "string" and (db.senders[from] or from:find("Auction House", 1, true)) then n = n + 1 end
    end
    return n
end
-- A letter from the auction house came while this character was offline. What can it be? {sure, id, gold, text}, or nil when nothing was listed.
-- It is surely a sale when no listing can have run out yet and no gold of an earlier sale was still on its way.
function P.Away(player)
    local mine = type(db.listed[player]) == "table" and db.listed[player] or nil
    local t, over, earlier, n, only = now(), not mine, mine and mine.s and t0(mine.t) < 259200, 0, nil
    for _, x in ipairs(type(db.told[player]) == "table" and db.told[player] or {}) do
        if t0(x.t) < 259200 then earlier = true end
    end
    if mine then
        local soon = (mine.t or 0) + 43200                  -- the shortest auction runs twelve hours
        if mine.open and soon <= t then over = true end
        for _, e in pairs(mine.a or {}) do
            n, only = n + 1, e
            if (e[4] or soon) <= t then over = true end
        end
        if n == 0 and not mine.open and not earlier then return nil end
    end
    if earlier then return {text="Gold from something you sold, or a new sale."} end
    if over then return {text="Something sold while you were away, or ran out and came back to you."} end
    if n ~= 1 or mine.open then return {sure=true, text=n > 1 and not mine.open and "At least one of your " .. n .. " listings sold while you were away." or "It sold while you were away."} end
    return {sure=true, id=only[1], gold=only[2] == 1 and (only[3] or 0) > 0 and only[3] * 0.95 or nil, text="It sold while you were away."}
end
-- A sale was told the moment it happened, so its mail is no news any more.
function P.Told(player, name)
    local list = type(db.told[player]) == "table" and db.told[player] or {}
    db.told[player] = list
    list[#list+1] = {m=name, t=now()}
    if #list > 200 then table.remove(list, 1) end
end
function P.Sales(player, sales)
    local old, fresh, used, kept = db.sold[player], {}, {}, {}
    if #sales == 0 then
        if (GetInboxNumItems() or 0) > 0 then db.sold[player] = old or {} end      -- an empty box may just not be loaded yet
        return nil
    end
    for _, o in ipairs(old or {}) do if o.x > now() then kept[#kept+1] = o end end
    local known, told = #kept, type(db.told[player]) == "table" and db.told[player] or {}
    for _, s in ipairs(sales) do
        local seen
        for j = 1, known do
            local o = kept[j]
            if not used[j] and o.m == s.m and o.b == s.b and math.abs(o.x - s.x) < 300 then seen, used[j] = true, true break end
        end
        if not seen then
            kept[#kept+1] = {m=s.m, b=s.b, x=s.x}
            for j, x in ipairs(told) do
                if x.m == s.m and now() - x.t < 259200 then seen = table.remove(told, j) break end
            end
            if not seen and old then fresh[#fresh+1] = {name=s.m, n=1, gold=s.g} end
        end
    end
    while #kept > 400 do table.remove(kept, 1) end
    db.sold[player] = kept                                  -- the first time there is nothing to compare with, so old mail is only remembered
    return #fresh > 0 and fresh or nil
end

-- The recipes this character knows, read while their own profession window is open.
-- What this character still has to open once: the bank, the mailbox and each crafting profession. Nil when all is done.
function P.Opened(player, what)
    if not player then return end
    if type(db.opened[player]) ~= "table" then db.opened[player] = {} end
    db.opened[player][what] = true
end
local crafts
function P.Todo(player)
    if not player then return nil end
    local seen = type(db.opened[player]) == "table" and db.opened[player] or {}
    local list = {{"Open your bank", seen.bank or db.bankbound[player] ~= nil}, {"Open your mailbox", seen.mail or db.mail[player] ~= nil}}
    if GetProfessions and GetProfessionInfo and C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        local known, odd, mine, left, any = {}, false, {}, nil, false
        if not crafts then                                  -- gathering and fishing have no recipes to read
            crafts = {}
            for _, fact in pairs(ns.Facts.craft) do crafts[tonumber(fact:match("^%d+"))] = true end
            for _, line in ipairs({182, 356, 393}) do crafts[line] = nil end      -- herbalism, fishing, skinning
        end
        for id in pairs(type(db.recipes[player]) == "table" and db.recipes[player] or {}) do
            local fact = ns.Facts.craft[id]
            if fact then known[tonumber(fact:match("^%d+"))] = true end
        end
        local all = {GetProfessions()}
        for j = 1, 6 do
            local name, _, _, _, _, _, line = nil, nil, nil, nil, nil, nil, nil
            if all[j] then name, _, _, _, _, _, line = GetProfessionInfo(all[j]) end
            if name and line then
                mine[line] = true
                if crafts[line] then
                    any = true
                    if not known[line] and not seen[line] then left = left or name end
                end
            end
        end
        for what in pairs(seen) do odd = odd or type(what) == "number" and crafts[what] and not mine[what] end
        if any then list[3] = {left and not odd and "Open " .. left or "Professions", not left or odd} end      -- odd: the game numbers them another way, so don't keep asking
    end
    for _, item in ipairs(list) do if not item[2] then return list end end
    return nil
end
function P.Recipes(player)
    local T = C_TradeSkillUI
    if not player or not T or not T.GetAllRecipeIDs or not T.GetRecipeInfo or not T.GetBaseProfessionInfo then return false end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() or T.IsTradeSkillGuild and T.IsTradeSkillGuild()
        or T.IsNPCCrafting and T.IsNPCCrafting() then return false end
    local base = T.GetBaseProfessionInfo()
    local line = base and base.professionID
    if line then P.Opened(player, line) end
    local ids = T.GetAllRecipeIDs()
    if not line or type(ids) ~= "table" or #ids == 0 then return false end
    local mine = type(db.recipes[player]) == "table" and db.recipes[player] or {}
    local found = {}
    for _, id in ipairs(ids) do
        local fact = ns.Facts.craft[id]
        if fact and tonumber(fact:match("^%d+")) == line then
            local info = T.GetRecipeInfo(id)
            if info and info.learned then
                local plan = T.GetRecipeSchematic and T.GetRecipeSchematic(id, false)
                found[id] = plan and plan.quantityMin and plan.quantityMin > 0 and plan.quantityMin or 1
            end
        end
    end
    if not next(found) then return false end
    for id in pairs(mine) do                                -- replace this profession, keep the others
        local fact = ns.Facts.craft[id]
        if not fact or tonumber(fact:match("^%d+")) == line then mine[id] = nil end
    end
    for id, n in pairs(found) do mine[id] = n end
    db.recipes[player] = mine
    return true
end
