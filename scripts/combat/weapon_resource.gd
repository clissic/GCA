class_name WeaponResource
extends Resource

enum Kind { HITSCAN, PROJECTILE }

@export var id := "single"
@export var label := "Pistola"
@export var kind: Kind = Kind.HITSCAN
@export var damage := 18.0
@export var rate := 3.5
@export var weapon_range := 42.0
@export var spread_degrees := 1.2
@export var magazine := 12
@export var reload_time := 1.05
@export var automatic := false
@export var burst_count := 1
@export var burst_gap := 0.07
@export var recoil := 0.0
@export var knockback := 4.0
@export var bloom := 0.25
@export var pellets := 1
@export var gravity := 0.0
@export var projectile_scene: PackedScene
@export var blast_radius := 0.0
@export var projectile_speed := 95.0
