extends Control
## Preparacion de la Copa de Campeones:
## 1) elegir tu club con la tarjeta de Partido Rapido y 2) armar los 4 bombos (al azar o uno por uno).

signal finished(user: int, pots: Array)
signal cancelled

const UI := preload("res://scripts/ui/fifa_ui.gd")
const Look := preload("res://scripts/champions/champions_ui.gd")
const Select := preload("res://scripts/team_select.gd")
const POTS := 4
const PER_POT := 9
const MAGENTA := Color("ff2fb9")
const NIGHT := Color(0.03, 0.05, 0.22, 0.94)

var _user: int = -1
var _pots: Array = []            # 4 bombos de 9; -1 = hueco libre
var _page: Control               # paso actual
var _overlay: Control = null     # selector de rival abierto
var _slots: Array = []           # botones [bombo][puesto]
var _count: Label
var _bar: ProgressBar
var _ok: Button
var _random: Button
var _clear: Button
var _back: Button
var _last_slot: Vector2i = Vector2i(0, 1)
var _busy: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.full_rect(NightSky.new()))
	_show_club_page()

func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if _busy:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _overlay != null:
			_close_overlay()
		elif _user >= 0:
			_back_to_club()
		else:
			cancelled.emit()
		return
	if _overlay != null or _user < 0:
		return
	var key := (event as InputEventKey).keycode if event is InputEventKey else KEY_NONE
	var pad := (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if key == KEY_R or pad == JOY_BUTTON_X:
		get_viewport().set_input_as_handled()
		_fill_random()
	elif pad == JOY_BUTTON_Y:
		get_viewport().set_input_as_handled()
		_clear_all()
	elif key == KEY_DELETE or key == KEY_BACKSPACE:
		var at := _focused_slot()
		if at.x >= 0 and at != Vector2i.ZERO:
			get_viewport().set_input_as_handled()
			_pots[at.x][at.y] = -1
			_paint_slot(at.x, at.y, true)
			_refresh_count()

# ---------- Datos de cada club ----------

static func _name(tid: int) -> String:
	return str(GameData.get_team(tid).get("team_name", "?"))

func _country(tid: int) -> String:
	return GameData.champions.country_of(tid)

func _placed() -> Array:
	var list := []
	for pot: Array in _pots:
		list.append_array(pot.filter(func(t): return t >= 0))
	return list

func _available() -> Array:
	var used := _placed()
	return GameData.champions.eligible().filter(func(t): return not t in used)

# ---------- Piezas ----------

func _new_page(title: String, subtitle: String) -> VBoxContainer:
	if _page != null:
		remove_child(_page)
		_page.queue_free()
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(UI.full_rect(margin))
	_page = margin
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	head.add_child(UI.label(title, 32, UI.TEXT, 1.2, 0.2))
	var sub := UI.label(subtitle, 16, UI.MUTED)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sub)
	root.add_child(head)
	margin.modulate.a = 0.0
	create_tween().tween_property(margin, "modulate:a", 1.0, 0.3)
	return root

func _button(text: String, on_press: Callable, width: float, primary: bool = false) -> Button:
	var b := UI.button(text, 20, primary)
	b.custom_minimum_size = Vector2(width, 46)
	if not primary:
		b.add_theme_stylebox_override("normal", UI.box(NIGHT, MAGENTA, 3, 4, 8))
		b.add_theme_stylebox_override("disabled", UI.box(Color(NIGHT, 0.6), Color(MAGENTA, 0.35), 3, 4, 8))
	b.pressed.connect(on_press)
	b.mouse_entered.connect(func():
		if not b.disabled:
			b.grab_focus())
	return b

