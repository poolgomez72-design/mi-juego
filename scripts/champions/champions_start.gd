extends Control
## Portada de la Copa de Campeones: 4 espacios para cargar, crear o borrar partidas.

signal load_game
signal new_game
signal back

const Look := preload("res://scripts/champions/champions_ui.gd")
const UI := preload("res://scripts/ui/fifa_ui.gd")

var _list: VBoxContainer

func _ready() -> void:
	var center := CenterContainer.new()
	add_child(UI.full_rect(center))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	center.add_child(_list)
	_build()
	Look.fade_in(_list, 0.0)

func _build(focus: int = 0) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_list.add_child(Look.text("COPA DE CAMPEONES", 52, Look.WHITE, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
	_list.add_child(Look.text("PARTIDAS GUARDADAS", 20, Look.GOLD, Look.F_BOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var cup: Object = GameData.champions
	var mains: Array[Button] = []
	for n in range(1, cup.SLOTS + 1):
		cup.slot = n
		cup.load_saved()
		_list.add_child(_slot_row(cup, n, mains))
	var exit := Look.button("VOLVER", func(): back.emit(), 220)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.add_child(exit)
	mains[focus].grab_focus.call_deferred()

func _slot_row(cup: Object, n: int, mains: Array[Button]) -> Control:
	var card := Look.panel(Look.PANEL, Color.TRANSPARENT, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var saved: bool = cup.active()
	var number := Look.text(str(n), 34, Look.GOLD, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
	number.custom_minimum_size = Vector2(34, 0)
	row.add_child(number)
	if saved:
		var tid: int = cup.data["user"]
		row.add_child(Look.crest(tid, 72))
		var info := VBoxContainer.new()
		info.custom_minimum_size = Vector2(330, 0)
		info.add_child(Look.text(cup.name_of(tid).to_upper(), 26))
		info.add_child(Look.text(cup.stage_name(), 18, Look.SOFT, Look.F_MEDIUM))
		row.add_child(info)
	else:
		var empty := Look.text("ESPACIO VACÍO", 24, Look.SOFT, Look.F_MEDIUM)
		empty.custom_minimum_size = Vector2(416, 52)
		row.add_child(empty)
	var main := Look.button("CARGAR" if saved else "NUEVA PARTIDA", func():
		cup.slot = n
		cup.load_saved()
		if saved:
			load_game.emit()
		else:
			new_game.emit(), 200, saved)
	row.add_child(main)
	mains.append(main)
	var erase := Look.button("BORRAR", func(): pass, 150)
	erase.disabled = not saved
	erase.modulate.a = 1.0 if saved else 0.0
	erase.focus_mode = Control.FOCUS_ALL if saved else Control.FOCUS_NONE
	var armed := [false]
	erase.pressed.connect(func():
		if not armed[0]:
			armed[0] = true
			erase.text = "¿SEGURO?"
		else:
			cup.slot = n
			cup.abandon()
			_build(n - 1))
	row.add_child(erase)
	return card
