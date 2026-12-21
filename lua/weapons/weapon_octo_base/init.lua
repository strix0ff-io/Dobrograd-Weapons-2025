AddCSLuaFile 'cl_init.lua'
AddCSLuaFile 'shared.lua'
include 'shared.lua'

util.AddNetworkString('octoweapons.sound')
util.AddNetworkString('octoweapons.bend')
util.AddNetworkString("octoweapons.recoil")

function SWEP:ShootEffects()
    local ply = self:GetOwner()
    if not self:HasAttachmentSuppressor() then
        local e = EffectData()
        e:SetEntity(self)
        e:SetAttachment(self:LookupAttachment('muzzle'))
        e:SetScale(.1)
        e:SetFlags(self.MuzzleflashFlag or 3)
        util.Effect('MuzzleFlash', e)
    end

    if IsValid(ply) and ply:IsPlayer() then
        net.Start("octoweapons.recoil")
            net.WriteEntity(self)
            net.WriteEntity(ply)
        net.SendPVS(ply:GetPos())
    end
end
SWEP.WorldModel = ''

util.AddNetworkString('octoweapons.muzzleanimation')

function SWEP:MuzzleFlashCustom()
	if self.Silent or self:HasAttachmentSuppressor() then return end
    net.Start('octoweapons.muzzleanimation')
        net.WriteEntity(self)
    net.SendPVS(self:GetShootPos())
end

function SWEP:ChangeFireMode(mode)

    local modeNum = tonumber(mode)
    if not modeNum or not self.FireModes[modeNum] then return end

    self:SetNWString('firemode', modeNum)

    local strMode = self.FireModes[modeNum]

    if strMode == 'semi' then
        self.Primary.Automatic = false
    elseif strMode == 'auto' then
        self.Primary.Automatic = true
    elseif strMode == 'single' then
        self.Primary.Automatic = false
    end
end

function SWEP:Initialize()
    local firemode = self:GetNWString('firemode', '') 
    if firemode ~= "" and self.ChangeFireMode then
        self:ChangeFireMode(firemode)
    else
        -- start in a mode the weapon has: bolt-action rifles list only 'single', and with
        -- no valid firemode set PrimaryAttack rejects every shot
        local mode = self.Primary.Automatic and 2 or 1
        if not self.FireModes[mode] then mode = 1 end
        self:ChangeFireMode(mode)
    end

    self:SetReady(false)
    self:SetNWBool('CanSetReady', true)
    self:SetNWBool('CanFire', true)
end

-- a gesture layer sometimes stays stuck on the server, tilts the hand the bullets are fired from
-- and is only cleared by a respawn, so every raise starts from clean gesture slots
local function resetGestures(ply)
	for slot = GESTURE_SLOT_ATTACK_AND_RELOAD, GESTURE_SLOT_CUSTOM do
		ply:AnimResetGestureSlot(slot)
	end
end

function SWEP:SetReady(b)

	if not self:GetNWBool('CanSetReady') then return end
	local ply = self.Owner
	if not ply:IsOnGround() then return end

	local newHT = b and self.ActiveHoldType or self.PassiveHoldType
	if IsValid(ply:GetVehicle()) and newHT == 'revolver' then newHT = 'pistol' end
	self:SetHoldType(newHT)
	self:SetNWBool('IsReady', b)

	self.lastOwner = ply
	-- if not self.CanRunWhenReady then
	-- 	ply:MoveModifier('weapon', b and {
	-- 		norun = true,
	-- 		nojump = true,
	-- 	} or nil)
	-- end

	if b then
		-- right after a reload the round is already chambered, so the first raise does not wait a whole
		-- shot interval (2.4 s on bolt-action snipers) on top of the reload
		local delay = self.reloaded and 0 or (self.ReadyDelay or 60 / self.Primary.RPM)
		self.reloaded = nil
		self:SetNextPrimaryFire(math.max(self:GetNextPrimaryFire(), CurTime() + delay))
		resetGestures(ply)
	else
		self:SetNWBool('octoweapons.bending', false)
	end