func _text(text: String, size: int, color: Color = UI.TEXT, bold: float = 0.8) -> Label:
	var l := UI.label(text, size, color, bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## Animacion de "salto" al aparecer.
func _pop(c: Control, delay: float = 0.0) -> void:
	c.modulate.a = 0.0
	var t := c.create_tween()
	t.tween_interval(delay)
	t.tween_callback(func():
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2(0.7, 0.7))
	t.tween_property(c, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Bandera, nombre, estrellas y ATQ / MED / DEF.
func _team_info(tid: int, flag_size: Vector2, name_size: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_text(_name(tid), name_size, UI.TEXT, 1.0))
	v.add_child(UI.picture(GameData.get_team_flag_texture(tid), flag_size))
	var stars := UI.HalfStars.new()
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stars.value = Select._stars_for(Select._team_rating(tid))
	v.add_child(stars)
	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 30)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ratings: Array = Select._ratings(tid)
	for i in range(3):
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(_text(["ATQ", "MED", "DEF"][i], 14, UI.MUTED))
		col.add_child(_text(str(ratings[i]), 28))
		stats.add_child(col)
	v.add_child(stats)
	return v

## Selector igual al de Partido Rapido: pais arriba, equipo en el centro y liga abajo.
func _club_card(ids: Array, start: int, caption: String, on_choose: Callable) -> Dictionary:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(400, 0)
	v.add_theme_constant_override("separation", 8)
	var state := {"tid": start if start in ids else ids[0]}
	var normal := UI.box(UI.PANEL, Color(1, 1, 1, 0.08), 1, 12, 0)
	var active := UI.box(UI.PANEL_LIGHT, UI.CYAN, 3, 12, 0)

	var rows: Array[Button] = []
	for height in [58, 350]:
		var row := Button.new()
		row.custom_minimum_size = Vector2(400, height)
		for k in ["normal", "hover"]:
			row.add_theme_stylebox_override(k, normal)
		for k in ["pressed", "focus"]:
			row.add_theme_stylebox_override(k, active)
		v.add_child(row)
		rows.append(row)
	var country := _text("", 20)
	rows[0].add_child(UI.full_rect(country))
	country.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.clip_contents = true
	rows[1].add_child(UI.full_rect(holder))
	var league_box := PanelContainer.new()
	league_box.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Color(1, 1, 1, 0.08), 1, 12, 8))
	var league_col := VBoxContainer.new()
	var league := _text("", 20)
	league_col.add_child(league)
	league_col.add_child(_text("1ª DIVISIÓN", 13, UI.MUTED))
	league_box.add_child(league_col)
	v.add_child(league_box)

	var show := func(dir: int):
		var tid: int = state["tid"]
		country.text = _country(tid).to_upper()
		league.text = str(GameData.get_team(tid).get("league", ""))
		for c in holder.get_children():
			holder.remove_child(c)
			c.queue_free()
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(_text(caption, 15, UI.CYAN, 1.0))
		box.add_child(_team_info(tid, Vector2(220, 130), 26))
		holder.add_child(UI.full_rect(box))
		if dir != 0:   # la tarjeta entra deslizandose
			box.position.x = 90.0 * dir
			box.modulate.a = 0.0
			var t := box.create_tween().set_parallel()
			t.tween_property(box, "position:x", 0.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.tween_property(box, "modulate:a", 1.0, 0.2)

	var step_team := func(dir: int):
		var list := ids.filter(func(t): return _country(t) == _country(state["tid"]))
		state["tid"] = list[posmod(list.find(state["tid"]) + dir, list.size())]
		SoundFX.play_sfx("kick")
		show.call(dir)
	var step_country := func(dir: int):
		var countries := []
		for t in ids:
			if not _country(t) in countries:
				countries.append(_country(t))
		var next: String = countries[posmod(countries.find(_country(state["tid"])) + dir, countries.size())]
		state["tid"] = ids.filter(func(t): return _country(t) == next)[0]
		SoundFX.play_sfx("kick")
		show.call(dir)

	for i in range(2):
		var row := rows[i]
		var step: Callable = step_country if i == 0 else step_team
		row.gui_input.connect(func(event: InputEvent):
			for dir in [-1, 1]:
				if event.is_action_pressed("ui_left" if dir < 0 else "ui_right", true):
					row.accept_event()
					step.call(dir))
		for dir in [-1, 1]:
			var arrow := Button.new()
			arrow.text = "◀" if dir < 0 else "▶"
			arrow.flat = true
			arrow.focus_mode = Control.FOCUS_NONE
			arrow.add_theme_font_size_override("font_size", 20)
			row.add_child(arrow)
			arrow.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if dir < 0 else Control.PRESET_RIGHT_WIDE)
			if dir < 0:
				arrow.offset_right = 56
			else:
				arrow.offset_left = -56
			arrow.pressed.connect(func():
				row.grab_focus()
				step.call(dir))
	rows[0].pressed.connect(rows[1].grab_focus)
	rows[1].pressed.connect(func(): on_choose.call(state["tid"]))
	show.call(0)
	return {"node": v, "rows": rows, "state": state}

# ---------- Paso 1: tu club ----------

