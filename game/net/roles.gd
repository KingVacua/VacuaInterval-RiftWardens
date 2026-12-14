extends Node

const ABILITIES := {
	"vanguard": ["move", "shield", "taunt"],
	"weaver": ["move", "rift_bind", "heal"],
	"sentinel": ["move", "turret", "scan"],
	"cipher": ["move", "hack", "decoy"],
}


func allowed(role: String, action: String) -> bool:
	return ABILITIES.has(role) and action in ABILITIES[role]
