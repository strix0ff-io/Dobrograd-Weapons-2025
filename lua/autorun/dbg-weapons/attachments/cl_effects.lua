local attachments = dbgWeapons.attachments
local sightHalo = Color(242, 28, 17, 100)
local sightColor = Color(255, 74, 60)
local sightMaterials = {}

-- Glass centers in the model's right-hand bone space, plus the narrower lens dimension.
local collimators = {
    rifle_ak = {Vector(8.044, -0.832, -6.396), 1.000},
    rifle_ak105 = {Vector(7.080, -0.623, -7.148), 0.905},
    rifle_ar15 = {Vector(7.501, -0.663, -7.384), 1.260},
    rifle_famas = {Vector(5.067, -0.673, -10.279), 0.976},
    rifle_g36 = {Vector(6.920, -0.717, -8.165), 0.798},
    rifle_hk416 = {Vector(6.186, -0.674, -6.770), 1.080},
    rifle_tar21 = {Vector(3.152, -0.728, -7.406), 0.829},
    smg_ar15_pistol = {Vector(7.973, -0.663, -6.630), 0.493},
    smg_mp5 = {Vector(7.719, -0.639, -7.198), 0.571},
    smg_mp7 = {Vector(7.702, -0.832, -7.981), 1.000},
    smg_p90 = {Vector(13.449, -1.179, -9.704), 0.625},
    smg_smg919 = {Vector(7.382, -0.803, -8.112), 1.078},
    smg_tmp = {Vector(3.841, -0.808, -5.242), 0.614},
    smg_ump45 = {Vector(7.721, -0.646, -7.329), 0.944},
}
local worldModels = {}

function attachments.worldModel(weapon)
    local owner = weapon:GetOwner()
    if not IsValid(owner) or IsValid(weapon.csEnt) then return weapon end

    local model = worldModels[weapon]
    local modified = false
    for _, slot in ipairs(attachments.getSlots(weapon) or {}) do
        if slot.group and attachments.get(weapon, slot.key) > 0 then
            modified = true
            break
        end
    end
    if not modified then return weapon end

    -- Held SWEPs can expose the view model's groups. Merge the configured world
    -- model with the owner's bones, as the original client did for custom groups.
    if not IsValid(model) then
        model = ClientsideModel(weapon.WorldModel, RENDERGROUP_BOTH)
        if not IsValid(model) then return weapon end
        model:SetNoDraw(true)
        model:AddEffects(EF_BONEMERGE)
        worldModels[weapon] = model
    end
    if model:GetParent() ~= owner then model:SetParent(owner) end
    return model
end

hook.Add('Think', 'octoweapons.attachments.worldModels', function()
    for weapon, model in pairs(worldModels) do
        local owner = IsValid(weapon) and weapon:GetOwner()
        if not IsValid(owner) or owner:GetActiveWeapon() ~= weapon then
            if IsValid(model) then model:Remove() end
            worldModels[weapon] = nil
        end
    end
end)

local function localWeapon()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    local weapon = ply:GetActiveWeapon()
    if IsValid(weapon) and weapon.IsOctoWeapon then return weapon, ply end
end

hook.Add('Think', 'octoweapons.attachments.magazine', function()
    local weapon = localWeapon()
    if not weapon then return end
    for _, slot in ipairs(attachments.getSlots(weapon) or {}) do
        if slot.capacity then attachments.syncMagazine(weapon, slot) return end
    end
end)

local function getCollimatorLens(weapon, owner)
    if weapon.SightPos or attachments.get(weapon, 'scope') == 0 then return end
    local lens = collimators[string.sub(weapon:GetClass(), 13)]
    if not lens then return end
    local hand = owner:LookupBone('ValveBiped.Bip01_R_Hand')
    local matrix = hand and owner:GetBoneMatrix(hand)
    if matrix then return matrix * lens[1], lens[2] end
end

function attachments.collimatorView(weapon, owner, normalEye)
    local lens = getCollimatorLens(weapon, owner)
    if not lens then return end

    local muzzle, direction = weapon:GetShootPosAndDir()
    local aim = (muzzle + direction * 1200 - lens):GetNormalized()
    local eyeRelief = math.Clamp((lens - normalEye):Dot(aim), 3.5, 24)
    return lens - aim * eyeRelief, aim:Angle()
end

local function drawCollimatorReticle(weapon, lens, aperture)
    local point = lens:ToScreen()
    if not point.visible then return end

    local path = weapon.ScopeReticleMaterial
    if path and sightMaterials[path] == nil then
        local material = Material(path, 'smooth')
        sightMaterials[path] = not material:IsError() and material
    end
    local material = path and sightMaterials[path]
    if material then
        local edge = (lens + EyeAngles():Right() * aperture * .22):ToScreen()
        local size = math.Clamp(math.abs(edge.x - point.x) * 2, 5, 28)
        surface.SetMaterial(material)
        surface.SetDrawColor(sightColor)
        surface.DrawTexturedRect(point.x - size / 2, point.y - size / 2, size, size)
    else
        draw.RoundedBox(3, point.x - 3, point.y - 3, 6, 6, sightHalo)
        draw.RoundedBox(2, point.x - 1.5, point.y - 1.5, 3, 3, sightColor)
    end
end

hook.Add('HUDPaint', 'octoweapons.attachments.sights', function()
    local weapon, ply = localWeapon()
    if not weapon or ply:GetViewEntity() ~= ply then return end

    local ready = weapon:GetNWBool('IsReady')
    local usingSights = ready and dbgView and dbgView.useSights and (weapon.aimProgress or 0) >= .9
    if usingSights then
        if weapon.SightPos then return end
        local lens, aperture = getCollimatorLens(weapon, ply)
        if lens then drawCollimatorReticle(weapon, lens, aperture) end
    end
end)

net.Receive(attachments.lightClick, function()
    surface.PlaySound(attachments.lightSounds[net.ReadBool()])
end)

local light
local function removeLight()
    if IsValid(light) then light:Remove() end
    light = nil
end

hook.Add('PreRender', 'octoweapons.attachments.flashlight', function()
    local weapon, ply = localWeapon()
    if not weapon or not weapon:GetNWBool(attachments.light) or ply:GetViewEntity() ~= ply then
        removeLight()
        return
    end

    if not IsValid(light) then
        light = ProjectedTexture()
        if not IsValid(light) then return end
        light:SetTexture('effects/flashlight001')
        light:SetEnableShadows(true)
        light:SetFOV(50)
        light:SetFarZ(700)
    end

    local origin, direction = weapon:GetShootPosAndDir()
    if weapon.FlashlightPos ~= vector_origin then
        local hand = ply:GetAttachment(ply:LookupAttachment('anim_attachment_rh'))
        if hand then origin = LocalToWorld(weapon.FlashlightPos, weapon.FlashlightAng, hand.Pos, hand.Ang) end
    else
        local model = attachments.worldModel(weapon)
        local socket = model:LookupAttachment('flashlight')
        local offset = socket and socket > 0 and model:GetAttachment(socket)
        origin = offset and offset.Pos or origin - direction:Angle():Up() * 1.5
    end
    light:SetPos(origin)
    light:SetAngles(direction:Angle())
    light:SetBrightness(weapon.FlashlightHalo or 1)
    light:Update()
end)

hook.Add('ShutDown', 'octoweapons.attachments.flashlight', removeLight)
