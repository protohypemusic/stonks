local addon, ns = ...
local L, UI = ns.Logic, {}
ns.UI = UI
local MEDIA = "Interface\\AddOns\\" .. addon .. "\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local db, bar, clip, belt, window, age, summary, headings, empty, note, thumb, toast, quote, picker, menu, footer, options, gauge, scanner, beacon, bell, clearer
local tabs, rows, pool, bars, lists = {}, {}, {}, {}, {{},{},{},{},{}}
local totals, people, profiles, traders = {}, {}, {}, {}
local wide, me, buyer, tape = {}, nil, nil, {}
local selected, offset, distance, span, picked = 1, 0, 0, 0, nil
local queue, timer, combat, whose, realms, notice, todo, search = {}, nil, false, nil, nil, nil, nil, nil
local arrived                                               -- the card that says a new version is live
local now = GetServerTime or time

-- Colors by name. A skin swaps the ones that set the mood; green, red and amber always mean the same thing.
local C = {white="ffffff", green="35d67f", red="ff6464", amber="ffc23d", ink="04102c"}
local SKINS = {
    {name="Wall Street", text="dfe8fb", dim="9fb3dc", navy="050f2b", panel="0a1a44", row="0c2152", accent="1c5be0", rest="294a8f",
        head="1746ad", foot="0a1f58", strip="0f2a68", pop="12357f", logo="2a6cf5", glow="73a6ff", rise="0d4a4a", fall="4a1f45"},
    {name="After Hours", text="e6e8ec", dim="a3a9b5", navy="0d0f13", panel="171a20", row="1d2128", accent="5a6880", rest="3a4250",
        head="3a4250", foot="171a20", strip="22262e", pop="2b303a", logo="65748e", glow="b4c0d6", rise="14382a", fall="452226"},
    {name="Horde", text="f6e3e0", dim="d0a39d", navy="1a0506", panel="2b0a0c", row="380f11", accent="b0271f", rest="6d2a27",
        head="8f1f19", foot="3a0c0c", strip="4a1212", pop="5e1816", logo="c93a2f", glow="ff9c8c", rise="24401f", fall="6a1a1c"},
    {name="Goblin", text="e2f5e6", dim="9ccaa9", navy="04150c", panel="082616", row="0b321d", accent="147a45", rest="28593c",
        head="11683b", foot="08301c", strip="0c3f25", pop="10502f", logo="17834a", glow="8cf0b4", rise="0f5a35", fall="4d2a2c"},
    {name="Booty Bay", text="f8ecd6", dim="d3b98c", navy="170f05", panel="271a09", row="33220c", accent="8c5d0e", rest="664a1d",
        head="7d540f", foot="33210a", strip="443010", pop="553c14", logo="996810", glow="ffd98c", rise="2c4a1f", fall="5e2a1a"}
}
local painted = {}                                          -- what to repaint when the skin changes
local W, H, TOP, QH, ROW = 700, 0, 114, 116, 24
local TABS = TOP + QH
local BODY = TABS + 28 + 24
local deck, lines, tall, scrolls = nil, 10, 240, 0              -- what clips the rows, how many are drawn, how high they may stand, how far they scroll
local live, runs, mover, easing = {}, {}, nil, false            -- sizes on screen right now, and the ones on their way
-- Glides a size to its new value. Without a button press, or while nobody can see it, it is simply set.
local function glide(key,to,seen,apply)
    if not easing or not seen or not live[key] then
        runs[key] = nil
        if live[key] ~= to then
            live[key] = to
            apply(to)
        end
    elseif live[key] ~= to or runs[key] then
        runs[key] = {from=live[key],to=to,t=0,apply=apply}
        mover:Show()
    end
end
local function step(_,elapsed)
    for key,r in pairs(runs) do
        r.t = math.min(1,r.t + math.min(elapsed,0.05)/0.2)
        live[key] = r.t == 1 and r.to or r.from + (r.to-r.from)*(1-(1-r.t)^3)
        if r.t == 1 then runs[key] = nil end
        r.apply(live[key])
    end
    if not next(runs) then
        mover:Hide()
        UI.Anchor()
    end
end

local function rgb(hex)
    return tonumber(hex:sub(1,2),16)/255, tonumber(hex:sub(3,4),16)/255, tonumber(hex:sub(5,6),16)/255
end
local function tint(hex, text) return "|cff" .. hex .. text .. "|r" end
local function money(n) return n and L.Money(n) or "-" end
local function change(i)
    local x = L.Versus(i)
    if not x then return tint(C.dim,"-") end
    local n = math.floor(math.abs(x)*100+0.5)
    if n < 10 then return tint(C.dim,"usual") end
    return tint(x > 0 and C.amber or C.green, (n > 300 and "300%+" or n .. "%") .. (x > 0 and " over" or " under"))
end
-- For a card the last three days say more than what was usual, as they climb and crash with the Faire.
local function lately(i)
    if i.k ~= "card" or not i.up then return change(i) end
    local n = math.floor(math.abs(i.up)*100+0.5)
    if n < 8 then return tint(C.dim,"steady") end
    return tint(i.up > 0 and C.green or C.red,(i.up > 0 and "up " or "down ") .. n .. "%")
end
local function gain(n)
    if not n then return tint(C.dim,"-") end
    return tint(n < 0 and C.red or C.green, (n > 0 and "+" or "") .. money(n))
end

local function danger(i)
    local tag = L.Risk(i)
    return tag and tint(tag == "Safe" and C.green or tag == "Riskier" and C.amber or C.red,tag) or ""
end

local ours = {}                                             -- our own windows
local function box(parent, x, y, w, h, kind, name)
    local f = CreateFrame(kind or "Frame", name, parent)
    if parent == UIParent then ours[f] = true end
    f:SetSize(w,h)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x,-y)
    return f
end
-- Keeps this far from the right edge, and as wide as the window less this much, when the window is resized.
local function right(f,parent,x,y)
    f:ClearAllPoints()
    f:SetPoint("TOPRIGHT",parent,"TOPRIGHT",-x,-y)
    return f
