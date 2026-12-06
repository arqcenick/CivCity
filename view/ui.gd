class_name GameUI
extends CanvasLayer
## All on-screen panels, built in code. Emits signals; main.gd owns the game and tools.

signal tool_selected(tool: Dictionary)
signal speed_selected(speed: int)
signal command(name: String)

const SPEED_LABELS := ["||", ">", ">>", ">>>"]

var game: Game
var selected: Settlement
var top: Label
var info: RichTextLabel
var hover: Label
var log_box: RichTextLabel
var toast: Label
var demand_bars: Control
var tool_list: VBoxContainer
var tool_buttons := {}   # key -> [Button, tool Dictionary]
var speed_buttons: Array[Button] = []
var extra_panel: PanelContainer  # innovations / diplomacy (filled by later milestones)
var extra_text: RichTextLabel
var current_tool := "select"
var extra_kind := ""
var _toast_left := 0.0
var _last_event := 0


func _ready() -> void:
	var theme := Theme.new()
	theme.default_font_size = 13
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)

	# Top bar
	var bar := _panel(root, Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 34
	var hb := HBoxContainer.new()
	bar.add_child(hb)
	top = Label.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(top)
	for k in 4:
		var b := Button.new()
		b.text = SPEED_LABELS[k]
		b.toggle_mode = true
		b.tooltip_text = ["Pause (Space)", "Normal speed (1)", "Fast (2)", "Fastest (3)"][k]
		b.pressed.connect(func() -> void: speed_selected.emit(k))
		hb.add_child(b)
		speed_buttons.append(b)
	for c in [["Progress", "progress", "Innovations and ages (I)"], ["Diplomacy", "diplomacy", "Rivals, wars and takeovers (P)"], ["Government", "government", "Estates, laws, government and fiefs (G)"], ["Overlay", "overlay", "Cycle overlays: territory, water, storehouses, shrines, guards, health, flood risk, mills (O)"],
			["Save", "save", "Save (F5)"], ["Load", "load", "Load (F9)"], ["New map", "new", "Choose a scenario and start a new map"]]:
		var b := Button.new()
		b.text = c[0]
		b.tooltip_text = c[2]
		var cmd: String = c[1]
		b.pressed.connect(func() -> void: command.emit(cmd))
		hb.add_child(b)

	# Tool palette (left)
	var left := _panel(root, Control.PRESET_LEFT_WIDE)
	left.offset_top = 38
	left.offset_right = 206
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	tool_list = VBoxContainer.new()
	tool_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(tool_list)

	# Settlement info (right)
	var right := _panel(root, Control.PRESET_RIGHT_WIDE)
	right.offset_top = 38
	right.offset_left = -340
	right.offset_bottom = -170
	var rv := VBoxContainer.new()
	right.add_child(rv)
	hover = Label.new()
	hover.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hover.custom_minimum_size = Vector2(320, 0)
	hover.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	rv.add_child(hover)
	rv.add_child(HSeparator.new())
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size = Vector2(320, 200)
	info.meta_clicked.connect(func(meta: Variant) -> void: command.emit(str(meta)))
	rv.add_child(info)
	var actions := HFlowContainer.new()
	actions.name = "Actions"
	rv.add_child(actions)

	# Event log (bottom right)
	var lp := _panel(root, Control.PRESET_BOTTOM_RIGHT)
	lp.offset_left = -340
	lp.offset_top = -166
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.custom_minimum_size = Vector2(330, 156)
	lp.add_child(log_box)

	# Demand bars (bottom left, next to the palette)
	demand_bars = Control.new()
	demand_bars.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	demand_bars.position = Vector2(214, -110)
	demand_bars.custom_minimum_size = Vector2(120, 100)
	demand_bars.size = Vector2(120, 100)
	demand_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	demand_bars.draw.connect(_draw_demand)
	root.add_child(demand_bars)
	demand_bars.anchor_top = 1.0
	demand_bars.anchor_bottom = 1.0
	demand_bars.offset_top = -110
	demand_bars.offset_bottom = -10

	# Extra panel (centre), toggled by later systems
	extra_panel = _panel(root, Control.PRESET_CENTER)
	extra_panel.custom_minimum_size = Vector2(560, 420)
	extra_panel.offset_left = -280
	extra_panel.offset_top = -210
	extra_panel.offset_right = 280
	extra_panel.offset_bottom = 210
	extra_text = RichTextLabel.new()
	extra_text.bbcode_enabled = true
	extra_text.meta_clicked.connect(func(meta: Variant) -> void: command.emit(str(meta)))
	extra_panel.add_child(extra_text)
	extra_panel.visible = false

	toast = Label.new()
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.offset_top = 44
	toast.offset_left = -300
	toast.offset_right = 300
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 5)
	toast.add_theme_font_size_override("font_size", 16)
	root.add_child(toast)


