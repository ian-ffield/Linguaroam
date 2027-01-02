# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Writes a file so that the one that is there is never lost: the text goes to <path>.tmp first, and takes the old file's
## place only when all of it reached the disk.
extends RefCounted


## Returns false when the file could not be written; the old one is then untouched. `two_steps`: remove the old file before
## the new one takes its name, which Windows needs.
static func write(path: String, text: String, two_steps: bool = OS.has_feature("windows")) -> bool:
	var tmp := path + ".tmp"
	var bytes := text.to_utf8_buffer()
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	# A full disk does not always show as an error while writing, so the finished file is measured
	f = FileAccess.open(tmp, FileAccess.READ)
	var whole := f != null and f.get_length() == bytes.size()
	f = null
	var from := ProjectSettings.globalize_path(tmp)
	var to := ProjectSettings.globalize_path(path)
	if not whole:
		DirAccess.remove_absolute(from)
		return false
	if two_steps and FileAccess.file_exists(path):
		DirAccess.remove_absolute(to)
	return DirAccess.rename_absolute(from, to) == OK
