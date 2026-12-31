-- The walkthrough: five pictures the first time Stonks runs, and again from the ? button or /stonks tour.
-- The pictures are drawn with the same parts as the real window, so they follow the chosen colors. Every item, name and price in them is made up.
local _, ns = ...
local L, UI = ns.Logic, ns.UI
local K = UI.Kit
local C, box, label, fill, shade, glow, badge, setBadge = K.C, K.box, K.label, K.fill, K.shade, K.glow, K.badge, K.setBadge
local paintWith, tint, money, gain, rgb = K.paintWith, K.tint, K.money, K.gain, K.rgb
local MEDIA, WHITE = K.media, "Interface\\Buttons\\WHITE8X8"
local WIDE, STAGE, HIGH, LEFT, INNER = 640, 252, 440, 32, 576
local tour, step
local pictures, dots = {}, {}

local function icon(f, x, y, size, name)
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    tex:SetPoint("TOPLEFT", x, -y)
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    tex:SetTexture("Interface\\Icons\\" .. name)
end
-- Text with colors inside it has to be written again when the skin changes.
local function words(s, make) paintWith(function() s:SetText(make()) end) end
local function signal(f, x, y, w, h, size, sig)
    local b = badge(f, x, y, w, h, size)
    paintWith(function() setBadge(b, sig) end)
end
local function versus(over, text) return tint(over and C.amber or C.green, text) end

-- One table: columns are {title, width, align}, and each cell is text or a function that makes it.
local function sheet(f, y, columns, items, size, tall)
    local x = LEFT
    for _, col in ipairs(columns) do
        label(f, x, y, col[2] - 4, 20, 12, "Medium", col[3], "dim"):SetText(col[1])
        x = x + col[2]
    end
    for j, item in ipairs(items) do
        local row = box(f, LEFT, y + 20 + (j - 1) * tall, INNER, tall)
        if j % 2 == 1 then fill(row, "row") end
        signal(row, 0, (tall - 16) / 2, 56, 16, 10, item[1])
        icon(row, 62, (tall - 18) / 2, 18, item[2])
        x = 0
        for k, col in ipairs(columns) do
            local cell = item[k + 1]
            if k > 1 then
                local pad = k == 2 and 24 or 0
                local s = label(row, x + pad, 0, col[2] - pad - 4, tall, size, k == 2 and "SemiBold" or "Medium", col[3], k == 2 and "white" or "text")
                if type(cell) == "function" then words(s, cell) else s:SetText(cell) end
            end
            x = x + col[2]
        end
    end
end

local function hello(f)
    local tape = box(f, 0, 34, WIDE, 30)
    fill(tape, "navy")
    fill(box(tape, 0, 28, WIDE, 2), "accent")
    local logo = box(tape, 0, 0, 104, 30)
    shade(logo, "logo", "head")
    local small = logo:CreateTexture(nil, "ARTWORK")
    small:SetTexture(MEDIA .. "guy")
    small:SetSize(30, 30)
    small:SetPoint("LEFT")
    label(logo, 37, 0, 66, 30, 15, "SemiBold", nil, "white"):SetText("STONKS")
    for j, t in ipairs({{"Murloc Caviar", 18000, true, "32% over", "INV_Misc_Fish_02"}, {"Gnomish Parts", 2200, false, "24% under", "INV_Misc_Gear_01"}}) do
        local x = 116 + (j - 1) * 246
        icon(tape, x, 5, 18, t[5])
        words(label(tape, x + 24, 0, 0, 28, 14, "SemiBold"), function() return tint(C.white, t[1]) .. "  " .. money(t[2]) .. "  " .. versus(t[3], t[4]) end)
    end

    local alert = box(f, 90, 88, 460, 72)
    shade(alert, "pop", "head")
    local guy = alert:CreateTexture(nil, "ARTWORK")
    guy:SetTexture(MEDIA .. "guy")
    guy:SetSize(72, 72)
    guy:SetPoint("LEFT")
    signal(alert, 84, 14, 52, 18, 12, "SELL")
    label(alert, 144, 12, 308, 22, 15, "SemiBold", nil, "white"):SetText("Murloc Caviar  1g 80s")
    label(alert, 84, 38, 366, 18, 12):SetText("Hit your sell price  -  on Moneybags")

    for j, s in ipairs({{"BUY", "It's cheap right now"}, {"SELL", "Time to cash in"}, {"HOLD", "Sit tight, not yet"}}) do
        local x = LEFT + (j - 1) * 200
        signal(f, x, 190, 48, 20, 12, s[1])
        label(f, x + 56, 190, 136, 20, 13):SetText(s[2])
    end