func _panel(root: Control, preset: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(preset)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.1, 0.86)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	root.add_child(p)
	return p


## Rebuilds the tool palette. tools: [{key, label, kind, arg, group}].
func set_tools(tools: Array) -> void:
	for c in tool_list.get_children():
		c.queue_free()
	tool_buttons.clear()
	var group := ""
	var grid: GridContainer
	for t in tools:
		if t.group != group:
			group = t.group
			var l := Label.new()
			l.text = group
			l.add_theme_color_override("font_color", Color(0.75, 0.7, 0.5))
			tool_list.add_child(l)
			grid = GridContainer.new()
			grid.columns = 2
			tool_list.add_child(grid)
		var b := Button.new()
		b.text = t.label
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(96, 0)
		b.clip_text = true
		var tool: Dictionary = t
		b.pressed.connect(func() -> void: tool_selected.emit(tool))
		grid.add_child(b)
		tool_buttons[t.key] = [b, t]


func set_tool(key: String) -> void:
	current_tool = key
	for k in tool_buttons:
		tool_buttons[k][0].button_pressed = k == key


func set_speed(k: int) -> void:
	for i in speed_buttons.size():
		speed_buttons[i].button_pressed = i == k


func show_toast(text: String, seconds := 2.5) -> void:
	toast.text = text
	_toast_left = seconds


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			toast.text = ""


## Tooltips and enabled state of tool buttons (called once per tick).
func refresh_tools(tooltips: Dictionary) -> void:
	for k in tooltips:
		if tool_buttons.has(k):
			var b: Button = tool_buttons[k][0]
			b.tooltip_text = tooltips[k][0]
			b.modulate = Color.WHITE if tooltips[k][1] else Color(1, 1, 1, 0.45)


func refresh() -> void:
	if game == null:
		return
	var p := game.player()
	var pop := 0.0
	var food := 0.0
	var tax := 0.0
	for s in game.settlements_of(0):
		pop += s.pop
		food += s.get_stock("food")
		tax += s.tax_last
	var net := tax - game.building_upkeep(0)
	top.text = "%s, Year %d  |  %s  |  Treasury %d (%+.1f/mo)  |  Population %d  |  Food %d%s" % [
		Defs.MONTH_NAMES[game.month()], game.year() + 1, Defs.AGE_NAMES[p.age], int(p.treasury), net,
		int(pop), int(food), "  |  DROUGHT" if game.drought else ""]
	if selected == null or selected.abandoned:
		selected = game.settlements[p.capital] if p.capital >= 0 else null
	if selected != null:
		info.text = settlement_text(selected)
	demand_bars.queue_redraw()
	if extra_panel.visible and extra_kind == "progress":
		extra_text.text = progress_text()
	elif extra_panel.visible and extra_kind == "diplomacy":
		extra_text.text = diplomacy_text()
	elif extra_panel.visible and extra_kind == "government":
		extra_text.text = government_text()
	for i in range(_last_event, game.events.size()):
		var e: Dictionary = game.events[i]
		var col: String = {"warn": "#ffb060", "good": "#90e090", "bad": "#ff7070", "raid": "#ff5050"}.get(e.kind, "#d0d0d0")
		log_box.append_text("[color=%s]%s %d: %s[/color]\n" % [col, Defs.MONTH_NAMES[e.tick % 12], e.tick / 12 + 1, e.text])
	_last_event = game.events.size()