func _show_club_page(start: int = -1) -> void:
	_user = -1
	var root := _new_page("COPA DE CAMPEONES", "ELIGE TU CLUB")
	var ids: Array = GameData.champions.eligible()
	if ids.size() < POTS * PER_POT:
		root.add_child(_text("Faltan clubes: se necesitan %d. Agrégalos en el editor." % (POTS * PER_POT), 20, UI.ACCENT))
		var only_back := _button("ATRÁS", func(): cancelled.emit(), 220)
		root.add_child(only_back)
		only_back.grab_focus.call_deferred()
		return
	var card := _club_card(ids, start, "TÚ", _choose_club)
	(card["node"] as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(card["node"] as Control).size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	root.add_child(card["node"])
	root.add_child(_text("↑ ↓ elegir fila   ·   ← → cambiar   ·   ENTER elegir   ·   ESC volver", 14, UI.MUTED, 0.4))
	var btns := HBoxContainer.new()
	root.add_child(btns)
	var back := _button("ATRÁS", func(): cancelled.emit(), 220)
	btns.add_child(back)
	btns.add_child(_spacer())
	var next := _button("ELEGIR CLUB  ›", func(): _choose_club(card["state"]["tid"]), 260, true)
	btns.add_child(next)
	var rows: Array = card["rows"]
	UI.link(rows[0], null, rows[1], null, null)
	UI.link(rows[1], rows[0], next, null, null)
	UI.link(back, rows[1], null, null, next)
	UI.link(next, rows[1], null, back, null)
	(rows[1] as Control).grab_focus.call_deferred()

func _choose_club(tid: int) -> void:
	_user = tid
	_pots = []
	for p in range(POTS):
		var pot := []
		pot.resize(PER_POT)
		pot.fill(-1)
		_pots.append(pot)
	_pots[0][0] = tid
	_last_slot = Vector2i(0, 1)
	SoundFX.play_sfx("whistle")
	_show_pots_page()

func _back_to_club() -> void:
	_show_club_page(_user)

# ---------- Paso 2: bombos ----------

func _show_pots_page() -> void:
	var root := _new_page("COPA DE CAMPEONES", "ARMA LOS BOMBOS")
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	# Tu club, al costado
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(250, 0)
	side.add_theme_stylebox_override("panel", UI.box(NIGHT, UI.CYAN, 2, 12, 12))
	body.add_child(side)
	var mine := VBoxContainer.new()
	mine.alignment = BoxContainer.ALIGNMENT_CENTER
	mine.add_theme_constant_override("separation", 14)
	side.add_child(mine)
	mine.add_child(_text("TU EQUIPO", 15, UI.CYAN, 1.0))
	mine.add_child(_team_info(_user, Vector2(190, 118), 22))
	mine.add_child(HSeparator.new())
	_count = _text("", 22, UI.ACCENT, 1.0)
	mine.add_child(_count)
	_bar = ProgressBar.new()
	_bar.max_value = POTS * PER_POT
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.1), Color.TRANSPARENT, 0, 4, 0))
	_bar.add_theme_stylebox_override("fill", UI.box(MAGENTA, Color.TRANSPARENT, 0, 4, 0))
	mine.add_child(_bar)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	right.add_child(top)
	_random = _button("AL AZAR  (R)", _fill_random, 0)
	_clear = _button("BORRAR TODO", _clear_all, 0)
	for b: Button in [_random, _clear]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(b)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(columns)
	_slots = []
	for p in range(POTS):
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", UI.box(Color(0.10, 0.16, 0.55, 0.45), Color.TRANSPARENT, 0, 8, 6))
		columns.add_child(panel)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		panel.add_child(col)
		col.add_child(_text("BOMBO %d" % (p + 1), 24, UI.TEXT, 1.2))
		var list := []
		for i in range(PER_POT):
			var slot := _make_slot(p, i)
			col.add_child(slot)
			list.append(slot)
		_slots.append(list)
		_pop(panel, 0.08 * p)

	root.add_child(_text("Flechas mover   ·   ENTER elegir equipo   ·   SUPR quitar   ·   R (mando X) al azar   ·   mando Y borrar todo   ·   ESC volver", 13, UI.MUTED, 0.4))
	var btns := HBoxContainer.new()
	root.add_child(btns)
	_back = _button("ATRÁS", _back_to_club, 220)
	btns.add_child(_back)
	btns.add_child(_spacer())
	_ok = _button("SORTEAR  ›", _confirm, 260, true)
	_ok.add_theme_stylebox_override("disabled", UI.box(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 0, 8, 10))
	btns.add_child(_ok)
	for p in range(POTS):
		for i in range(PER_POT):
			_paint_slot(p, i)
	_refresh_count()
	(_slots[0][1] as Control).grab_focus.call_deferred()