end

hook.Add('octolib.canUseAnimation', 'dbg_weapons', function(ply, cat)

	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and wep:GetNWBool('IsReady') and (cat.stand or cat.freeze) then
		return false
	end

end)
local curAmmo = {}

function SWEP:Think()
	if table.IsEmpty(curAmmo) then
		curAmmo = {self:Clip1(), self:Ammo1()}
	end

	if curAmmo[1] ~= self:Clip1() or curAmmo[2] ~= self:Ammo1() then self:SetNWBool('updateLook', true) end

	local ply = self.Owner
	if (not self:GetNWBool('dbgLook') and self.canLook) or self:GetNWBool('updateLook') then
		local text = '- В магазине: ' .. self:Clip1() .. '\n- В запасе: ' .. self:Ammo1() .. '\n- Режим огня: ' .. (self.Primary.Automatic and 'Автоматический' or 'Одиночный')
		if self.itemData and self.itemData.desc and self.itemData.desc ~= L.desc_weapon then
			text = text .. '\n- ' .. self.itemData.desc
		end

		-- self:SetNWBool('dbgLook', {
		-- 	name = self:GetPrintName(),
		-- 	desc = text,
		-- 	time = 2.5,
		-- 	checkLoader = 'gunInspect',
		-- 	bone = 'ValveBiped.Bip01_R_Hand',
		-- 	posRel = self.LookPos or Vector(0, 0, 0),
		-- })
		self:SetNWBool('updateLook', false)
	end
	local ply = self.Owner
	if ply:KeyDown(IN_ATTACK2) and not self:GetNWBool('IsReady') then
		-- if ply.octolib_customAnim and ply.octolib_customAnim[1] == 'walk' then
		-- 	-- octolib.stopAnimations(ply)
		-- end

		-- if ply.octolib_customAnim or CurTime() < (ply.nextAnim or 0) then
		-- 	return
		-- end

		self:SetReady(true)
	elseif !ply:KeyDown(IN_ATTACK2) and self:GetNWBool('IsReady') then
		self:SetReady(false)
	end

	if self:GetNWBool('IsReady') then
		local _, aim = self:GetShootPosAndDir()
		local trStart = ply:GetShootPos()
		local trEnd = trStart + aim * 400
		local tr = util.TraceLine({
			start = trStart,
			endpos = trEnd,
			filter = function(ent)
				if not ent:IsPlayer() then return true end
				return ent ~= ply
			end
		})

		local tgt = tr.Hit and tr.Entity
		if IsValid(tgt) and tgt:IsPlayer() and self.CanScare and tgt:Team() ~= TEAM_ADMIN then
			-- local jtOwner, jtTgt = ply:getJobTable(), tgt:getJobTable()
			-- if jtOwner.orgID and jtOwner.orgID == jtTgt.orgID then return end
			tgt:SetNWInt('ScareState', math.min(tgt:GetNWInt('ScareState', 0) + (FrameTime() / 3) * (self.ScareMultiplier or 1), 1))
			if tgt.lastScare <= 0.6 and tgt:GetNWInt('ScareState', 0) > 0.6 then
				tgt:EmitSound('d1_trainstation.cryingloop')
				-- tgt:MoveModifier('scare', {
				-- 	walkmul = 0.5,
				-- 	norun = true,
				-- 	nujump = true,
				-- })
				hook.Run('dbg.scareStart', tgt, ply, self)
			end

			if not self.isScaring then
				hook.Run('dbg.scareInit', tgt, ply, self)
			end
			self.isScaring = true
		else
			self.isScaring = nil
		end

		ply.lastAim = CurTime()
	end

end

