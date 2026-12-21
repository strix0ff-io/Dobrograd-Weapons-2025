SWEP.Base						= "weapon_octo_base_rifle"
SWEP.Category					= 'Доброград'
SWEP.Spawnable			= true
SWEP.AdminSpawnable		= false
SWEP.PrintName						= "M249"

if SERVER then

	AddCSLuaFile()

end

SWEP.Primary.Sound 				= Sound( "m249.fire" )
SWEP.Primary.DistantSound 		= Sound( "m249.fire-distant" )
SWEP.Primary.Damage				= 32
SWEP.Primary.RPM				= 650
SWEP.Primary.ClipSize			= 60
SWEP.Primary.DefaultClip = 0
SWEP.Primary.KickUp			 = 0
SWEP.Primary.KickDown		   = 1
SWEP.Primary.KickHorizontal	 = 1.04
SWEP.Primary.Spread			 = 0.04

SWEP.ReloadSound = 'dbg/weapons/m249/m249-reload.wav'

SWEP.FireModes = {'single', 'auto'}

SWEP.WorldModel					= "models/weapons/w_mach_m249para.mdl"
SWEP.AimPos = Vector(-6, -0.82, 6.4)
SWEP.AimAng = Angle(-9, 0, 0)

SWEP.MuzzlePos = Vector(25, -1, 10)
SWEP.MuzzleAng = Angle(-10, 0, 0)

SWEP.IconOverride = 'octoteam/icons/weapon_m249.png'
