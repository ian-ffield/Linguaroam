# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Loads the game's fonts. A font file normally has to be imported by the Godot editor first (that
## makes a copy under .godot, which the zips leave out). If the import is missing, this reads the
## .ttf file itself, so the game still starts. If that also fails, it returns null and Godot uses
## its built-in font.
extends RefCounted

static var _cache := {}


static func load_font(path: String) -> Font:
	if _cache.has(path):
		return _cache[path]
	var font: Font = null
	if ResourceLoader.exists(path):
		font = load(path) as Font
	if font == null and FileAccess.file_exists(path):
		var ff := FontFile.new()
		ff.set("data", FileAccess.get_file_as_bytes(path))
		font = ff
	if font is FontFile:
		_smooth(font as FontFile)
	_cache[path] = font
	return font


## Smooth letters (0.9.51). Hinting snaps each glyph to whole pixels, so the words in the talk
## looked wobbly: the baseline jumped from letter to letter. FreeFont needs no hinting, and
## subpixel positioning spaces the letters evenly.
static func _smooth(ff: FontFile) -> void:
	ff.hinting = TextServer.HINTING_NONE
	ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_HALF
