import logic.Catalog
import logic.Palette
import pf.Tea
import pf.TeaUi as Ui
import Samples
import State
import Theme

## A palette that a person keeps, as a list or as tiles, and the controls of the
## gallery in a tree.
Collections := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| Ui.split(
		{ axis: Stacked, divider_tint: Samples.divider(model), opening_primary: 300, min_primary: 200, min_secondary: 140, remember: Remember("collections") },
		{
			primary: palette(model),
			secondary: controls(model),
		},
	)

	## Both ways to show the palette have one selection, one order and one set of
	## commands, which this mounts beside them.
	palette : State.Model -> Ui.View(State.Msg)
	palette = |model| {
		theme = Theme.named(model.theme)
		only = model.selected_color
		Ui.vstack(
			{ align: Fill, width: Fill, height: Fill, padding: Each({ bottom: 12 }) },
			[
				Ui.hstack(
					{},
					[
						Ui.text("Your palette", theme.type.name),
						Ui.text("${model.colors.len().to_str()} of ${Palette.most.to_str()}", { ..theme.type.quiet, digits: Monospaced }),
						Ui.status_text(model.said, { text: theme.type.said }),
						Ui.spacer(),
						Ui.segmented(
							if (model.palette_layout == AsList) "List" else "Tiles",
							{ label: "Show the palette as", size: theme.control.size, tint: theme.control.bezel, choices: Ui.choices(["List", "Tiles"]), on_change: |key| PaletteLayoutChanged(if (key == "List") AsList else AsTiles) },
						),
						Ui.button(
							"Add Colour",
							{ bezel: theme.control.button, icon: Symbol("plus"), size: theme.control.size, enabled: model.colors.len() < Palette.most, on_press: PaletteAdd(only) },
						),
					],
				),
				Ui.split(
					{ divider_tint: Samples.divider(model), opening_primary: 420, min_primary: 200, min_secondary: 180, remember: Remember("palette") },
					{
						primary: if model.colors.is_empty() {
							nothing_yet(theme)
						} else {
							Samples.beside_divider(
								Samples.framed(
									theme,
									if (model.palette_layout == AsList) rows(model, theme) else tiles(model, theme),
								),
							)
						},
						secondary: Ui.vstack(
							{ align: Fill, width: Fill, height: Fill, padding: Each({ top: 8, leading: 16 }) },
							[
								if (only != NotOne) details(model, theme, only) else Ui.text("Select a colour to change it.", { ..theme.type.quiet, overflow: Wrap, width: Fill }),
							],
						),
					},
				),
				Ui.edit_command(Delete, { enabled: only != NotOne, on_run: PaletteDelete(only) }),
				Ui.edit_command(Copy, { enabled: only != NotOne, on_run: PaletteCopy(only) }),
				history_command(model, Undo),
				history_command(model, Redo),
			],
		)
	}

	## The menu of a row and the Palette menu have the same commands. Dragging a row
	## does the same as Move Up and Move Down.
	commands : State.Model, State.Chosen -> List(Ui.View(State.Msg))
	commands = |model, only| {
		command = |title, chord, can, msg| Ui.menu_action({
			title,
			key: Key(chord),
			enabled: model.category == Collections and can,
			on_run: msg,
		})
		[
			command("Add Colour", Ui.command_key("n"), model.colors.len() < Palette.most, PaletteAdd(only)),
			command("Move Up", Ui.command_key("ArrowUp").with_ctrl(), can_move(model.colors, only, Up), PaletteMoveBy(only, Up)),
			command("Move Down", Ui.command_key("ArrowDown").with_ctrl(), can_move(model.colors, only, Down), PaletteMoveBy(only, Down)),
		]
	}

	## Return on the selected row edits its name.
	rows : State.Model, Theme -> Ui.View(State.Msg)
	rows = |model, theme| Ui.list(
		{
			label: "Palette",
			selection_shape: theme.rows.selection,
			border: theme.rows.border,
			background: theme.rows.background,
			grid: theme.rows.grid,
			tint: theme.rows.tint,
			min_row_height: theme.rows.least_height,
			width: Fill,
			height: Fill,
			gestures: Gestures({
				selection: One,
				moves: Movable("palette"),
				order: model.palette_order,
				answer: model.palette_answer,
				on_gesture: |asked| PaletteGesture(asked),
				asked: model.palette_menu_asked,
				menu: Collections.commands(model, model.palette_menu_target),
			}),
		},
		model.colors.map(
			|{ key, row: color }| Tea.keyed(
				key.to_str(),
				Ui.row(
					{
						focus_name: Named("palette-row-${key.to_str()}"),
						selected: if (model.selected_color == One(key)) Selected else Unselected,
						padding: theme.rows.padding,
					},
					[
						swatch(theme, color.rgb, 18),
						Ui.editable_text(color.name, { on_commit: |name| PaletteRename(One(key), name), squeeze: Yield }),
						Ui.text(Palette.web(color.rgb), theme.rows.type.code),
					],
				),
			),
		),
	)

	## A palette is short, so it draws every tile.
	tiles : State.Model, Theme -> Ui.View(State.Msg)
	tiles = |model, theme| Ui.tiles(
		{ label: "Palette", selection_shape: theme.rows.selection, border: theme.rows.border, background: theme.rows.background, tint: theme.control.tint, tile_size: { width: 96, height: 80 }, padding: All(8), width: Fill, height: Fill, on_deselect: Handled(PaletteSelect(NotOne)) },
		model.colors.map(
			|{ key, row: color }| Tea.keyed(
				key.to_str(),
				Ui.tile(
					{
						focus_name: Named("palette-tile-${key.to_str()}"),
						selected: if (model.selected_color == One(key)) Selected else Unselected,
						on_select: Handled(PaletteSelect(One(key))),
					},
					[
						Ui.context_menu(
							Collections.commands(model, One(key)),
							Ui.vstack(
								{ align: Center, width: Fill, height: Fill, padding: All(8), spacing: 6 },
								[
									swatch(theme, color.rgb, 40),
									Ui.text(color.name, theme.rows.type.caption),
								],
							),
						),
					],
				),
			),
		),
	)

	nothing_yet : Theme -> Ui.View(State.Msg)
	nothing_yet = |theme| Ui.vstack(
		{ align: Center, width: Fill, height: Fill, padding: All(24) },
		[
			Ui.image("paintpalette", { style: LargeTitle, color: theme.palette.secondary }),
			Ui.text("No colours yet", theme.type.name),
			Ui.text("Add a colour to try it on text and shapes.", { ..theme.type.quiet, overflow: Wrap }),
		],
	)

	## The selected colour, on a light and a dark ground. The name can be edited here
	## too, because a tile has no room for that.
	details : State.Model, Theme, State.Chosen -> Ui.View(State.Msg)
	details = |model, theme, only| {
		shown = find_color(model.colors, only) ?? { name: "", rgb: 0 }
		rgb = shown.rgb
		ground = |title, back| {
			ratio = Palette.contrast(rgb, back)
			note_color = if (back == 0xFFFFFF) 0x4A4A4A else 0xD0D0D0
			Ui.box(
				{ fill: Solid(Adaptive({ light: back, dark: back })), border: Line({ color: Separator, width: 1 }), radius: theme.corner(8), padding: All(12), width: Fill },
				Ui.vstack(
					{ spacing: 4 },
					[
						Ui.text(title, { style: Title2, color: Adaptive({ light: rgb, dark: rgb }) }),
						Ui.text("${Palette.ratio_text(ratio)} to 1. ${Palette.verdict(ratio)}.", { style: Caption1, color: Adaptive({ light: note_color, dark: note_color }), overflow: Wrap, width: Fill }),
					],
				),
			)
		}
		Ui.vstack(
			{ spacing: 12, align: Fill, width: Fill },
			[
				Ui.hstack(
					{},
					[
						Ui.editable_text(shown.name, { on_commit: |name| PaletteRename(only, name), style: Headline, color: theme.type.body.color }),
						Ui.color_well(rgb, { label: "Colour of ${shown.name}", on_change: |picked| PaletteRecolour(only, picked) }),
					],
				),
				ground("On white", 0xFFFFFF),
				ground("On black", 0x000000),
			],
		)
	}

	## The controls of the gallery under their categories. Return or a double-click shows its category.
	controls : State.Model -> Ui.View(State.Msg)
	controls = |model| {
		theme = Theme.named(model.theme)
		tree = model.controls_tree
		Ui.vstack(
			{ align: Fill, width: Fill, height: Fill, padding: Each({ top: 12 }) },
			[
				Ui.text("Controls in this gallery", theme.type.name),
				Samples.framed(
					theme,
					Ui.outline(
						{
							label: "Controls in this gallery",
							selection_shape: theme.rows.selection,
							border: theme.rows.border,
							background: theme.rows.background,
							grid: theme.rows.grid,
							tint: theme.rows.tint,
							min_row_height: theme.rows.least_height,
							columns: Columns([{ key: "control", heading: "Control", width: Points(172) }, { key: "builder", heading: "Builder", width: Points(124) }, { key: "use", heading: "When to use it", width: Fill, min_width: 72 }]),
							on_deselect: Handled(ControlsTreeChanged({ ..tree, chosen: "" })),
							width: Fill,
							height: Fill,
						},
						branches(tree.closed).map(
							|line| Tea.keyed(
								line.id,
								Ui.outline_row(
									{
										depth: line.depth,
										disclosure: line.disclosure,
										on_disclose: |asked| ControlsTreeChanged({ ..tree, closed: if (asked == Collapse) tree.closed.append(line.category) else tree.closed.drop_if(|other| other == line.category) }),
										selected: if (tree.chosen == line.id) Selected else Unselected,
										on_select: Handled(ControlsTreeChanged({ ..tree, chosen: line.id })),
										on_activate: Handled(ControlsActivate(line.category)),
									},
									[
										Ui.text(line.name, {}),
										Ui.text(line.builder, theme.rows.type.code),
										Ui.text(line.use, theme.rows.type.quiet),
									],
								),
							),
						),
					),
				),
			],
		)
	}

	find_color : Palette.Colors, State.Chosen -> Try(Palette.Color, [NotFound])
	find_color = |colors, only| match only {
		One(key) => colors.find_first(|held| held.key == key).map_ok(|held| held.row).map_err(|_| NotFound)
		NotOne => Err(NotFound)
	}

	index_of : Palette.Colors, U64 -> Try(U64, [NotFound])
	index_of = |colors, key| colors.find_first_index(|held| held.key == key)

	neighbour_key : Palette.Colors, U64 -> [One(U64), NotOne]
	neighbour_key = |colors, key| match index_of(colors, key) {
		Err(_) => NotOne
		Ok(index) => match colors.get(index + 1) {
			Ok(next) => One(next.key)
			Err(_) => if (index > 0) colors.get(index - 1).map_ok(|prev| One(prev.key)) ?? NotOne else NotOne
		}
	}

	can_move : Palette.Colors, State.Chosen, State.MoveWay -> Bool
	can_move = |colors, only, way| match only {
		One(key) => match index_of(colors, key) {
			Ok(index) => match way {
				Up => index > 0
				Down => index + 1 < colors.len()
			}
			Err(_) => Bool.False
		}
		NotOne => Bool.False
	}

	moved_by_one : Palette.Colors, U64, State.MoveWay -> Try(Palette.Colors, [Nowhere])
	moved_by_one = |colors, key, way| {
		index = index_of(colors, key) ? |_| Nowhere
		target = match way {
			Up if index > 0 => index - 1
			Down if index + 1 < colors.len() => index + 1
			_ => return Err(Nowhere)
		}
		Ok(reordered(colors, key, target))
	}

	## Move `key` to insert before pre-removal index `dest` (or at the end).
	moved_to_gap : Palette.Colors, U64, [At(U64), End] -> Palette.Colors
	moved_to_gap = |colors, key, dest| match index_of(colors, key) {
		Err(_) => colors
		Ok(from) => {
			target = match dest {
				End => colors.len() - 1
				At(place) => if (from < place) (if (place > 0) place - 1 else 0) else place.min(colors.len() - 1)
			}
			reordered(colors, key, target)
		}
	}
}

