class_name Layers
extends RefCounted

const WORLD := 1
const VEHICLE := 2
const PAWN := 4
const PEDESTRIAN := 8
const PROJECTILE := 16
const SENSOR := 32
const TRIGGER := 64

const SOLID := WORLD | VEHICLE | PAWN | PEDESTRIAN
