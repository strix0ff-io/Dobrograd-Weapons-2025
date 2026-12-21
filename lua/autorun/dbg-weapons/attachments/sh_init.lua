dbgWeapons = dbgWeapons or {}
local attachments = {}
dbgWeapons.attachments = attachments

attachments.request = 'octoweapons.attachment.apply'
attachments.result = 'octoweapons.attachment.result'
attachments.light = 'octoweapons.attachment.light'
attachments.lightClick = 'octoweapons.attachment.lightClick'
attachments.lightSounds = {
    [true] = 'weapons-new/shared/flashlight_on.wav',
    [false] = 'weapons-new/shared/flashlight_off.wav',
}

local slotTypes = {
    {'scope', 'Прицел', 'gun_part_hscope', {'Штатный', 'Коллиматор'}},
    {'silencer', 'Дульный модуль', 'gun_part_silencer', {'Без глушителя', 'Глушитель'}},
    {'handle', 'Рукоятка', 'gun_part_grip', {'Штатная', 'Передняя рукоятка'}},
    {'magazine', 'Магазин', 'gun_riflemag', {'Штатный', 'Увеличенный'}},
    {'flashlight', 'Фонарь', 'gun_part_flashlight', {'Без фонаря', 'Подствольный фонарь'}},
    {'laser', 'Целеуказатель', 'gun_part_laser', {'Выключен', 'Лазерный'}},
    {'stock', 'Приклад', 'gun_part_handle', {'Разложен', 'Сложен'}},
    {'bipods', 'Сошки', 'gun_part_bipod', {'Без сошек', 'Сложены', 'Разложены'}},
}

-- A string is a local model bodygroup, true is an effect without a separate mesh.
-- Magazine limits follow the published module list for the corresponding class.
local profiles = {
    pistol_1911 = {magazine = {'clip', 15}, silencer = 'muffler'},
    pistol_glock17 = {magazine = {'clip', 32}, flashlight = 'flashlight'},
    pistol_makarov = {silencer = 'muffler'},
    pistol_usp = {silencer = 'muffler'},
    rifle_ak = {scope = 'scope', silencer = 'muffler'},
    rifle_ak105 = {scope = 'scope', silencer = 'muffler', handle = 'handle'},
    rifle_ak74u = {stock = 'stock'},
    rifle_ar15 = {scope = 'scope', handle = 'handle', flashlight = 'flashlight'},
    rifle_famas = {scope = 'scope'},
    rifle_g36 = {scope = 'scope'},
    rifle_hk416 = {scope = 'scope', silencer = 'muffler', flashlight = 'flashlight', handle = 'handle'},
    rifle_tar21 = {scope = 'scope'},
    shotgun_m3 = {flashlight = true},
    shotgun_rem870 = {flashlight = true},
    shotgun_xm1014 = {flashlight = true},
    smg_ar15_pistol = {scope = 'scope'},
    smg_mac10 = {magazine = {'clip', 30}},
    smg_mp5 = {flashlight = 'flashlight', silencer = 'muffler', scope = 'scope'},
    smg_mp7 = {silencer = 'muffler', scope = 'scope'},
    smg_p90 = {silencer = 'muffler', scope = 'scope', flashlight = 'flashlight'},
    smg_smg919 = {scope = 'scope'},
    smg_tmp = {scope = 'scope', flashlight = 'flashlight', silencer = 'muffler'},
    smg_ump45 = {scope = 'scope', flashlight = 'flashlight', silencer = 'muffler', handle = 'handle'},
    sniper_rem700 = {bipods = 'handle', silencer = 'muffler'},
}

local catalog = {}
function attachments.getSlots(weapon)
    if not IsValid(weapon) or not weapon.IsOctoWeapon or not weapon.Spawnable then return end
    local class = weapon:GetClass()
    if catalog[class] then return catalog[class] end

    local profile = profiles[string.sub(class, 13)] or {}
    local slots = {}
    for id, slotType in ipairs(slotTypes) do
        local key, title, icon, options = unpack(slotType)
        local value = profile[key]
        if key == 'laser' and not string.StartWith(class, 'weapon_octo_sniper_') then value = true end
        if value then
            slots[#slots + 1] = {
                id = id, key = key, title = title, options = options,
                icon = 'octoteam/icons/' .. icon .. '.png',
                group = isstring(value) and value or istable(value) and value[1] or nil,
                capacity = istable(value) and value[2] or nil,
            }
        end
    end
    catalog[class] = slots
    return slots
end

function attachments.get(weapon, key)
    return weapon:GetNWInt('octoweapons.attachment.' .. key, 0)
end

function attachments.baseCapacity(weapon)
    local stored = weapons.GetStored(weapon:GetClass())
    return stored and stored.Primary and stored.Primary.ClipSize or weapon.Primary.ClipSize
end

function attachments.syncMagazine(weapon, slot)
    if not slot or not slot.capacity then return end
    local capacity = attachments.get(weapon, 'magazine') == 1 and slot.capacity or attachments.baseCapacity(weapon)
    if weapon.Primary.ClipSize ~= capacity then weapon.Primary.ClipSize = capacity end
end

function attachments.applyModelSlot(model, slot, value)
    if not slot.group then return end
    local group = model:FindBodygroupByName(slot.group)
    if group and group >= 0 and value < model:GetBodygroupCount(group) and model:GetBodygroup(group) ~= value then
        model:SetBodygroup(group, value)
    end
end

function attachments.applyAppearance(weapon, model, selectedSlot, selection, defaultValue)
    for _, slot in ipairs(attachments.getSlots(weapon) or {}) do
        local value = slot.id == selectedSlot and selection or weapon:GetNWInt('octoweapons.attachment.' .. slot.key, defaultValue or -1)
        if value >= 0 then attachments.applyModelSlot(model, slot, value) end
    end
end

function attachments.kickMultiplier(ply, weapon)
    if ply:Crouching() and attachments.get(weapon, 'bipods') == 2 then return .5 end
    if attachments.get(weapon, 'handle') > 0 then return .9 end
    return 1
end
