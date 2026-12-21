local punchEffect = 'dbg-hands.punchEffect'
local leftSwing, rightSwing, impact = 0, 1, 2
local swingSound = Sound('WeaponFrag.Throw')
local hitSound = Sound('Flesh.ImpactHard')

if SERVER then
	AddCSLuaFile()
	util.AddNetworkString(punchEffect)
end

SWEP.Base = 'weapon_base'
SWEP.Category = 'Доброград'
SWEP.PrintName = 'Руки'
SWEP.Instructions = 'ЛКМ — указать или тащить\nУдержание ПКМ — боевая стойка\nЛКМ в стойке — удар\nR — переключить метку'
SWEP.IconOverride = 'octoteam/icons/hand.png'
SWEP.Slot = 1
SWEP.SlotPos = 1
SWEP.ViewModel = 'models/weapons/c_arms.mdl'
SWEP.ViewModelFOV = 54
SWEP.WorldModel = ''
SWEP.UseHands = true
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = true
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Spawnable = true
SWEP.AdminOnly = true

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = 0
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = 'none'
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = 0
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = 'none'

local reach, holdDistance, breakDistanceSqr = 100, 80, 10000
local hitDistance, hitDelay, swingCooldown = 48, 0.2, 0.9
local hitMins, hitMaxs = Vector(-10, -10, -8), Vector(10, 10, 8)
local pushScale = GetConVar('phys_pushscale')
local excluded = {
	func_breakable_surf = true,
	prop_door_rotating = true,
	func_door_rotating = true,
	func_movelinear = true,
	func_door = true,
	func_breakable = true,
	gmod_sent_vehicle_fphysics_wheel = true,
}
local holders = setmetatable({}, {__mode = 'k'})

function SWEP:SetupDataTables()
	self:NetworkVar('Entity', 0, 'GrabbedEntity')
	self:NetworkVar('Vector', 0, 'GrabbedOffset')
	self:NetworkVar('Bool', 0, 'HideCrosshair')
	self:NetworkVar('Bool', 1, 'Fighting')
	self:NetworkVar('Float', 0, 'PunchVisibleUntil')
end

function SWEP:Initialize()
	self:DrawShadow(false)
	self:SetHoldType('normal')
end

function SWEP:Deploy()
	local readyAt = CurTime() + 0.5
	self:SetNextPrimaryFire(readyAt)
	self:SetNextSecondaryFire(readyAt)
	if SERVER then self.NextPunch = readyAt end
	return true
end

function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModelTranslucent() end
function SWEP:PreDrawViewModel()
	if not self:GetFighting() and CurTime() >= self:GetPunchVisibleUntil() then return true end
end
-- The hands handle both mouse buttons through the KeyPress dispatcher.
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end

local function canTarget(tr)
	local ent = tr.Entity
	return IsValid(ent) and not ent:IsWorld() and not ent:IsPlayer() and not ent:IsNPC()
		and not excluded[ent:GetClass()] and ent:GetMoveType() == MOVETYPE_VPHYSICS
		and not ent.nograb
end

local function notify(ply, kind, message)
	if octolib and octolib.notify and octolib.notify.send then
		octolib.notify.send(ply, kind, message)
	end
end

local function sendPunchEffect(ply, effect)
	local recipients = RecipientFilter()
	recipients:AddPAS(ply:GetPos())
	recipients:AddPlayer(ply)

	net.Start(punchEffect)
	net.WriteEntity(ply)
	net.WriteUInt(effect, 2)
	net.Send(recipients)
end

function SWEP:ReleaseGrab()
	local ent = self:GetGrabbedEntity()
	if IsValid(ent) and holders[ent] == self then holders[ent] = nil end
	self:SetGrabbedEntity(NULL)
	self.GrabbedBone = nil
	self.GrabbedPoint = nil
	self.NextDragUpdate = nil
end

function SWEP:ResetHands()
	self:ReleaseGrab()
	self:SetFighting(false)
	self:SetPunchVisibleUntil(0)
	self:SetHoldType('normal')
	self.IsPointing = nil
	self.PendingHit = nil
	self.NextIdle = nil
end

function SWEP:Holster()
	if SERVER then self:ResetHands() end
	return true
end

function SWEP:OnRemove()
	if SERVER then self:ReleaseGrab() end
end

function SWEP:OnDrop()
	if SERVER then self:ResetHands() end
end

function SWEP:PlayFistsSequence(ply, name)
	local vm = ply:GetViewModel()
	if not IsValid(vm) then return end
	local sequence = vm:LookupSequence(name)
	if sequence < 0 then return end
	vm:SendViewModelMatchingSequence(sequence)
	self.NextIdle = CurTime() + vm:SequenceDuration(sequence) / vm:GetPlaybackRate()
	return self.NextIdle
end

