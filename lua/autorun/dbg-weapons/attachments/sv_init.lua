local attachments = dbgWeapons.attachments
util.AddNetworkString(attachments.request)
util.AddNetworkString(attachments.result)
util.AddNetworkString(attachments.lightClick)

local function reply(ply, weapon, slotID, status)
    net.Start(attachments.result)
        net.WriteEntity(weapon)
        net.WriteUInt(slotID, 4)
        net.WriteUInt(status, 2)
    net.Send(ply)
end

local function restoreMagazineAmmo(ply, weapon)
    local excess = weapon:Clip1() - attachments.baseCapacity(weapon)
    if excess <= 0 then return true end

    local ammoType = weapon:GetPrimaryAmmoType()
    local returned = ply:GiveAmmo(excess, ammoType, true)
    if returned < excess then
        if returned > 0 then ply:RemoveAmmo(returned, ammoType) end
        return false
    end
    weapon:SetClip1(weapon:Clip1() - excess)
    return true
end

net.Receive(attachments.request, function(_, ply)
    local weapon = net.ReadEntity()
    local slotID, value = net.ReadUInt(4), net.ReadUInt(2)
    if not IsValid(weapon) or weapon ~= ply:GetActiveWeapon() or weapon:GetOwner() ~= ply then return end
    if (ply.octoAttachmentNextChange or 0) > CurTime() then return end
    ply.octoAttachmentNextChange = CurTime() + .12

    local slot
    for _, candidate in ipairs(attachments.getSlots(weapon) or {}) do
        if candidate.id == slotID then slot = candidate break end
    end
    if not slot or not slot.options[value + 1] then return end
    if not ply:Alive() or not weapon:GetNWBool('CanSetReady') then
        return reply(ply, weapon, slotID, 1)
    end
    local previous = attachments.get(weapon, slot.key)
    if previous == value then return reply(ply, weapon, slotID, 0) end
    if slot.capacity and value == 0 and not restoreMagazineAmmo(ply, weapon) then
        return reply(ply, weapon, slotID, 2)
    end

    if slot.key == 'flashlight' and value == 0 then weapon:SetNWBool(attachments.light, false) end
    weapon:SetNWInt('octoweapons.attachment.' .. slot.key, value)
    attachments.syncMagazine(weapon, slot)
    local group = slot.group and weapon:FindBodygroupByName(slot.group)
    local needsModel = weapon:GetModel() ~= weapon.WorldModel or (slot.group and (not group or group < 0))
    if slot.group and needsModel and weapon.WorldModel then
        weapon:SetModel(weapon.WorldModel)
    end
    attachments.applyAppearance(weapon, weapon)
    local sound = value == 0 and 'module_off.wav' or 'module_on.wav'
    weapon:EmitSound('weapons-new/shared/' .. sound, 50)
    reply(ply, weapon, slotID, 0)
end)

hook.Add('PlayerSwitchFlashlight', 'octoweapons.attachments', function(ply)
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.IsOctoWeapon or attachments.get(weapon, 'flashlight') == 0 then return end
    if ply:FlashlightIsOn() then return end

    local enabled = not weapon:GetNWBool(attachments.light)
    weapon:SetNWBool(attachments.light, enabled)
    local listeners = RecipientFilter()
    listeners:AddPAS(ply:GetPos())
    listeners:RemovePlayer(ply)
    ply:EmitSound(attachments.lightSounds[enabled], 60, 100, 1, CHAN_AUTO, 0, 1, listeners)
    net.Start(attachments.lightClick)
        net.WriteBool(enabled)
    net.Send(ply)
    return false
end)
