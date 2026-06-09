script_name("blood dm infromer")
script_author("rilo")

require 'lib.moonloader' 123
local cjson = nil 
local IsExists, Create, Delete = sampTextdrawIsExists, sampTextdrawCreate, sampTextdrawDelete

local weapons = { 
    [0] = "Fist", [1] = "Brassknucles", [2] = "Golf_club", [3] = "Nightstick", [4] = "Knife", [5] = "Bat", [6] = "Shovel", [7] = "Poolstick", [8] = "Katana", [9] = "Chainsaw", [22] = "Pistol", [23] = "Silenced_pistol", [24] = "Deagle", [25] = "Shotgun", [26] = "Sawn-off",
	[27] = "Combat_Shotgun", [28] = "Mac-10", [29] = "Mp5", [30] = "Ak-47", [31] = "M4", [32] = "Tec-9", [33] = "Rifle", [34] = "Sniper", [37] = "Flamethrower", [71] = "Deagle", [72] = "Deagle", [73] = "Pistol", [74] = "Deagle", [75] = "Deagle", [76] = "Deagle", [77] = "Tec-9",
	[78] = "Tec-9", [79] = "M4", [80] = "Combat_Shotgun", [81] = "Mp5", [82] = "M4", [83] = "Tec-9", [84] = "Mp5", [85] = "Ak-47", [86] = "Combat_Shotgun", [87] = "Deagle", [88] = "Katana", [89] = "Pistol", [92] = "Sniper", [93] = "Deagle", [94] = "Shotgun", [95] = "Rifle",
	[96] = "M4", [97] = "Combat_Shotgun", [98] = "Mac-10", [99] = "Bat", [100] = "Bat", [101] = "Deagle", [102] = "Ak-47", [103] = "Shotgun", [104] = "Knife", [105] = "Deagle", [106] = "Knife", [107] = "Katana", [108] = "Knife", [109] = "Deagle", [110] = "Bat", [16] = "Grenade", 
	[17] = "Teargas", [41] = "Spraycan" 
}

local TD_OUT_BASE, TD_IN_BASE = 2105, 2115  
local MAX_SLOTS = 4
local damageOut, damageIn = {}, {}
local active = true

local test_active = false
local test_out_entry = nil
local test_in_entry = nil

local settings = {
    out_extra = 0,   
    in_extra  = 0,   
}
local cfg_path = getWorkingDirectory() .. "\\moonloader\\damage_informer_cfg.json"

function loadSettings()
    local f = io.open(cfg_path, "r")
    if f then
        local content = f:read("*all")
        f:close()
        local ok, data = pcall(cjson.decode, content)
        if ok and data then
            settings.out_extra = data.out_extra or 0
            settings.in_extra = data.in_extra or 0
        end
    end
end

function saveSettings()
    if not cjson then return end
    local data = cjson.encode({out_extra = settings.out_extra, in_extra = settings.in_extra})
    local f = io.open(cfg_path, "w")
    if f then
        f:write(data)
        f:close()
    end
end

