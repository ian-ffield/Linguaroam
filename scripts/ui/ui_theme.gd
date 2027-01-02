# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Classic desktop look (think Office 2003 / KDE): light warm-grey panels,
## clear 1-pixel borders, blue title bars and highlights, pale-yellow tooltips,
## serif text (GNU FreeSerif, a free Times-style face).
extends RefCounted
const Fonts := preload("res://scripts/core/fonts.gd")

const BG := Color("#ECE9E2")
const PANEL := Color("#F6F4EF")
const FIELD := Color("#FFFFFF")
const BORDER := Color("#8C8A84")
const ACCENT := Color("#2F5DA8")
const ACCENT_LIGHT := Color("#D3E1F5")
const TEXT := Color("#1B1B1B")
const MUTED := Color("#5E5E5E")   # 0.9.74: was #6A6A6A, 4.46:1 on BG; now 5.35:1 (WCAG AA for small text)
const TIP := Color("#FFFFE1")
const GOOD := Color("#2E7D32")
const WARN := Color("#9A4F14")   # 0.9.74: was #B5651D, 3.94:1 on PANEL; now 5.45:1


static func build(font_size: int) -> Theme:
	var t := Theme.new()
	var regular: Font = Fonts.load_font("res://assets/fonts/FreeSerif.ttf")
	var bold: Font = Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf")
	var italic: Font = Fonts.load_font("res://assets/fonts/FreeSerifItalic.ttf")
	t.default_font = regular
	t.default_font_size = font_size

	t.set_stylebox("panel", "PanelContainer", box(PANEL, BORDER, 1, 0, 8, 6))
	t.set_stylebox("panel", "Panel", box(PANEL, BORDER, 1, 0, 0, 0))
	# Dialogs made with AcceptDialog (the welcome text, the help): they had the engine's dark panel under the
	# near-black text, so the text was hard to read. Same light panel and dark text as the other windows.
	t.set_stylebox("panel", "AcceptDialog", box(PANEL, BORDER, 1, 0, 14, 12))
	t.set_color("font_color", "AcceptDialog", TEXT)

	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, box(Color("#EAE8E1"), BORDER, 1, 2, 12, 5))
		t.set_stylebox("hover", type, box(ACCENT_LIGHT, ACCENT, 1, 2, 12, 5))
		t.set_stylebox("pressed", type, box(Color("#B9CDEB"), ACCENT, 1, 2, 12, 5))
		t.set_stylebox("disabled", type, box(Color("#F0EFEB"), Color("#C4C2BC"), 1, 2, 12, 5))
		t.set_stylebox("focus", type, focus_box())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, TEXT)
		t.set_color("font_disabled_color", type, Color("#9A9A9A"))
	for type in ["CheckBox", "CheckButton"]:
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, TEXT)
		t.set_stylebox("focus", type, focus_box())

	t.set_color("font_color", "Label", TEXT)
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font("italics_font", "RichTextLabel", italic)
	t.set_font("normal_font", "RichTextLabel", regular)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())

	t.set_stylebox("normal", "LineEdit", box(FIELD, BORDER, 1, 0, 6, 4))
	t.set_stylebox("focus", "LineEdit", box(FIELD, ACCENT, 2, 0, 6, 4))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_color("selection_color", "LineEdit", ACCENT_LIGHT)
	t.set_stylebox("normal", "TextEdit", box(FIELD, BORDER, 1, 0, 6, 4))
	t.set_color("font_color", "TextEdit", TEXT)

	t.set_stylebox("normal", "SpinBox", box(FIELD, BORDER, 1, 0, 4, 2))

	# Tooltips: the classic pale yellow
	t.set_stylebox("panel", "TooltipPanel", box(TIP, Color("#767676"), 1, 0, 8, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", maxi(14, font_size - 2))

	# Menu bar and drop-down menus
	t.set_stylebox("normal", "MenuBar", StyleBoxEmpty.new())
	t.set_stylebox("hover", "MenuBar", box(ACCENT_LIGHT, ACCENT, 1, 0, 10, 4))
	t.set_stylebox("pressed", "MenuBar", box(ACCENT, ACCENT, 1, 0, 10, 4))
	t.set_color("font_color", "MenuBar", TEXT)
	t.set_color("font_hover_color", "MenuBar", TEXT)
	t.set_color("font_pressed_color", "MenuBar", Color.WHITE)
	t.set_stylebox("panel", "PopupMenu", box(FIELD, BORDER, 1, 0, 2, 2))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT, ACCENT, 0, 0, 0, 0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color("#9A9A9A"))
	t.set_color("font_accelerator_color", "PopupMenu", MUTED)
	t.set_constant("v_separation", "PopupMenu", 8)

	# Windows: blue title bar
	var win := box(PANEL, ACCENT, 2, 0, 0, 0)
	win.border_width_top = 30
	win.expand_margin_top = 30
	win.expand_margin_left = 2
	win.expand_margin_right = 2
	win.expand_margin_bottom = 2
	win.shadow_color = Color(0, 0, 0, 0.25)
	win.shadow_size = 6
	# The thick top border *is* the title bar (it sits in the expanded margin).
	t.set_stylebox("embedded_border", "Window", win)
	var unfocused: StyleBoxFlat = win.duplicate()
	unfocused.border_color = Color("#7D93B8")
	t.set_stylebox("embedded_unfocused_border", "Window", unfocused)
	t.set_constant("title_height", "Window", 30)
	t.set_font("title_font", "Window", bold)
	t.set_color("title_color", "Window", Color.WHITE)
	t.set_font_size("title_font_size", "Window", font_size)

	# Progress bars: classic green fill
	t.set_stylebox("background", "ProgressBar", box(FIELD, BORDER, 1, 0, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color("#4CAF50"), Color("#3B8E3F"), 1, 0, 0, 0))
	t.set_color("font_color", "ProgressBar", TEXT)

	# Item lists (My words, classroom topics). Without these the list drew engine-default grey text on a dark grey
	# row: 1.25:1 for the word column in the cycle-10 browser measurement (C-05). Dark text on the field colour.
	t.set_stylebox("panel", "ItemList", box(FIELD, BORDER, 1, 0, 6, 4))
	t.set_stylebox("focus", "ItemList", focus_box())
	t.set_stylebox("selected", "ItemList", box(ACCENT_LIGHT, ACCENT, 1, 0, 6, 4))
	t.set_stylebox("selected_focus", "ItemList", box(ACCENT_LIGHT, ACCENT, 1, 0, 6, 4))
	for c in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		t.set_color(c, "ItemList", TEXT)

	# Tabs
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL, BORDER, 1, 0, 12, 4))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color("#DEDBD3"), BORDER, 1, 0, 12, 4))
	t.set_stylebox("tab_hovered", "TabContainer", box(ACCENT_LIGHT, BORDER, 1, 0, 12, 4))
	t.set_stylebox("panel", "TabContainer", box(PANEL, BORDER, 1, 0, 8, 8))
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(c, "TabContainer", TEXT)

	t.set_stylebox("separator", "HSeparator", line_box())
	return t


## A flat box with a border. pad_x/pad_y become content margins.
static func box(bg: Color, border: Color, border_w: int, radius: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func focus_box() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = ACCENT
	s.set_border_width_all(2)
	s.set_corner_radius_all(2)
	return s


static func line_box() -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = Color("#BEBBB3")
	s.thickness = 1
	return s
