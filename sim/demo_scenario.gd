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
	c.add_unit(&"bn1", "1st Bn", Vector2(905, 200), 800, Vector2(1250, 205))
	c.add_unit(&"bn2", "2nd Bn", Vector2(1765, -560), 800, Vector2(2128, -555))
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


## La batalla jugable: tres batallones británicos (dos en primera línea, uno en reserva), dos
## regimientos alemanes en sus trincheras, y un puesto de observación adelantado en cada sector. Lo que
## queda fuera de su vista (la retaguardia alemana, el camino de vuelta) solo se conoce por los informes.
static func build_battle(seed_value: int = 1916) -> Battle:
	var sim := Simulation.new(seed_value)
	var c := Comms.new(sim)
	c.add_unit(&"bn1", "1st Bn", Vector2(905, 200), 800, Vector2(1250, 205))
	c.add_unit(&"bn2", "2nd Bn", Vector2(1765, -560), 800, Vector2(2128, -555))
	c.add_unit(&"bn3", "3rd Bn", Vector2(420, 60), 800, Vector2(1250, 235))
	c.add_unit(&"g1", "R.I.R. 119", Vector2(1262, 195), 500, Vector2(1262, 195))
	c.add_unit(&"g2", "I.R. 169", Vector2(2142, -560), 500, Vector2(2142, -560))
	for id in [&"bn1", &"bn3"]:
		c.units[id]["sector"] = &"s1"
	c.units[&"bn2"]["sector"] = &"s2"
	c.units[&"bn1"]["front"] = &"s1"
	c.units[&"bn2"]["front"] = &"s2"
	c.units[&"bn3"]["front"] = &"hq"
	c.units[&"bn1"]["assault"] = true
	c.units[&"bn2"]["assault"] = true
	c.units[&"bn3"]["assault"] = false  # reserva
	for gid in [&"g1", &"g2"]:
		c.units[gid]["side"] = &"german"
		c.units[gid]["mgs"] = 4
	c.units[&"g1"]["sector"] = &"s1"
	c.units[&"g1"]["front"] = &"s1"
	c.units[&"g2"]["sector"] = &"s2"
	c.units[&"g2"]["front"] = &"s2"
	for id in [&"bn1", &"bn2", &"bn3"]:
		c.add_line(id)
	c.observers.append({"pos": Vector2(930, 180), "radius": 650.0})  # puestos de observación adelantados,
	c.observers.append({"pos": Vector2(1815, -585), "radius": 650.0})  # uno por sector
	c.start()
	sim.schedule(900, &"line_cut", {"unit": &"bn2"})  # 06:15: la artillería alemana corta la línea del 2.º
	var b := Battle.new(c)
	b.add_sector(MapLayout.SECTORS[0], &"g1", 0.8)  # alambrada casi intacta, como en Beaumont-Hamel
	b.add_sector(MapLayout.SECTORS[1], &"g2", 0.6)
	b.start()
	return b
