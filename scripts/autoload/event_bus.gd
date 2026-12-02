extends Node

# Las emiten y escuchan otros nodos. El bus solo las publica.
@warning_ignore_start("unused_signal")
signal damaged(target: Node, amount: float, source: Node)
signal died(target: Node, source: Node)
signal entered_vehicle(pawn: Node, vehicle: Node)
signal exited_vehicle(pawn: Node, vehicle: Node)
signal weapon_fired(origin: Vector3, by: Node)
signal impact(at: Vector3)
signal heat_changed(level: int)
@warning_ignore_restore("unused_signal")