func reset_log() -> void:
	log_box.clear()
	_last_event = 0


func settlement_text(s: Settlement) -> String:
	var p := game.polities[s.polity]
	var t := "[b][color=#%s]%s[/color][/b] — %s, %s\n" % [p.color.to_html(false), s.name, Defs.TIER_NAMES[s.tier], p.name]
	t += "Population %d / housing %d  (levels: %d · %d · %d)\n" % [s.pop, s.housing_total(), s.housing[0], s.housing[1], s.housing[2]]
	var e := s.employed
	t += "Workers %d: fields %d, herds %d, camps %d, crafts %d, market %d, [color=#ffb060]idle %d[/color]\n" % [
		s.workers(), e.get("farm", 0), e.get("pasture", 0), e.get("extract", 0), e.get("workshop", 0), e.get("market", 0), e.get("idle", 0)]
	t += "Food %d (keep %d) · fields growing %d · harvest in %d mo\n" % [s.get_stock("food"), Logistics.target(game, s, "food"),
		s.crop, Logistics.months_to_harvest(game.month())]
	if s.food_shortfall > 0.0:
		t += "[color=#ff7070]Hunger: %d%% unfed[/color]\n" % int(s.food_shortfall * 100)
	var goods: Array[String] = []
	for g in Defs.GOODS:
		if g != "food" and s.get_stock(g) >= 1.0:
			goods.append("%s %d" % [g, s.get_stock(g)])
	t += "Stores: %s\n" % (", ".join(goods) if not goods.is_empty() else "—")
	t += "Needs met: level 2 %d%%, level 3 %d%%\n" % [s.needs_met[1] * 100, s.needs_met[2] * 100]
	t += "\n[b]Attractiveness %.2f[/b]: " % s.attractiveness
	var at := Economy.attractiveness_terms(s)
	var parts: Array[String] = []
	for k in at:
		parts.append("%s %.2f" % [k, at[k]])
	t += ", ".join(parts) + "\n"
	t += "[b]Control %d[/b]: " % s.control
	parts.clear()
	for k in s.control_terms:
		parts.append("%s %+d" % [k, s.control_terms[k]])
	t += ", ".join(parts) + "\n"
	t += "Taxes %+.1f/mo (yield %d%%)\n" % [s.tax_last, (Defs.TAX_FLOOR + (1.0 - Defs.TAX_FLOOR) * s.control / 100.0) * 100]
	t += "Admin: %d / %d settlements\n" % [Governance.admin_used(game, p), Governance.admin_capacity(game, p)]
	t += "Defence %d (garrison %d, walls %d%%, militia)  ·  raid risk %.1f%%/mo in season
" % [Raids.defence(s), s.garrison,
		s.walled_share * 100, Raids.chance(game, s) * 100]
	t += "Health %d%% (water %d%%, healers %d%%)" % [s.health * 100, s.water_share * 100, s.healer_share * 100]
	if s.sick > 0.0:
		t += "  [color=#ff7070]%s: %d%% ill, %d dead[/color]" % ["PLAGUE" if s.virulence > 1.0 else "sickness", s.sick * 100, s.sick_dead]
	t += "