end

local function own(f)
    local fish = {p=18000, c=11000}
    local quote = box(f, LEFT, 14, INNER, 96)
    fill(quote, "navy")
    icon(quote, 12, 12, 32, "INV_Misc_Fish_02")
    label(quote, 54, 9, 200, 20, 16, "SemiBold", nil, "white"):SetText("Murloc Caviar")
    label(quote, 54, 28, 220, 16, 12, "Medium", nil, "dim"):SetText("Hit your sell price  -  on Moneybags")
    label(quote, 12, 50, 100, 22, 20, "SemiBold", nil, "white"):SetText(money(fish.p))
    words(label(quote, 100, 53, 180, 18, 13, "SemiBold"), function() return versus(true, "32% over") .. tint(C.dim, " its usual price") end)
    words(label(quote, 12, 74, 290, 16, 12), function()
        return tint(C.dim, "Own ") .. "20   " .. tint(C.dim, "Paid ") .. money(fish.c) .. "   " .. tint(C.dim, "Profit ") .. gain(L.Profit(fish, 20))
    end)
    local plot = box(quote, 312, 10, 252, 76)
    local shape = {20,24,22,18,15,17,21,19,14,10,12,16,20,26,24,29,34,31,36,42,40,45,43,49,54,52,58,61,59,66}
    for j, v in ipairs(shape) do
        local bar, cap = plot:CreateTexture(nil, "BACKGROUND"), plot:CreateTexture(nil, "ARTWORK")
        bar:SetTexture(WHITE)
        bar:SetPoint("BOTTOMLEFT", (j - 1) * 8.4, 0)
        bar:SetSize(8.4, v)
        cap:SetTexture(WHITE)
        cap:SetPoint("BOTTOMLEFT", (j - 1) * 8.4, v)
        cap:SetSize(8.4, 2)
        paintWith(function()
            K.gradient(bar, C.rise, C.navy)
            cap:SetVertexColor(rgb(C.green))
        end)
    end
    local function line(sig, art, name, spot, who, n, p, c)
        return {sig, art, function() return name .. (spot and tint(C.dim, "  " .. spot) or "") end, who, tostring(n), money(p), function() return gain(L.Profit({p=p, c=c}, n)) end}
    end
    local items = {
        line("SELL", "INV_Misc_Fish_02", "Murloc Caviar", nil, "Moneybags", 20, 18000, 11000),
        line("HOLD", "INV_Potion_54", "Goblin Cough Syrup", "bank", "Pennypincher", 12, 9500, 8000),
        line("HOLD", "INV_Misc_Gear_01", "Gnomish Spare Parts", nil, "Moneybags", 40, 2200, 2500),
        line("LISTED", "INV_Sword_04", "Slightly Used Sword", nil, "Moneybags", 1, 65000, 40000)
    }
    sheet(f, 116, {{"Signal", 62}, {"Item", 214}, {"Held by", 100}, {"Qty", 40, "RIGHT"}, {"Cheapest", 80, "RIGHT"}, {"Profit", 80, "RIGHT"}}, items, 13, 26)
end

