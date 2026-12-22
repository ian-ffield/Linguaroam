# LinguaRoam QA cycle 10: bugs

Status words: **Fixed in source** means a change and a test exist in the work copy. Godot is not installed here, so nothing was re-exported and nothing is browser-verified. **Open** means not fixed in this pass. **Measured** means a number was recorded and no fix is proposed (owner decision O-4 or O-5 applies).

Every fix below needs a re-export. Once the web build is rebuilt, the browser check for each item is listed in the last column.

| ID | Area | Finding | Where | Evidence | Priority | Status | Browser check after re-export |
|---|---|---|---|---|---|---|---|
| C-05 | C | "My words" rows are hard to read. Word column text 1.25:1; status columns 1.55 to 1.86:1 on a dark grey row. The header label (15.7:1) passes. | ui_theme.gd had no ItemList entries. The Godot 4 class reference gives the engine default ItemList font_color as a 0.65 grey. | Canvas pixel sampling at 1280x800 in the pane, cycle 10. Row (114,113,111), word text (130,129,128). | P1 | Fixed in source. Test: tools/test_contrast.py (2 new ItemList checks; 48 of 48 pass; 46 before). Needs re-export, not browser-verified. | Open My words; sample row text and background; expect TEXT #1B1B1B on the field colour. Also check the classroom topic list. |
| R-01 | R (runtime) | Console error on every status refresh: `Invalid type in function 'is_due'... Cannot convert argument 1 from Nil to Dictionary` at learner.gd:84. About 147 errors on an earlier page load (count from the console; not recounted this pass). | learner.gd due_lemmas used `w.has("card") and Srs.is_due(w.card, t)`. A null card passes has() and is_due() then fails. The same null also breaks the `get("card", default)` reads in learner.gd (record_reply, record_review) and progress_window.gd. | Console messages in the pane. Called from main.gd _refresh_status through clock.gd:116. | P1 | Fixed in source. Adds Srs.card_of(); due checks `card is Dictionary`. Test: tools/test_card_guards.py 1a to 1g (12 checks; 11 fail on the old source). Needs re-export, not browser-verified. | Open a save that has been played; count console errors over 60 s; expect none from learner.gd:84. Source of the null card in the served build is not confirmed (see note). |
| R-01b | R | My words marks a word with no card as "review due", but the Reviews count leaves it out. | progress_window.gd: `Srs.is_due({})` returns true, so a missing card counted as due. | Source reading only. Not seen in the browser (no such word in the test saves). | P2 | Fixed in source. Test: 2a. Needs re-export. | Only testable with a save that has a word without a card. Not reproduced. |
| R-02 | R | Console error `Invalid call. Nonexistent 'String' constructor` at service_window.gd:123 when a service row action returns null. The function stopped before the list was rebuilt. | service_window.gd `_on_row`: `String(action.call())`. | Console messages in the pane. Which row action returned null was not identified. | P2 | Fixed in source. `str()` for any non-null result, nothing for null. Test: 3a and 3b. Needs re-export. | Find the row action that returns null (not yet identified) and click it; expect the list to refresh with no console error. |
| R-03 | R | Three "Failed to load resource: 404" messages on page load. | Not identified. | Console messages in the pane. | P2 | Open. | Use read_network_requests on a reload and list the 404 URLs. |
| D-01 | D | Portrait sizes shrink the inventory to about 0.24 to 0.29 of design size. The inventory caption (12 units) is about 3.7 CSS px wide at 390 px. | Stretch settings (project.godot: canvas_items, expand, base 1280x800). Caption size inventory_window.gd:239. | Measured inventory box (canvas, panel colour flood fill): see the table below. | P1 | Measured. No redesign (owner decision O-4). | Repeat the measurement after re-export; the widths are the number to watch. |
| D-02 | D | At portrait sizes the inventory width does not follow the stretch scale. Height does. | Not identified in source. | 360 px: width 201 (uniform scale would give 253). 375 px: 218 (263). 390 px: 236.5 (274). Height matches the scale at each size. The width is about the viewport width less 155 CSS px at each size (159, 157, 153.5). That fit is a hypothesis from three points. | P2 | Measured. Cause open. | Compare the inventory width at 360, 375, 390 after re-export. |
| D-03 | D | At 390 px portrait the conversation panel covers the right half of the screen, about 194 CSS px wide, and runs to the right edge. Full height. | Layout not checked in source. | Pane at 390x844, talk with Nils. Panel colour runs to x=387 at y=600. | P1 | Measured. No redesign (O-4). | Measure the panel box after re-export; the width is the number. |
| D-04 | D | The conversation header subtitle is cut off mid-word: "Talking with Nils · A visitor who keeps g". No ellipsis. | Label width in conversation_panel.gd (not checked). | Zoom of the header at 390x844. | P2 | Open. | Check the header at 390 and 1280; expect the subtitle to wrap or end with an ellipsis. |
| C-07 | C | At 390x844, NPC name labels are drawn very large when the NPC stands close to the camera: "Leo Skejtare" and "Ingrid Granne" are about a third of the screen width. | World-space labels (not checked in source). | Screenshots at 390x844 (Leo, Ingrid). At 1280x800 the labels looked smaller, but at different distances; the same distance was not compared. | P2 | Observed. Not confirmed as a defect yet (perspective may explain it). | Compare the label size at 1280 and 390 with the NPC at the same distance. |
| T-01 | D | Inventory text is about 3.7 CSS px for captions at 390 px, which is below a readable size. | Consequence of D-01 (stretch). Caption 12 units, title 20 units. | Derived from the stretch scale and the font sizes; the screenshot shows the caption as unreadable. | P1 | Open. Design question (O-4). | As D-01. |
| X-01 | ? | Cut-off text "on!" and "e" at the left edge at 375 px. Unidentified. | Not identified. | Screenshot in an earlier pass (cycle 10, before the measurements). | P3 | Open. | Reproduce at 375x812 and identify the object. |
| B-01 | B | Light-blue roads (owner's report). | Not checked. | None this pass. | - | Not checked. Segment B not done. | Segment B. |
| B-02 | B | Black text on dark grey and objects bleeding into each other (owner's report). Flickering fonts (owner's report). | Not checked. | None this pass. | - | Not checked. Segment B and C. | Segment B and C. |
| E-01 | E | Per-talk new-word budget freeze. Source fix in cycle 9 (learner_port.py, conversation_panel.gd). | Cycle 9 record. | Cycle 9 tests. | - | Not checked in browser this pass. | Describe the observation method in play (not done). |
| C-01 to C-04 | C | Contrast fixes from cycle 9: phone badge, two shop boards, charging sign, home plate. | Cycle 9 record. | test_contrast.py passes (46 cycle 9 checks). | - | Not checked on screen this pass. | Check each on screen. |

## D-01 measurements (inventory window, pane emulation, DPR 2 at portrait)

Measured in canvas pixels with a flood fill of the panel colour (246,244,239). Box sizes in CSS px. The scale per design unit is the stretch scale: min(viewport width / 1280, viewport height / 800).

| Viewport | Scale (expected) | Box measured (CSS px) | Expected at scale (w x h) | Width ratio to desktop (measured / expected) | Height ratio (measured / expected) |
|---|---|---|---|---|---|
| 1280x800 (desktop, DPR 1) | 1.000 | 898 x 638 | 898 x 638 | 1.00 | 1.00 |
| 360x740 (DPR 2) | 0.281 | 201 x 178.5 | 253 x 179 | 0.224 vs 0.281 | 0.280 vs 0.281 |
| 375x812 (DPR 2) | 0.293 | 218 x 186 | 263 x 187 | 0.243 vs 0.293 | 0.292 vs 0.293 |
| 390x844 (DPR 2) | 0.305 | 236.5 x 194 | 274 x 194 | 0.263 vs 0.305 | 0.304 vs 0.305 |

The 375 px row was measured earlier in this pass (the 360 and 390 rows came after it). Each row is a single measurement, not an average.

Not measured this pass: placement window at any portrait size, conversation panel at 360 and 375 px, 360x740 conversation panel.

## Notes

- **Null card source (R-01).** The GDScript writers in the candidate source (Srs.review, Srs.new_card, apply_placement, expose) always store a Dictionary. The JSON load does too. So a null card in the served build must come from save data written by a different build. Not confirmed: the served build is not traced to the candidate source (see progress.md, build identification). The fix holds either way.
- **Python port.** tools/learner_port.py already treats a null or missing card as not due (due_set: `if w["card"] and ...`). After R-01 the GDScript does the same, so the parity suite is unchanged.
- **Godot not run.** The GDScript changes were reviewed by reading. Godot 4.4 (the pin) and 4.7.2 (the export) were not run. Any syntax error shows only at re-export.