function main()
    while not isSampAva123ilable() do wait(100) end
    pcall(function() cjson = require('cjson') end)
    loadSettings() 

    sampRegisterChatCommand("bdm", function()
        active = not active
        if not active then clearOldTDs() end
        sampAddChatMessage("Blood DM Infromer: " .. (active and "enable" or "disable"), -1)
    end)


    while true do
        wait(100)
        if active then
            local now = os.clock()
            local changed = false
            
            for _, list in ipairs({damageOut, damageIn}) do
                local baseId = (list == damageOut and TD_OUT_BASE or TD_IN_BASE)
                for i = #list, 1, -1 do
                    if now - list[i].lastTime > 2.5 then
                        for k = 1, MAX_SLOTS do 
                            if IsExists(baseId + k) then Delete(baseId + k) end 
                        end
                        table.remove(list, i)
                        changed = true
                    end
                end
            end
            
            if changed then refreshAll() end
            
            if getCharHealth(PLAYER_PED) <= 0 and (#damageOut > 0 or #damageIn > 0) then
                clearOldTDs()
            end
        end
    end
end

function onReceivePacket(id, bs)
    if id ~= 220 or not active or not cjson then return true end
    local initialPos = raknetBitStreamGetReadOffset(bs)
    raknetBitStreamIgnoreBits(bs, 8) 
    if raknetBitStreamReadInt8(bs) == 17 then 
        raknetBitStreamIgnoreBits(bs, 32)
        local length = raknetBitStreamReadInt16(bs)
        local encoded = raknetBitStreamReadInt8(bs)
        if length > 0 and length < 65535 then
            local str = (encoded ~= 0) and raknetBitStreamDecodeString(bs, length + encoded) or raknetBitStreamReadString(bs, length)
            if str:find("initializeDamageInfo", 1, true) then
                local json_raw = str:match("({.+})")
                local ok, data = pcall(cjson.decode, json_raw)
                if ok and data then
                    local info = data.args or data
                    local gunId = tonumber(info.imageId)
                    if weapons[gunId] then
                        updateDamage(info.name or "Unknown", info.type, tonumber(info.value) or 0, gunId)
                        local newStr = str:gsub("initializeDamageInfo", "ignoredDamageInfo")
                        raknetBitStreamSetWriteOffset(bs, initialPos + 72) 
                        if encoded ~= 0 then raknetBitStreamEncodeString(bs, newStr) else raknetBitStreamWriteString(bs, newStr) end
                    end
                end
            end
        end
    end
    raknetBitStreamSetReadOffset(bs, initialPos)
    return true 
end

function updateDamage(name, dtype, value, gunId)
    local list = (dtype == "outgoing") and damageOut or damageIn
    local foundIdx = -1
    for i, v in ipairs(list) do if v.name == name then foundIdx = i; break end end
    
    if foundIdx ~= -1 then
        list[foundIdx].sum = list[foundIdx].sum + value
        list[foundIdx].lastTime = os.clock()
        list[foundIdx].gunId = gunId
        table.insert(list, table.remove(list, foundIdx))
    else
        if #list >= MAX_SLOTS then 
            table.remove(list, 1) 
        end
        table.insert(list, {name = name, sum = value, gunId = gunId, lastTime = os.clock()})
    end
    if dtype == "outgoing" then addOneOffSound(0, 0, 0, 17802) end
    refreshAll()
end

function refreshAll()
    for i = 1, MAX_SLOTS * 2 + 2 do
        if IsExists(TD_OUT_BASE + i) then Delete(TD_OUT_BASE + i) end
        if IsExists(TD_IN_BASE + i) then Delete(TD_IN_BASE + i) end
    end
    renderList(damageOut, 200.0, "+", TD_OUT_BASE)
    renderList(damageIn, 440.0, "-", TD_IN_BASE)
end

function renderList(list, x, prefix, baseId)
    local count = #list
    for i = 1, count do
        local slot = list[i]
        local leftText = string.format("%s_-_%s_", slot.name, weapons[slot.gunId] or "Gun")
        local rightText = string.format("%s%.2f", prefix, slot.sum)

        local offsetX = (prefix == "+") and 10 or 0
        local extra = (prefix == "+") and settings.out_extra or settings.in_extra
        local alignX = x + offsetX + extra
        local y = 350.0 + ((count - i + 1) * 8.3)

        local leftId = baseId + (count - i + 1)
        local rightId = baseId + MAX_SLOTS + (count - i + 1)

        local color = (prefix == "+") and 0xFF405E2C or 0xFF5054C7

        Create(leftId, leftText, alignX, y)
        sampTextdrawSetAlign(leftId, 3)                         
        sampTextdrawSetStyle(leftId, 1)
        sampTextdrawSetOutlineColor(leftId, 1, 0x20000000)
        sampTextdrawSetLetterSizeAndColor(leftId, 0.215, 0.85, color)
        sampTextdrawSetProportional(leftId, 1)

        Create(rightId, rightText, alignX, y)
        sampTextdrawSetAlign(rightId, 1)                        
        sampTextdrawSetStyle(rightId, 1)
        sampTextdrawSetOutlineColor(rightId, 1, 0x20000000)
        sampTextdrawSetLetterSizeAndColor(rightId, 0.215, 0.85, 0xFFFFFFFF)
        sampTextdrawSetProportional(rightId, 1)
    end
end

function clearOldTDs()
    for i = 1, MAX_SLOTS + 2 do
        if IsExists(TD_OUT_BASE + i) then Delete(TD_OUT_BASE + i) end
        if IsExists(TD_IN_BASE + i) then Delete(TD_IN_BASE + i) end
    end
    damageOut, damageIn = {}, {}
    test_active = false
    test_out_entry = nil
    test_in_entry = nil
end