local function buy(f)
    local rock = {p=12000, r=18500}
    sheet(f, 12, {{"Signal", 62}, {"Item", 150}, {"Risk", 74}, {"Cheapest", 76, "RIGHT"}, {"How many", 68, "RIGHT"}, {"Costs", 66, "RIGHT"}, {"Could make", 80, "RIGHT"}},
        {{"BUY", "INV_Ore_Copper_01", "Shiny Rock", function() return tint(C.green, "Safe") end, money(rock.p), "12", money(rock.p * 12), function() return gain(L.Worth(rock, 12)) end}}, 14, 34)
    for _, c in ipairs({{212, 74, "How safe a bet"}, {366, 120, "Fits the gold you have"}, {508, 100, "After the 5% cut"}}) do   -- what the columns mean
        fill(box(f, c[1] + c[2] / 2, 68, 1, 14), "glow", 0.6)
        label(f, c[1] - 30, 84, c[2] + 60, 18, 12, "Medium", "CENTER", "glow"):SetText(c[3])
    end
    label(f, LEFT, 124, INNER, 20, 13, "SemiBold", nil, "white"):SetText("How often buys like these made money in past weeks")
    for j, r in ipairs({{"Safe", 8, "green", "About 8 times in 10"}, {"Riskier", 6, "amber", "About 6 times in 10"}, {"Gamble", 5, "red", "About half the time"}}) do
        local y = 152 + (j - 1) * 26
        label(f, LEFT, y, 70, 18, 13, "SemiBold", nil, r[3]):SetText(r[1])
        for n = 1, 10 do fill(box(f, 110 + (n - 1) * 24, y + 2, 20, 14), n <= r[2] and r[3] or "rest", n <= r[2] and 1 or 0.6) end
        label(f, 366, y, 240, 18, 13):SetText(r[4])
    end
end

local function earn(f)
    local function free() return tint(C.green, "Free") end
    local function plus(n) return function() return gain(n) end end
    sheet(f, 30, {{"Way", 62}, {"Item", 238}, {"Cheapest", 74, "RIGHT"}, {"How many", 68, "RIGHT"}, {"Costs", 58, "RIGHT"}, {"Could make", 76, "RIGHT"}},
        {{"GATHER", "INV_Ore_Copper_01", "Shiny Rock", "1g 20s", "40", free, plus(446800)},
        {"HUNT", "INV_Misc_Fish_02", "Murloc Caviar", "1g 80s", "12", free, plus(201000)},
        {"CRAFT", "INV_Potion_54", "Goblin Cough Syrup", "95s 0c", "10", "4g 20s", plus(46400)},
        {"VENDOR", "INV_Misc_Food_15", "Suspicious Stew", "15s 0c", "10", "50s 0c", plus(8900)}}, 13, 36)
end

local function setup(f)
    for j, s in ipairs({{"INV_Misc_Bag_08", "Your bank", "What you have stored"}, {"INV_Letter_15", "Your mailbox", "What you bought and paid"}, {"Trade_Engineering", "Your professions", "What you can craft"}}) do
        local card = box(f, LEFT + (j - 1) * 197, 44, 182, 160)
        fill(card, "row")
        fill(box(card, 0, 0, 182, 3), "accent")
        icon(card, 65, 26, 52, s[1])
        label(card, 0, 92, 182, 22, 16, "SemiBold", "CENTER", "white"):SetText(s[2])
        label(card, 0, 116, 182, 18, 12, "Medium", "CENTER"):SetText(s[3])
    end
end

local steps = {
    {hello, "Welcome to Stonks", "It's a stock market for the auction house. Stonks watches the prices and tells you what to buy, sell and hold. You do the buying and selling yourself, so it never spends your gold."},
    {own, "See what you own", "The Portfolio adds up your items on all your characters, with what they're worth and your profit. Click an item for its price chart. A small \"bank\" by the name means it isn't in your bags."},
    {buy, "Find something to buy", "A green BUY sells well under its usual price: buy it, then list it for more. In a big city, the Auction tab looks for bargains while the auction house is open. Neutral ones like Booty Bay have their own prices."},
    {earn, "Short on gold? Start with Earn", "The Earn tab lists ways to make gold with your level and skills, and many of them are free to start. Click a line to see where to go. Want small tips too? Set the smallest profit to Any in Settings."},
    {setup, "Last step: open these three", "Do it once on each character, so Stonks knows what you have. A checklist under the window shows what is left. New prices and versions arrive by themselves: type /reload to load them."}
}