function SWEP:DealPunch(ply)
	ply:LagCompensation(true)
	local start = ply:GetShootPos()
	local direction = ply:GetAimVector()
	local trace = {start = start, endpos = start + direction * hitDistance, filter = ply, mask = MASK_SHOT_HULL}
	local tr = util.TraceLine(trace)
	if not IsValid(tr.Entity) or tr.HitWorld then
		trace.mins, trace.maxs = hitMins, hitMaxs
		tr = util.TraceHull(trace)
	end
	if tr.Hit then sendPunchEffect(ply, impact) end
	local ent = tr.Entity
	if IsValid(ent) and not tr.HitWorld and not ent:IsWorld() then
		local scale = pushScale:GetFloat()
		if ent:IsPlayer() or ent:IsNPC() or ent:Health() > 0 then
			local damage = DamageInfo()
			damage:SetAttacker(ply)
			damage:SetInflictor(self)
			damage:SetDamage(math.random(8, 12))
			damage:SetDamageType(DMG_CLUB)
			damage:SetDamagePosition(tr.HitPos)
			local side = self.PunchRight and -4912 or 4912
			local forward = self.PunchRight and 9989 or 9998
			damage:SetDamageForce((ply:GetRight() * side + ply:GetForward() * forward) * scale)
			ent:TakeDamageInfo(damage)
		end
		local phys = ent:GetPhysicsObjectNum(tr.PhysicsBone or 0)
		if IsValid(phys) then phys:ApplyForceOffset(direction * (80 * phys:GetMass() * scale), tr.HitPos) end
	end
	ply:LagCompensation(false)
end

function SWEP:StartPunch(ply)
	local now = CurTime()
	if self.NextPunch and now < self.NextPunch then return end
	local allowed, reason = hook.Run('dbg-hands.canPunch', ply, ply:GetEyeTrace())
	if allowed == false then
		if reason then notify(ply, 'warning', reason) end
		return
	end

	local right = not self.PunchRight
	self.PunchRight = right
	local animationEnd = self:PlayFistsSequence(ply, right and 'fists_right' or 'fists_left')
	self:SetPunchVisibleUntil(animationEnd or now + hitDelay)
	sendPunchEffect(ply, right and rightSwing or leftSwing)
	self.PendingHit = now + hitDelay
	self.NextPunch = now + swingCooldown
end

function SWEP:PrimaryAttackPressed()
	if not SERVER then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return end
	if ply:KeyDown(IN_ATTACK2) then
		if self:GetFighting() then self:StartPunch(ply) end
		return
	end
	if self:GetFighting() then self:SecondaryAttackReleased() end
	if self.GrabbedBone then self:ReleaseGrab() end
	local start = ply:EyePos()
	local tr = util.TraceLine({
		start = start, endpos = start + ply:GetAimVector() * reach, filter = ply,
	})
	local ent = tr.Entity
	if canTarget(tr) and not ent:IsPlayerHolding() then
		local allowed, reason = hook.Run('dbg-hands.canDrag', ply, ent, tr)
		if allowed ~= false then allowed, reason = hook.Run('dbg-hands.canGrab', ply, ent, tr) end
		if allowed == false then
			if reason then notify(ply, 'warning', reason) end
			return
		end
		local bone = tr.PhysicsBone or 0
		local phys = ent:GetPhysicsObjectNum(bone)
		if IsValid(phys) and phys:IsMotionEnabled() and not IsValid(holders[ent])
			and hook.Run('AllowPlayerPickup', ply, ent) ~= false then
			holders[ent] = self
			self.GrabbedBone = bone
			self.GrabbedPoint = phys:WorldToLocal(tr.HitPos)
			self:SetGrabbedOffset(ent:WorldToLocal(tr.HitPos))
			self:SetGrabbedEntity(ent)
			self:SetHoldType('magic')
			if ent.OnHandsPickup then ent:OnHandsPickup(ply, self) end
			return
		end
	end

	self.IsPointing = true
	self:SetHoldType('pistol')
end

function SWEP:PrimaryAttackReleased()
	if not SERVER or not (self.IsPointing or self.GrabbedBone) then return end
	self:ReleaseGrab()
	self.IsPointing = nil
	self:SetHoldType('normal')
end

function SWEP:SecondaryAttackPressed()
	if not SERVER or self:GetFighting() then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return end
	self:ReleaseGrab()
	self.IsPointing = nil
	self:SetFighting(true)
	self:SetHoldType('fist')
	if CurTime() >= self:GetPunchVisibleUntil() then
		self:PlayFistsSequence(ply, 'fists_draw')
	end
end

function SWEP:SecondaryAttackReleased()
	if not SERVER or not self:GetFighting() then return end
	self:SetFighting(false)
	self:SetHoldType('normal')
	self.NextIdle = nil
end

