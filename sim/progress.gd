class_name Progress
extends RefCounted
## Innovation effects. (Discovery and ages are added in M3.)


static func farm_bonus(p: Polity) -> float:
	var b := 1.0
	if p.knows("irrigation"): b += 0.2
	if p.knows("plough"): b += 0.3
	if p.knows("two_field"): b += 0.2
	if p.knows("calendar"): b += 0.1
	return b


static func craft_bonus(p: Polity, recipe: String) -> float:
	var b := 1.0
	if recipe == "tools":
		if p.knows("copper_working"): b += 0.5
		if p.knows("iron_working"): b += 0.5
	return b