local function show(n)
    step = math.max(1, math.min(#steps, n))
    for j, s in ipairs(steps) do
        if j == step and not pictures[j] then               -- drawn the first time it is looked at
            pictures[j] = box(tour, 0, 0, WIDE, STAGE)
            s[1](pictures[j])
        end
        if pictures[j] then pictures[j]:SetShown(j == step) end
        dots[j].on:SetShown(j <= step)
    end
    tour.title:SetText(steps[step][2])
    tour.text:SetText(steps[step][3])
    tour.back:SetShown(step > 1)
    tour.next.text:SetText(step == #steps and "Open Stonks" or "Next")
    tour.fade:Play()
end

local function build()
    tour = box(UIParent, 0, 0, WIDE, HIGH, "Frame", "StonksTour")
    tour:Hide()
    tour:ClearAllPoints()
    tour:SetPoint("CENTER")
    tour:SetFrameStrata("DIALOG")
    tour:SetFrameLevel(200)                                 -- over the window and its settings
    tour:SetClampedToScreen(true)
    tour:EnableMouse(true)
    table.insert(UISpecialFrames, "StonksTour")
    fill(tour, "navy")
    fill(box(tour, 0, 0, WIDE, STAGE), "panel")
    fill(box(tour, 0, STAGE, WIDE, 2), "accent")
    label(tour, LEFT + 122, HIGH - 43, 220, 22, 11, "Medium", nil, "dim"):SetText("Made-up items and prices")
    tour.title = label(tour, LEFT, STAGE + 18, INNER, 28, 22, "SemiBold", nil, "white")
    tour.text = label(tour, LEFT, STAGE + 50, INNER, 60, 14)
    tour.text:SetWordWrap(true)
    tour.text:SetJustifyV("TOP")

    local function button(x, y, w, h, text, color, onClick)
        local b = box(tour, x, y, w, h, "Button")
        fill(b, color)
        glow(b, 0.2)
        b.text = label(b, 0, 0, w, h, 14, "SemiBold", "CENTER", "white")
        b.text:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end
    tour.close = button(WIDE - 28, 6, 22, 22, "X", "ink", function() tour:Hide() end)
    tour.back = button(WIDE - LEFT - 226, HIGH - 48, 90, 32, "Back", "rest", function() show(step - 1) end)
    tour.next = button(WIDE - LEFT - 128, HIGH - 48, 128, 32, "Next", "accent", function()
        if step < #steps then return show(step + 1) end
        tour:Hide()
        UI.Open()
    end)
    for j in ipairs(steps) do
        local b = box(tour, LEFT + (j - 1) * 22 - 6, HIGH - 43, 22, 22, "Button")
        local dot = box(b, 6, 6, 10, 10)
        fill(dot, "rest")
        b.on = fill(dot, "green", 1, "ARTWORK")             -- one frame, two layers: frames side by side have no fixed order
        b.step = j
        glow(b, 0.15)
        b:SetScript("OnClick", function() show(j) end)
        dots[j] = b
    end
    tour.fade = tour:CreateAnimationGroup()
    local fade = tour.fade:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.4)
    fade:SetToAlpha(1)
    fade:SetDuration(0.15)
    tour:SetScript("OnHide", function() if not tour:IsShown() then K.Settings().toured = true end end)      -- not when the whole interface is hidden
end

function UI.Tour()
    if not tour then build() end
    tour:SetScale(K.Settings().scale / 100)
    show(1)
    tour:Show()
    tour:Raise()
end
-- Once per account, never in the middle of a fight.
function UI.Welcome()
    if not K.Settings().toured and not InCombatLockdown() and not (tour and tour:IsShown()) then UI.Tour() end
end