function SWEP:Think()
	if CLIENT then
		self.DrawCrosshair = not self:GetHideCrosshair()
		return
	end
	local ply = self:GetOwner()
	local active = IsValid(ply) and ply:IsPlayer() and ply:Alive()
		and ply:GetActiveWeapon() == self and not ply:InVehicle()
	if not active or not ply:KeyDown(IN_RELOAD) then self.ReloadHeld = nil end
	if not active then
		if self:GetFighting() or self.IsPointing or self.GrabbedBone or self.PendingHit then self:ResetHands() end
		return
	end

	local now = CurTime()
	if self.PendingHit and now >= self.PendingHit then
		self.PendingHit = nil
		self:DealPunch(ply)
	end
	if self:GetFighting() then
		if not ply:KeyDown(IN_ATTACK2) then
			self:SecondaryAttackReleased()
			return
		end
		if self.NextIdle and now >= self.NextIdle then
			self.NextIdle = nil
			self:PlayFistsSequence(ply, 'fists_idle_0' .. math.random(1, 2))
		end
		return
	end

	if not ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2) then
		self:PrimaryAttackReleased()
		return
	end
	if not self.GrabbedBone or (self.NextDragUpdate and now < self.NextDragUpdate) then return end
	self.NextDragUpdate = now + 0.03

	local ent = self:GetGrabbedEntity()
	if not IsValid(ent) or ply:GetGroundEntity() == ent or ent:IsPlayerHolding() or ent.APG_Picked then
		self:PrimaryAttackReleased()
		return
	end
	local phys, root = ent:GetPhysicsObjectNum(self.GrabbedBone), ent:GetPhysicsObject()
	if not IsValid(phys) or not IsValid(root) or not phys:IsMotionEnabled() then
		self:PrimaryAttackReleased()
		return
	end
	local point = phys:LocalToWorld(self.GrabbedPoint)
	local target = ply:EyePos() + ply:GetAimVector() * holdDistance
	local delta = target - point
	if delta:LengthSqr() > breakDistanceSqr then
		self:PrimaryAttackReleased()
		return
	end

	local force = math.min(100, root:GetMass() ^ 0.7 * 4)
	if ent:GetPhysicsObjectCount() > 1 then force = force * 1.5 end
	local pull = delta * force
	local velocity = phys:GetVelocity()
	if pull.z > 0 and velocity.z < 0 then pull.z = pull.z * 2.5 end
	phys:Wake()
	phys:ApplyForceOffset(pull, point)
	phys:ApplyForceCenter(-velocity * 0.3)
	phys:AddAngleVelocity(-phys:GetAngleVelocity() * 0.3)
	pull.z = pull.z * 0.4
	ply:SetVelocity(-pull * 0.02)
	self:SetGrabbedOffset(ent:WorldToLocal(point))
end

function SWEP:Reload()
	if not SERVER or self.ReloadHeld then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() or ply:InVehicle() then return end
	self.ReloadHeld = true
	local hide = not self:GetHideCrosshair()
	self:SetHideCrosshair(hide)
	notify(ply, 'rp', 'Прицел ' .. (hide and 'выключен' or 'включён'))
end

if CLIENT then
	net.Receive(punchEffect, function()
		local ply = net.ReadEntity()
		local effect = net.ReadUInt(2)
		if not IsValid(ply) then return end

		if effect ~= impact then
			local sequence = ply:LookupSequence(effect == rightSwing and 'range_fists_r' or 'range_fists_l')
			if sequence >= 0 then
				ply:AddVCDSequenceToGestureSlot(GESTURE_SLOT_ATTACK_AND_RELOAD, sequence, 0, true)
			else
				ply:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_FIST, true)
			end
		end

		local name = effect == impact and hitSound or swingSound
		if ply ~= LocalPlayer() then
			ply:EmitSound(name)
			return
		end

		local properties = sound.GetProperties(name)
		local sample = properties and properties.sound
		if istable(sample) then sample = sample[math.random(#sample)] end
		surface.PlaySound(sample and sample:gsub('^%)', '') or name)
	end)

	local palm = Material('octoteam/icons/hand.png')
	local fist = Material('octoteam/icons/hand_fist.png')
	local visibleLine = Color(255, 208, 121)
	local hiddenLine = Color(255, 208, 121, 15)

	local function activeHands(ply)
		if not IsValid(ply) then return end
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep:GetClass() == 'dbg_hands' then return wep end
	end

	hook.Add('dbg-view.chShouldDraw', 'dbg_hands', function(ply)
		local wep = activeHands(ply)
		if wep and wep:GetHideCrosshair() then return false end
	end)

	hook.Add('dbg-view.chOverride', 'dbg_hands', function(tr)
		local ply = LocalPlayer()
		local wep = activeHands(ply)
		if not wep then return end

		if IsValid(wep:GetGrabbedEntity()) then
			local direction = ply:GetAimVector()
			tr.Hit = true
			tr.HitPos = ply:EyePos() + direction * holdDistance
			tr.HitNormal = -direction
			tr.Fraction = 0.05
			return fist, 255, 0.35
		end
		if not wep:GetFighting() and tr.Fraction <= reach / 2000 and canTarget(tr) then return palm, 255, 0.35 end
	end)

	hook.Add('PostDrawTranslucentRenderables', 'dbg_hands', function(depth, skybox, skybox3D)
		if depth or skybox or skybox3D or render.GetRenderTarget() ~= nil then return end
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		local wep = activeHands(ply)
		if not wep then return end
		local ent = wep:GetGrabbedEntity()
		if not IsValid(ent) then return end

		local start = ply:EyePos() + ply:GetAimVector() * holdDistance
		local point = ent:LocalToWorld(wep:GetGrabbedOffset())
		render.DrawLine(start, point, visibleLine, true)
		render.DrawLine(start, point, hiddenLine, false)
	end)
end
