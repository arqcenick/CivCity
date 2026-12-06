class_name Culture
extends RefCounted
## Culture shares per settlement (polity id -> share). Migrants bring their culture with them.


## Mixes `amount` people with culture `incoming` into a settlement of `existing` people.
static func mix(s: Settlement, incoming: Dictionary, amount: float, existing: float) -> void:
	var total := existing + amount
	if total <= 0.0:
		return
	var out := {}
	for k in s.culture:
		out[k] = s.culture[k] * existing / total
	for k in incoming:
		out[k] = out.get(k, 0.0) + incoming[k] * amount / total
	s.culture = out


static func share(s: Settlement, pid: int) -> float:
	return s.culture.get(pid, 0.0)