func _make_slot(p: int, i: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_stylebox_override("hover", UI.box(Color(MAGENTA, 0.35), MAGENTA, 2, 5, 0))
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, UI.ACCENT, 3, 5, 0))
	b.add_theme_stylebox_override("pressed", UI.box(Color(MAGENTA, 0.5), UI.ACCENT, 3, 5, 0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 7
	row.offset_right = -5
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(34, 22)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	var name := UI.label("", 14, UI.TEXT, 0.6)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name)
	b.set_meta("badge", badge)
	b.set_meta("name", name)
	b.pressed.connect(func(): _open_overlay(p, i))
	b.mouse_entered.connect(b.grab_focus)
	return b

func _paint_slot(p: int, i: int, animate: bool = false, delay: float = 0.0) -> void:
	var b: Button = _slots[p][i]
	var tid: int = _pots[p][i]
	var mine := tid == _user and tid >= 0
	var color := Color(UI.ACCENT, 0.95) if mine else (Color(0.08, 0.11, 0.34, 0.96) if tid >= 0 else Color(0, 0, 0.08, 0.35))
	b.add_theme_stylebox_override("normal", UI.box(color, Color(1, 1, 1, 0.14), 1, 5, 0))
	var badge: Control = b.get_meta("badge")
	var name: Label = b.get_meta("name")
	badge.visible = tid >= 0
	for old in badge.get_children():
		old.queue_free()
	if tid >= 0:
		badge.add_child(UI.full_rect(Look.crest(tid, 34)))
	name.text = _name(tid) if tid >= 0 else "+  Elegir"
	name.add_theme_color_override("font_color", UI.DARK if mine else (UI.TEXT if tid >= 0 else UI.MUTED))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if tid >= 0 else HORIZONTAL_ALIGNMENT_CENTER
	if animate:
		_pop(b, delay)

func _refresh_count() -> void:
	var n := _placed().size()
	_count.text = "%d / %d EQUIPOS" % [n, POTS * PER_POT]
	create_tween().tween_property(_bar, "value", float(n), 0.3)
	_ok.disabled = n < POTS * PER_POT
	_ok.focus_mode = Control.FOCUS_NONE if _ok.disabled else Control.FOCUS_ALL
	_clear.disabled = n <= 1
	_random.disabled = n >= POTS * PER_POT

func _focused_slot() -> Vector2i:
	var owner := get_viewport().gui_get_focus_owner()
	for p in range(_slots.size()):
		var i: int = _slots[p].find(owner)
		if i >= 0:
			return Vector2i(p, i)
	return Vector2i(-1, -1)

## Rellena solo los huecos libres: los mas fuertes van a los primeros bombos,
## con 3 clubes del mismo pais como maximo por bombo (si se puede).
func _fill_random() -> void:
	var free := _available()
	var key := {}
	for t in free:
		key[t] = Select._team_rating(t) + randf() * 4.0
	free.shuffle()
	free = free.slice(0, POTS * PER_POT - _placed().size())
	free.sort_custom(func(a, b): return key[a] > key[b])
	if free.is_empty():
		return
	var empty := []
	for p in range(POTS):
		for i in range(PER_POT):
			if _pots[p][i] < 0:
				empty.append(Vector2i(p, i))
	var chosen: Array = []
	if _placed().size() == 1:
		var countries := {}
		var order: Array = [_user] + free
		for t in order:
			countries[t] = _country(t)
		var made: Array = GameData.champions._pots(order, countries)
		made[0].erase(_user)
		for pot: Array in made:
			chosen.append_array(pot)
	else:
		for at: Vector2i in empty:
			var pick := 0
			for k in range(free.size()):
				var same: int = _pots[at.x].filter(func(t): return t >= 0 and _country(t) == _country(free[k])).size()
				if same < 3:
					pick = k
					break
			_pots[at.x][at.y] = free[pick]
			chosen.append(free[pick])
			free.remove_at(pick)
	var delay := 0.0
	for k in range(empty.size()):
		var at: Vector2i = empty[k]
		_pots[at.x][at.y] = chosen[k]
		_paint_slot(at.x, at.y, true, delay)
		delay += 0.035
	SoundFX.play_sfx("whistle")
	_refresh_count()
	_ok.grab_focus.call_deferred()

func _clear_all() -> void:
	for p in range(POTS):
		for i in range(PER_POT):
			if _pots[p][i] >= 0 and _pots[p][i] != _user:
				_pots[p][i] = -1
				_paint_slot(p, i, true)
	SoundFX.play_sfx("kick")
	_refresh_count()
	(_slots[0][1] as Control).grab_focus()

# ---------- Elegir un equipo para un hueco ----------

func _open_overlay(p: int, i: int) -> void:
	if p == 0 and i == 0 or _overlay != null:
		return
	_last_slot = Vector2i(p, i)
	var current: int = _pots[p][i]
	var ids := _available()
	if current >= 0:
		ids.append(current)
		ids.sort()
	if ids.is_empty():
		return
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0.06, 0.82)
	add_child(UI.full_rect(shade))
	_overlay = shade
	var center := CenterContainer.new()
	shade.add_child(UI.full_rect(center))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	center.add_child(v)
	v.add_child(_text("BOMBO %d  ·  PUESTO %d" % [p + 1, i + 1], 24, UI.TEXT, 1.2))
	var put := func(tid: int):
		_pots[p][i] = tid
		SoundFX.play_sfx("whistle" if tid >= 0 else "kick")
		_close_overlay()
		_paint_slot(p, i, true)
		_refresh_count()
		if tid >= 0:
			_focus_next_empty()
	var card := _club_card(ids, current, "RIVAL", put)
	v.add_child(card["node"])
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	var cancel := _button("CANCELAR", _close_overlay, 0)
	var remove := _button("QUITAR", func(): put.call(-1), 0)
	var choose := _button("ELEGIR", func(): put.call(card["state"]["tid"]), 0, true)
	remove.visible = current >= 0
	for b: Button in [cancel, remove, choose]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b)
	var rows: Array = card["rows"]
	var middle: Control = remove if remove.visible else choose
	UI.link(rows[0], null, rows[1], null, null)
	UI.link(rows[1], rows[0], choose, null, null)
	UI.link(cancel, rows[1], null, null, middle)
	UI.link(remove, rows[1], null, cancel, choose)
	UI.link(choose, rows[1], null, remove if remove.visible else cancel, null)
	_pop(v)
	(rows[1] as Control).grab_focus.call_deferred()

