class_name Polity
extends RefCounted
## A civilization: the player or a rival town's ruler.

var id: int
var name: String
var is_player := false
var color := Color.WHITE
var treasury := 500.0
var capital := -1          # settlement id
var known := {}            # innovation id -> true
var progress := {}         # innovation id -> points
var age := 0
var relations := {}        # polity id -> -100..100
var at_war := {}           # polity id -> true
var trade_pact := {}       # polity id -> true
var vassal_of := -1
var personality := ""
var patronage_uses := 0
var war_start := {}       # polity id -> tick
var war_score := {}       # polity id -> battles and sieges won minus lost
var offmap_traded := 0.0
var estates := {}         # estate -> {influence, loyalty, bonus, demand, ...} (player only, see Estates)
var laws := {}            # law id -> true
var government := "chiefdom"
var gov_pending := false  # may choose a new government (at the start of an age)
var strike_until := -1    # merchants' tax strike
var religion := "old"     # see Religion
var traditions := {}      # tradition id -> true (see Traditions)
var tradition_pending := false  # may choose a tradition (at the start of an age)
var alive := true


func _init(pid: int, pname: String, player: bool, c: Color) -> void:
	id = pid
	name = pname
	is_player = player
	color = c


func has_law(id: String) -> bool:
	return laws.has(id)


func knows(innovation: String) -> bool:
	return innovation == "" or known.has(innovation)