function SWEP:Reload()

    if not self:GetNWBool('CanSetReady') then return end
    if self:Clip1() >= self:GetMaxClip1() or self:Ammo1() < 1 then return end

    self:SetNextPrimaryFire(CurTime() + self.ReloadTime)

    self:SetReady(false)
    self:SetHoldType(self.ActiveHoldType) -- just to be sure we do it BEFORE sending animation
    timer.Simple(.2, function()
        if not IsValid(self) then return end

        self.Weapon:DefaultReload(ACT_VM_RELOAD)
        -- DefaultReload ends the reload after the world model's sequence, which lasts about zero, so the clip
        -- refilled at once; finish it together with CanSetReady below instead
        self:SetNextPrimaryFire(CurTime() + self.ReloadTime + .1)
        local reloadSound = self.ReloadSound
        if isstring(reloadSound) and reloadSound ~= '' then
            self:EmitSound(reloadSound, 50)
        end
    end)

    self:SetNWBool('CanSetReady', false)
    timer.Simple(self.ReloadTime + .3, function()
        if IsValid(self) then
            self:SetHoldType(self.PassiveHoldType)
            self:SetNWBool('CanSetReady', true)
            self.reloaded = true
        end
    end)

end

function SWEP:ResetStats()

	if not IsValid(self) then return end
	self:SetNWBool('octoweapons.bending', false)
	self:SetNWBool(dbgWeapons.attachments.light, false)

end

function SWEP:Holster()

	self:ResetStats()
	return true

end

function SWEP:OnRemove()

	self:ResetStats()

end

function SWEP:OnDrop()

	self:ResetStats()

end

function SWEP:PlaySounds(sounds, filter)
	net.Start('octoweapons.sound', true)
		net.WriteUInt(#sounds, 5)
		net.WriteVector(self:GetPos())
		for _, name in ipairs(sounds) do
			net.WriteString(name)
		end
	if filter then
		net.Send(filter)
	else
		net.SendPVS()
	end
end

net.Receive('octoweapons.bend', function(_, ply)
    local start = net.ReadBool()
    local weapon = ply:GetActiveWeapon()
    if not IsValid(weapon) or not weapon.IsOctoWeapon or not weapon.CanBend then return end

    if start then
        local now = CurTime()
        if not ply:Alive() or not weapon:GetNWBool('IsReady') or not weapon:GetNWBool('CanSetReady')
            or ply:GetVelocity():Length2DSqr() >= 10 or (ply.nextBend or 0) > now then return end
        ply.nextBend = now + .75
    end

    weapon:SetNWBool('octoweapons.bending', start)
end)

hook.Add('PlayerSpawn', 'dbg-scare', function(ply)

	ply.lastScare = 0
	ply:StopSound('d1_trainstation.cryingloop')

end)

hook.Add('Think', 'dbg-scare', function(ply)

	for i, ply in ipairs(player.GetAll()) do
		local scare = ply:GetNWInt('ScareState', 0)
		if scare <= ply.lastScare and scare ~= 0 then
			scare = math.max(scare - FrameTime() / 10, 0)
			ply:SetNWInt('ScareState', scare)

			if ply.lastScare > 0.6 and ply:GetNWInt('ScareState', 0) <= 0.6 then
				ply:StopSound('d1_trainstation.cryingloop')
				-- ply:MoveModifier('scare', nil)
				hook.Run('dbg.scareEnd', ply)
			end
		end
		ply.lastScare = scare
	end

end)

hook.Add('PlayerDisconnected', 'dbg-scare', function(ply)

	if ply:GetNWInt('ScareState', 0) > 0.6 then
		ply:Kill()
		-- octodeath.triggerDeath(ply)
	end

end)

local disabledCmds = {'/cr', '/sms', '/pm'}

hook.Add('octochat.canExecute', 'dbg-scare', function(ply, cmd)

	if ply:GetNWInt('ScareState', 0) > 0.6 and table.HasValue(disabledCmds, cmd) then
		return false, L.you_scared
	end

end)

hook.Add('closelook.canZoom', 'dbg-weapons', function(ply)
	local weapon = ply:GetActiveWeapon()
	if IsValid(weapon) and weapon.HasZoom and weapon:GetNWBool('IsReady') then
		return true
	end
end)
