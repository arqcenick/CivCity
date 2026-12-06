class_name Traditions
extends RefCounted
## One tradition is chosen at each new age. The player picks among those backed by an estate
## with enough influence (the estates' influence is the civilization's identity); rivals take
## the next one on their personality's list.


## "" if the player's polity may take tradition `id` now, else why not.
static func problem(g: Game, p: Polity, id: String) -> String:
	if not p.tradition_pending:
		return "traditions are chosen at the start of an age"
	if p.traditions.has(id):
		return "already yours"
	var e: String = Defs.TRADITIONS[id].estate
	if not Estates.present(g, p, e) or Estates.estate(p, e).influence < Defs.TRADITION_BACKING:
		return "the %s need %d%% influence" % [Estates.estate_name(p, e), Defs.TRADITION_BACKING]
	return ""


static func choose(g: Game, p: Polity, id: String) -> String:
	var why := problem(g, p, id)
	if why != "":
		return why
	p.traditions[id] = true
	p.tradition_pending = false
	g.log_event("A new tradition: %s. %s" % [Defs.TRADITIONS[id].name, Defs.TRADITIONS[id].desc], Vector2i(-1, -1), "good")
	return ""


## Called when a polity enters a new age.
static func on_age(p: Polity) -> void:
	if p.is_player:
		p.tradition_pending = true
		return
	for id in Defs.PERSONALITY_TRADITIONS.get(p.personality, []):
		if not p.traditions.has(id):
			p.traditions[id] = true
			return
