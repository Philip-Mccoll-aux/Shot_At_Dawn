class_name DemoScenario
extends RefCounted
## Escenario mínimo de la Iteración 1: un puesto de mando y dos batallones.
## bn1 está a la vista del puesto de observación; bn2 está fuera de la vista y solo se conoce
## por reportes. Con `scripted` se programan eventos del enemigo (un corte de línea y bajas).

## Rectángulo del mundo en metros (x, y de la sim = x, z del mundo 3D).
const WORLD_RECT := Rect2(-500, -1000, 2750, 2000)
const START_CLOCK := 6 * 3600  # la sim arranca a las 06:00


static func build(seed_value: int = 1916, scripted: bool = true) -> Comms:
	var sim := Simulation.new(seed_value)
	var c := Comms.new(sim)
	c.add_unit(&"bn1", "1st Bn", Vector2(700, 250), 800, Vector2(1150, 200))
	c.add_unit(&"bn2", "2nd Bn", Vector2(1700, -550), 800, Vector2(2050, -500))
	c.units[&"bn1"]["side"] = &"british"
	c.units[&"bn2"]["side"] = &"british"
	c.units[&"bn1"]["front"] = &"s1"
	c.units[&"bn2"]["front"] = &"s2"
	c.add_line(&"bn1")
	c.add_line(&"bn2")
	c.start()
	if scripted:
		sim.schedule(900, &"line_cut", {"unit": &"bn2"})  # 06:15, artillería enemiga
		sim.schedule(2400, &"unit_hit", {"unit": &"bn2", "losses": 200})  # 06:40
		sim.schedule(3000, &"unit_hit", {"unit": &"bn1", "losses": 60})  # 06:50
	return c
