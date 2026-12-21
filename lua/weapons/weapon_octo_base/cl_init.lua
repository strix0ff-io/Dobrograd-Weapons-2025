octolib = octolib or {}
octolib.math = octolib.math or {}

include "shared.lua"
SWEP.PrintName = "Octothorp Weapon"
SWEP.Slot = 3
SWEP.SlotPos = 1
SWEP.DrawAmmo = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon = false
SWEP.VisualRecoilState = Vector()
SWEP.TriggerFingerAnimation = 0
SWEP.SmoothAimAng = nil
CreateClientConVar("octoweapons_sight_resolution", 512, true)
local n = {}
local t, e, i, a
local s = Material("octoteam/overlays/scope1")
local function o()
    e = GetConVar("octoweapons_sight_resolution"):GetInt()
    i = GetRenderTarget("weaponSight-" .. e, e, e)
    if not n[e] then
        n[e] = CreateMaterial("weaponSight-" .. e, "UnlitGeneric", {})
    end
    a = n[e]
    t = {}
    local l, a, n, e = 0, 0, e / 2 - 1, 24
    t[#t + 1] = {x = l, y = a, u = .5, v = .5}
    for o = 0, e do
        local e = math.rad((o / e) * -360)
        t[#t + 1] = {
            x = l + math.sin(e) * n,
            y = a + math.cos(e) * n,
            u = math.sin(e) / 2 + .5,
            v = math.cos(e) / 2 + .5
        }
    end
end
o()
cvars.AddChangeCallback("octoweapons_sight_resolution", o, "octoweapons")
local l = false
local function renderOpticalSight(weapon)
    l = true
    local origin, direction, angles = weapon:GetShootPosAndDir()
    render.PushRenderTarget(i)
    if util.TraceLine({start = origin - direction * 15, endpos = origin + direction * ((weapon.SightZNear or 5) + 2), filter = LocalPlayer()}).Hit then
        render.Clear(0, 0, 0, 255)
    else
        local levels = weapon.SightZoomLevels
        local level = levels and #levels > 0 and math.Clamp(weapon.currentZoomLevel or 1, 1, #levels)
        local zoom = level and levels[level] or 1
        render.RenderView({origin = origin, angles = angles, fov = weapon.SightFOV / zoom, znear = weapon.SightZNear})
    end
    render.PopRenderTarget()
    l = false
end

function SWEP:SetReady(e)
    if not self:GetNWBool("CanSetReady") then
        return
    end
    if e and not self.Owner:IsOnGround() then
        return
    end
    self.DrawCrosshair = e
end
local function translateFiremode(num)
	return (num == 1 and false) or (num == 2 and true)
end

function SWEP:Think()
	if translateFiremode(self:GetNWString('firemode')) ~= self.Primary.Automatic then
		self.Primary.Automatic = translateFiremode(self:GetNWString('firemode'))
	end
	-- if self:GetNetVar('NoReadyInput') then return end
	-- Use the server readiness state for the original crosshair flag in Sandbox.
	self.DrawCrosshair = self:GetNWBool('IsReady')

end

local n = 0
local d = 1.2
local u = .1
local p = 1.2
local r = false
local h = 0
local o = false
local function S()
    local e = LocalPlayer()
    local t = e:GetActiveWeapon()
    if dbgView.useSights and t.SightPos then return end
    if not IsValid(t) or not t:GetNWBool("IsReady") then
        r = false
        h = 0
        o = false
        n = 0
        return
    end

    if r then
        for t, n in pairs({"ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine4"}) do
            e:ManipulateBoneAngles(e:LookupBone(n), Angle(0, 0, 0))
        end
    else
        if not o then
            n = 0
            o = true
        end

        n = n + d * FrameTime()
        local a = math.sin(n) * .3 + .3
        local t = math.sin(n * p) * u
        local t = {
            ["ValveBiped.Bip01_Spine"] = Angle(t, 0, a * -2),
            ["ValveBiped.Bip01_Spine1"] = Angle(t, 0, a * 1),
            ["ValveBiped.Bip01_Spine2"] = Angle(t, 0, a * -1),
            ["ValveBiped.Bip01_Spine4"] = Angle(t, 0, a * 1)
        }

        local o = math.min(n / 2, 1)
        for t, a in pairs(t) do
            local n = Angle(0, 0, 0)
            local a = a
            local n = LerpAngle(o, n, a)
            e:ManipulateBoneAngles(e:LookupBone(t), n)
        end
    end
end

-- the engine animates the own model after CalcView, right before drawing it, from values that change once per tick:
-- the predicted eye angles (aim pose) and velocity (walk blend, move_x/move_y). So while aiming the pose is fixed
-- twice per frame: in CalcView for the sight camera, which reads the hand there, and in UpdateAnimation for the
-- drawn model; otherwise the hand, the camera and the gun on screen move in steps or apart from each other
local moveBlend = {}
local sightView -- view angles of the frame the sight camera was calculated in

-- the walk blend: spread each new value of the engine over one tick, like the origin between ticks
local function interpolateMoveBlend(ply)
    local now = UnPredictedCurTime()
    for _, name in ipairs({"move_x", "move_y"}) do
        local id = ply:LookupPoseParameter(name)
        if id >= 0 then
            local value = ply:GetPoseParameter(name) -- 0..1 on the client
            local s = moveBlend[name]
            if not s or now - s.seen > .1 then
                s = {from = value, to = value, set = value, time = now}
                moveBlend[name] = s
            end
            s.seen = now
            -- the engine wrote a new value since our last write
            if math.abs(value - s.set) > 1e-4 and math.abs(value - s.to) > 1e-4 then
                s.from, s.to, s.time = s.set, value, now
            end
            s.set = Lerp(math.min((now - s.time) / engine.TickInterval(), 1), s.from, s.to)
            local min, max = ply:GetPoseParameterRange(id)
            ply:SetPoseParameter(name, min + s.set * (max - min))
        end
    end
end

local function applySightPose(ply, view)
    ply:SetPoseParameter("aim_pitch", view.p)
    ply:SetPoseParameter("aim_yaw", math.NormalizeAngle(view.y - ply:GetRenderAngles().y))
    interpolateMoveBlend(ply)
    ply:InvalidateBoneCache()
end

hook.Add("UpdateAnimation", "octoweapons.sightPose", function(ply)
    if ply ~= LocalPlayer() or not sightView or sightView.frame < FrameNumber() - 1 then return end
    applySightPose(ply, sightView.ang)
end)

function SWEP:CalcView(a, i, o, l)
    self:UpdateVisualRecoil(a)
    self:UpdateTriggerFinger(a)
    if not self.__RANDOMIZE_AimPos__ then return end
    local e = dbgView.useSights and self:GetHoldType() == self.ActiveHoldType and self:GetNWBool("IsReady")
    local n = math.Approach(self.aimProgress or 0, e and 1 or 0, FrameTime() * (e and 1 or 3))
    self.aimProgress = n
    if n <= 0 then return end
    local t = a:LookupAttachment("anim_attachment_rh")
    if not t then return end
    if e then n = math.Clamp(n - .4, 0, 1) / .6 end
    local e = dbgView.calcView(a, i, o, l)
    -- the own model aims with the predicted angles (changed once per tick), the view turns every frame;
    -- pin the aim pose to the view angles, otherwise the hand and the sight camera move in steps
    if a == LocalPlayer() then
        sightView = {ang = Angle(o.p, o.y, o.r), frame = FrameNumber()}
        applySightPose(a, o)
    end
    local a = a:GetAttachment(t)
    local t = Angle(self.VisualRecoilState.y, self.VisualRecoilState.x, 0)
    local aimPos, aimAng = LocalToWorld(self.__RANDOMIZE_AimPos__, self.__RANDOMIZE_AimAng__, a.Pos, a.Ang + t)
    local lensPos, lensAng = dbgWeapons.attachments.collimatorView(self, self:GetOwner(), aimPos)
    local n = octolib.tween.easing.inOutQuad(n, 0, 1, 1)
    e.origin = LerpVector(n, e.origin, lensPos or aimPos)
    e.angles = LerpAngle(n, e.angles, lensAng or aimAng) + dbgView.lookOff
    e.znear = .5
    e.angles.r = 0
    return e
end

function SWEP:DrawWorldModel()
    local attachments = dbgWeapons.attachments
    local model = attachments.worldModel(self)
    attachments.applyAppearance(self, model)
    model:DrawModel()
    if self.SightPos and self.aimProgress and self.aimProgress > 0 then
        local n = self:GetOwner()
        local o = n:LookupAttachment("anim_attachment_rh")
        if not o then return end
        local n = n:GetAttachment(o)
        local l, o = LocalToWorld(self.SightPos, self.SightAng, n.Pos, n.Ang)
        local n = e / -2
        cam.Start3D2D(l, o, self.SightSize / e)
        cam.IgnoreZ(true)
        render.ClearStencil()
        render.SetStencilEnable(true)
        render.SetStencilTestMask(255)
        render.SetStencilWriteMask(255)
        render.SetStencilReferenceValue(42)
        render.SetStencilCompareFunction(STENCIL_ALWAYS)
        render.SetStencilFailOperation(STENCIL_KEEP)
        render.SetStencilPassOperation(STENCIL_REPLACE)
        render.SetStencilZFailOperation(STENCIL_KEEP)
        surface.SetDrawColor(0, 0, 0, 1)
        draw.NoTexture()
        surface.DrawPoly(t)
        render.SetStencilCompareFunction(STENCIL_EQUAL)
        render.SetStencilFailOperation(STENCIL_ZERO)
        render.SetStencilZFailOperation(STENCIL_ZERO)
        a:SetTexture("$basetexture", i)
        a:SetFloat("$alpha", math.Clamp(math.Remap(self.aimProgress, .6, 1, 0, 1), 0, 1))
        surface.SetMaterial(a)
        surface.DrawTexturedRect(n, n, e, e)
        surface.SetDrawColor(255, 255, 255)
        surface.SetMaterial(s)
        surface.DrawTexturedRect(n, n, e, e)
        render.SetStencilEnable(false)
        cam.IgnoreZ(false)
        cam.End3D2D()
    end
end

function SWEP:DrawWorldModelTranslucent()
    local n = self:GetOwner()
    local e = self.csEnt
    local t = self.GetNetVar and self:GetNetVar('bodygroups')
    if t and not IsValid(e) then
        e = ClientsideModel(self.WorldModel)
        e:SetNoDraw(true)
        e:SetupBones()
        e:SetParent(n)
        e:AddEffects(EF_BONEMERGE)
        for n, t in pairs(t) do
            e:SetBodygroup(e:FindBodygroupByName(n), t)
        end

        hook.Add('Think', e, function()
            if IsValid(self) and IsValid(n) and n:GetActiveWeapon() == self then
                if e:GetParent() ~= n then e:SetParent(n) end
                return
            end

            e:Remove()
        end)

        self.csEnt = e
    end

    if IsValid(e) then
        dbgWeapons.attachments.applyAppearance(self, e)
        hook.Run('dbgWeapons.preDrawWeapon', self, e)
        e:DrawModel()
        if dbgWeapons.renderScope and self.SightPos and self.SightAng and (self.aimProgress or 0) > 0 then
            dbgWeapons.renderScope(self)
        end
    end

    if n ~= LocalPlayer() and IsValid(n) then
        self:UpdateVisualRecoil(n)
        self:UpdateTriggerFinger(n)
    end
end

function octolib.math.lerpVector(src, tgt, fraction, min, max)
	if src == tgt then return src end
	local diff = tgt - src
	local len = diff:Length()
	local dist = len * fraction
	if min then dist = math.max(dist, min) end
	if max then dist = math.min(dist, max) end
	dist = math.min(len, dist)

	return src + diff:GetNormalized() * dist
end

function SWEP:UpdateVisualRecoil(e)
    local n = self:GetOwner()
    local e = self.VisualRecoilState:Length2D()
    if e == 0 then return end
    local e = FrameTime() * self.VisualRecoilRecoverRate * math.max(e * 2, .1)
    self.VisualRecoilState = octolib.math.lerpVector(self.VisualRecoilState, vector_origin, 1, nil, e)
    if self.VisualRecoilState:Length2D() < .01 then self.VisualRecoilState:SetUnpacked(0, 0, 0) end
    n:ManipulateBoneAngles(n:LookupBone("ValveBiped.Bip01_R_Hand"), Angle(self.VisualRecoilState.y, self.VisualRecoilState.x, 0), false)
	n:ManipulateBonePosition(n:LookupBone("ValveBiped.Bip01_R_Clavicle"), Vector(0, math.min(self.VisualRecoilState.y, 8) * -0.25, 0), false)
end

function SWEP:UpdateTriggerFinger(e)
    local e = self:GetOwner()
    if self.TriggerFingerAnimation == 0 then return end
    self.TriggerFingerAnimation = math.Approach(self.TriggerFingerAnimation, 0, FrameTime() / .2)
    local n = octolib.tween.easing.outQuad(self.TriggerFingerAnimation, 0, 1, 1)
    e:ManipulateBoneAngles(e:LookupBone("ValveBiped.Bip01_R_Finger11"), Angle(0, n * -40, 0), false)
end

function SWEP:ResetBones()
    local e = self:GetOwner()
    if not IsValid(e) then return end
    e:ManipulateBonePosition(e:LookupBone("ValveBiped.Bip01_R_Clavicle"), vector_origin)
    e:ManipulateBoneAngles(e:LookupBone("ValveBiped.Bip01_R_Hand"), angle_zero)
    e:ManipulateBoneAngles(e:LookupBone("ValveBiped.Bip01_R_Finger11"), angle_zero)
end

net.Receive('octoweapons.muzzleanimation', function()
	local wep = net.ReadEntity()
	if not IsValid(wep) then return end

	local dlight = DynamicLight(wep:EntIndex())
	if dlight then
		dlight.pos = wep:GetShootPos()
		dlight.r = 255
		dlight.g = 145
		dlight.b = 10
		dlight.brightness = 1
		dlight.decay = 5000
		dlight.size = 200
		dlight.dietime = CurTime() + 0.2
		dlight.nomodel = true
	end
end)

function SWEP:AddVisualRecoil()
    self.VisualRecoilState.x = self.VisualRecoilState.x + self.VisualRecoilHorizontal * math.Rand(-1, 1)
    self.VisualRecoilState.y = self.VisualRecoilState.y + self.VisualRecoilVertical * math.Rand(.8, 1.2)
    self.TriggerFingerAnimation = 1
end

function SWEP:ShootEffects()
    self:AddVisualRecoil()
    if self:HasAttachmentSuppressor() then return end
    local e = EffectData()
    e:SetEntity(self)
    e:SetAttachment(self:LookupAttachment("muzzle"))
    e:SetScale(.1)
    e:SetFlags(self.MuzzleflashFlag or 3)
    util.Effect("MuzzleFlash", e)
end

function SWEP:Reload()
end
net.Receive("octoweapons.recoil", function()
    local wep = net.ReadEntity()
    local ply = net.ReadEntity()
    if not IsValid(ply) or not IsValid(wep) or not wep.VisualRecoilState then return end
    if ply == LocalPlayer() then
        -- in singleplayer the own ShootEffects never runs on the client, so the visual recoil comes from here;
        -- CalcView applies it every frame
        if game.SinglePlayer() then wep:AddVisualRecoil() end
        return
    end

    wep:AddVisualRecoil()

    wep:UpdateVisualRecoil(ply)
    wep:UpdateTriggerFinger(ply)
        
    timer.Simple(0.04, function()
        if IsValid(wep) and IsValid(ply) then
            wep:ResetBones()
        end
    end)
end)

net.Receive("octoweapons.sound", function(e, e)
    local n = net.ReadUInt(5)
    local e = net.ReadVector()
    for n = 1, n do
        sound.Play(net.ReadString(), e)
    end
end)

hook.Add("CreateMove", "octoweapons", function(e)
    local n = LocalPlayer():GetActiveWeapon()
    if IsValid(n) and n:GetNWBool("IsReady") and bit.band(e:GetButtons(), IN_JUMP) > 0 then e:SetButtons(e:GetButtons() - IN_JUMP) end
end)

hook.Add("HUDPaint", "dbg-scare", function()
    local e = LocalPlayer()
    local e = e:GetNWInt("ScareState", 0)
    if e > 0 then draw.RoundedBox(0, -1, -1, ScrW() + 2, ScrH() + 2, Color(0, 0, 0, 180 * e)) end
end)

hook.Add("PreDrawEffects", "octoweapons", function()
    if l then return end
    local weapon = LocalPlayer():GetActiveWeapon()
    if IsValid(weapon) and weapon.SightPos and (weapon.aimProgress or 0) > 0 then renderOpticalSight(weapon) end
end)

hook.Add('dbg-view.chTraceOverride', 'octoweapons', function()
    local ply = LocalPlayer()
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.IsOctoWeapon then return end

    local origin, direction = weapon:GetShootPosAndDir()
    return util.TraceLine({
        start = origin,
        endpos = origin + direction * 2000,
        filter = function(ent)
            return ent ~= ply and ent:GetRenderMode() ~= RENDERMODE_TRANSALPHA
        end,
    })
end)

hook.Add('dbg-view.chShouldDraw', 'octoweapons', function(ply)
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.__RANDOMIZE_AimPos__ then return end
    if dbgWeapons.attachments.get(weapon, 'laser') == 0 or dbgView.useSights then return false end
end)


local bendKey = CreateClientConVar('cl_dbg_key_bend', tostring(KEY_C), true, false)
local bendKeyDown
local function requestBend(active)
    net.Start('octoweapons.bend')
        net.WriteBool(active)
    net.SendToServer()
end

hook.Add('PlayerButtonDown', 'octoweapons.bend', function(ply, key)
    if key ~= bendKey:GetInt() or bendKeyDown or (not game.SinglePlayer() and not IsFirstTimePredicted()) then return end
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.IsOctoWeapon or not weapon.CanBend or not weapon:GetNWBool('IsReady') then return end

    bendKeyDown = key
    requestBend(true)
end)

hook.Add('PlayerButtonUp', 'octoweapons.bend', function(_, key)
    if key ~= bendKeyDown or (not game.SinglePlayer() and not IsFirstTimePredicted()) then return end
    bendKeyDown = nil
    requestBend(false)
end)

local nextZoom = 0
hook.Add('PlayerBindPress', 'octoweapons.sightControls', function(ply, bind, pressed, key)
    if not pressed then return end
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.IsOctoWeapon or not weapon:GetNWBool('IsReady') then return end

    if bind == '+menu_context' and key == bendKey:GetInt() and weapon.CanBend then return true end
    if bind ~= 'invprev' and bind ~= 'invnext' then return end
    if not dbgView or not dbgView.active or not dbgView.useSights then return end

    local levels = weapon.SightZoomLevels
    if not weapon.SightPos or not weapon.SightFOV or not levels or #levels < 2 then return end

    local current = weapon.currentZoomLevel or 1
    local zoom = math.Clamp(current + (bind == 'invprev' and 1 or -1), 1, #levels)
    local now = CurTime()
    if zoom ~= current and now >= nextZoom then
        weapon.currentZoomLevel = zoom
        nextZoom = now + .1
        ply:EmitSound('weapons/zoom.wav', 50)
    end
    return true
end)

local timerguns = false

hook.Add("PlayerButtonDown", "octoweapons", function(ply, key)
    -- if key == GetConVar('cl_dbg_key_firemode'):GetInt() and not timerguns then
    local wep = ply:GetActiveWeapon()
    if key == KEY_B and not timerguns and IsValid(wep) and wep.IsOctoWeapon then
        -- netstream.Start('octoweapons.firemode')
        net.Start('octoweapons.firemode')
        net.SendToServer()
        timerguns = true

        timer.Create("removetimerguns", 1, 1, function()
            timerguns = false 
        end)
    end
end)