Flood risk %d%%/spring (upstream forest %d%% cleared)%s
" % [s.flood_risk * 100,
		Ecology.upstream_cleared(game, s.center) * 100, "  · silt +%d%% at harvest" % int(s.silt * 100) if s.silt > 0.0 else ""]
	if Culture.share(s, s.polity) < 0.99:
		var cs: Array[String] = []
		for pid in s.culture:
			if s.culture[pid] >= 0.01:
				cs.append("%s %d%%" % [game.polities[pid].name, s.culture[pid] * 100])
		t += "Culture: %s
" % ", ".join(cs)
	if game.creed_tick >= 0:
		var fs: Array[String] = []
		for r in s.faith:
			if s.faith[r] >= 0.01:
				fs.append("%s %d%%" % [Defs.RELIGIONS[r], s.faith[r] * 100])
		t += "Faith: %s
" % ", ".join(fs)
	if not s.prices.is_empty() or s.traded > 0.0 or s.purse > 0.0:
		var pr: Array[String] = []
		for good in ["food", "wood", "stone", "tools", "pottery", "cloth", "tin", "bronze"]:
			if s.prices.has(good):
				pr.append("%s %.1f" % [good, s.prices[good]])
		t += "Market: traded %d loads, tax %+.1f, merchant purse %d
  prices: %s
" % [s.traded, s.trade_income, s.purse, ", ".join(pr)]
	if s.fief:
		t += "[color=#d0b0ff]Fief of a noble house: lord's influence %d/100%s[/color]
" % [s.fief_influence, " — DEMANDS MORE" if s.fief_demand else ""]
	if s.polity == 0:
		t += "
[url=reserve:%d:-1][-][/url] Food reserve %d mo [url=reserve:%d:1][+][/url]   " % [s.id, s.reserve_months, s.id]
		t += "[url=priority:%d]Priority: %s[/url]
" % [s.id, "HIGH" if s.priority else "normal"]
		if s.tier < Defs.Tier.CITY:
			var missing := game.promote_missing(s)
			if missing.is_empty():
				t += "[url=promote:%d][b]» Promote to %s[/b][/url] (%s)
" % [s.id, Defs.TIER_NAMES[s.tier + 1], game._cost_str(Defs.TIER_UP_COST[s.tier])]
			else:
				t += "[color=#a0a0a0]To become a %s: %s[/color]
" % [Defs.TIER_NAMES[s.tier + 1], ", ".join(missing)]
	return t


func _draw_demand() -> void:
	if selected == null:
		return
	var names := ["H", "F", "W", "M"]
	var keys := ["housing", "farm", "workshop", "market"]
	var cols := [Color(0.3, 0.8, 0.3), Color(0.9, 0.8, 0.2), Color(0.9, 0.5, 0.2), Color(0.3, 0.5, 0.95)]
	var mid := 45.0
	demand_bars.draw_rect(Rect2(0, 0, 120, 100), Color(0.07, 0.08, 0.1, 0.8))
	demand_bars.draw_line(Vector2(4, mid), Vector2(116, mid), Color(1, 1, 1, 0.4))
	for k in 4:
		var v: float = selected.demand.get(keys[k], 0.0)
		var x := 10.0 + k * 27.0
		var h := v * 38.0
		demand_bars.draw_rect(Rect2(x, mid - maxf(h, 0.0), 18, absf(h)), cols[k])
		demand_bars.draw_string(ThemeDB.fallback_font, Vector2(x + 4, 96), names[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)


func actions_box() -> HFlowContainer:
	return info.get_parent().get_node("Actions")


func show_extra(bbcode: String, kind := "") -> void:
	extra_kind = kind
	extra_text.text = bbcode
	extra_panel.visible = true


func hide_extra() -> void:
	extra_panel.visible = false


func progress_text() -> String:
	var p := game.player()
	var t := "[b]%s[/b]   [url=close](close)[/url]
" % Defs.AGE_NAMES[p.age]
	var sc: Dictionary = Defs.SCENARIOS[game.scenario]
	t += "Scenario [b]%s[/b]: %s. Score %d.%s
" % [sc.name, Scenarios.goal_text(game), Scenarios.score(game, 0),
		{"": "", "won": " [color=#90e090]Won![/color]", "lost": " [color=#ff7070]Not met.[/color]"}[game.outcome]]
	var missing := Progress.age_missing(game, p)
	if missing.is_empty() or missing[0].begins_with("the last"):
		t += "[color=#a0a0a0]%s[/color]