swatch : Theme, U32, U32 -> Ui.View(State.Msg)
swatch = |theme, rgb, side| Samples.swatch(theme, Adaptive({ light: rgb, dark: rgb }), { width: side, height: side })

Branch : { id : Str, category : Catalog.Category, depth : U32, disclosure : Ui.Disclosure, name : Str, builder : Str, use : Str }

## The rows that the tree shows, without those of a closed category.
branches : List(Catalog.Category) -> List(Branch)
branches = |closed| Catalog.entries.map(
	|{ category, title, summary, controls, .. }| {
		is_closed = closed.contains(category)
		top = { id: title, category, depth: 0, disclosure: if (is_closed) Collapsed else Expanded, name: title, builder: "", use: summary }
		[top].concat(if (is_closed) [] else controls.map(|{ name, builder, use }| { id: "${title}/${builder}", category, depth: 1, disclosure: Leaf, name, builder, use }))
	},
).join()

reordered : Palette.Colors, U64, U64 -> Palette.Colors
reordered = |colors, key, target| match colors.find_first(|held| held.key == key) {
	Err(_) => colors
	Ok(item) => {
		without = colors.drop_if(|held| held.key == key)
		at = target.min(without.len())
		without.take_first(at).append(item).concat(without.drop_first(at))
	}
}