end
local function stretch(f,less)
    wide[#wide+1] = {f,less}
    return f
end
local function paintWith(fn)
    painted[#painted+1] = fn
    fn()
end
local function fill(f, name, alpha, layer)
    local tex = f:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetAllPoints()
    tex:SetTexture(WHITE)
    paintWith(function()
        local r,g,b = rgb(C[name])
        tex:SetVertexColor(r,g,b,alpha or 1)
    end)
    return tex
end
local function glow(f, alpha)                               -- lights up under the mouse
    return fill(f,"glow",alpha,"HIGHLIGHT")
end
local function gradient(tex, top, bottom)
    local r,g,b = rgb(top)
    local r2,g2,b2 = rgb(bottom)
    tex:SetVertexColor(1,1,1,1)
    tex:SetGradient("VERTICAL",CreateColor(r2,g2,b2,1),CreateColor(r,g,b,1))
end
local function shade(f, top, bottom)
    local tex = fill(f,top)
    paintWith(function() gradient(tex,C[top],C[bottom]) end)
    return tex
end
local backs = {}                                            -- what the Background setting makes see-through
local function back(tex) backs[#backs+1] = tex end
local function label(f,x,y,w,h,size,weight,align,name)
    local s = f:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    if not s:SetFont(MEDIA .. "FiraSans-" .. (weight or "Medium") .. ".ttf",size or 12,"") then
        s:SetFont(STANDARD_TEXT_FONT,size or 12,"")
    end
    s:SetPoint("TOPLEFT",x,-y)
    s:SetSize(w,h)
    paintWith(function() s:SetTextColor(rgb(C[name or "text"])) end)
    s:SetJustifyH(align or "LEFT")
    s:SetWordWrap(false)
    return s
end
-- The solid BUY / SELL / HOLD block. HOLD stays quiet: nothing to do.
local function badge(parent,x,y,w,h,size)
    local f = box(parent,x,y,w,h)
    f.bg = fill(f,"rest")
    f.text = label(f,0,0,w,h,size,"SemiBold","CENTER")
    return f
end
local function setBadge(f,sig)
    local hot = (sig == "BUY" or sig == "SOLD") and C.green or sig == "SELL" and C.red
    f.bg:SetVertexColor(rgb(hot or sig == "LISTED" and C.accent or C.rest))
    f.text:SetTextColor(rgb(hot and C.ink or C.text))
    f.text:SetText(sig)
end

local function place(f,key)
    f:ClearAllPoints()
    local p = db.pos[key]
    if p then f:SetPoint(p[1],UIParent,p[2],p[3],p[4])
    elseif key == "ticker" then
        local s = type(db.spot) == "table" and db.spot or nil      -- the free spot it found itself, see aside
        f:SetPoint("TOP",UIParent,"TOP",s and s[1] or 0,s and -s[2] or -12)
    elseif key == "options" then f:SetPoint("TOPLEFT",window,"TOPRIGHT",8,0)      -- beside the window; the screen edge pushes it back in
    else f:SetPoint("CENTER") end
end
local function save(f,key)
    local a,_,b,x,y = f:GetPoint()
    db.pos[key] = {a,b,x,y}
end
local function drag(handle, f, key)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart",function()
        if key ~= "ticker" or not db.lock or IsShiftKeyDown() then
            f.moving = true
            f:StartMoving()
        end
    end)
    handle:SetScript("OnDragStop",function()
        if not f.moving then return end
        f:StopMovingOrSizing()
        f.moving = false
        save(f,key)
        if key ~= "toast" then UI.Anchor() end
        if f.stale then UI.Tape() end
    end)
end
local function panel(f,key)
    f.back = fill(f,"navy")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    place(f,key)
    drag(f,f,key)
end

local function entry(parent,x,y,w,h)
    local f = box(parent,x,y,w,h,"Button")
    f.icon = f:CreateTexture(nil,"ARTWORK")
    f.icon:SetSize(18,18)
    f.icon:SetTexCoord(0.07,0.93,0.07,0.93)
    glow(f,0.14)
    return f
end
local function setIcon(tex,id)
    if not id then tex:SetTexture(nil) return end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not icon and instant then icon = select(5,instant(id)) end
    tex:SetTexture(icon)
end
local function bind(f,r)
    f.row = r
    setIcon(f.icon,r.id)
    f:Show()
end

-- "bank" or "mail" when none of it is in anyone's bags, so nobody walks to the auction house empty-handed.
local function whereabouts(r)
    local bag, bank, mail = 0, 0, 0
    for _,p in pairs(r.places or {}) do bag, bank, mail = bag+p[1], bank+p[2], mail+p[3] end
    return bag == 0 and (bank > 0 and "bank" or mail > 0 and "mail") or nil
end
local function reason(r)
    local spot = whereabouts(r)
    local bags, bank = 0, 0
    for _,p in pairs(r.places or {}) do bags, bank = bags+p[1], bank+p[2] end
    local split = r.sig == "SELL" and bags > 0 and bank > 0 and ". " .. bank .. " of them in the bank" or ""
    return r.reason .. split .. (r.held ~= "" and not r.worn and (r.held == "Warband bank" and ". In the " or spot and ". In the " .. spot .. " of " or "  -  on ") .. r.held or "")
end

-- The quote box: one item, big, with its last 30 days.
local CW, CH = 262, 62
-- The mouse is on the chart: the line above it shows that day's date and price, and the other days step back. No pop-up.
local function probe()
    local days, j = quote.h, nil
    if days and quote.plot:IsMouseOver() then
        local x = GetCursorPosition() / quote.plot:GetEffectiveScale() - quote.plot:GetLeft()
        j = math.max(1,math.min(quote.n,math.floor(x / (CW/quote.n)) + 1))
    end
    if j == quote.at then return end
    quote.at = j
    for k,b in ipairs(bars) do
        b.body:SetAlpha(j and k ~= j and 0.45 or 1)
        b.cap:SetAlpha(j and k ~= j and 0.45 or 1)
    end
    if not days then return end
    local v = j and days[#days-quote.n+j]
    quote.days:SetText(j and tint(C.white,ns.Date(quote.n-j)) or quote.title)
    quote.range:SetText(j and (v and v > 0 and "Price " .. tint(C.white,money(v)) or "None listed") or quote.ends)
end
local function chart(id)
    local h, lo, hi, first, last = ns.History(id), nil, nil, nil, nil
    if type(h) == "table" then
        for j=1,#h do
            local v = h[j]
            if type(v) == "number" and v > 0 then
                lo, hi = math.min(lo or v,v), math.max(hi or v,v)
                first, last = first or v, v
            end
        end
    end
    local ok = first ~= nil and #h > 1
    quote.nochart:SetShown(not ok)
    quote.ends = ok and ("Low " .. tint(C.white,money(lo)) .. "   High " .. tint(C.white,money(hi))) or ""
    quote.title = ok and ("Price, " .. #h .. " days") or ""
    quote.range:SetText(quote.ends)
    quote.days:SetText(quote.title)
    local n = ok and math.min(#h,30) or 0
    quote.h, quote.n, quote.at = ok and h or nil, n, 0      -- 0: drawn again, so look where the mouse is again
    local step = n > 0 and CW/n or 0
    local cap, foot = C.green, C.rise
    if ok and last < first then cap, foot = C.red, C.fall end
    for j,b in ipairs(bars) do
        local v = j <= n and h[#h-n+j]
        local show = type(v) == "number" and v > 0
        b.body:SetShown(show)
        b.cap:SetShown(show)
        if show then
            local top = 6 + (hi > lo and (v-lo)/(hi-lo) or 0.5)*(CH-8)
            b.body:ClearAllPoints()
            b.body:SetPoint("BOTTOMLEFT",quote.plot,"BOTTOMLEFT",(j-1)*step,0)
            b.body:SetSize(step,top)
            gradient(b.body,foot,C.panel)
            b.cap:ClearAllPoints()
            b.cap:SetPoint("BOTTOMLEFT",quote.plot,"BOTTOMLEFT",(j-1)*step,top)
            b.cap:SetSize(step,2)
            b.cap:SetVertexColor(rgb(cap))
        end
    end
    probe()
end
local function showQuote(r)
    quote.body:SetShown(r ~= nil)
    if not r then return end
    local i = r.i
    picked = r.id
    setIcon(quote.icon,r.id)
    quote.name:SetText(i.n)
    quote.reason:SetText(reason(r))
    setBadge(quote.sig,r.sig)
    quote.price:SetText(money(i.p))
    quote.change:ClearAllPoints()
    quote.change:SetPoint("TOPLEFT",quote.body,"TOPLEFT",24+math.ceil(quote.price:GetStringWidth()),-59)
    local x = L.Versus(i)
    local live = i.at and tint(C.dim,"   seen at " .. date("%H:%M",i.at)) or ""
    if i.k == "card" and i.up then quote.change:SetText(lately(i) .. tint(C.dim," in 3 days") .. live)
    else quote.change:SetText((x and (math.abs(x) < 0.095 and tint(C.dim,"about its usual price") or change(i) .. tint(C.dim," its usual price")) or "") .. live) end
    local own = r.owned .. (r.up > 0 and r.up < r.owned and " (" .. r.up .. " listed)" or "")
    local function pair(k,v) return tint(C.dim,k .. " ") .. v .. "   " end
    if r.stats then
        local text = ""
        for _,s in ipairs(r.stats) do text = text .. pair(s[1],s[2]) end
        quote.stats:SetText(text)
    elseif i.most and r.owned == 0 then
        quote.stats:SetText(pair("Strong buy",money(i.strong)) .. pair("Most to pay",money(i.most)) .. (i.sold and pair("Has sold for",money(i.sold) .. "+") or ""))
    elseif r.owned > 0 and i.c then
        quote.stats:SetText(pair("Own",own) .. pair("Paid",money(i.c)) ..
            pair("Break even",money(L.BreakEven(i.c))) .. pair("Profit",gain(r.profit)))
    else
        quote.stats:SetText((r.owned > 0 and pair("Own",own) or "") .. (i.writ and "" or pair("Buy under",money(i.b))) ..
            pair("Relist up to",money(i.r)) .. pair("Usual",money(i.t)))
    end
    chart(r.id)
end
local function buildQuote()
    quote = stretch(box(window,0,TOP,W,QH),0)
    back(fill(quote,"panel"))
    quote.body = stretch(box(quote,0,0,W,QH),0)
    local b = quote.body
    quote.icon = b:CreateTexture(nil,"ARTWORK")
    quote.icon:SetSize(34,34)
    quote.icon:SetPoint("TOPLEFT",14,-12)
    quote.icon:SetTexCoord(0.07,0.93,0.07,0.93)
    quote.name = stretch(label(b,58,9,290,22,17,"SemiBold",nil,"white"),410)
    quote.reason = stretch(label(b,58,30,346,18,12,"Medium",nil,"dim"),354)
    quote.sig = right(badge(b,0,0,56,18,12),b,296,10)
    quote.price = label(b,14,52,0,32,26,"SemiBold",nil,"white")
    quote.change = label(b,120,59,0,20,14,"SemiBold")
    quote.stats = stretch(label(b,14,88,400,18,12),300)
    quote.plot = right(box(b,0,0,CW,CH+2),b,14,30)
    quote.days = right(label(b,0,0,CW,16,12,"Medium",nil,"dim"),b,14,10)
    quote.range = right(label(b,0,0,CW,16,12,"Medium","RIGHT","dim"),b,14,10)
    quote.nochart = label(quote.plot,0,20,CW,20,12,"Medium","CENTER","dim")
    quote.nochart:SetText("No price chart for this item yet")
    quote.plot:SetScript("OnUpdate",probe)
    local base = fill(box(quote.plot,0,CH+2,CW,1),"rest")
    base:SetAlpha(0.9)
    for j=1,30 do
        local body = quote.plot:CreateTexture(nil,"BACKGROUND")
        local cap = quote.plot:CreateTexture(nil,"ARTWORK")
        body:SetTexture(WHITE)
        cap:SetTexture(WHITE)
        bars[j] = {body=body,cap=cap}
    end
end

local titles = {"Portfolio","Buy","Market","Earn","Cards","Auction"}
local spots = {1,3,5,6,4,2}                                    -- where each tab stands in the row
local columns = {
    {{"Signal",60},{"Item",200},{"Held by",98,true},{"Qty",42},{"Cheapest",90},{"Vs usual",80},{"Profit",98}},
    {{"Signal",60},{"Item",182},{"Risk",100,true},{"Cheapest",82},{"How many",68},{"Costs",84},{"Could make",92}},
    {{"Signal",60},{"Item",236},{"Cheapest",96},{"Vs usual",88},{"Usual",96},{"Past dips",92}},
    {{"Way",60},{"Item",206},{"Cheapest",84},{"Sells a day",84},{"How many",74},{"Costs",68},{"Could make",92}},
    {{"Signal",60},{"Item",196},{"Cheapest",88},{"3 days",74},{"Listed",118},{"Doing",132}},
    {{"Signal",60},{"Item",196},{"Pay up to",84},{"How many",68},{"Costs",84},{"Relist at",84},{"Could make",92}},
    {{"Signal",60},{"Item",196},{"What happened",336,true},{"When",76}}
}
-- The Cards tab on a realm where it is known what the cards are worth.
local trends, worths = columns[5], {{"Signal",60},{"Item",168},{"Cheapest",80},{"Strong buy",78},{"Most to pay",86},{"Confidence",86},{"Doing",110}}
local function width(j,col) return col[2] + (j == 2 and W-700 or 0) end      -- a wider window gives the room to the names
-- What each heading sorts by. Text starts A to Z, numbers start biggest first.
local rank = {SELL=1,BUY=2,HOLD=3,LISTED=4,EQUIPPED=5,WAIT=6}
local sorts = {
    Signal=function(r) return rank[r.sig] end,
    Item=function(r) return r.i.n:lower() end,
    ["Held by"]=function(r) return r.held:lower() end,
    Qty=function(r) return r.owned end,
    Cheapest=function(r) return r.i.p end,
    ["Vs usual"]=function(r) return L.Versus(r.i) end,
    Profit=function(r) return r.profit end,
    ["Buy under"]=function(r) return r.i.b end,
    Way=function(r) return r.sig end,
    Risk=function(r) return r.sig == "BUY" and select(3,L.Risk(r.i)) or nil end,
    ["How many"]=function(r) return r.n end,
    Costs=function(r) return r.cost end,
    ["Pay up to"]=function(r) return r.top end,
    ["Relist at"]=function(r) return r.relist end,
    ["Could make"]=function(r) return r.could end,
    ["Sells a day"]=function(r) return r.i.f end,
    Usual=function(r) return r.i.t end,
    ["3 days"]=function(r) return r.i.up end,
    Listed=function(r) return r.i.q end,
    Doing=function(r) return r.i.doing end,
    ["Strong buy"]=function(r) return r.i.strong end,
    ["Most to pay"]=function(r) return r.i.most end,
    Confidence=function(r) return r.i.sure end,
    ["Past dips"]=function(r) return r.i.won and r.i.won/(r.i.won+r.i.lost) end
}
local function textual(name) return name == "Signal" or name == "Way" or name == "Risk" or name == "Item" or name == "Held by" or name == "Doing" end
local shown, buyNote = {}
local function trading() return selected == 2 or selected == 4 end          -- these two tabs are about one character's gold
-- What is cheap at the auction house right now, for the character being played.
local function dealing()
    local list = {}
    for id,d in pairs((ns.Deals())) do
        local top = math.ceil(d.top/100)*100
        list[#list+1] = {id=id,i=d.i,owned=0,up=0,value=0,holders={},listed={},places={},held="",sig="BUY",ts=d.t,live=true,
            n=d.n,cost=d.cost,could=d.could,top=top,relist=d.relist,
            reason="Pay up to " .. L.Money(top) .. " each. Relist at " .. L.Money(d.relist) .. (d.i.fl and ". Many listed, be quick" or d.i.rare and ". A gamble, sells slowly" or ""),
            stats={{"Buy",d.n .. " for " .. money(d.cost)},{"Could make",gain(d.could)}}}
    end
    table.sort(list,function(a,b)
        if a.could ~= b.could then return a.could > b.could end
        return a.id < b.id
    end)
    return list
end
-- The buys that suit one character's gold, most profitable first. Watched items that are not a buy yet follow.
local function fitted()
    local p = profiles[buyer]
    local gold = db.fit and p and p.g or nil
    local least = L.Bar(gold,db.least)
    local buys, rest = {}, {}
    local deals, who = ns.Deals()
    if buyer ~= who then deals = {} end
    for _,r in ipairs(lists[2]) do if not deals[r.id] then
        local i = r.i
        local n = L.Fit(i,gold,db.share)
        local buy = r.sig == "BUY" or r.deal
        local fine = buy and n >= 1 and not L.TooBig(i,n) and (L.Worth(i,n) >= least or r.mine)
        if n >= 1 and (not buy or L.Dares(i,db.risk)) and (not r.deal or fine or r.watched and (i.k ~= "card" or r.mine)) then
            local copy = L.Copy(r)
            if fine then
                if r.deal then copy.sig, copy.reason = "BUY", r.deal end
                copy.n, copy.cost, copy.could = n, n*i.p, L.Worth(i,n)
                copy.stats = {{"Buy",n .. " for " .. money(copy.cost)},{"Could make",gain(copy.could)}}
                if L.Risk(i) then copy.stats[3] = {"Risk",danger(i)} end
                if i.k == "card" then copy.stats[4] = {"In","5 days"} end
                buys[#buys+1] = copy
            elseif r.sig ~= "BUY" then rest[#rest+1] = copy end
        end
    end end
    table.sort(buys,L.Better)                               -- safest first, then the most gold
    for j = #buys, 41, -1 do buys[j] = nil end
    if #buys == 0 then buyNote = "Nothing worth buying" .. (gold and " with " .. money(gold) or "") .. " right now. These show the price to wait for."
    elseif db.least > 0 and least < db.least then buyNote = "Little gold, so tips from " .. money(least) .. " show too. Check the next listing is 15% higher."
    else buyNote = nil end
    for _,r in ipairs(rest) do buys[#buys+1] = r end
    return buys
end
local function earning()
    local p = profiles[buyer]
    local list = p and ns.Earn(p) or {}
    for _,r in ipairs(list) do
        r.ts = UI.ts
        r.stats = {{r.sig == "HUNT" and "About" or "Make",r.n .. (r.sig == "HUNT" and " from 60 kills" or r.sig == "VENDOR" and " bought" or r.sig == "GATHER" and " gathered" or " crafted")},
            {"Costs",r.cost > 0 and money(r.cost) or "nothing"},{"Could make",gain(r.could)}}
        if r.sig == "GATHER" or r.sig == "VENDOR" then r.stats[1][1] = "For" end
    end
    return list
end
local function arrange()
    if selected == 2 then lists.fit = fitted() elseif selected == 6 then lists[6] = dealing() elseif selected == 7 then lists[7] = ns.News() elseif selected == 4 then lists[4] = earning() end
    local list, by = selected == 2 and lists.fit or lists[selected], db.sort[selected]
    local wanted = selected == 3 and strtrim(search:GetText() or "") or ""
    if #wanted > 1 then list = ns.Find(wanted) end
    if selected == 1 and db.who ~= "" and totals[db.who] then       -- one character's share of each item
        local mine = {}
        for _,r in ipairs(list) do
            local n = r.holders[db.who]
            if n then
                local copy = {}
                for k,v in pairs(r) do copy[k] = v end
                copy.up = r.listed[db.who] or 0
                copy.places = {[db.who]=r.places and r.places[db.who]}
                if copy.up == n and n > 0 then copy.sig, copy.reason = "LISTED", "Up on the auction house" end
                copy.owned, copy.value, copy.profit = n, L.Fair(r.i)*n, r.profit and L.Profit(r.i,n)
                mine[#mine+1] = copy
            end
        end
        list = mine
    end
    local key
    for _,col in ipairs(columns[selected]) do               -- a saved sort may name a column this tab no longer has
        if type(by) == "table" and by.key == col[1] then key = sorts[by.key] end
    end
    if not key then shown = list return end
    local order, value = {}, {}
    shown = {}
    for j,r in ipairs(list) do
        shown[j], order[r], value[r] = r, j, key(r)
    end
    table.sort(shown,function(a,b)
        local x,y = value[a], value[b]
        if x ~= y then
            if x == nil then return false end               -- blanks stay at the bottom either way
            if y == nil then return true end
            if by.down then return x > y end
            return x < y
        end
        return order[a] < order[b]
    end)
end
local blanks = {"Nothing here worth listing.",
    "Nothing worth buying right now. Settings, Buying, sets the smallest profit to show.", "No item with that name in the prices.",
    "Nothing found yet. Open your profession windows once, so Stonks learns your recipes.",
    "No card prices yet.","Things listed far under their usual price show up here.",
    "No alerts yet. When Stonks tells you something, you can read it back here."}
local notes = {[2]="First check the next cheapest listing is at least 15% higher. Use a big city's auction house.",
    [3]="Under usual is cheap, over usual is pricey. Past dips: how often it bounced back within a week.",
    [5]="",
    [4]="Could make: 40 gathered, 60 kills or up to 10 made or bought, sold just under today's cheapest."}
local function cells(f, header)
    f.cells = {}
    for j=1,7 do f.cells[j] = label(f,0,0,1,ROW,header and 12 or 13) end
    if not header then
        f.icon:SetPoint("LEFT",60,0)
        f.sig = badge(f,0,4,54,16,10)
    end
end
local function ago(t)
    local s = math.max(0,now()-(t or 0))
    return s < 90 and "just now" or s < 5400 and math.floor(s/60+0.5) .. " min" or s < 129600 and math.floor(s/3600+0.5) .. " h" or math.floor(s/86400+0.5) .. " days"
end
local function paint(f,r)
    local x, values = 0, nil
    if r then
        bind(f,r)
        f.icon:Show()
        setBadge(f.sig,r.sig)
        f.mark:SetShown(r.id == picked)
        local i = r.i
        local spot = selected == 1 and whereabouts(r)
        values = {"",tint(C.white,i.n) .. (spot and tint(C.dim,"  " .. spot) or ""),money(i.p)}
        if selected == 1 then
            values[3],values[4],values[5],values[6],values[7] = r.held,r.owned,money(i.p),change(i),gain(r.profit)
        elseif selected == 2 then
            values[3],values[4],values[5],values[6],values[7] = r.sig == "BUY" and danger(i) or i.b and tint(C.dim,"under " .. money(i.b)) or "",money(i.p),r.n or "-",money(r.cost),gain(r.could)
        elseif selected == 4 then
            values[4],values[5],values[6],values[7] = i.f or "-",r.n,r.cost > 0 and money(r.cost) or tint(C.green,"Free"),gain(r.could)
        elseif selected == 7 then
            f.icon:SetShown(r.id ~= nil)
            f.mark:Hide()
            values[3],values[4] = tint(r.news.seen and C.dim or C.text,r.reason),tint(C.dim,ago(r.ts))
        elseif selected == 6 then
            values[3],values[4],values[5],values[6],values[7] = money(r.top),r.n,money(r.cost),money(r.relist),gain(r.could)
        elseif selected == 5 and columns[5] == worths then
            values[4],values[5] = money(i.strong),money(i.most or i.ok and i.b)
            values[6] = i.trust and tint(i.sure == 3 and C.green or i.sure == 2 and C.amber or C.dim,i.trust) or tint(C.dim,"-")
            values[7] = tint(r.sig == "BUY" and C.green or i.doing == "Just jumped" and C.red or (i.doing == "More listed" or i.doing == "Close" or i.doing == "Slow to sell") and C.amber or C.dim,i.doing or "-")
        elseif selected == 5 then
            local n = i.up and math.floor(math.abs(i.up)*100+0.5)
            values[4] = not n and tint(C.dim,"-") or n < 8 and tint(C.dim,"steady") or tint(i.up > 0 and C.green or C.red,(i.up > 0 and "+" or "-") .. n .. "%")
            values[5] = (i.q or 0) .. (i.qn and tint(C.dim," (usual " .. math.floor(i.qn+0.5) .. ")") or "")
            values[6] = tint(r.sig == "BUY" and C.green or i.doing == "Just jumped" and C.red or (i.doing == "More listed" or i.doing == "Slow to sell") and C.amber or C.dim,i.doing or "-")
        else
            values[4],values[5] = change(i),money(i.t)
            values[6] = i.won and tint(i.bad and C.red or C.text,i.won .. " of " .. i.won+i.lost) or tint(C.dim,"-")
        end
    end
    for j=#columns[selected]+1,7 do f.cells[j]:Hide() end
    for j,col in ipairs(columns[selected]) do
        local s = f.cells[j]
        local pad = j == 2 and 26 or 0
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT",x+pad,0)
        s:SetWidth(width(j,col)-pad-4)
        s:SetJustifyH(j > 2 and not col[3] and "RIGHT" or "LEFT")
        s:SetText(values and values[j] or tint(C.dim,col[1]))
        s:Show()
        x = x + width(j,col)
    end
end
local function totalUp()
    local sum = totals[db.who] or totals[""]
    if not sum then return end
    summary:SetText(money(sum.value))
    if not trading() then picker.text:SetText(totals[db.who] and db.who ~= "" and L.First(db.who) or "All characters")
    elseif buyer and profiles[buyer] then picker.text:SetText(L.First(buyer) .. ", " .. money(profiles[buyer].g)) end
end
-- The rows stop above the line of text at the bottom, and the scroll mark follows the height.
local function trim()
    local room = tall - (note:IsShown() and ROW or 0)
    deck:SetHeight(room)
    thumb:SetShown(scrolls > 0)
    if scrolls > 0 then
        local top = selected == 6 and ROW or 0
        room = room - top
        local h = math.max(12,room*room/ROW/#shown)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT",window,"TOPRIGHT",-5,-BODY-top-(room-h)*offset/scrolls)
    end
end
local function render()
    local list = shown
    local first = selected == 6 and 1 or 0                  -- the scan bar stands above the headings, so the rows start one lower
    local count = (notes[selected] or first == 1) and lines-1 or lines
    headings:ClearAllPoints()
    headings:SetPoint("TOPLEFT",14,-(BODY-24+first*24))
    if gauge then gauge:SetShown(first == 1) end
    scanner:SetShown(first == 1)
    clearer:SetShown(selected == 7 and #list > 0)
    UI.Bell()
    UI.Progress()
    local limit = math.max(0,#list-count)
    offset = math.max(0,math.min(limit,offset))
    for j,b in ipairs(tabs) do
        b.active:SetShown(j == selected)
        b.text:SetTextColor(rgb(j == selected and C.white or C.dim))
    end
    note:SetShown(notes[selected] ~= nil)
    note:SetText(selected == 3 and not ns.Scored() and "To see past dips, run Install Stonks from the newest download once." or selected == 5 and ns.Cards() or selected == 2 and buyNote or notes[selected] or "")
    picker:SetShown(#(trading() and traders or people) > 0)
    picker.name:SetShown(picker:IsShown())
    search:SetShown(selected == 3)
    totalUp()
    paint(headings)
    local by, x = db.sort[selected], 0
    for j,b in ipairs(headings.sorts) do
        local col = columns[selected][j]
        b:SetShown(col ~= nil and selected ~= 7)
        if col then
            local on = type(by) == "table" and by.key == col[1]
            b.key = col[1]
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT",headings,"TOPLEFT",x,0)
            b:SetWidth(width(j,col))
            b.arrow:SetShown(on)
            if on then
                local s = headings.cells[j]
                s:SetText(tint(C.white,col[1]))
                b.arrow:ClearAllPoints()
                if j > 2 and not col[3] then b.arrow:SetPoint("RIGHT",s,"RIGHT",-math.ceil(s:GetStringWidth())-4,0)
                else b.arrow:SetPoint("LEFT",s,"LEFT",math.ceil(s:GetStringWidth())+4,0) end
                b.arrow:SetTexCoord(0,0.5625,by.down and 0 or 1,by.down and 1 or 0)
            end
            x = x + width(j,col)
        end
    end
    empty:SetShown(#list == 0)
    empty:SetText(UI.status or blanks[selected])
    for j,f in ipairs(rows) do
        local r = list[j+offset-first]
        if j > first and j <= count+first and r then paint(f,r) else f:Hide() end
    end
    scrolls = limit
    trim()
end
-- Keep showing the picked item through price updates; otherwise the top row.
local function requote(fresh)
    local keep
    if not fresh and picked and not (UI.loose and selected == 6 and shown[1]) then     -- the first deal replaces an item nobody chose
        for _,list in ipairs({selected ~= 7 and shown or {},lists[1],lists[2],lists[3],lists[5]}) do
            for _,r in ipairs(list) do
                if r.id == picked then keep = keep or r end
            end
        end
    end
    UI.loose = selected == 6 and not shown[1]
    showQuote(keep or selected ~= 7 and shown[1] or db.who == "" and lists[1][1] or lists[3][1])
end
local function open(tab,id)
    if tab ~= selected then menu:Hide() end
    selected, offset = tab or selected, 0
    if id then picked, UI.loose = id, false end
    arrange()
    requote(not id)
    render()
    window:Show()
    window:Raise()
    UI.Bell()
end
-- Every alert is kept, so one that was missed can be read later: {sig, id, title, reason, tab, t, h}, the newest first.
local function remember(a)
    local first = a.reason:match("^[^\n]*")
    for j = #db.news,1,-1 do
        local n = db.news[j]
        if type(n) ~= "table" or type(n.title) ~= "string" or type(n.reason) ~= "string" or a.sig ~= "SOLD" and n.h == a.h and n.sig == a.sig and n.id == a.id and (not a.id or n.title == a.title) then table.remove(db.news,j) end
    end
    local n = {sig=a.sig,id=a.id,title=a.title,reason=first,tab=a.tab,live=a.live,t=a.t,h=a.h}
    table.insert(db.news,1,n)
    for j = #db.news,51,-1 do db.news[j] = nil end
    a.note = n
    UI.Bell()
end
-- Old advice about something you have none of to sell, like a bag that is in use, is left out of the list.
local function past(n)
    if n.sig ~= "SELL" and n.sig ~= "HOLD" or not n.id then return false end
    local r = ns.Now(n.id)
    return r ~= false and (not r or r.owned == 0 or r.worn == true or r.food == true)
end
function ns.News()
    local list = {}
    for _,n in ipairs(db.news) do
        if type(n) == "table" and n.h == db.house and n.title and n.reason and not past(n) then
            list[#list+1] = {id=n.id,i={n=n.title,p=0},sig=n.sig or "SCAN",reason=n.reason,ts=n.t,news=n,holders={}}
        end
    end
    return list
end
-- The number on the bell: alerts you have not looked at.
function UI.Bell()
    if not bell then return end
    local n = 0
    for _,a in ipairs(db.news) do
        if type(a) == "table" and a.h == db.house and not a.seen and not a.old and not past(a) then
            if selected == 7 and window:IsShown() then a.old = true else n = n + 1 end      -- the list is open: nothing is missed
        end
    end
    bell.count:SetShown(n > 0)
    bell.count.text:SetText(n > 9 and "9+" or n)
    bell.on:SetAlpha(selected == 7 and window:IsShown() and 1 or 0)
end
-- Goes to what an alert is about, on its own tab. A live deal is also looked up in the auction house.
local function follow(a)
    local n = a.note or a
    if n.title and n.h then n.seen = true end
    if a.live then ns.ShowListings(a.id) end
    open(a.tab,a.id)
end
function UI.Toggle()
    if window:IsShown() then window:Hide() else open() end
end
-- Choose the character to look at. The Portfolio, Buy and Earn tabs share the choice.
local function choose(who)
    db.who = who
    buyer = who ~= "" and who or me
    offset = 0
    menu:Hide()
    arrange()
    requote(true)
    render()
end
local function openMenu()
    if menu:IsShown() then menu:Hide() return end
    local choices = trading() and traders or people
    for j=1,math.max(#choices,#menu.rows) do
        local b = menu.rows[j]
        if not b then
            b = box(menu,0,(j-1)*26,220,26,"Button")
            b.name = label(b,12,0,140,26,13,"SemiBold")
            b.value = label(b,120,0,88,26,13,"Medium","RIGHT","dim")
            glow(b,0.2)
            b:SetScript("OnClick",function(self) choose(self.who) end)
            menu.rows[j] = b
        end
        local who = choices[j]
        b:SetShown(who ~= nil)
        if who then
            b.who = who
            b.name:SetText(who == "" and "All characters" or L.First(who))
            b.name:SetTextColor(rgb((trading() and who == buyer or not trading() and (who == db.who or who == "" and not totals[db.who])) and C.green or C.white))
            b.value:SetText(money(not trading() and totals[who].value or profiles[who] and profiles[who].g))
        end
    end
    menu:SetHeight(#choices*26)
    menu:Show()
end
local function buildPicker(strip,head)
    picker = box(head,152,82,180,22,"Button")
    picker.name = label(head,152,68,150,14,11,"Medium",nil,"dim")
    picker.name:SetText("Character")
    fill(picker,"navy")
    picker.text = label(picker,10,0,152,22,13,"SemiBold",nil,"white")
    local drop = picker:CreateTexture(nil,"OVERLAY")
    drop:SetTexture("Interface\\Buttons\\UI-SortArrow")
    drop:SetTexCoord(0,0.5625,0,1)
    drop:SetSize(9,8)
    drop:SetPoint("RIGHT",-10,0)
    glow(picker,0.2)
    picker:SetScript("OnClick",openMenu)
    search = right(box(strip,0,0,180,22,"EditBox"),strip,14,3)
    fill(search,"navy")
    if not search:SetFont(MEDIA .. "FiraSans-Medium.ttf",13,"") then search:SetFont(STANDARD_TEXT_FONT,13,"") end
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    search:SetTextInsets(10,10,0,0)
    paintWith(function() search:SetTextColor(rgb(C.white)) end)
    local hint = label(search,10,0,160,22,13,"Medium",nil,"dim")
    hint:SetText("Search every item")
    search:SetScript("OnTextChanged",function(self)
        hint:SetShown(self:GetText() == "")
        if selected ~= 3 or not window:IsShown() then return end
        offset = 0
        arrange()
        requote(#self:GetText() > 1)
        render()
    end)
    search:SetScript("OnEscapePressed",function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    search:SetScript("OnHide",function(self) self:ClearFocus() end)
    search:Hide()
    scanner = right(box(strip,0,0,120,22,"Button"),strip,14,3)
    scanner.bg = fill(scanner,"accent")
    scanner.text = label(scanner,0,0,120,22,13,"SemiBold","CENTER","white")
    scanner.text:SetText("Scan now")
    glow(scanner,0.2)
    scanner:SetScript("OnClick",function()
        if select(4,ns.Scan()) then ns.ScanNow() UI.Progress() end
    end)
    scanner:Hide()
    clearer = right(box(strip,0,0,120,22,"Button"),strip,14,3)
    fill(clearer,"rest")
    label(clearer,0,0,120,22,13,"SemiBold","CENTER","white"):SetText("Clear all")
    glow(clearer,0.2)
    clearer:SetScript("OnClick",function()
        for j = #db.news,1,-1 do if db.news[j].h == db.house then table.remove(db.news,j) end end
        open(7)
    end)
    clearer:Hide()
    gauge = stretch(box(window,14,TABS+32,W-28,20),28)      -- how far the scan is
    fill(gauge,"row")
    gauge.bar = gauge:CreateTexture(nil,"BORDER")
    gauge.bar:SetTexture(WHITE)
    gauge.bar:SetPoint("TOPLEFT")
    gauge.bar:SetHeight(20)
    paintWith(function() gauge.bar:SetVertexColor(rgb(C.accent)) end)
    gauge.text = label(gauge,10,0,440,20,12,"SemiBold",nil,"white")
    gauge.left = label(gauge,0,0,190,20,12,"Medium","RIGHT")
    gauge.left:ClearAllPoints()
    gauge.left:SetPoint("TOPRIGHT",gauge,"TOPRIGHT",-10,0)
    gauge:Hide()
    menu = box(window,0,0,220,26)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT",picker,"BOTTOMLEFT",0,-1)
    menu:SetFrameLevel(window:GetFrameLevel()+20)
    menu:EnableMouse(true)
    fill(menu,"pop")
    menu.rows = {}
    menu:Hide()
end
local function buildWindow()
    window = box(UIParent,0,0,W,500,"Frame","StonksWindow")
    window:Hide()
    panel(window,"window")
    window:SetFrameStrata("DIALOG")
    table.insert(UISpecialFrames,"StonksWindow")

    local head = stretch(box(window,0,0,W,TOP),0)
    back(shade(head,"head","foot"))
    local art = head:CreateTexture(nil,"ARTWORK")
    art:SetTexture(MEDIA .. "header")
    art:SetSize(TOP*2,TOP)
    art:SetPoint("TOPRIGHT",-122,0)
    label(head,14,11,300,32,28,"SemiBold",nil,"white"):SetText("STONKS")
    age = label(head,14,43,470,18,12)
    label(head,14,68,140,14,11,"Medium",nil,"dim"):SetText("Your stuff is worth")
    summary = label(head,14,82,140,22,16,"SemiBold",nil,"white")
    local close = right(box(head,0,0,22,22,"Button"),head,14,12)
    fill(close,"ink",0.8)
    label(close,0,0,22,22,13,"SemiBold","CENTER","white"):SetText("X")
    glow(close,0.2)
    close:SetScript("OnClick",function() window:Hide() end)
    window:SetScript("OnHide",function() menu:Hide() UI.Anchor() end)
    local wheel = right(box(head,0,0,22,22,"Button"),head,40,12)
    fill(wheel,"ink",0.8)
    glow(wheel,0.2)
    local function tooth(w,h,angle,name)                    -- a gear drawn from squares, so no new picture file is needed
        local t = wheel:CreateTexture(nil,name == "ink" and "OVERLAY" or "ARTWORK")
        t:SetTexture(WHITE)
        t:SetSize(w,h)
        t:SetPoint("CENTER")
        t:SetRotation(angle)
        t:SetVertexColor(rgb(C[name]))
    end
    for j=0,3 do tooth(15,3.4,j*math.pi/4,"white") end
    tooth(9,9,0,"white")
    tooth(9,9,math.pi/4,"white")
    tooth(4,4,0,"ink")
    tooth(4,4,math.pi/4,"ink")
    wheel:SetScript("OnClick",function() UI.Options() end)

    bell = right(box(head,0,0,22,22,"Button"),head,92,12)
    bell.on = fill(bell,"accent",1,"BORDER")
    fill(bell,"ink",0.8)
    glow(bell,0.2)
    for _,s in ipairs({{4,2,4},{8,7,6},{10,3,12},{14,2,14},{4,2,17}}) do      -- a bell from squares: width, height, how far down
        local t = bell:CreateTexture(nil,"ARTWORK")
        t:SetTexture(WHITE)
        t:SetSize(s[1],s[2])
        t:SetPoint("TOP",0,-s[3]+1)
        paintWith(function() t:SetVertexColor(rgb(C.white)) end)
    end
    bell.count = box(bell,12,-5,16,13)
    fill(bell.count,"red")
    bell.count.text = label(bell.count,0,0,16,13,10,"SemiBold","CENTER","ink")
    bell:SetScript("OnClick",function() open(selected == 7 and 1 or 7) end)

    local help = right(box(head,0,0,22,22,"Button"),head,66,12)
    fill(help,"ink",0.8)
    label(help,0,0,22,22,13,"SemiBold","CENTER","white"):SetText("?")
    glow(help,0.2)
    help.help = true
    help:SetScript("OnClick",function() UI.Tour() end)

    buildQuote()

    local strip = stretch(box(window,0,TABS,W,28),0)
    back(fill(strip,"strip"))
    for j,title in ipairs(titles) do
        local b = box(strip,(spots[j]-1)*84,0,84,28,"Button")
        tabs[j] = b
        b.active = fill(b,"accent")
        b.text = label(b,0,0,84,28,14,"SemiBold","CENTER")
        b.text:SetText(title)
        b:SetScript("OnClick",function() open(j) end)
    end
    buildPicker(strip,head)
    headings = stretch(box(window,14,TABS+28,672,24),28)
    cells(headings,true)
    headings.sorts = {}
    for j=1,7 do
        local b = box(headings,0,0,1,24,"Button")
        headings.sorts[j] = b
        b.arrow = b:CreateTexture(nil,"OVERLAY")
        b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
        b.arrow:SetSize(9,8)
        glow(b,0.18)
        b:SetScript("OnClick",function()
            local by = db.sort[selected]
            if type(by) == "table" and by.key == b.key then by.down = not by.down
            else db.sort[selected] = {key=b.key,down=not textual(b.key)} end
            offset = 0
            arrange()
            render()
        end)
    end
    empty = stretch(label(window,14,BODY+48,W-28,40,14,"Medium","CENTER","dim"),28)
    realms = box(window,0,0,412,34)                         -- only shown when the game doesn't say which rules this realm has
    realms:ClearAllPoints()
    realms:SetPoint("TOP",window,"TOP",0,-(BODY+92))
    for j,r in ipairs({{"PvP","pvp"},{"PvE","pve"},{"Roleplay","rp"},{"Roleplay PvP","rppvp"}}) do
        local b = box(realms,(j-1)*104,0,100,34,"Button")
        fill(b,"accent")
        glow(b,0.2)
        b.realm = r[2]
        label(b,0,0,100,34,13,"SemiBold","CENTER","white"):SetText(r[1])
        b:SetScript("OnClick",function()
            db.realm = r[2]
            ReloadUI()
        end)
    end
    realms:Hide()
    deck = stretch(box(window,0,BODY,W,tall),0)
    deck:SetClipsChildren(true)
    mover = CreateFrame("Frame")
    mover:Hide()
    mover:SetScript("OnUpdate",step)
    thumb = box(window,0,0,3,20)
    fill(thumb,"dim")
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel",function(_,delta)
        offset = offset - delta*3
        render()
    end)
    note = stretch(label(window,14,0,W-28,ROW,12,"Medium",nil,"amber"),28)
    footer = stretch(box(window,0,0,W,26),0)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT",window,"BOTTOMLEFT",0,0)
    note:ClearAllPoints()
    note:SetPoint("BOTTOMLEFT",footer,"TOPLEFT",14,2)
    back(fill(footer,"panel"))
    label(footer,14,0,W-28,26,11,"Medium",nil,"dim"):SetText("Data by Umbral Market - umbralmarket.com/forever")
    footer.new = right(box(footer,0,0,236,20,"Button"),footer,30,3)
    footer.new.bg = fill(footer.new,"accent")
    glow(footer.new,0.2)
    footer.new.text = label(footer.new,0,0,236,20,12,"SemiBold","CENTER","white")
    footer.new:SetScript("OnClick",function() UI.Reload() end)
    footer.new:Hide()
    todo = stretch(box(window,0,0,W,32),0)                 -- hangs under the window until this character is set up
    todo:ClearAllPoints()
    todo:SetPoint("TOPLEFT",window,"BOTTOMLEFT",0,-3)
    fill(todo,"pop")
    fill(box(todo,0,0,3,32),"amber")
    todo.title = label(todo,14,0,140,32,13,"SemiBold",nil,"amber")
    for j=1,3 do
        local x = 160 + (j-1)*178
        local tick = box(todo,x,10,12,12)
        fill(tick,"navy")
        todo[j] = {box=tick,on=fill(tick,"green",1,"ARTWORK"),text=label(todo,x+20,0,154,32,13,"SemiBold")}
    end
    todo:Hide()
    local grip = right(box(footer,0,0,18,18,"Button"),footer,3,5)
    for j=1,3 do                                            -- three steps in the corner: drag to resize
        local line = grip:CreateTexture(nil,"ARTWORK")
        line:SetTexture(WHITE)
        line:SetSize(j*4,2)
        line:SetPoint("BOTTOMRIGHT",-2,14-j*4)
        paintWith(function() line:SetVertexColor(rgb(C.dim)) end)
    end
    glow(grip,0.2)
    -- The corner stays under the mouse the whole way; rows slide in and out below. Let go and it settles on a whole row.
    grip:SetScript("OnMouseDown",function()
        local k = window:GetEffectiveScale()
        local x, y = window:GetLeft(), window:GetTop()
        local cx, cy = GetCursorPosition()
        local dx, dy = cx/k-window:GetRight(), cy/k-window:GetBottom()
        window:ClearAllPoints()                             -- hold the top left corner still
        window:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x,y)
        runs.w, runs.tall, grip.held = nil, nil, true
        grip:SetScript("OnUpdate",function()
            local a, b = GetCursorPosition()
            live.w = math.max(700,math.min(1200,math.floor(a/k-dx-x+0.5)))
            live.tall = math.max(5*ROW,math.min(24*ROW,math.floor(y-b/k+dy-BODY-28+0.5)))
            UI.Fit()
        end)
    end)
    local function drop()
        grip:SetScript("OnUpdate",nil)
        if not grip.held then return end
        grip.held = false
        db.w, db.n = live.w, math.floor(live.tall/ROW+0.5)
        save(window,"window")
        easing = true
        UI.Layout()
        easing = false
        UI.Anchor()
        if options then options.refresh() end
    end
    grip:SetScript("OnMouseUp",drop)
    grip:SetScript("OnHide",drop)

    window.fade = window:CreateAnimationGroup()
    local fade = window.fade:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(0.15)
    window:SetScript("OnShow",function() window.fade:Play() UI.Anchor() end)
end

-- A wider window only moves the columns: no need to fill in every row again for that.
local function columnsTo()
    local function line(cells)
        local x = 0
        for j,col in ipairs(columns[selected]) do
            local s, pad = cells[j], j == 2 and 26 or 0
            s:SetPoint("TOPLEFT",x+pad,0)
            s:SetWidth(width(j,col)-pad-4)
            x = x + width(j,col)
        end
    end
    line(headings.cells)
    for _,f in ipairs(rows) do if f:IsShown() then line(f.cells) end end
    local x = 0
    for j,col in ipairs(columns[selected]) do
        headings.sorts[j]:SetPoint("TOPLEFT",headings,"TOPLEFT",x,0)
        headings.sorts[j]:SetWidth(width(j,col))
        x = x + width(j,col)
    end
    if selected == 6 then UI.Progress() end
end
-- Make the window the size it has right now, in the middle of a drag or glide too.
function UI.Fit()
    local wider = W ~= math.floor(live.w+0.5)
    W, tall = math.floor(live.w+0.5), math.floor(live.tall+0.5)
    H = BODY + tall + 28
    window:SetSize(W,H)
    local n = math.ceil(tall/ROW)
    for j=#rows+1,n do
        local f = stretch(entry(deck,14,(j-1)*ROW,W-28,ROW),28)
        if j%2 == 1 then
            local stripe = fill(f,"row")
            stripe:SetAlpha(db.alpha/100)
            back(stripe)
        end
        f.mark = fill(f,"accent",0.5,"BORDER")
        cells(f)
        f:SetScript("OnClick",function()
            if f.row and f.row.news then follow(f.row.news) return end
            if f.row and f.row.live then ns.ShowListings(f.row.id) end
            showQuote(f.row)
            render()
        end)
        rows[j] = f
    end
    if wider or not window.fitted then
        window.fitted = true
        for _,s in ipairs(wide) do s[1]:SetWidth(W-s[2]) end
    end
    if n ~= lines then
        lines = n
        if window:IsShown() then render() end
    elseif wider then
        columnsTo()
    end
    trim()
end
-- Fit everything to the chosen width and number of rows.
function UI.Layout()
    local n = math.max(5,math.min(24,math.floor(db.n)))
    live.w, live.tall = live.w or W, live.tall or n*ROW
    glide("w",math.max(700,math.min(1200,db.w)),window:IsShown(),UI.Fit)
    glide("tall",n*ROW,window:IsShown(),UI.Fit)
    if not easing then
        UI.Fit()
        if window:IsShown() then render() end
    end
end

local BH, LOGO = 30, 104
local function clickEntry(f,button)
    if button == "RightButton" then UI.Options()
    elseif not bar.moving then
        local r = f.row
        local sig = r and r.sig
        open(sig == "BUY" and 2 or r and r.owned == 0 and 3 or 1,r and r.id)
    end
end
local function move(_,elapsed)
    if span == 0 or db.speed == 0 or bar.moving or bar:IsMouseOver() then return end      -- a quick drag leaves the mouse behind
    distance = (distance + elapsed*db.speed) % span
    belt:SetPoint("LEFT",clip,"LEFT",-distance,0)
end
local function buildBar()
    local BW = db.tickw
    bar = box(UIParent,0,0,BW,BH,"Button")
    panel(bar,"ticker")
    bar:SetFrameStrata("LOW")                               -- always on screen, so never on top of another addon
    bar:RegisterForClicks("LeftButtonUp","RightButtonUp")
    bar:SetScript("OnClick",clickEntry)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel",function(_,delta)          -- roll the tape by hand
        if span == 0 then return end
        distance = (distance - delta*120) % span
        belt:SetPoint("LEFT",clip,"LEFT",-distance,0)
    end)
    clip = box(bar,LOGO,0,BW-LOGO,BH)
    clip:SetClipsChildren(true)
    clip.status = label(clip,12,0,BW-LOGO-20,BH,13)
    belt = box(clip,0,0,BW-LOGO,BH)
    belt:ClearAllPoints()
    belt:SetPoint("LEFT",clip,"LEFT")
    local logo = box(bar,0,0,LOGO,BH)
    shade(logo,"logo","head")
    local guy = logo:CreateTexture(nil,"ARTWORK")
    guy:SetTexture(MEDIA .. "guy")
    guy:SetSize(BH,BH)
    guy:SetPoint("LEFT")
    label(logo,BH+7,0,LOGO-BH-8,BH,15,"SemiBold",nil,"white"):SetText("STONKS")
    bar.line = box(bar,0,BH-2,BW,2)
    fill(bar.line,"accent")
    bar:SetScript("OnUpdate",move)
end
local function populate(all)
    tape = all or tape
    if bar.moving then bar.stale = true return end          -- new items wait until it is dropped, so the drag never stutters
    bar.stale = nil
    if not db.ticker then return end
    local x, used, view, list = 0, 0, math.max(db.tickw,live.tickw or 0)-LOGO, tape
    if db.show ~= "All" then
        list = {}
        for _,r in ipairs(tape) do
            if db.show == "Mine" and r.owned > 0 or db.show == "Buy / Sell" and (r.sig == "BUY" or r.sig == "SELL") then list[#list+1] = r end
        end
    end
    local function append(r)
        used = used + 1
        local f = pool[used]
        if not f then
            f = entry(belt,0,0,1,BH)
            pool[used] = f
            f.icon:SetPoint("LEFT",10,1)
            f.text = label(f,34,0,0,BH-2,14,"SemiBold")
            f.sig = badge(f,0,6,42,16,11)
            fill(box(f,0,7,1,14),"rest")
            f:RegisterForClicks("LeftButtonUp","RightButtonUp")
            f:SetScript("OnClick",clickEntry)
            drag(f,bar,"ticker")
        end
        bind(f,r)
        f.text:SetText(tint(C.white,r.i.n) .. "  " .. money(r.i.p) .. "  " .. lately(r.i) .. (r.i.k == "card" and r.i.up and tint(C.dim," in 3 days") or math.abs(L.Versus(r.i) or 0) >= 0.095 and tint(C.dim," usual") or ""))
        local width = 34 + math.ceil(f.text:GetStringWidth())
        local act = r.sig == "BUY" or r.sig == "SELL"
        f.sig:SetShown(act)
        if act then
            setBadge(f.sig,r.sig)
            f.sig:SetPoint("TOPLEFT",f,"TOPLEFT",width+8,-6)
            width = width + 50
        end
        width = width + 12
        f:SetWidth(width)
        f:SetPoint("TOPLEFT",belt,"TOPLEFT",x,0)
        x = x + width
    end
    for _,r in ipairs(list) do append(r) end
    span = x
    -- Repeat only enough of the prefix to cover the viewport at wraparound.
    while span > 0 and x < span + view do append(list[used % #list + 1]) end
    for j=used+1,#pool do pool[j]:Hide() end
    belt:SetWidth(math.max(view,x))
    distance = span > 0 and distance % span or 0
    belt:SetPoint("LEFT",clip,"LEFT",-distance,0)
    clip.status:SetShown(span == 0)
    clip.status:SetText(UI.status or #tape > 0 and "Nothing to show right now. Right-click for settings." or "No watched items. Use /stonks add <item ID>.")
end

UI.Tape = function() populate() end
-- What lifts a pop-up off everything behind it: a soft shadow, a bright hairline around it and a dark face.
local function lift(f,name)
    f.lift = {}
    for j,e in ipairs({16,12,8,5,2}) do
        local tex = f:CreateTexture(nil,"BACKGROUND")
        tex:SetDrawLayer("BACKGROUND",j-8)
        tex:SetTexture(WHITE)
        tex:SetVertexColor(0,0,0,0.05+j*0.03)
        tex:SetPoint("TOPLEFT",-e,e-5)
        f.lift[j] = {tex,e}
    end
    f.edge = f:CreateTexture(nil,"BACKGROUND")
    f.edge:SetDrawLayer("BACKGROUND",-2)
    f.edge:SetTexture(WHITE)
    f.edge:SetAllPoints()
    f.face = f:CreateTexture(nil,"BACKGROUND")
    f.face:SetDrawLayer("BACKGROUND",-1)
    f.face:SetTexture(WHITE)
    f.face:SetPoint("TOPLEFT",1,-1)
    f.hue = name
    paintWith(function()
        gradient(f.face,C.row,C.navy)
        f.edge:SetVertexColor(rgb(C[f.hue]))
    end)
end
local function fit(f,w,h)
    f:SetSize(w,h)
    f.face:SetSize(w-2,h-2)
    for _,s in ipairs(f.lift) do s[1]:SetSize(w+2*s[2],h+2*s[2]) end
end
-- Where a frame is on the screen: left, bottom, right, top, in UIParent's measure.
local function spot(f)
    if not f or not f:IsVisible() or not f:GetLeft() or not f:GetTop() then return end
    local k = f:GetEffectiveScale()/UIParent:GetEffectiveScale()
    return f:GetLeft()*k, f:GetBottom()*k, f:GetRight()*k, f:GetTop()*k
end
-- Moves a pop-up that would cover Stonks to the nearest free place: beside the window, above or below it, or else a corner of the screen.
local function dodge(f)
    if f.moving then return end
    local l, b, r, t = spot(f)
    if not l then return end
    local sw, sh, w, h = UIParent:GetWidth(), UIParent:GetHeight(), r-l, t-b
    local solid = {}
    local all = {window,bar,beacon,toast,options or false,todo or false,notice or false,arrived or false}      -- no gaps: ipairs stops at one
    for _,o in ipairs(all) do
        if o and o ~= f then
            local a = {spot(o)}
            if a[1] then solid[#solid+1] = a end
        end
    end
    local function covers(x,y)                              -- how much of something else it would hide with its top left corner here
        local sum = 0
        for _,a in ipairs(solid) do
            sum = sum + math.max(0,math.min(x+w,a[3])-math.max(x,a[1])) * math.max(0,math.min(y,a[4])-math.max(y-h,a[2]))
        end
        return sum
    end
    local least, x, y = covers(l,t), nil, nil
    if least <= 0 then return end
    local wl, wb, wr, wt = spot(window)
    local places = {{sw-w-12,sh-72},{12,sh-72},{sw-w-12,h+72},{12,h+72}}
    if wl then
        local _, low = spot(todo)
        local _, _, far = spot(options)
        for j,p in ipairs({{wr+8,wt},{wl-8-w,wt},{(wl+wr-w)/2,wt+10+h},{(wl+wr-w)/2,(low or wb)-10},{(far or wr)+10,wt}}) do table.insert(places,j,p) end
    end
    for _,p in ipairs(places) do
        if p[1] >= 4 and p[1]+w <= sw-4 and p[2] <= sh-4 and p[2]-h >= 4 then
            local n = covers(p[1],p[2])
            if n < least then least, x, y = n, p[1], p[2] end
        end
    end
    if x then
        local k = f:GetEffectiveScale()/UIParent:GetEffectiveScale()
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/k,y/k)
    end
end
-- The ticker starts at the top of the screen, where other addons like to put small things too. Until the player drags it somewhere, it takes
-- the nearest free spot up there: beside, above or below what is in the way. It remembers the spot, and only moves again when something else
-- gets in the way. It only looks at the others and never changes them. No free spot: it stays where it is, behind them.
local GAP = 4
local function edges(f)
    local k = f:GetEffectiveScale()
    return f:GetLeft()*k, f:GetRight()*k, f:GetTop()*k, f:GetBottom()*k
end
local function obstacle(f,taken,k,floor)                    -- something small that is there to be seen and clicked, no window or screen effect
    if f:IsForbidden() or not f:IsVisible() or not f:IsMouseEnabled() or f:GetEffectiveAlpha() < 0.05 then return end
    local l, r, t, b = edges(f)
    if r-l >= 8 and t-b >= 8 and r-l <= 600*k and t-b <= 250*k and t > floor then taken[#taken+1] = {l,r,t,b} end
end
local blocked = false
local function aside(sure)
    if not bar or bar.moving or not db.ticker or db.pos.ticker or InCombatLockdown() then return end
    local k, screen = bar:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local wide, high = UIParent:GetWidth()*screen, UIParent:GetHeight()*screen
    local w, h, gap, taken = bar:GetWidth()*k, bar:GetHeight()*k, GAP*k, {}
    for _,f in ipairs({UIParent:GetChildren()}) do
        if not ours[f] then pcall(obstacle,f,taken,k,high-300*k) end      -- the game hides the place of some frames from addons
    end
    local function free(x,y)                                -- x from the middle, y down from the top
        local l, t = wide/2+x-w/2, high-y
        for _,o in ipairs(taken) do
            if o[1] < l+w and o[2] > l and o[4] < t and o[3] > t-h then return false end
        end
        return true
    end
    local at = type(db.spot) == "table" and db.spot or {0,12}
    if free(at[1]*k,at[2]*k) then blocked = false return end
    if not sure and not blocked then blocked = true return end            -- a passing pop-up is no reason to move: look twice
    blocked = false
    local xs, ys = {0}, {12*k,0}
    for _,o in ipairs(taken) do
        xs[#xs+1], xs[#xs+2] = o[1]-gap-w/2-wide/2, o[2]+gap+w/2-wide/2
        ys[#ys+1], ys[#ys+2] = high-o[4]+gap, high-o[3]-gap-h
    end
    local best, spot
    for _,x in ipairs(xs) do
        for _,y in ipairs(ys) do
            local cost = math.abs(x)+2*math.abs(y-12*k)
            if y >= 0 and y <= 250*k and (x == 0 or math.abs(x)+w/2 <= wide/2) and (not best or cost < best) and free(x,y) then best, spot = cost, {x/k,y/k} end
        end
    end
    if spot then
        db.spot = spot
        place(bar,"ticker")
        return true
    end
end
-- Alerts hang under the ticker, and while the auction house is open the scan bar stands between them. They never cover the Stonks window.
local function anchorToast()
    if not toast or not beacon then return end
    local _, y = bar:GetCenter()
    local low = db.ticker and y and y*bar:GetScale() < UIParent:GetHeight()/2      -- ticker in the lower half: go above it
    local function hang(f,key,over)
        f:ClearAllPoints()
        if db.pos[key] then place(f,key)
        elseif over then
            if low then f:SetPoint("BOTTOM",over,"TOP",0,key == "toast" and 16 or 6) else f:SetPoint("TOP",over,"BOTTOM",0,key == "toast" and -16 or -6) end
        else f:SetPoint("TOP",UIParent,"TOP",0,-52) end
    end
    local line = db.ticker and bar or nil
    hang(beacon,"beacon",line)
    if not toast.moving then
        hang(toast,"toast",beacon:IsShown() and not db.pos.beacon and beacon or line)
        dodge(toast)
        toast.at = {toast:GetPoint()}
    end
end
UI.Anchor = anchorToast
function UI.Aside(sure) if aside(sure) then anchorToast() end end
local CARD = 308
local advance
local function stopToast()
    if timer then timer:Cancel() timer = nil end
    toast:Hide()
end
local function dismiss()
    stopToast()
    table.remove(queue,1)
    advance()
end
local function waiting()                                    -- how many alerts stand in line behind this one
    toast.more:SetText(#queue > 1 and "+" .. #queue-1 .. " more" or "")
end
-- Alerts wait in line, and things change: listed, bought, or the price moved on. What is no longer true is not told.
local advice = {BUY=true,SELL=true,HOLD=true}
local function stale(t)
    if not t.id or not advice[t.sig or ""] or t.live or t.test then return false end
    local r = ns.Now(t.id)
    return r ~= false and (not r or r.sig ~= t.sig or t.sig == "SELL" and r.listed[whose or ""] ~= nil)
end
local function prune()
    for j = #queue,1,-1 do
        local t = queue[j]
        if stale(t) then
            if t.note then t.note.seen = true end
            if t.sig == "SELL" and not t.shown then ns.Untell(t.id) end
            if j == 1 and timer then dismiss() else table.remove(queue,j) end
        end
    end
    if timer then waiting() end
    UI.Bell()
end
local HUES = {BUY="green",SOLD="green",SELL="red"}
local function dress(t)                                     -- fills the card in and makes it as tall as its text
    toast.hue = HUES[t.sig] or "glow"
    toast.edge:SetVertexColor(rgb(C[toast.hue]))
    toast.stripe:SetVertexColor(rgb(C[toast.hue]))
    toast.left:SetVertexColor(rgb(C[toast.hue]))
    toast.sig:SetShown(t.sig ~= nil)
    if t.sig then setBadge(toast.sig,t.sig) end
    if t.id then
        setIcon(toast.icon,t.id)
        toast.icon:SetTexCoord(0.07,0.93,0.07,0.93)
    else
        toast.icon:SetTexture(MEDIA .. "guy")
        toast.icon:SetTexCoord(0,1,0,1)
    end
    waiting()
    local y = t.sig and 32 or 14
    toast.title:SetPoint("TOPLEFT",76,-y)
    toast.title:SetFont((toast.title:GetFont()),#t.title > 36 and 11 or #t.title > 30 and 12 or #t.title > 25 and 14 or 16,"")     -- long names still fit
    toast.title:SetText(t.title)
    toast.big:SetShown(t.big ~= nil)
    toast.big:SetText(t.big or "")
    toast.what:SetText(t.big and t.what or "")
    toast.big:SetTextColor(rgb(C[HUES[t.sig] == "green" and "green" or "white"]))
    y = y + 22
    if t.big then
        toast.big:SetPoint("TOPLEFT",76,-y)
        toast.what:SetPoint("TOPLEFT",84+math.ceil(toast.big:GetStringWidth()),-y-3)
        y = y + 28
    end
    y = math.max(y,66) + 4
    toast.reason:SetPoint("TOPLEFT",16,-y)
    toast.reason:SetHeight(90)
    toast.reason:SetText(t.text or t.reason)
    local tall = math.max(16,math.ceil(toast.reason:GetStringHeight())+2)
    toast.reason:SetHeight(tall)
    y = y + tall + 12
    for j,b in ipairs(toast.keys) do b:SetPoint("TOPLEFT",16+(j-1)*140,-y) end
    fit(toast,CARD,y+26+16)
end
-- Slides down into place while it fades in, and fades out when its time is up. A click closes it at once.
local function drift()
    local t, life = GetTime()-toast.born, db.stay
    local p = math.min(1,t/0.25)
    local out, over = (1-p)^4, toast:IsMouseOver()
    local left = math.max(0,1-t/life)
    toast:SetAlpha(math.min(1-out,(over or t > life) and 1 or math.min(1,(life-t)/0.2)))
    toast.left:SetShown(left > 0)
    if left > 0 then toast.left:SetWidth(math.max(1,(CARD-2)*left)) end
    local at = toast.at
    if at and at[1] and not toast.moving and (p < 1 or toast.sliding) then
        toast.sliding = p < 1
        toast:SetPoint(at[1],at[2],at[3],at[4],(at[5] or 0)+14*out)
    end
end
advance = function()
    local t = queue[1]
    if timer then waiting() end
    if not t or timer or combat or InCombatLockdown() then return end
    if t.sound and db.sound and PlaySound then
        PlaySound((SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856)
    end
    t.sound, t.shown = false, true
    dress(t)
    toast.born, toast.sliding = GetTime(), true
    toast:SetAlpha(0)
    toast:Show()
    anchorToast()
    local function leave()                                  -- not while the mouse is on it
        if toast:IsMouseOver() then timer = C_Timer.NewTimer(1,leave) else dismiss() end
    end
    timer = C_Timer.NewTimer(db.stay,leave)
end
local function meter(g,w,text,share,left)
    g.text:SetText(text)
    g.left:SetText(left)
    g.bar:SetShown((share or 0) > 0)
    if share and share > 0 then g.bar:SetWidth(math.max(1,w*share)) end
    g.bar:SetAlpha(share == 1 and 0.45 or 1)
end
local function scanButton(b,ready)
    b.bg:SetVertexColor(rgb(ready and C.accent or C.rest))
    b.text:SetTextColor(rgb(ready and C.white or C.dim))
end
-- The scan bar on screen while the auction house is open, so nobody has to open Stonks to see that it is looking.
local function buildBeacon()
    beacon = box(UIParent,0,0,640,32)
    beacon:Hide()
    beacon:SetClampedToScreen(true)
    beacon:SetFrameStrata("FULLSCREEN")
    beacon:SetMovable(true)
    shade(beacon,"pop","panel")
    local guy = beacon:CreateTexture(nil,"ARTWORK")
    guy:SetTexture(MEDIA .. "guy")
    guy:SetSize(32,32)
    guy:SetPoint("LEFT")
    local g = box(beacon,38,5,498,22,"Button")
    beacon.gauge = g
    fill(g,"row")
    g.bar = g:CreateTexture(nil,"BORDER")
    g.bar:SetTexture(WHITE)
    g.bar:SetPoint("TOPLEFT")
    g.bar:SetHeight(22)
    paintWith(function() g.bar:SetVertexColor(rgb(C.accent)) end)
    g.text = label(g,10,0,340,22,12,"SemiBold",nil,"white")
    g.left = label(g,338,0,150,22,12,"Medium","RIGHT")
    glow(g,0.12)
    g:SetScript("OnClick",function() open(6) end)
    drag(g,beacon,"beacon")
    local b = box(beacon,542,5,92,22,"Button")
    beacon.button = b
    b.bg = fill(b,"accent")
    b.text = label(b,0,0,92,22,13,"SemiBold","CENTER","white")
    b.text:SetText("Scan now")
    glow(b,0.2)
    b:SetScript("OnClick",function()
        if select(4,ns.Scan()) then ns.ScanNow() UI.Progress() end
    end)
end
function UI.Beacon(on)
    beacon:SetShown(on and true or false)
    anchorToast()
    UI.Progress()
end
local function buildToast()
    toast = box(UIParent,0,0,CARD,150,"Button")
    toast:Hide()
    toast:SetClampedToScreen(true)
    toast:SetFrameStrata("FULLSCREEN")
    toast:SetMovable(true)
    drag(toast,toast,"toast")
    lift(toast,"glow")
    toast.stripe = toast:CreateTexture(nil,"BORDER")        -- the color says what it is about before you read it
    toast.stripe:SetTexture(WHITE)
    toast.stripe:SetPoint("TOPLEFT",1,-1)
    toast.stripe:SetSize(CARD-2,3)
    toast.left = toast:CreateTexture(nil,"BORDER")          -- how long it stays
    toast.left:SetTexture(WHITE)
    toast.left:SetPoint("BOTTOMLEFT",1,1)
    toast.left:SetSize(CARD-2,2)
    toast.left:SetAlpha(0.6)
    local rim = toast:CreateTexture(nil,"ARTWORK")
    rim:SetTexture(WHITE)
    rim:SetVertexColor(0,0,0,0.7)
    rim:SetPoint("TOPLEFT",15,-15)
    rim:SetSize(50,50)
    toast.icon = toast:CreateTexture(nil,"OVERLAY")
    toast.icon:SetSize(48,48)
    toast.icon:SetPoint("TOPLEFT",16,-16)
    toast.sig = badge(toast,76,14,48,15,11)
    toast.more = label(toast,204,14,88,15,11,"Medium","RIGHT","dim")
    toast.title = label(toast,76,32,220,20,16,"SemiBold",nil,"white")
    toast.big = label(toast,76,54,0,26,22,"SemiBold",nil,"white")
    toast.what = label(toast,76,54,110,26,12,"Medium",nil,"dim")
    toast.reason = label(toast,16,70,276,32,12)
    toast.reason:SetJustifyV("TOP")
    toast.reason:SetWordWrap(true)
    toast:RegisterForClicks("LeftButtonUp","RightButtonUp")
    toast:SetScript("OnUpdate",drift)
    toast:SetScript("OnClick",function(_,button)
        if button == "LeftButton" and queue[1] and queue[1].tab then follow(queue[1])
        elseif queue[1] and queue[1].note then queue[1].note.seen = true end
        dismiss()
        UI.Bell()
    end)
    toast.keys = {}
    for j,name in ipairs({"Open Stonks","Dismiss"}) do
        local b = box(toast,16+(j-1)*140,110,136,26,"Button")
        fill(b,j == 1 and "accent" or "rest")
        glow(b,0.2)
        b.text = label(b,0,0,136,26,13,"SemiBold","CENTER","white")
        b.text:SetText(name)
        b:SetScript("OnClick",function()
            local a = queue[1]
            if a and j == 1 then follow(a) elseif a and a.note then a.note.seen = true end
            dismiss()
            UI.Bell()
        end)
        toast.keys[j] = b
    end
end
local function told(r)                                      -- what an alert says: for a buy first how many and what it could make
    local t = r.sig == "BUY" and r.tip
    return (t and "Buy " .. t[1] .. " for " .. L.Money(t[2]) .. ", could make " .. L.Money(t[3]) .. ".\n" or "") .. reason(r)
end
function UI.Batch(ids, lookup)
    for j=#ids,5,-1 do                                      -- the rest are only counted on screen, but kept too
        local r = lookup[ids[j]]
        remember({sig=r.sig,id=r.id,title=r.i.n,reason=told(r),tab=r.sig == "BUY" and 2 or 1,t=now(),h=db.house})
    end
    for j=1,math.min(#ids,4) do
        local r = lookup[ids[j]]
        local t, more = r.sig == "BUY" and r.tip, r.sig == "BUY" and (L.Risk(r.i) and ". Risk: " .. L.Risk(r.i) or "") .. ".\nFirst check the next cheapest is at least 15% higher." or ""
        queue[#queue+1] = {sig=r.sig,id=r.id,title=r.i.n,big=t and "+" .. L.Money(t[3]) or L.Money(r.i.p),what=t and "possible profit" or "each",reason=told(r) .. more,
            text=t and "Buy " .. t[1] .. " at " .. L.Money(r.i.p) .. (t[1] > 1 and " each, " .. L.Money(t[2]) .. " in all" or "") .. ".\n" .. reason(r) .. more or nil,
            tab=r.sig == "BUY" and 2 or 1,sound=j == 1,t=now(),h=db.house,who=whose}
        remember(queue[#queue])
    end
    if #ids > 4 then
        queue[#queue+1] = {title="and " .. (#ids-4) .. " more",reason="They are all under the bell in Stonks.",
            tab=lookup[ids[5]].sig == "BUY" and 2 or 1,t=now(),h=db.house,who=whose}
    end
    advance()
end
-- A sale goes bonk: one of the game's own sounds. Its ship's bell stands in if that one is ever gone.
local rang = 0
local function bellRing(again)
    if not PlaySoundFile or not again and (not db.sound or GetTime() - rang < 2) then return end
    rang = GetTime()
    local ok, will = pcall(PlaySoundFile,568956,"Master")
    if not ok or not will then pcall(PlaySoundFile,1129273,"Master") end
end
UI.Ring = bellRing
-- Auctions of yours that sold: {id, name, gold after the auction house's cut, when known}. More than one waiting becomes one alert.
function UI.Sold(list)
    if not db.onSOLD then return end
    bellRing()
    for _,s in ipairs(list) do
        local a = {sig="SOLD",id=s.id,title=s.name,tab=s.id and 1 or 7,t=now(),h=db.house,who=whose,names={s.name},gold=s.gold or 0,open=not s.gold}
        a.reason = s.gold and "About " .. L.Money(s.gold) .. " for you after the auction house's cut.\nIt comes by mail."
            or "The gold comes by mail."
        if s.gold then a.big, a.what, a.text = "+" .. L.Money(s.gold), "for you", "After the auction house's cut. It comes by mail." end
        if db.alerts then
            remember(a)
            local last
            for _,q in ipairs(queue) do if q.sig == "SOLD" and not q.shown and q.names then last = q end end
            if last then
                local names = last.names
                names[#names+1] = s.name
                last.gold, last.open = last.gold + a.gold, last.open or a.open
                last.title, last.tab, last.id = #names .. " auctions sold", 7, nil
                local text = names[1]
                for j=2,math.min(3,#names) do text = text .. ", " .. names[j] end
                last.reason = text .. (#names > 3 and " and " .. (#names-3) .. " more" or "") .. ".\n" ..
                    (last.open and "The gold comes by mail." or "It comes by mail.")
                last.text, last.what, last.big = nil, "for you", not last.open and "+" .. L.Money(last.gold) or nil
            else table.insert(queue,timer and math.min(2,#queue+1) or 1,a) end      -- next, before any advice that waits
        end
    end
    advance()
end
-- Mail from the auction house came while you were offline: told once at login, with a bonk when it is surely a sale.
function UI.Away(s)
    if not db.onSOLD then return end
    if s.sure then bellRing() end
    if not db.alerts then return end
    local gold = s.gold and L.Money(s.gold)
    local a = {sig=s.sure and "SOLD" or nil,id=s.id,title=s.name or s.sure and "Something sold" or "Auction house mail",tab=s.id and 1 or 7,
        t=now(),h=db.house,who=whose,letter=true,big=gold and "+" .. gold,what=gold and "for you"}
    a.reason = s.text .. "\nPick it up at a mailbox."
    remember(a)
    table.insert(queue,timer and math.min(2,#queue+1) or 1,a)
    advance()
end
-- At the mailbox you see it yourself: that alert goes, and what sold is only written in the list of alerts.
function UI.Mailbox()
    for j = #queue,1,-1 do
        if queue[j].letter then
            if queue[j].note then queue[j].note.seen = true end
            if j == 1 and timer then dismiss() else table.remove(queue,j) end
        end
    end
    UI.Bell()
end
function UI.Collected(list)
    if not db.onSOLD then return end
    for _,s in ipairs(list) do
        local a = {sig="SOLD",title=s.name,tab=7,t=now(),h=db.house,reason="Sold for " .. L.Money(s.gold) .. " while you were away."}
        remember(a)
        a.note.seen = true
    end
    UI.Bell()
end
-- The scan bar, again and again while the auction house is open.
function UI.Progress()
    local inside, outside = gauge and gauge:IsVisible(), beacon and beacon:IsShown()
    if not inside and not outside then return end
    local text, share, left, ready = ns.Scan()
    if inside then
        meter(gauge,W-28,text,share,left)
        scanButton(scanner,ready)
    end
    if outside then
        meter(beacon.gauge,498,text,share,left)
        scanButton(beacon.button,ready)
    end
end
-- The scan is done. Deals told themselves already, so this only counts them.
function UI.Scanned(count, n, minor)
    if not db.alerts then return end
    queue[#queue+1] = {title="Auction house scan done",reason="Checked " .. count .. " items. " .. (n == 0 and (minor > 0 and "No deals over " .. L.Money(db.least) .. " right now." or "No deals right now.") or n == 1 and "Found 1 deal." or "Found " .. n .. " deals.") ..
        "\nIt keeps checking while the auction house is open.",tab=6,t=now(),h=db.house,who=whose}
    remember(queue[#queue])
    advance()
end
-- A deal at the auction house: tell it before anything else that is waiting. Without one, only the list changes.
function UI.Deals(d)
    if d and db.alerts then
        table.insert(queue,timer and math.min(2,#queue+1) or 1,{sig="BUY",id=d.id,title=(d.n > 1 and d.n .. " " or "") .. d.i.n,live=true,big="+" .. L.Money(d.could),what="profit",
            reason="Up to " .. L.Money(math.ceil(d.top/100)*100) .. (d.n > 1 and " each, " .. L.Money(d.cost) .. " in all" or "") .. ". Relist at " .. L.Money(d.relist) .. "." .. (d.i.rare and " A gamble: only about one a day sells." or d.i.fl and " Many are listed, so relist soon." or ""),
            tab=6,sound=true,t=now(),h=db.house,who=whose})
        remember(queue[timer and math.min(2,#queue) or 1])
        advance()
    elseif not d and next((ns.Deals())) == nil then         -- closed, or all gone: don't tell them any more
        for j = #queue,timer and 2 or 1,-1 do if queue[j].live then table.remove(queue,j) end end
    end
    if window and window:IsShown() and (selected == 2 or selected == 6) then
        arrange()
        requote()
        render()
    end
end
function UI.Combat(active)
    combat = active
    if notice and active then notice:Hide() end            -- the button at the bottom of the window stays
    if active then stopToast() return end
    advance()
    if not whose then return end                            -- still logging in
    UI.Welcome()
end
-- Swap the colors and repaint everything already on screen.
local function skin()
    local chosen = SKINS[1]
    for _,s in ipairs(SKINS) do if s.name == db.skin then chosen = s end end
    for k,v in pairs(chosen) do C[k] = v end
    for _,paint in ipairs(painted) do paint() end
    if toast and toast:IsShown() and queue[1] then dress(queue[1]) end
end
local function between(key,low,high) db[key] = math.max(low,math.min(high,db[key])) end
-- Change a frame's size on screen without it jumping: saved positions count in the frame's own scale.
local function rescale(f,key,percent)
    local old, new = f:GetScale(), percent/100
    if math.abs(old-new) < 0.001 then return end
    local p = db.pos[key]
    if p then p[3], p[4] = p[3]*old/new, p[4]*old/new end
    f:SetScale(new)
    place(f,key)
end
local function resize(f,key,was,percent)
    if db[was] == nil then db[was] = 100 end
    f:SetScale(db[was]/100)                                 -- the scale the saved position was made in
    rescale(f,key,percent)
    db[was] = percent
    place(f,key)
end
-- Make the screen match the settings. Runs at login and after every change.
function UI.Settings()
    between("scale",60,150) between("alpha",40,100) between("w",700,1200) between("n",5,24)
    between("tickscale",60,200) between("tickw",400,2400) between("speed",0,200) between("stay",3,30)
    between("least",0,1000000) between("share",5,100)
    if db.show ~= "Mine" and db.show ~= "Buy / Sell" then db.show = "All" end
    if db.risk ~= "No gambles" and db.risk ~= "Safe only" then db.risk = "All" end
    db.n, db.w = math.floor(db.n), math.floor(db.w)
    glide("scale",db.scale,window:IsShown(),function(v) resize(window,"window","scaled",v) end)
    glide("tickscale",db.tickscale,bar:IsShown(),function(v) resize(bar,"ticker","tickscaled",v) end)
    window.back:SetAlpha(db.alpha/100)
    for _,tex in ipairs(backs) do tex:SetAlpha(db.alpha/100) end
    bar.back:SetAlpha(db.alpha/100)
    glide("tickw",db.tickw,bar:IsShown(),function(v)
        v = math.floor(v+0.5)
        bar:SetWidth(v)
        bar.line:SetWidth(v)
        clip:SetWidth(v-LOGO)
    end)
    bar:SetShown(db.ticker)
    populate()
    anchorToast()
    C_Timer.After(0.5,function() UI.Aside(true) end)      -- when it is done growing or shrinking
    if not db.alerts then
        for j = #queue, 1, -1 do queue[j] = nil end
        stopToast()
    end
    if options then options.refresh() end
end
function UI.Reset()
    db.pos, db.spot = {}, nil
    place(window,"window")
    place(bar,"ticker")
    aside(true)
    if options then place(options,"options") end
    anchorToast()
end

-- The settings window: four pages of switches, steppers and choices.
local OW, OROW = 420, 34
local function step(list) return function(v,way)
    local at = 1
    for j,n in ipairs(list) do if math.abs(n-v) < math.abs(list[at]-v) then at = j end end
    return list[math.max(1,math.min(#list,at+way))]
end end
local function buildOptions()
    options = box(UIParent,0,0,OW,426,"Frame","StonksOptions")
    options:Hide()
    options:SetScript("OnShow",function() UI.Anchor() end)
    options:SetScript("OnHide",function() UI.Anchor() end)
    panel(options,"options")
    options:SetFrameStrata("DIALOG")
    options:SetFrameLevel(window:GetFrameLevel()+60)
    table.insert(UISpecialFrames,"StonksOptions")
    local head = box(options,0,0,OW,40)
    shade(head,"head","foot")
    label(head,14,0,300,40,18,"SemiBold",nil,"white"):SetText("Settings")
    local close = box(head,OW-38,9,22,22,"Button")
    fill(close,"ink",0.8)
    glow(close,0.2)
    label(close,0,0,22,22,13,"SemiBold","CENTER","white"):SetText("X")
    close:SetScript("OnClick",function() options:Hide() end)
    local strip = box(options,0,40,OW,28)
    fill(strip,"strip")
    local pages, buttons, live, page, y = {}, {}, {}, nil, 0
    local function changed(full)
        if full then ns.Recompute() end
        UI.Settings()
    end
    local function row(text,hint)
        label(page,16,y,190,OROW-(hint and 14 or 0),13,"Medium",nil,"white"):SetText(text)
        if hint then label(page,16,y+18,270,14,11,"Medium",nil,"dim"):SetText(hint) end
        y = y + OROW + (hint and 4 or 0)
        return y - OROW - (hint and 4 or 0)
    end
    local function button(x,top,w,text,onClick)
        local b = box(page,x,top,w,24,"Button")
        b.bg = fill(b,"rest")
        glow(b,0.2)
        b.text = label(b,0,0,w,24,12,"SemiBold","CENTER","white")
        b.text:SetText(text)
        b:SetScript("OnClick",onClick)
        return b
    end
    local function toggle(key,text,hint,full)
        local top = row(text,hint)
        local b = box(page,OW-60,top+8,44,20,"Button")
        b.key = key
        local track = fill(b,"rest")
        glow(b,0.15)
        local knob = b:CreateTexture(nil,"ARTWORK")
        knob:SetTexture(WHITE)
        knob:SetSize(18,16)
        b:SetScript("OnClick",function()
            db[key] = not db[key]
            changed(full)
        end)
        live[#live+1] = function()
            track:SetVertexColor(rgb(db[key] and C.green or C.rest))
            knob:SetVertexColor(rgb(db[key] and C.ink or C.text))
            knob:ClearAllPoints()
            knob:SetPoint("LEFT",db[key] and 24 or 2,0)
        end
    end
    local function stepper(key,text,hint,move,show,full)
        local top = row(text,hint)
        local value = label(page,OW-120,top+6,78,24,13,"SemiBold","CENTER","white")
        for _,way in ipairs({-1,1}) do
            local b = button(way < 0 and OW-146 or OW-42,top+6,26,way < 0 and "-" or "+",function()
                db[key] = move(db[key],way)
                if window:IsShown() and not db.pos.options and (key == "w" or key == "scale") then
                    local x, top = window:GetRight(), window:GetTop()       -- grow away from these settings, so the button stays under the mouse
                    window:ClearAllPoints()
                    window:SetPoint("TOPRIGHT",UIParent,"BOTTOMLEFT",x,top)
                    save(window,"window")
                end
                easing = true
                if key == "w" or key == "n" then UI.Layout() end
                changed(full)
                easing = false
            end)
            b.key, b.way = key, way
        end
        live[#live+1] = function() value:SetText(show(db[key])) end
    end
    local function choice(key,text,names,w,full)
        local top = row(text)
        for j,name in ipairs(names) do
            local b = button(OW-16-(#names-j+1)*(w+4)+4,top+6,w,name,function()
                db[key] = name
                changed(full)
            end)
            b.key = key
            live[#live+1] = function() b.bg:SetVertexColor(rgb(db[key] == name and C.accent or C.rest)) end
        end
    end
    local function percent(v) return v .. "%" end
    local function start(j)
        page, y = box(options,0,76,OW,314), 0
        pages[j] = page
    end

    start(1)
    label(page,16,0,200,20,13,"Medium",nil,"white"):SetText("Colors")
    for j,s in ipairs(SKINS) do
        local b = box(page,16+(j-1)*78,24,74,44,"Button")
        b.skin = s.name
        local edge = fill(b,"rest")
        for part,hex in ipairs({s.navy,s.panel,s.accent,s.logo}) do
            local tex = b:CreateTexture(nil,"ARTWORK")
            tex:SetTexture(WHITE)
            tex:SetSize(17.5,22)
            tex:SetPoint("TOPLEFT",2+(part-1)*17.5,-2)
            tex:SetVertexColor(rgb(hex))
        end
        label(b,0,25,74,18,11,"SemiBold","CENTER","white"):SetText(s.name)
        glow(b,0.2)
        b:SetScript("OnClick",function()
            db.skin = s.name
            skin()
            if window:IsShown() then
                requote()
                render()
            end
            changed()
        end)
        live[#live+1] = function() edge:SetVertexColor(rgb(db.skin == s.name and C.accent or C.navy)) end
    end
    y = 78
    stepper("scale","Window size",nil,step({60,70,80,90,100,110,120,130,140,150}),percent)
    stepper("w","Window width","Or drag the bottom right corner",step({700,750,800,850,900,1000,1100,1200}),tostring)
    stepper("n","Rows shown",nil,function(v,way) return math.max(5,math.min(24,v+way)) end,tostring)
    stepper("alpha","Background","Lower lets the game show through",step({40,50,60,70,80,90,97,100}),percent)

    start(2)
    toggle("ticker","Show the ticker")
    toggle("lock","Lock it in place","So you can't drag it by accident. Shift-drag still moves it.")
    local top = row("Move it to")
    button(OW-168,top+6,74,"Top",function() db.pos.ticker = nil place(bar,"ticker") anchorToast() end)
    button(OW-90,top+6,74,"Bottom",function()
        db.pos.ticker = {"BOTTOM","BOTTOM",0,4}
        place(bar,"ticker")
        anchorToast()
    end)
    choice("show","Show",{"All","Mine","Buy / Sell"},74)
    stepper("tickw","Width",nil,step({400,500,600,700,760,850,1000,1200,1400,1600,1920,2400}),tostring)
    stepper("tickscale","Size",nil,step({60,70,80,90,100,110,120,130,150,175,200}),percent)
    stepper("speed","Speed","The mouse wheel rolls it by hand",step({0,20,45,80,130}),
        function(v) return v == 0 and "Still" or v < 33 and "Slow" or v < 63 and "Normal" or v < 105 and "Fast" or "Faster" end)

    start(3)
    toggle("alerts","Pop-up alerts")
    toggle("sound","Play a sound")
    toggle("scan","Scan the auction house","Looks for deals while it is open")
    toggle("onSELL","Tell me when to sell")
    toggle("onBUY","Tell me when to buy")
    toggle("onHOLD","Tell me when to hold")
    toggle("onSOLD","Bonk when I sell something")
    stepper("stay","Stay on screen",nil,step({6,8,12,20,30}),function(v) return v .. " sec" end)
    top = row("Try one","Drag the alert to where you want it")
    button(OW-168,top+6,74,"Alert",function() UI.Test() end)
    button(OW-90,top+6,74,"Bonk",function() UI.Ring(true) end)

    start(4)
    toggle("fit","Fit buys to my gold","Suggests how many each character can afford",true)
    stepper("share","Most gold on one item",nil,step({10,20,30,40,50,75,100}),percent,true)
    stepper("least","Smallest profit to show","Lists go lower with little gold",step({0,50000,100000,150000,200000,300000,500000}),function(v) return v == 0 and "Any" or v/10000 .. "g" end,true)
    choice("risk","Risk to show",{"All","No gambles","Safe only"},78,true)
    toggle("worn","List gear I'm wearing","Only what can still be sold",true)

    local foot = box(options,0,426-30,OW,30)
    fill(foot,"panel")
    page = foot
    local sure = false
    local reset
    reset = button(OW-168,3,152,"Reset all settings",function()
        if not sure then                                    -- ask once
            sure = true
            reset.text:SetText("Click again to reset")
            C_Timer.After(4,function() sure = false reset.text:SetText("Reset all settings") end)
            return
        end
        sure = false
        reset.text:SetText("Reset all settings")
        for k,v in pairs(ns.Defaults) do db[k] = v end
        db.pos = {}
        skin()
        UI.Layout()
        changed(true)
        UI.Reset()
        if window:IsShown() then requote() render() end
    end)
    label(foot,14,0,220,30,11,"Medium",nil,"dim"):SetText("Your watchlist is never reset")

    local names = {"Look","Ticker","Alerts","Buying"}
    local function turn(n)
        for j,p in ipairs(pages) do
            p:SetShown(j == n)
            buttons[j].on:SetShown(j == n)
        end
    end
    for j,name in ipairs(names) do
        local b = box(strip,(j-1)*OW/4,0,OW/4,28,"Button")
        b.on = fill(b,"accent")
        glow(b,0.15)
        label(b,0,0,OW/4,28,13,"SemiBold","CENTER","white"):SetText(name)
        b.page = j
        b:SetScript("OnClick",function() turn(j) end)
        buttons[j] = b
    end
    options.refresh = function() for _,f in ipairs(live) do f() end end
    turn(1)
end
function UI.Options()
    if not options then buildOptions() end                  -- built the first time it is opened
    if options:IsShown() then options:Hide() return end
    options.refresh()
    options:Show()
    options:Raise()
end
function UI.Test()
    stopToast()
    if queue[1] and queue[1].test then table.remove(queue,1) end
    table.insert(queue,1,{sig="SELL",title="Stonks test alert",big="12g 34s",what="each",reason="This is what an alert looks like. Drag it where you want it.",sound=true,test=true})
    advance()
end
function UI.Age(ts,t)
    UI.ts = ts
    if not ts then return end
    local message = (UI.house and UI.house .. ".  " or "") .. "Prices from " .. date("%H:%M",ts) .. ", " .. L.Age(ts,t) .. " old"
    age:SetText(message .. (L.Stale(ts,t) and tint(C.amber,"    Type /reload for newer prices") or ""))
end
-- Picks up alerts that a /reload cut off before they were shown, but not those of another realm or another purse.
function UI.Resume(player,login)
    whose = player
    if player and (login or db.me ~= player) then db.who = player end   -- open on whoever just logged in; a /reload keeps what was picked
    db.me = player
    for _,t in ipairs(db.queue) do
        if t.t and not t.shown and not t.live and now()-t.t < 1800 and t.h == db.house and (t.sig ~= "BUY" or t.who == player) then queue[#queue+1] = t end
    end
    db.queue = queue
end
-- Which auction house the prices are for, or what is wrong.
function UI.House(name,problem,ask)
    UI.house = name
    realms:SetShown(ask or false)
    if problem then
        UI.status = problem
        age:SetText(problem)
        populate({})
        if window:IsShown() then render() end
    end
end
function UI.Update(newLists,ticker,sums,player,people2)
    UI.status = nil
    columns[5] = ns.Season.guide and worths or trends
    lists, totals, people, profiles, traders = newLists, sums, {}, people2, {}
    for _,who in ipairs({player or "",db.who}) do           -- with nothing worth listing it is still that character's page, not everyone's
        if who ~= "" and profiles[who] and not sums[who] then sums[who] = {value=0,paid=0,profit=0} end
    end
    for who in pairs(sums) do people[#people+1] = who end
    table.sort(people,function(a,b)                         -- everyone, then who you are playing, then the richest
        if (a == "") ~= (b == "") then return a == "" end
        if (a == player) ~= (b == player) then return a == player end
        if sums[a].value ~= sums[b].value then return sums[a].value > sums[b].value end
        return a < b
    end)
    for who,p in pairs(profiles) do if p.g then traders[#traders+1] = who end end
    table.sort(traders,function(a,b)
        if (a == player) ~= (b == player) then return a == player end
        if profiles[a].g ~= profiles[b].g then return profiles[a].g > profiles[b].g end
        return a < b
    end)
    me = player
    buyer = db.who ~= "" and profiles[db.who] and profiles[db.who].g and db.who or player
    populate(ticker)
    prune()
    if window:IsShown() then                                -- a closed window catches up when it opens
        arrange()
        requote()
        render()
        if menu:IsShown() then                              -- refill the open list instead of closing it on the player
            menu:Hide()
            openMenu()
        end
    end
end
function UI.Todo(list,name)
    todo:SetShown(list ~= nil)
    window:SetClampRectInsets(0,0,0,list and -35 or 0)      -- keeps it on the screen too
    if not list then return end
    todo.title:SetText("Set up " .. name)
    for j=1,3 do
        local item, t = list[j], todo[j]
        t.box:SetShown(item ~= nil)
        t.text:SetShown(item ~= nil)
        if item then
            t.on:SetShown(item[2])
            t.text:SetText(tint(item[2] and C.dim or C.white,item[1]))
        end
    end
end
-- A newer version is out. "ready": a /reload loads it. "stuck": that was tried, so it has to wait until WoW is closed.
function UI.Reload()
    if type(db.newer) == "table" then
        if db.newer.tried then return end
        db.newer.tried = true
    end
    ReloadUI()
end
local function buildNotice()
    notice = box(UIParent,0,0,460,92,"Frame","StonksNotice")
    notice:Hide()
    notice:ClearAllPoints()
    notice:SetPoint("TOP",UIParent,"TOP",0,-140)
    notice:SetFrameStrata("FULLSCREEN_DIALOG")
    notice:EnableMouse(true)
    lift(notice,"green")
    fit(notice,460,92)
    fill(box(notice,1,1,458,3),"green")
    local guy = notice:CreateTexture(nil,"ARTWORK")
    guy:SetTexture(MEDIA .. "guy")
    guy:SetSize(87,87)
    guy:SetPoint("BOTTOMLEFT",1,1)
    notice.title = label(notice,104,9,346,22,16,"SemiBold",nil,"white")
    notice.text = label(notice,104,31,346,18,12)
    local function button(x,w,text,color,onClick)
        local b = box(notice,x,57,w,26,"Button")
        fill(b,color)
        glow(b,0.2)
        b.text = label(b,0,0,w,26,13,"SemiBold","CENTER","white")
        b.text:SetText(text)
        b:SetScript("OnClick",onClick)
        return b
    end
    notice.reload = button(104,110,"Reload","accent",function() UI.Reload() end)
    notice.later = button(222,80,"Later","rest",function() notice:Hide() end)
end
function UI.Newer(version,state,announce)
    footer.new:SetShown(version ~= nil)
    if not version then
        if notice then notice:Hide() end
        return
    end
    local ready = state == "ready"
    footer.new.text:SetText(ready and "New version out! Click to reload" or "Close WoW to get version " .. version)
    footer.new.bg:SetVertexColor(rgb(ready and C.accent or C.rest))
    if not announce then return end
    if not notice then buildNotice() end
    notice:SetScale(db.scale/100)
    notice.title:SetText(ready and "New version out!" or "Stonks " .. version .. " is waiting")
    notice.text:SetText(ready and "Stonks " .. version .. " is ready. Reloading takes a few seconds." or "Close WoW for 10 minutes and it installs by itself.")
    notice.reload:SetShown(ready)
    notice.later:ClearAllPoints()
    notice.later:SetPoint("TOPLEFT",ready and 222 or 104,-57)
    notice.later.text:SetText(ready and "Later" or "OK")
    notice:ClearAllPoints()
    notice:SetPoint("TOP",UIParent,"TOP",0,-140)
    notice:Show()
    dodge(notice)
    UI.Anchor()
end

-- After an update: which version is live now and what changed since the one this player had. Leaves by itself.
function UI.Arrived(version,changes)
    if not arrived then
        arrived = box(UIParent,0,0,460,140,"Frame","StonksArrived")
        arrived:Hide()
        arrived:SetFrameStrata("FULLSCREEN_DIALOG")
        arrived:SetClampedToScreen(true)
        arrived:EnableMouse(true)
        lift(arrived,"green")
        fill(box(arrived,1,1,458,3),"green")
        local guy = arrived:CreateTexture(nil,"ARTWORK")
        guy:SetTexture(MEDIA .. "guy")
        guy:SetSize(87,87)
        guy:SetPoint("BOTTOMLEFT",1,1)
        arrived.title = label(arrived,104,14,340,22,17,"SemiBold",nil,"white")
        arrived.keys, arrived.lines = {}, {}
        for j=1,3 do
            arrived.lines[j] = {dot=fill(box(arrived,104,0,4,4),"green"),text=label(arrived,116,0,328,32,12)}
            arrived.lines[j].text:SetJustifyV("TOP")
            arrived.lines[j].text:SetWordWrap(true)
        end
        for j,name in ipairs({"Open Stonks","Got it"}) do
            local b = box(arrived,104+(j-1)*126,0,j == 1 and 120 or 90,26,"Button")
            fill(b,j == 1 and "accent" or "rest")
            glow(b,0.2)
            b.text = label(b,0,0,j == 1 and 120 or 90,26,13,"SemiBold","CENTER","white")
            b.text:SetText(name)
            b:SetScript("OnClick",function()
                arrived:Hide()
                if j == 1 then open() end
            end)
            arrived.keys[j] = b
        end
        arrived.fade = arrived:CreateAnimationGroup()
        local fade = arrived.fade:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(0.2)
        fade:SetSmoothing("OUT")
        arrived:SetScript("OnHide",function() UI.Anchor() end)
    end
    arrived:SetScale(db.scale/100)
    arrived.title:SetText("Stonks " .. version .. " is now live!")
    local y = 44
    for j,f in ipairs(arrived.lines) do
        f.text:SetShown(changes[j] ~= nil)
        f.dot:SetShown(changes[j] ~= nil)
        if changes[j] then
            f.text:SetHeight(60)
            f.text:SetText(changes[j])
            local tall = math.max(16,math.ceil(f.text:GetStringHeight())+2)
            f.text:SetHeight(tall)
            f.text:SetPoint("TOPLEFT",116,-y)
            f.dot:ClearAllPoints()
            f.dot:SetPoint("TOPLEFT",arrived,"TOPLEFT",104,-y-6)
            f.dot:SetSize(4,4)
            y = y + tall + 4
        end
    end
    y = math.max(y + 8,62)
    for j,b in ipairs(arrived.keys) do b:SetPoint("TOPLEFT",104+(j-1)*126,-y) end
    fit(arrived,460,y+42)
    arrived:ClearAllPoints()
    arrived:SetPoint("TOP",UIParent,"TOP",0,-140)
    arrived:Show()
    arrived.fade:Play()
    dodge(arrived)
    UI.Anchor()
    local round = {}
    arrived.round = round
    local function leave()                                  -- not while someone is reading it
        if arrived.round ~= round or not arrived:IsShown() then return end
        if arrived:IsMouseOver() then C_Timer.After(2,leave) else arrived:Hide() end
    end
    C_Timer.After(30,leave)
end

-- What the walkthrough in Tour.lua draws with.
UI.Kit = {C=C, media=MEDIA, box=box, label=label, fill=fill, shade=shade, glow=glow, gradient=gradient, badge=badge, setBadge=setBadge,
    paintWith=paintWith, tint=tint, money=money, gain=gain, rgb=rgb, Settings=function() return db end}
function UI.Open() open() end
function UI.Init(settings)
    db = settings
    UI.status = "Loading prices..."
    skin()
    buildWindow()
    buildBar()
    buildBeacon()
    buildToast()
    UI.Layout()
    age:SetText(UI.status)
    showQuote(nil)
    populate({})
    UI.Settings()
end
