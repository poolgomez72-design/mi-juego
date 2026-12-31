extends HBoxContainer
## Pestana "Alineacion" de la copa: formacion, titulares y suplentes. Se guarda con la copa.

const Look := preload("res://scripts/champions/champions_ui.gd")
const Select := preload("res://scripts/team_select.gd")
const Hub := preload("res://scripts/ui/prematch_hub.gd")
const MatchRules := preload("res://scripts/match_manager.gd")

var _tid: int
var _form: String
var _pitch: Control
var _bench: VBoxContainer
var _msg: Label
var _form_label: Label
var _slot: int = -1     # titular marcado
var _sub: int = -1      # suplente marcado

func _ready() -> void:
	var cup: Object = GameData.champions
	_tid = cup.data["user"]
	if cup.data.has("lineup"):
		_form = cup.data["lineup"]["formation"]
		GameData.custom_lineups[_tid] = {"formation": _form, "ids": cup.data["lineup"]["ids"].duplicate()}
	else:
		_form = GameData.get_team_default_formation(_tid)
	add_theme_constant_override("separation", 14)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 6)
	add_child(mid)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	mid.add_child(top)
	var previous := Look.button("◀", _change_form.bind(-1), 60)
	var following := Look.button("▶", _change_form.bind(1), 60)
	_form_label = Look.text("", 26, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER)
	_form_label.custom_minimum_size = Vector2(230, 0)
	for c: Control in [previous, _form_label, following]:
		if c is Button:
			c.custom_minimum_size = Vector2(60, 36)
		top.add_child(c)
	_msg = Look.name_label("", 19, Look.CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	top.add_child(_msg)
	_pitch = Hub.LineupPitch.new()
	_pitch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pitch.clip_contents = true
	mid.add_child(_pitch)
	_pitch.picked.connect(_pick_slot)

	var panel := Look.panel(Look.PANEL, Look.CYAN, 8)
	panel.custom_minimum_size = Vector2(340, 0)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	v.add_child(Look.text("SUPLENTES", 22, Look.WHITE, Look.F_ITALIC))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	v.add_child(scroll)
	_bench = VBoxContainer.new()
	_bench.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bench.add_theme_constant_override("separation", 2)
	scroll.add_child(_bench)
	var reset := Look.button("ALINEACIÓN ORIGINAL", func():
		GameData.custom_lineups.erase(_tid)
		GameData.champions.data.erase("lineup")
		GameData.champions.save()
		_form = GameData.get_team_default_formation(_tid)
		_refresh("Alineación restaurada"), 0)
	reset.custom_minimum_size = Vector2(0, 36)
	v.add_child(reset)
	_refresh("Elige un titular y luego un suplente")

func _ids() -> Array[int]:
	return MatchRules.lineup_for(_tid, _form)

func _store(ids: Array) -> void:
	GameData.custom_lineups[_tid] = {"formation": _form, "ids": Array(ids)}
	GameData.champions.data["lineup"] = {"formation": _form, "ids": Array(ids)}
	GameData.champions.save()

func _record(idx: int) -> Dictionary:
	return GameData.get_team(_tid).get("players", [])[idx]

func _change_form(dir: int) -> void:
	var list: Array = GameData.FORMATIONS
	var ids := _ids()
	_form = list[posmod(list.find(_form) + dir, list.size())]
	# Formacion vacia: lineup_for reparte estos mismos 11 en los puestos nuevos
	GameData.custom_lineups[_tid] = {"formation": "", "ids": Array(ids)}
	_store(_ids())
	SoundFX.play_sfx("kick")
	_refresh("Formación %s" % _form)

func _pick_slot(slot: int) -> void:
	SoundFX.play_sfx("kick")
	if _sub >= 0:
		_swap_bench(slot, _sub)
	elif _slot == slot:
		_slot = -1
		_refresh("Cambio cancelado")
	elif _slot >= 0:
		var ids := _ids()
		var a := _slot
		_slot = -1
		if (str(_record(ids[a]).get("pos_group", "")) == "GK") != (str(_record(ids[slot]).get("pos_group", "")) == "GK"):
			_refresh("El portero no puede jugar de jugador de campo")
			return
		var tmp := ids[a]
		ids[a] = ids[slot]
		ids[slot] = tmp
		_store(ids)
		_refresh("Cambiaron de puesto")
	else:
		_slot = slot
		_refresh("Ahora elige el suplente que entra")

func _pick_bench(idx: int) -> void:
	SoundFX.play_sfx("kick")
	if _slot >= 0:
		_swap_bench(_slot, idx)
	else:
		_sub = -1 if _sub == idx else idx
		_refresh("Ahora elige el titular que sale" if _sub >= 0 else "Cambio cancelado")
		if _sub >= 0:
			_pitch.focus_slot(10)

func _swap_bench(slot: int, idx: int) -> void:
	var ids := _ids()
	var out := ids[slot]
	_slot = -1
	_sub = -1
	if (str(_record(out).get("pos_group", "")) == "GK") != (str(_record(idx).get("pos_group", "")) == "GK"):
		_refresh("El portero solo se cambia por otro portero")
		return
	ids[slot] = idx
	_store(ids)
	_refresh("Entra %s, sale %s" % [_record(idx).get("name", ""), _record(out).get("name", "")])

func _refresh(message: String) -> void:
	_msg.text = message
	_form_label.text = "FORMACIÓN  %s" % _form
	var ids := _ids()
	var template: Array = MatchRules.FORMATION_TEMPLATES.get(_form, MatchRules.FORMATION_TEMPLATES["4-4-2"])
	var list := []
	for i in range(mini(11, ids.size())):
		var p := _record(ids[i])
		list.append({"x": float(template[i]["x"]), "z": float(template[i]["z"]), "num": int(p.get("shirt_number", ids[i] + 1)),
			"name": str(p.get("name", "")), "pos": str(p.get("position", "")), "ovr": Select._player_ovr(p)})
	_pitch.players = list
	_pitch.team_color = GameData.get_team_primary_color(_tid)
	_pitch.selected = _slot
	_pitch.layout_slots()
	_pitch.queue_redraw()
	_pitch.wire(null, null)

	var owner := get_viewport().gui_get_focus_owner()
	var focused := owner.get_index() if owner != null and owner.get_parent() == _bench else -1
	for c in _bench.get_children():
		_bench.remove_child(c)
		c.queue_free()
	var roster: Array = GameData.get_team(_tid).get("players", [])
	for i in range(roster.size()):
		if i in ids:
			continue
		var p: Dictionary = roster[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 32)
		b.text = "  %2d   %s   %s" % [int(p.get("shirt_number", i + 1)), p.get("position", ""), p.get("name", "")]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", Look.F_BOLD)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_stylebox_override("normal", Look.box(Look.LIME if i == _sub else Look.ROW, Color.TRANSPARENT, 0, 4, 2))
		for k in ["hover", "focus", "pressed"]:
			b.add_theme_stylebox_override(k, Look.box(Look.WHITE, Look.CYAN, 2, 4, 2))
		b.add_theme_color_override("font_color", Look.DARK if i == _sub else Look.WHITE)
		for k in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Look.DARK)
		var ovr := Look.text(str(Select._player_ovr(p)) + "  ", 20, Look.CYAN, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
		b.add_child(Select.UI.full_rect(ovr))
		b.pressed.connect(_pick_bench.bind(i), CONNECT_DEFERRED)
		_bench.add_child(b)
	if focused >= 0 and focused < _bench.get_child_count():
		(_bench.get_child(focused) as Control).grab_focus.call_deferred()
