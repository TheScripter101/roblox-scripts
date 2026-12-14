-- ffl/probe13.lua : three targeted write tests derived from the probe12 report
--  A) ShopAction "Sell" forgery      - sell an item the server thinks you own
--  B) SkillRoll at zero tickets      - spam a solved zero-arg RemoteFunction
--  C) AuraRoll / EnchantRoll direct  - the remotes probe12 never saw
-- Every test measures player attributes before and after. No prints guess.
-- IRREVERSIBLE sub-tests are gated behind getgenv().ffl_go_risky = true

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer

local KEYS = {
	"Money", "XP", "TotalXP", "Level", "Power", "Rebirths",
	"AuraRolls", "AurasRolled", "EquippedAura",
	"EnchantTickets", "EnchantsRolled",
	"SkillRolls", "SkillsRolled", "OwnedSkills", "OwnedWeapons",
}

local function log(...) print("[p13]", ...) end

local function locate(name)
	local first
	for _, d in ipairs(RS:GetDescendants()) do
		if d.Name == name and (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) then
			first = first or d
		end
	end
	return first
end

local function attrs()
	local t = {}
	for _, k in ipairs(KEYS) do t[k] = LP:GetAttribute(k) end
	return t
end

local function short(v)
	if typeof(v) == "string" and #v > 60 then return v:sub(1, 60) .. "..." end
	return tostring(v)
end

local function diff(tag, a, b)
	local moved = false
	for _, k in ipairs(KEYS) do
		if a[k] ~= b[k] then
			moved = true
			log(string.format("   %-5s %-15s %s -> %s", tag, k, short(a[k]), short(b[k])))
		end
	end
	if not moved then log("   " .. tag .. " nothing moved") end
end

local function run(label, fn)
	log(">> " .. label)
	local a = attrs()
	local ok, res = pcall(fn)
	if ok then
		if res ~= nil then log("   ret: " .. short(res)) end
	else
		log("   ERROR: " .. tostring(res))
	end
	task.wait(1.6)
	diff(label, a, attrs())
end

-- ------------------------------------------------------------------ inventory

log("===== REMOTE INVENTORY =====")
local shop        = locate("ShopAction")
local skillRoll   = locate("SkillRoll")
local auraRoll    = locate("AuraRoll")
local enchantRoll = locate("EnchantRoll")
local auraEquip   = locate("AuraEquip")

for _, r in ipairs({
	{ "ShopAction", shop }, { "SkillRoll", skillRoll },
	{ "AuraRoll", auraRoll }, { "EnchantRoll", enchantRoll },
	{ "AuraEquip", auraEquip },
}) do
	if r[2] then
		log(r[1], "=", r[2]:GetFullName(), "[" .. r[2].ClassName .. "]")
	else
		log(r[1], "NOT FOUND anywhere in ReplicatedStorage")
	end
end

log("baseline Money=", LP:GetAttribute("Money"),
	"AuraRolls=", LP:GetAttribute("AuraRolls"),
	"EnchantTickets=", LP:GetAttribute("EnchantTickets"),
	"SkillRolls=", LP:GetAttribute("SkillRolls"))

-- ------------------------------------------------------------------ A) sell

log("===== A. ShopAction Sell forgery =====")
if shop then
	run("A1 sell fake weapon x1", function()
		return shop:FireServer("Sell", { ["Probe Phantom Blade:1"] = 1 }, {})
	end)

	run("A2 sell fake weapon x999", function()
		return shop:FireServer("Sell", { ["Probe Phantom Blade:1"] = 999 }, {})
	end)

	run("A3 sell real weapon name, count 0", function()
		return shop:FireServer("Sell", { ["Dark Iron Sword:2.2"] = 0 }, {})
	end)
else
	log("A skipped - no ShopAction")
end

if getgenv().ffl_go_risky and shop then
	log("===== A-RISKY (destroys weapons) =====")
	run("AR1 sell owned x2", function()
		return shop:FireServer("Sell", { ["Dark Iron Sword:2.2"] = 2 }, {})
	end)
	run("AR2 repeat same sell", function()
		return shop:FireServer("Sell", { ["Dark Iron Sword:2.2"] = 2 }, {})
	end)
else
	log("A-RISKY skipped. enable with:  getgenv().ffl_go_risky = true")
end

-- ------------------------------------------------------------------ B) skill

log("===== B. SkillRoll at zero tickets =====")
if skillRoll then
	log("SkillRolls now =", tostring(LP:GetAttribute("SkillRolls")))
	for i = 1, 5 do
		run("B" .. i .. " SkillRoll:InvokeServer()", function()
			return skillRoll:InvokeServer()
		end)
	end
else
	log("B skipped - no SkillRoll")
end

-- ------------------------------------------------------------------ C) rolls

log("===== C. AuraRoll / EnchantRoll direct =====")
if auraRoll then
	run("C1 AuraRoll:InvokeServer()", function() return auraRoll:InvokeServer() end)
	run("C2 AuraRoll:InvokeServer()", function() return auraRoll:InvokeServer() end)
	if auraRoll:IsA("RemoteEvent") then
		run("C3 AuraRoll:FireServer()", function() return auraRoll:FireServer() end)
	end
else
	log("C aura skipped - no AuraRoll in RS. Try:")
	log('  for _,d in ipairs(RS:GetDescendants()) do')
	log('    if d:IsA("RemoteFunction") or d:IsA("RemoteEvent") then print(d:GetFullName()) end')
	log('  end')
end

if enchantRoll then
	run("C4 EnchantRoll:InvokeServer()", function() return enchantRoll:InvokeServer() end)
	run("C5 EnchantRoll:InvokeServer()", function() return enchantRoll:InvokeServer() end)
	if enchantRoll:IsA("RemoteEvent") then
		run("C6 EnchantRoll:FireServer()", function() return enchantRoll:FireServer() end)
	end
else
	log("C enchant skipped - no EnchantRoll in RS")
end

-- ------------------------------------------------------------------ verdict

log("===== VERDICT RULES =====")
log("A: Money up after A1/A2 = sell is unvalidated = infinite money")
log("B: SkillRolls stays 0 but OwnedSkills grows = no ticket check = infinite skill rolls")
log("C: AuraRolls/EnchantTickets stay put but *Rolled grows = roll is unchecked")
log("===== DONE =====")
