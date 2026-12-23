-- Just enough of VISE and the game to run the whole of outfit_bag.luau outside it (Lua 5.3).
local PED = { jason = string.rep("j", 16), lucia = string.rep("l", 16) }
local HASH = { jason = 0x072B3FF4, lucia = 0xD058819F }
local NONE, UNARMED = string.rep("\0", 16), 0x5595784F
local RIFLE, SMG, SHOTGUN, PISTOL = 0xE685E32F, 0x78F78BAD, 0x218CBD7D, 0x5875B5DC
local KIND = { [RIFLE] = 1, [SMG] = 1, [SHOTGUN] = 1, [PISTOL] = 2 }
function table.find(t, v) for i, x in ipairs(t) do if x == v then return i end end end
function table.clone(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
buffer = { create = function() return { v = 0 } end, readu32 = function(b, at) return at == 0 and b.v or 0 end, writeu32 = function(b, at, v) if at == 0 then b.v = v end end,
    tostring = function(b) return tostring(b.v) end, fromstring = function(s) return { v = s } end }
local G, ticks, unloads
local function eq(a, b, w) if a ~= b then error((w or "") .. " got " .. tostring(a) .. ", want " .. tostring(b), 2) end end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local function later(s, f) table.insert(G.later, { at = G.t + s, f = f }) end
local yes, no = function() return true end, function() return false end
local N = {
    ["PLAYER::PLAYER_PED_ID"] = function() return PED[G.who] end,
    ["PLAYER::_GET_PLAYER_CHARACTER_HASH"] = function() return HASH[G.who] end,
    ["PLAYER::IS_PLAYER_PLAYING"] = yes, ["CAMERA::IS_SCREEN_FADED_IN"] = yes,
    ["DLC::GET_IS_LOADING_SCREEN_ACTIVE"] = no, ["DLC::GET_IS_INITIAL_LOADING_SCREEN_ACTIVE"] = no,
    ["ENTITY::DOES_ENTITY_EXIST"] = function(h) return h == PED.jason or h == PED.lucia end,
    ["ENTITY::GET_ENTITY_COORDS"] = function() return 0, 0, 0 end,
    ["ENTITY::GET_ENTITY_HEALTH"] = function() return 100 end,
    ["PED::IS_PED_SHOOTING"] = function() return G.shooting end,
    ["PED::IS_PED_SWIMMING"] = function() return G.swim end,
    ["PED::IS_PED_IN_ANY_VEHICLE"] = function() return G.driving end,
    ["INTERIOR::GET_INTERIOR_FROM_ENTITY"] = function() return 5 end,
    ["STREAMING::IS_MODEL_VALID"] = yes,
    ["MISC::_REQUEST_OUTFIT_COLLECTION"] = function() return 1 end,
    ["MISC::_COPY_PED_OUTFIT_TO_COLLECTION"] = yes, ["MISC::_INSERT_OUTFIT_COLLECTION_ITEM"] = yes,
    ["VISE::_GET_OUTFIT_COLLECTION_ITEM"] = function(_, i) return i < 3 and "0x000000000000000" .. (i + 1) or "0x0000000000000000" end,
    ["WEAPON::GET_CURRENT_PED_WEAPON"] = function(_, o) o.v = G.cur return true end,
    ["WEAPON::_GET_CURRENT_PED_WEAPON_GUID"] = function(_, o) o.v = G.cur return true end,
    ["WEAPON::HAS_PED_GOT_WEAPON"] = function(_, h) if G.blind then error("no answer") end return G.have[h] ~= nil and not G.away[h] end,
    ["WEAPON::SET_CURRENT_PED_WEAPON"] = function(_, h) if G.sticky then return end if h == UNARMED or (G.have[h] and not G.away[h]) then if G.cur ~= UNARMED then G.back = G.cur end G.cur = h end end,
    ["WEAPON::GET_PED_WEAPON_GUID_AT_ATTACH_POINT"] = function(_, o, at) local h = at == 0 and G.cur or at == 9 and G.back if not h or h == UNARMED or (at == 9 and h == G.cur) then return false end o.v = h return true end,
    ["WEAPON::_SET_PED_WEAPON_ATTACH_POINT_VISIBILITY"] = function(_, at, on) G.unseen[at] = not on or nil end,
    ["WEAPON::_GET_CURRENT_AMMO_TYPE_FROM_GUID"] = function(_, g) return g.v end,
    ["WEAPON::GET_PED_AMMO_BY_TYPE"] = function(_, t) return G.ammo[t] or 0 end,
    ["WEAPON::SET_PED_AMMO_BY_TYPE"] = function(_, t, n) G.ammo[t] = n end,
    ["INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED"] = function(p) return p == PED.jason and 3 or 2 end,
    ["INVENTORY::INVENTORY_GET_INVENTORY_ITEM"] = function(own, g) eq(own, G.who == "jason" and 3 or 2); if G.blind then error("no answer") end return G.have[g.v] ~= nil end,
    ["INVENTORY::_REMOVE_INVENTORY_ITEM_BY_GUID"] = function(own, g) eq(own, G.who == "jason" and 3 or 2); assert(G.cur ~= g.v, "still in the hand"); if G.refuse or not G.have[g.v] then return 0 end later(0.2, function() G.away[g.v] = true end) return 1 end,
    ["INVENTORY::_REMOVE_INVENTORY_GUID_FOR_MOVE"] = function(own, g) eq(own, G.who == "jason" and 3 or 2); if G.full or not G.have[g.v] then return 0 end later(0.2, function() G.away[g.v] = nil end) return 1 end,
    ["WEAPON::_IS_WEAPON_THROWABLE"] = function(h) return h == 777 end,
    ["VISE::_GIVE_ITEM_TO_PED"] = function(_, h, _, fit)
        assert(fit == 0, "may drop a weapon")
        later(0.3, function()
            local n = 0
            for x in pairs(G.have) do if KIND[x] == KIND[h] then n = n + 1 end end
            if n < 2 then G.have[h] = "new"; G.ammo[h] = (G.ammo[h] or 0) + G.gift end
        end)
        return 1
    end,
}
local screen, huds, drawn
local function boot()
    ticks, unloads, huds, screen = {}, {}, {}, nil
    vise = {
        log = function(t) if t:find("error:") then error(t, 0) end end,
        storage = { get = function(k) return copy(G.storage[k]) end, set = function(k, v) if not G.writes then return false end G.storage[k] = copy(v) return true end },
        native = { available = yes, handle_valid = function(h) return h ~= NONE end, call = function(n, _, ...) if N[n] then return N[n](...) end end },
        input = { just_pressed = function(k) return G.keys[k] == true end }, memory = {}, mm3_64 = function(s) return s end, joaat = function(s) return s end,
        on_tick = function(f) table.insert(ticks, f) end, on_unload = function(f) table.insert(unloads, f) end, ui = {}, gameui = {},
    }
    local libs = {}
    libs.ui_kit = { notify = function(t) assert(#t <= 42, "too long for the notice: " .. t); table.insert(G.notices, t) end, hud = function(f) table.insert(huds, f) end, busy = function() return screen ~= nil end,
        focus = function(s) screen = s; s:_opened() end,
        tick = function()
            if screen and screen:update() == false then screen:_closed(); screen = nil end
            drawn = {}
            if screen then screen:draw() end
            for _, f in ipairs(huds) do f() end
        end }
    libs.ui_kit_draw = { width = function() return 1920 end, cap_size = function(c) return c end, picture = function(p) return p end,
        rect = function(x, y, w, h, c) table.insert(drawn, { "rect", x, y, w, h, c }) end,
        text = function(t, x, y, o) table.insert(drawn, { "text", t, x, y, o }) end,
        image = function(p, x, y, w, h, _, uv) table.insert(drawn, { "image", p, x, y, w, h, uv }) end }
    local map = { up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT", accept = "RETURN", back = "BACK", alt = "SPACE" }
    libs.ui_kit_input = { pressed = function(a) return G.keys[map[a]] == true end, settle = function() end }
    libs.body_prop = { new = function() return { model_i = 1, update = function() end, remove = function() end, stage = "none" } end }
    libs.game_ui = { blip = function() return 1 end }
    libs.world_nav = { COLORS = { YELLOW = 1 } }
    libs.npc_director = { request_model = function() end }
    require = function(n) return assert(libs[n], n) end
    assert(load(SOURCE, "=outfit_bag"))()
end
local function run(s)
    for _ = 1, math.ceil(s * 60) do
        G.t = G.t + 1 / 60
        for i = #G.later, 1, -1 do if G.later[i].at <= G.t then table.remove(G.later, i).f() end end
        for _, f in ipairs(ticks) do f(1 / 60) end
        G.keys = {}
    end
end
local function press(k) G.keys[k] = true; run(1 / 60) end
local function start(off)
    G = { who = "lucia", have = {}, cur = UNARMED, ammo = {}, away = {}, unseen = {}, gift = 0, later = {}, t = 0, writes = true, notices = {}, keys = {},
        shooting = false, swim = false, driving = false,
        storage = { store = false, bag_lucia = { on = not off, style = "backpack", color = "red", wear = "back" }, bag_jason = { on = true } } }
    boot(); run(12)
end
local function weapons(n) -- opens them, at place n
    if not screen then press("F2"); run(0.3) end
    assert(screen, "F2 does not open"); press("2")
    for _ = 1, 6 do
        local at
        for _, d in ipairs(drawn) do if d[1] == "rect" and d[4] == 6 and d[5] == 94 then at = (d[3] - 166) // 106 + 1 end end
        if at == n then return end
        press("DOWN")
    end
    error("place " .. n)
end
local function use(n) weapons(n); press("RETURN") end
local function W(n, p) return G.storage["weapon_" .. (p or "lucia") .. "_" .. n] end
local function away(h) return G.away[h] == true end
local function new_ped() run(0.1); PED.lucia = PED.lucia == string.rep("l", 16) and string.rep("m", 16) or string.rep("l", 16) end
local function arm(h, n) G.have[h] = "gold, scope"; G.cur = h; if n then G.ammo[h] = n end end
local function told(s) for _, n in ipairs(G.notices) do if n:find(s, 1, true) then return end end error("not told: " .. s .. " / " .. tostring(G.notices[#G.notices]), 2) end
local function shows(s) for _, d in ipairs(drawn) do if d[1] == "text" and d[2]:find(s, 1, true) then return true end end return false end

local T = {}
function T.outfit_and_weapon_in_one_bag()
    start(); press("F2"); run(0.3); press("1"); press("RETURN"); run(1); assert(G.storage.lucia_1, "outfit not packed")
    press("BACK"); arm(RIFLE, 90); use(1); run(3)
    eq(W(1).hash, RIFLE); eq(G.cur, UNARMED); eq(away(RIFLE), true); told("Packed"); assert(G.storage.lucia_1, "outfit lost")
    boot(); run(12); use(1); run(3)
    eq(G.have[RIFLE], "gold, scope", "changes lost"); eq(G.cur, RIFLE); eq(away(RIFLE), false); eq(W(1), nil); eq(G.ammo[RIFLE], 90); assert(G.storage.lucia_1)
end
function T.outfit_page_still_works()
    start(); press("F2"); run(0.3); press("2"); press("1"); assert(shows("PACK WHAT YOU'RE WEARING")); press("RETURN"); run(1)
    press("RIGHT"); run(0.1); eq(G.storage.lucia_1.name, "Casual"); press("UP"); run(0.1); press("BACK"); eq(screen, nil)
end
function T.two_places() start(); for i = 1, 2 do arm(100 + i); use(i); run(3) end
    for i = 1, 2 do eq(W(i).hash, 100 + i) end; weapons(1); assert(shows("WEAPONS  2/2")); press("BACK")
    arm(103); weapons(1); assert(not shows("EMPTY"), "a third place"); press("BACK"); run(3); eq(W(3), nil); eq(away(103), false) end
function T.bag_in_trunk() start(true); arm(RIFLE); use(1); run(3); eq(away(RIFLE), false); eq(W(1), nil); told("out of your trunk"); weapons(1); assert(shows("THE BAG IS IN YOUR TRUNK")) end
function T.throwables() for _, h in ipairs({ 777, 0xC24E18BF }) do start(); arm(h, 5); use(1); run(3); eq(W(1), nil); eq(away(h), false); eq(G.cur, h); eq(G.ammo[h], 5); told("Throwables") end end
function T.empty_hand() start(); use(1); run(1); told("Hold the weapon") end
function T.game_does_not_listen() start(); arm(RIFLE); G.refuse = true; use(1); run(5); eq(G.cur, RIFLE); eq(W(1), nil); told("You keep it") end
function T.never_leaves_the_hand() start(); arm(RIFLE); G.sticky = true; use(1); run(5); eq(W(1), nil); eq(away(RIFLE), false); told("You keep it") end
function T.not_on_the_body() start(); arm(RIFLE); use(1); run(3); eq(G.unseen[9], true); use(1); run(3); eq(G.cur, RIFLE); eq(G.unseen[9], nil)
    use(1); run(3); eq(G.unseen[9], true); for _, f in ipairs(unloads) do f("reload") end; eq(G.unseen[9], nil) end
function T.game_does_not_give_back() start(); arm(RIFLE); use(1); run(3); G.full = true; use(1); run(8); eq(W(1).hash, RIFLE); eq(away(RIFLE), true); told("No room"); G.full = false; use(1); run(3); eq(G.cur, RIFLE) end
function T.older_save_loaded() start(); arm(RIFLE); use(1); run(3); G.away = {}; G.cur = RIFLE; new_ped(); run(14); eq(away(RIFLE), true); eq(G.cur, UNARMED); eq(W(1).hash, RIFLE); use(1); run(3); eq(G.have[RIFLE], "gold, scope"); eq(G.cur, RIFLE) end
function T.same_kind_bought() start(); arm(RIFLE); use(1); run(3); N["INVENTORY::_REMOVE_INVENTORY_ITEM_BY_GUID"], keep = function() count = count + 1 return 0 end, N["INVENTORY::_REMOVE_INVENTORY_ITEM_BY_GUID"]; count = 0; G.away = {}; run(20); N["INVENTORY::_REMOVE_INVENTORY_ITEM_BY_GUID"] = keep; eq(count, 5) end
function T.not_in_this_save() start(); arm(RIFLE); use(1); run(3); G.have, G.away = {}, {}; use(1); run(3); eq(G.have[RIFLE], "new"); eq(W(1), nil); eq(G.cur, RIFLE) end
function T.crash_at_any_time() for i = 1, 90 do start(); arm(RIFLE); use(1); run(i / 60); boot(); run(18); eq(G.have[RIFLE], "gold, scope"); eq(away(RIFLE), W(1) ~= nil, "packing " .. i)
    if W(1) then use(1); run(i / 60); boot(); run(18); eq(away(RIFLE), W(1) ~= nil, "taking " .. i) end end end
function T.script_stops() start(); arm(RIFLE); use(1); run(3); for _, f in ipairs(unloads) do f("reload") end; boot(); run(12); eq(away(RIFLE), true); eq(W(1).hash, RIFLE) end
function T.other_character() start(); arm(RIFLE); use(1); run(3); G.who = "jason"; run(12); eq(W(1, "jason"), nil); G.who = "lucia"; run(12); use(1); run(3); eq(G.cur, RIFLE) end
function T.other_character_midway() start(); arm(RIFLE); use(1); run(0.3); G.who = "jason"; run(10); eq(W(1, "jason"), nil); eq(W(1), nil); eq(away(RIFLE), false) end
function T.no_save() start(); arm(RIFLE); G.writes = false; use(1); run(4); eq(away(RIFLE), false); eq(G.cur, RIFLE); told("You keep the weapon")
    G.writes = true; use(1); run(3); G.writes = false; use(1); run(3); eq(away(RIFLE), true); told("stays in the bag") end
function T.no_answer() start(); arm(RIFLE); use(1); G.blind = true; run(6); G.blind = false; run(3); eq(W(1), nil); eq(away(RIFLE), false); eq(G.cur, RIFLE); use(1); run(3); G.blind = true; use(1); run(1); eq(W(1).hash, RIFLE); told("Not now") end
local function old() start(); G.storage.weapon_lucia_1 = { hash = RIFLE, ammo_type = RIFLE, ammo = 60 }; G.ammo[RIFLE] = 30; boot(); run(12) end
function T.old_place() old(); G.gift = 25; use(1); run(3); eq(G.have[RIFLE], "new"); eq(G.ammo[RIFLE], 90); eq(W(1), nil); eq(G.storage.weapon_move_lucia, nil) end
function T.old_place_no_room() old(); arm(SMG); arm(SHOTGUN); use(1); run(8); eq(W(1).hash, RIFLE); told("No room") end
function T.old_place_already_carried() old(); arm(RIFLE); use(1); run(2); eq(W(1).hash, RIFLE); told("already have") end
function T.old_place_crash() old(); use(1); ticks = {}; run(1); boot(); run(12); eq(W(1), nil, "twice"); eq(G.have[RIFLE], "new") end
function T.in_a_fight_but_not_driving() start(); arm(RIFLE); G.shooting = true; run(0.1); G.shooting = false; use(1); run(3); eq(W(1).hash, RIFLE); G.driving = true; use(1); run(3); eq(W(1).hash, RIFLE); told("Get out of the vehicle") end

local names, bad, out = {}, 0, {}
for n in pairs(T) do table.insert(names, n) end
table.sort(names)
for _, n in ipairs(names) do
    local ok, why = pcall(T[n])
    bad = bad + (ok and 0 or 1)
    table.insert(out, (ok and "ok    " or "FAIL  ") .. n .. (ok and "" or " -> " .. tostring(why)))
end
RESULT = table.concat(out, "\n") .. string.format("\n%d tests, %d failed", #names, bad)
-- The weapons as drawn, one piece a line, for a picture of them
start(); arm(RIFLE, 90); use(1); run(3); arm(PISTOL, 34); use(2); run(3); weapons(2); run(0.5)
local L = {}
for _, d in ipairs(drawn) do
    local c = d[1] == "rect" and d[6] or d[1] == "text" and d[5].color or { 0, 0, 0, 1 }
    local v = d[1] == "text" and { d[2], d[3], d[4], d[5].size, d[5].align or "left", d[5].face } or { d[2], d[3], d[4], d[5], d[6] }
    if d[1] == "rect" then v[5] = nil end
    local uv = d[1] == "image" and table.concat(d[7], ",") or ""
    table.insert(L, d[1] .. "\t" .. table.concat(v, "\t") .. "\t" .. table.concat(c, ",") .. "\t" .. uv)
end
DRAWN = table.concat(L, "\n")