" % ("Ready to advance." if missing.is_empty() else "This is the last age in this version.")
	else:
		t += "To enter the %s: [color=#ffb060]%s[/color]
" % [Defs.AGE_NAMES[p.age + 1], ", ".join(missing)]
	t += "Innovations come from what your people do (per person). Patronage costs %d wealth now.
" % Progress.patronage_cost(p)
	var act := Progress.activity(game, p)
	for age in range(0, mini(p.age + 2, Defs.AGE_NAMES.size())):
		var any := false
		for id in Defs.INNOVATIONS:
			any = any or Defs.INNOVATIONS[id].age == age
		if not any:
			continue
		t += "
[b]%s[/b]
" % Defs.AGE_NAMES[age]
		for id in Defs.INNOVATIONS:
			var d: Dictionary = Defs.INNOVATIONS[id]
			if d.age != age:
				continue
			if p.knows(id):
				t += "[color=#90e090]+ %s[/color] — %s
" % [d.name, d.desc]
			elif Progress.available(p, id):
				var pts: float = p.progress.get(id, 0.0)
				var r := Progress.rate(game, p, id, act)
				var drivers: Array[String] = []
				for k in d.driver:
					drivers.append(k)
				t += "%s  %d%%  (+%.1f/mo, ~%d mo; driven by %s)  [url=patron:%s]patronize[/url]
    [color=#a0a0a0]%s[/color]
" % [
					d.name, pts / d.cost * 100, r, ceili((d.cost - pts) / maxf(r, 0.01)), "/".join(drivers), id, d.desc]
			else:
				var why: Array[String] = []
				if d.age > p.age:
					why.append(Defs.AGE_NAMES[d.age])
				for n in d.get("needs", []):
					if not p.knows(n):
						why.append(Defs.INNOVATIONS[n].name)
				t += "[color=#707070]%s — needs %s[/color]
" % [d.name, ", ".join(why)]
	return t


func scenarios_text() -> String:
	var t := "[b]New game: choose a scenario[/b]   [url=close](close)[/url]
"
	for id in Defs.SCENARIOS:
		var d: Dictionary = Defs.SCENARIOS[id]
		t += "
