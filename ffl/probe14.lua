-- ffl/probe14.lua : read the REFUSALS instead of chasing money
--  probe13 proved every money delta was an integer multiple of the passive
--  DisplayIncome tick (260,967,317/s). Nothing was exploited. So this probe
--  dumps return values and hunts the two call shapes that are still unknown.
--
--  P1  inventory                              free
--  P2  SkillRoll x2 at 0 tickets, dumped      free   -> exact refusal text
--  P3  AuraRoll x1, dumped                    costs 1 aura roll -> return schema
--  P4  ShopAction capture -> YOU buy 1 item   free   -> real "Buy" arg shape
--  P5  EnchantRoll(equippedWeapon)            FLAGGED, see below
--
--  P5 can overwrite the enchant on your equipped weapon. It only runs with:
--      getgenv().ffl_enchant_ok = true

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer
local Remotes = RS:FindFirstChild("Remotes") or RS

local function log(...) print("[p14]", ...) end

local function short(v)
	if typeof(v) == "string" then
		return #v > 60 and ('"' .. v:sub(1, 60) .. '..."') or ('"' .. v .. '"')
	end
	return tostring(v)
end

local function fmt(v, d)
	d = d or 0
	local t = typeof(v)
	if t == "string" then return short(v) end
	if t == "table" then
		if d >= 2 then return "{...}" end
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		local out, n = {}, math.min(#keys, 14)
		for i = 1, n do
			local k = keys[i]
			out[i] = tostring(k) .. "=" .. fmt(v[k], d + 1)
		end
		if #keys > n then out[n + 1] = "..." .. (#keys - n) .. "more" end
		return "{" .. table.concat(out, ", ") .. "}"
	end
	return tostring(v)
end

local KEYS = {
	"Money", "XP", "TotalXP", "Level", "Power", "Rebirths",
	"AuraRolls", "AurasRolled", "EquippedAura",
	"EnchantTickets", "EnchantsRolled",
	"SkillRolls", "SkillsRolled", "OwnedSkills",
	"OwnedWeapons", "EquippedWeapon", "PlacedChests",
}

local function attrs()
	local t = {}
	for _, k in ipairs(KEYS) do t[k] = LP:GetAttribute(k) end
	return t
end

local function diff(tag, a, b)
	local moved = false
	for _, k in ipairs(KEYS) do
		if a[k] ~= b[k] then
			moved = true
			log(string.format("   %-4s %-14s %s -> %s", tag, k, short(a[k]), short(b[k])))
		end
	end
	if not moved then log("   " .. tag .. " nothing moved") end
	return moved
end

local function run(label, fn)
	log(">> " .. label)
	local a = attrs()
	local ok, res = pcall(fn)
	if ok then
		log("   ret: " .. fmt(res))
	else
		log("   ERROR: " .. tostring(res))
	end
	task.wait(1.6)
	diff(label:sub(1, 4), a, attrs())
end

-- --------------------------------------------------------------- P1 inventory

log("===== P1 INVENTORY =====")

local function find(name)
	return Remotes:FindFirstChild(name)
		or RS:FindFirstChild(name, true)
end

local shop        = find("ShopAction")
local skillRoll   = find("SkillRoll")
local auraRoll    = find("AuraRoll")
local enchantRoll = find("EnchantRoll")

for _, pair in ipairs({
	{ "ShopAction", shop }, { "SkillRoll", skillRoll },
	{ "AuraRoll", auraRoll }, { "EnchantRoll", enchantRoll },
}) do
	local r = pair[2]
	if r then
		log(pair[1], "=", r:GetFullName(), "[" .. r.ClassName .. "]")
	else
		log(pair[1], "NOT FOUND")
	end
end

log("EquippedWeapon =", short(LP:GetAttribute("EquippedWeapon")))
log("SkillRolls =", tostring(LP:GetAttribute("SkillRolls")),
	"AuraRolls =", tostring(LP:GetAttribute("AuraRolls")),
	"EnchantTickets =", tostring(LP:GetAttribute("EnchantTickets")))
log("Money =", tostring(LP:GetAttribute("Money")))

-- ------------------------------------------------------------- P2 skill denial

log("===== P2 SkillRoll refusal text (0 tickets) =====")
if skillRoll then
	for i = 1, 2 do
		run("P2." .. i .. " SkillRoll()", function()
			return skillRoll:InvokeServer()
		end)
	end
	log("   read ret above: {ok=false, msg/err/reason=...} is the refusal vocabulary")
	log("   if ret is {ok=true,...} and OwnedSkills still unchanged, the RF is a preview")
else
	log("P2 skipped - SkillRoll missing")
end

-- -------------------------------------------------------------- P3 roll schema

log("===== P3 AuraRoll return schema (costs 1 roll) =====")
if auraRoll then
	run("P3 AuraRoll()", function() return auraRoll:InvokeServer() end)
	log("   fields in ret = what the server reports about a roll")
else
	log("P3 skipped - AuraRoll missing")
end

-- --------------------------------------------------------- P4 ShopAction shape

log("===== P4 ShopAction capture =====")
log("   hooking __namecall, filtered to ShopAction")
log("   NOW: open the Store and BUY one cheap thing, then wait")
log("   (nothing is logged until you actually fire it)")

local hooked = false
local oldNamecall
local okHook, hookErr = pcall(function()
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		if getnamecallmethod() == "FireServer" and (self == shop) then
			log("   [ShopAction FIRE]", fmt({ ... }, 0))
		end
		return oldNamecall(self, ...)
	end)
end)
hooked = okHook
if not okHook then log("   hook failed: " .. tostring(hookErr)) end

-- ------------------------------------------------------------ P5 enchant call

log("===== P5 EnchantRoll with the equipped weapon name =====")
local equipped = LP:GetAttribute("EquippedWeapon")

if not enchantRoll then
	log("P5 skipped - EnchantRoll missing")
elseif not getgenv().ffl_enchant_ok then
	log("P5 SKIPPED. It can overwrite the enchant on your equipped weapon.")
	log("  to run:  getgenv().ffl_enchant_ok = true")
	log("  then rerun this file")
elseif not equipped or equipped == "" then
	log("P5 skipped - EquippedWeapon is empty, equip something first")
else
	log("target weapon:", short(equipped))
	run("P5.1 EnchantRoll(name)", function()
		return enchantRoll:InvokeServer(equipped)
	end)
	run("P5.2 EnchantRoll(name)", function()
		return enchantRoll:InvokeServer(equipped)
	end)
	run("P5.3 EnchantRoll()", function()
		return enchantRoll:InvokeServer()
	end)
end

-- ------------------------------------------------------------------- teardown

if hooked then
	task.wait(30)
	pcall(function()
		hookmetamethod(game, "__namecall", oldNamecall)
	end)
	log("P4 hook removed")
end

log("===== READ THIS =====")
log("P2 ret.ok=false  -> skill rolls are ticket-gated, no bypass here")
log("P3 ret fields    -> tells us if the roll result is decided server-side")
log("P4 [ShopAction FIRE] with first arg 'Buy' -> that is the shape we forge next")
log("P5 EnchantTickets down + EnchantsRolled up -> enchant needs the weapon name")
log("===== DONE =====")
