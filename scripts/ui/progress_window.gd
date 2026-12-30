# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Progress: skill tree (topics un-grey as you level up), your weak spots, and your words.
## The city map is its own window (big_map.gd).
extends "res://scripts/ui/ui_window.gd"
const Fonts := preload("res://scripts/core/fonts.gd")

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const Srs := preload("res://scripts/core/srs.gd")

var tabs: TabContainer
var _level: RichTextLabel
var _tree: SkillTreeView
var _weak: VBoxContainer
var _words: ItemList
var _words_summary: Label


class SkillTreeView extends Control:
	var font: Font

	func _init() -> void:
		custom_minimum_size = Vector2(700, 380)
		font = Fonts.load_font("res://assets/fonts/FreeSerif.ttf")
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = "Skill tree"

	func _node_rect(n: Dictionary) -> Rect2:
		var c := Vector2(n.pos[0] * size.x, n.pos[1] * size.y)
		# Keep the whole box inside the tree: "Ferry abroad" at the right edge was cut in half
		c.x = clampf(c.x, 66.0, maxf(66.0, size.x - 66.0))
		return Rect2(c - Vector2(62, 22), Vector2(124, 44))

	func _draw() -> void:
		var unlocked := Progress.unlocked_topics()
		for n in Content.skill_nodes:
			for r in n.requires:
				for m in Content.skill_nodes:
					if m.id == r:
						var col := UiTheme.ACCENT if unlocked.has(n.id) else Color("#BDBDBD")
						draw_line(_node_rect(m).get_center(), _node_rect(n).get_center(), col, 2.0, true)
		for n in Content.skill_nodes:
			var rect := _node_rect(n)
			var open := unlocked.has(n.id)
			draw_rect(rect, Color("#DCE8F8") if open else Color("#E4E4E4"))
			draw_rect(rect, UiTheme.ACCENT if open else Color("#A8A8A8"), false, 2.0)
			var col := UiTheme.TEXT if open else Color("#8E8E8E")
			_draw_centered(n.title, rect.get_center() + Vector2(0, -2), 14, col)
			var sub := "Unlocked" if open else "Level %d" % int(n.level)
			_draw_centered(sub, rect.get_center() + Vector2(0, 15), 12, UiTheme.GOOD if open else Color("#8E8E8E"))

	func _draw_centered(text: String, at: Vector2, fsize: int, col: Color) -> void:
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_string(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

	func _get_tooltip(at: Vector2) -> String:
		var unlocked := Progress.unlocked_topics()
		for n in Content.skill_nodes:
			if _node_rect(n).has_point(at):
				var state := "Unlocked: conversations about this can happen in town."
				if not unlocked.has(n.id):
					var needs: PackedStringArray = []
					for r in n.requires:
						needs.append(Progress.node_title(r))
					state = "Locked: unlocks at level %d" % int(n.level)
					if needs.size() > 0:
						state += ", after: " + ", ".join(needs)
				return "%s\n%s\n%s" % [n.title, n.tip, state]
		return "Point at a topic to see what it covers and when it unlocks."


func _init() -> void:
	super("Progress: skill tree, weak spots and words", Vector2i(860, 640))
	_level = RichTextLabel.new()
	_level.bbcode_enabled = true
	_level.fit_content = true
	body.add_child(_level)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(0, 470)
	body.add_child(tabs)

	_tree = SkillTreeView.new()
	_tree.name = "Skill tree"
	tabs.add_child(_tree)

	var weak_scroll := ScrollContainer.new()
	weak_scroll.name = "Weak spots"
	_weak = VBoxContainer.new()
	_weak.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weak_scroll.add_child(_weak)
	tabs.add_child(weak_scroll)

	var words_box := VBoxContainer.new()
	words_box.name = "My words"
	_words_summary = Label.new()
	words_box.add_child(_words_summary)
	_words = ItemList.new()
	_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_words.max_columns = 1
	_words.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeMono.ttf"))
	_words.add_theme_font_size_override("font_size", 14)
	words_box.add_child(_words)
	tabs.add_child(words_box)
	about_to_popup.connect(refresh)


func show_tab(index: int) -> void:
	tabs.current_tab = index
	open()


func refresh() -> void:
	var lvl := Progress.level()
	var next := Progress.xp_for_level(lvl + 1)
	_level.text = "[b]Level %d[/b]   ·   %d XP (next level at %d)   ·   Placement: %s   ·   Certified: %s" % [
		lvl, Progress.xp(), next, Learner.data.placement.get("cefr", "not taken"),
		Progress.data.certified if Progress.data.certified != "" else "not yet (visit the Språkcentrum)"]
	_level.text += "\n[b]Ladder: %s[/b]   ·   %s" % [Learner.ladder_label(), Learner.weekly_text()]
	_tree.queue_redraw()

	for c in _weak.get_children():
		c.queue_free()
	var report := Learner.weak_report()
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.text = ("Based on your last replies in each area. Areas with more mistakes are practised more often in conversations automatically." if report.size() > 0
		else "Talk to people in town first. After a few replies, your problem areas will show up here.")
	_weak.add_child(intro)
	for r in report:
		var row := HBoxContainer.new()
		var name_l := Label.new()
		name_l.text = r.name
		name_l.custom_minimum_size = Vector2(260, 0)
		row.add_child(name_l)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.value = 1.0 - r.rate
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(220, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.tooltip_text = "Green = share of recent replies that were right."
		row.add_child(bar)
		var detail := Label.new()
		detail.text = "  %d mistakes in the last %d replies%s" % [r.errors, r.attempts, "  (practising more)" if r.rate > 0.15 and r.attempts >= 3 else ""]
		detail.add_theme_color_override("font_color", UiTheme.WARN if r.rate > 0.15 else UiTheme.MUTED)
		row.add_child(detail)
		_weak.add_child(row)

	_words.clear()
	var now := Time.get_unix_time_from_system()
	var ids: Array = Learner.data.words.keys()
	ids.sort_custom(func(a, b): return int(Content.word_by_id.get(a, {}).get("rank", 9999)) < int(Content.word_by_id.get(b, {}).get("rank", 9999)))
	var known := 0
	for id in ids:
		var w: Dictionary = Learner.data.words[id]
		var info: Dictionary = Content.word_by_id.get(id, {})
		var card := Srs.card_of(w, {})
		var r := Srs.retrievability(card, now)
		var due := w.get("card") is Dictionary and Srs.is_due(card, now)
		if float(w.get("rec", 0)) >= Learner.KNOWN_AT:
			known += 1
		_words.add_item("%-14s %-36s understand %3d%%   say %3d%%   %s" % [
			info.get("sv", id), info.get("en", ""), int(float(w.get("rec", 0)) * 100), int(float(w.get("prod", 0)) * 100),
			"review due" if due else "memory %d%%" % int(r * 100)])
	_words_summary.text = "%d words met, %d understood. You usually understand 2–3× more words than you can say; that's normal." % [ids.size(), known]