func _close_overlay() -> void:
	if _overlay == null:
		return
	remove_child(_overlay)
	_overlay.queue_free()
	_overlay = null
	(_slots[_last_slot.x][_last_slot.y] as Control).grab_focus.call_deferred()

func _focus_next_empty() -> void:
	var from := _last_slot.x * PER_POT + _last_slot.y
	for k in range(1, POTS * PER_POT):
		var at := (from + k) % (POTS * PER_POT)
		if _pots[at / PER_POT][at % PER_POT] < 0:
			_last_slot = Vector2i(at / PER_POT, at % PER_POT)
			(_slots[_last_slot.x][_last_slot.y] as Control).grab_focus.call_deferred()
			return
	_ok.grab_focus.call_deferred()

# ---------- Sorteo ----------

func _confirm() -> void:
	if _busy or _placed().size() < POTS * PER_POT:
		return
	_busy = true
	SoundFX.play_sfx("whistle")
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0.08, 0.85)
	add_child(UI.full_rect(shade))
	var label := _text("SORTEANDO…", 52, UI.TEXT, 1.4)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shade.add_child(UI.full_rect(label))
	shade.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(shade, "modulate:a", 1.0, 0.25)
	t.tween_interval(0.5)
	await t.finished
	finished.emit(_user, _pots.duplicate(true))

## Fondo azul noche con estrellas que se mueven (dibujado por codigo).
class NightSky extends Control:
	var _time := 0.0
	var _stars: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in range(70):
			_stars.append([rng.randf(), rng.randf(), rng.randf_range(1.5, 4.5), rng.randf() * TAU])

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color("06104a"), Color("0b1c86"), Color("04082c"), Color("02041a")]))
		for k in range(3):   # ondas de luz
			var pts := PackedVector2Array()
			for x in range(0, 41):
				pts.append(Vector2(w * x / 40.0, h * (0.25 + 0.25 * k) + sin(x * 0.22 + _time * 0.5 + k * 2.0) * 46.0))
			draw_polyline(pts, Color(0.35, 0.5, 1.0, 0.13), 3.0, true)
		for s in _stars:
			var pos := Vector2(fposmod(s[0] * w + _time * s[2] * 3.0, w), s[1] * h)
			var alpha := 0.25 + 0.2 * sin(_time * 2.0 + s[3])
			var r: float = s[2]
			draw_line(pos - Vector2(r * 2.0, 0), pos + Vector2(r * 2.0, 0), Color(1, 1, 1, alpha * 0.6), 1.0, true)
			draw_line(pos - Vector2(0, r * 2.0), pos + Vector2(0, r * 2.0), Color(1, 1, 1, alpha * 0.6), 1.0, true)
			draw_circle(pos, r * 0.45, Color(1, 1, 1, alpha))