## Undo and Redo of the Edit menu, with what they do in the title. The colour that
## came back, or that changed, is the selected one.
history_command : State.Model, State.HistoryWay -> Ui.View(State.Msg)
history_command = |model, way| {
	(command, word, steps) = match way {
		Undo => (Undo, "Undo", model.history.undo)
		Redo => (Redo, "Redo", model.history.redo)
	}
	what = steps.last().map_ok(|step| step.what)
	Ui.edit_command(
		command,
		{
			enabled: what.is_ok(),
			title: Titled(what.map_ok(|name| "${word} ${name}") ?? word),
			on_run: PaletteHistory(way),
		},
	)
}

## Moving a colour up, down or to a drop gap keeps every colour in the expected slot.
expect {
	c = Palette.starting
	up = Collections.moved_by_one(c, 3, Up).map_ok(|l| l.map(|x| x.key))
	down = Collections.moved_by_one(c, 1, Down).map_ok(|l| l.map(|x| x.key))
	drag_up = Collections.moved_to_gap(c, 3, At(0)).map(|x| x.key)
	drag_down = Collections.moved_to_gap(c, 1, At(2)).map(|x| x.key)
	drag_end = Collections.moved_to_gap(c, 1, End).map(|x| x.key)
	up == Ok([1, 3, 2])
		and down == Ok([2, 1, 3])
		and drag_up == [3, 1, 2]
		and drag_down == [2, 1, 3]
		and drag_end == [2, 3, 1]
}