[url=scenario:%s][b]%s[/b][/url]
  [color=#a0a0a0]%s[/color]
" % [id, d.name, d.desc]
	return t


func diplomacy_text() -> String:
	var me := game.player()
	var t := "[b]Diplomacy[/b]   [url=close](close)[/url]\n"
	if game.game_over:
		t += "[color=#ff5050][b]Your last settlement has fallen.[/b] Start a new map to play again.[/color]\n"
	for sid in game.pending_capture:
		var s := game.settlements[sid]
		t += "[color=#ffd060]You hold %s. Decide its fate:[/color] [url=fate:%d:occupy]occupy[/url] (yours, with unrest) · [url=fate:%d:sack]sack[/url] (loot, ruin) · [url=fate:%d:vassalize]vassalize[/url] (tribute, peace)\n" % [s.name, sid, sid, sid]
	for sid in game.petitions:
		var s := game.settlements[sid]
		t += "[color=#90e090]%s asks to join you.[/color] [url=accept:%d]accept[/url] · [url=decline:%d]decline[/url]\n" % [s.name, sid, sid]
	var mine := War.armies_of(game, 0)
	if not mine.is_empty():
		t += "\n[b]Your armies[/b]\n"
		for a in mine:
			var where: String = game.settlements[a.target].name if a.target >= 0 else game.settlements[a.home].name
			t += "  %d men (q %.1f) — %s %s  [url=recall:%d]recall[/url]\n" % [a.men, a.quality, a.state, where, a.id]
	t += "\nYour strength %d · admin %d/%d\n" % [War.power(game, 0), Governance.admin_used(game, me), Governance.admin_capacity(game, me)]
	for p in game.polities:
		if p.is_player:
			continue
		var col := p.color.to_html(false)
		if not p.alive:
			t += "\n[color=#%s]%s[/color] — gone\n" % [col, p.name.capitalize()]
			continue
		var rel: float = p.relations.get(0, 0.0)
		var status := "at WAR (score %+d)" % p.war_score.get(0, 0.0) if p.at_war.has(0) else ("your vassal" if p.vassal_of == 0 else ("trade pact" if p.trade_pact.has(0) else "peace"))
		t += "\n[b][color=#%s]%s[/color][/b] — %s, %s · relations %+d · strength %d · %s\n" % [col, p.name.capitalize(), p.personality,
			Defs.AGE_NAMES[p.age], rel, War.power(game, p.id), status]
		t += "  [url=gift:%d]gift %d[/url]" % [p.id, Defs.GIFT_COST]
		if not p.at_war.has(0) and not p.trade_pact.has(0):
			t += " · [url=pact:%d]trade pact[/url] (needs relations %d+)" % [p.id, Defs.PACT_MIN_RELATIONS]
		if p.at_war.has(0):
			t += " · [url=peace:%d]offer peace[/url]" % p.id
		elif p.vassal_of != 0:
			t += " · [url=war:%d]declare war[/url]" % p.id
		t += "\n"
		for s in game.settlements_of(p.id):
			t += "    %s (%s, %d people): influence %d%%, your culture %d%%, defence %d%s" % [s.name, Defs.TIER_NAMES[s.tier], s.pop,
				s.influence.get(0, 0.0), Culture.share(s, 0) * 100, War.defence(game, s), "  [color=#ff8080]besieged[/color]" if s.besieged else ""]
			if p.at_war.has(0):
				t += "  [url=attack:%d]attack[/url]" % s.id
			t += "\n"
	t += "\n[color=#a0a0a0]Take towns by trade (influence %d+ -> they petition; build a Trading Post there), by culture (shrines and landmarks nearby, %d%% culture -> they defect) or by war (levies march, storm or besiege).[/color]\n" % [Defs.PETITION_INFLUENCE, Defs.DEFECT_SHARE * 100]
	return t


func government_text() -> String:
	var p := game.player()
	var t := "[b]Government[/b]   [url=close](close)[/url]
"
	var gov: Dictionary = Defs.GOVERNMENTS[p.government]
	t += "Ruling as a [b]%s[/b]: %s
" % [gov.name, gov.desc]
	if p.gov_pending:
		t += "[color=#ffd060]A new age: choose how you rule.[/color]
"
		for id in Defs.GOVERNMENTS:
			var d: Dictionary = Defs.GOVERNMENTS[id]
			var why := Estates.government_problem(game, p, id)
			if why == "":
				t += "  [url=gov:0:%s]%s[/url] — %s
" % [id, d.name, d.desc]
			else:
				t += "  [color=#808080]%s — %s (%s)[/color]
" % [d.name, d.desc, why]
	if Estates.on_strike(game, p):
		t += "[color=#ff8080]Merchants on strike for %d more months.[/color]
" % (p.strike_until - game.tick)
	t += "
[b]Traditions[/b] (the estates' influence is your identity; one new tradition per age)
"
	for id in p.traditions:
		t += "  [color=#90e090]%s[/color] — %s
" % [Defs.TRADITIONS[id].name, Defs.TRADITIONS[id].desc]
	if p.tradition_pending:
		t += "[color=#ffd060]A new age: choose a tradition.[/color]
"
		for id in Defs.TRADITIONS:
			if p.traditions.has(id):
				continue
			var d: Dictionary = Defs.TRADITIONS[id]
			var why := Traditions.problem(game, p, id)
			if why == "":
				t += "  [url=trad:0:%s]%s[/url] — %s
" % [id, d.name, d.desc]
			else:
				t += "  [color=#808080]%s — %s (%s)[/color]
" % [d.name, d.desc, why]
	t += "
[b]Faith[/b]: you follow %s" % Defs.RELIGIONS[p.religion]
	if game.creed_tick < 0:
		t += ". [color=#a0a0a0]A new faith, the Creed, will come with the Early Medieval age.[/color]
"
	else:
		t += " (%d%% of your people; the Creed %d%%)." % [Religion.polity_share(game, 0, p.religion) * 100, Religion.polity_share(game, 0, "creed") * 100]
		if p.religion != "creed":
			t += "  [url=convert:0:creed]adopt the Creed[/url] [color=#a0a0a0](old priests -%d loyalty; Creed rivals become friendlier, old-faith ones cooler; monasteries)[/color]" % Defs.CONVERT_PRIESTS
		t += "
[color=#a0a0a0]Towns lose up to %d control for people not of your faith. Faith buildings hold your faith and spread it.[/color]
" % Defs.CONTROL_FAITH
	t += "
[b]Estates[/b] (influence · loyalty; below %d loyalty with %d%% influence they make demands)
" % [Defs.DEMAND_LOYALTY, Defs.DEMAND_INFLUENCE]
	for e in Defs.ESTATES:
		if not Estates.present(game, p, e):
			continue
		var d := Estates.estate(p, e)
		var col := "#90e090" if d.loyalty >= 60.0 else ("#ff7070" if d.loyalty < Defs.DEMAND_LOYALTY else "#e0e0a0")
		t += "  %s: influence %d%% · [color=%s]loyalty %d[/color] (heading to %d)
" % [Estates.estate_name(p, e), d.influence, col, d.loyalty, Estates.loyalty_target(game, p, e)]
		if not d.demand.is_empty():
			t += "    [color=#ffd060]They demand %s (%d months left):[/color] [url=grant:0:%s]grant[/url] · [url=refuse:0:%s]refuse[/url]
" % [
				d.demand.text, Defs.DEMAND_MONTHS - (game.tick - d.demand_tick), e, e]
	t += "
[b]Laws[/b]
"
	for id in Defs.LAWS:
		var d: Dictionary = Defs.LAWS[id]
		var react: Array[String] = []
		for e in d.reactions:
			react.append("%s %+d" % [Estates.estate_name(p, e), d.reactions[e]])
		var why := Estates.law_problem(p, id)
		if p.has_law(id):
			t += "  [color=#90e090]%s[/color] — %s [url=law:0:%s]repeal[/url]
" % [d.name, d.desc, id]
		elif why == "":
			t += "  %s — %s [url=law:0:%s]enact[/url] [color=#a0a0a0](%s)[/color]
" % [d.name, d.desc, id, ", ".join(react)]
		else:
			t += "  [color=#808080]%s — %s (%s)[/color]
" % [d.name, d.desc, why]
	t += "
[b]Fiefs[/b] [color=#a0a0a0](a fief costs no admin and holds at %d control, gives half its taxes, and its lord grows demanding)[/color]
" % Defs.FIEF_CONTROL
	for s in game.settlements_of(0):
		if s.id == p.capital:
			continue
		if s.fief:
			t += "  %s — lord's influence %d/100  [url=pay:%d]pay %d[/url] · [url=revoke:%d]revoke[/url]%s
" % [s.name, s.fief_influence, s.id, Defs.FIEF_PAYOFF, s.id,
				"  [color=#ffd060]demands more[/color]" if s.fief_demand else ""]
		else:
			t += "  %s — control %d  [url=fief:%d]grant as fief[/url]
" % [s.name, s.control, s.id]
	return t
