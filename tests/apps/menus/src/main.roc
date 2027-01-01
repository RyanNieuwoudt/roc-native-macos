app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.Grants
import pf.SignalsUi as Ui
import pf.App
import pf.Clock

grants = Grants.none

store = Signals.store(
	MenuText,
	{
		title: Signals.cell("Try the Edit menu"),
		notes: Signals.cell("Select some text and edit it."),
		shown: Signals.cell(Bool.False),
		override: Signals.cell(Bool.False),
		checked: Signals.cell(Bool.False),
		names: Signals.cell(["First", "Second"]),
		removing: Signals.cell(Bool.False),
		toolbar_layout: Signals.cell(0.U8),
		trailing: Signals.cell(Bool.False),
		last: Signals.cell("No command"),
		query: Signals.cell(""),
		songs: Signals.selectable_table({ rows: numbered_songs, selectable: |_, title| title != "Side B" }),
		single: Signals.selectable_table({ rows: numbered_songs, selectable: |_, title| title != "Side B" }),
		folder: Signals.cell("Documents"),
		trees: Signals.cell(all_trees),
	}.Signals.Cells,
)

# TODO(open-top-level)
cells : {
	title : Signals.Cell(_, Str),
	notes : Signals.Cell(_, Str),
	shown : Signals.Cell(_, Bool),
	override : Signals.Cell(_, Bool),
	checked : Signals.Cell(_, Bool),
	names : Signals.Cell(_, List(Str)),
	removing : Signals.Cell(_, Bool),
	toolbar_layout : Signals.Cell(_, U8),
	trailing : Signals.Cell(_, Bool),
	last : Signals.Cell(_, Str),
	query : Signals.Cell(_, Str),
	songs : Signals.SelectableTable(_, U64, Str),
	single : Signals.SelectableTable(_, U64, Str),
	folder : Signals.Cell(_, Str),
	trees : Signals.Cell(_, Trees),
}
cells = store.cells()

## Forty songs, with a heading in the middle.
numbered_songs : Signals.Table(U64, Str)
numbered_songs = Signals.Table.from_list((1.U64).until(41).fold([], |rows, key| rows.append({ key, row: if (key == 21) "Side B" else "Song ${key.to_str()}" }))) ?? Signals.Table.empty({})

## Native controls for checking the app's standard editing commands.
main : App.Program(_)
main = Signals.program_store(
	{ storage_keys: ["menu-page"] },
	|_boot| store,
	|boot| match App.boot_storage(boot, "menu-page") {
		Ok("toolbar") => toolbar_page()
		Ok("search") => search_page()
		Ok("search-windows") => Ui.windows([search_page(), read_window()])
		Ok("element-menus") => element_menus_page()
		Ok("selected-menus") => selected_menus_page()
		Ok("outline-menus") => outline_menus_page()
		Ok("status-items") => status_items_page()
		Ok("status-item-windows") => Ui.windows([read_window(), tools_item(), ring_item("ring")])
		Ok("edit-commands") => edit_commands_page()
		_ => menu_page()
	},
)

menu_page : () -> Signals.Elem(Signals.StoreRoot(_))
menu_page = || Ui.vstack(
	{ spacing: 12, padding: All(16), width: AtLeast(360) },
	[
		Ui.button("Show Commands", { on_press: Signals.handle(|_| [cells.shown.set(Bool.True)]) }),
		Ui.button("Switch Menu Bar", { on_press: Signals.handle(|_| [cells.override.update(|on| !on)]) }),
		Ui.button("Reverse Items", { on_press: Signals.handle(|_| [cells.names.update(|names| if (names.first() == Ok("First")) ["Second", "First"] else ["First", "Second"])]) }),
		Ui.text(cells.last.signal(), {}),
		Signals.when(cells.shown.signal(), primary_bar, Ui.empty),
		Signals.when(cells.override.signal(), alternate_bar, Ui.empty),
		Ui.shortcut([Ui.command_key("Backspace")], { on_key: Signals.handle(|_| [cells.last.set("Shortcut")]) }),
		Ui.text_field(
			cells.title.signal(),
			{
				label: "Document title",
				on_input: Signals.handle(|title| [cells.title.set(title)]),
				width: Fill,
				bezel: Rounded,
			},
		),
		Ui.text_area(
			cells.notes.signal(),
			{
				label: "Document notes",
				on_input: Signals.handle(|notes| [cells.notes.set(notes)]),
				height: AtLeast(120),
			},
		),
	],
)

## Keep these controls on a separate page from the menu bar and toolbar specs.
element_menus_page : () -> Signals.Elem(Signals.StoreRoot(_))
element_menus_page = || Ui.vstack(
	{ spacing: 10, padding: All(16), width: AtLeast(360), align: Fill },
	[
		Ui.context_menu(
			[action("Choose", "Outer chosen")],
			Ui.vstack(
				{ align: Fill },
				[
					Ui.text("Outer target", {}),
					Ui.context_menu(
						[Ui.menu("More", [action("Choose", "Inner chosen")])],
						Ui.text("Inner target", {}),
					),
				],
			),
		),
		Ui.context_menu(
			[action("Choose", "Field chosen")],
			Ui.text_field(cells.title.signal(), { label: "Document title", on_input: Signals.handle(|title| [cells.title.set(title)]), bezel: Rounded }),
		),
		Ui.hstack(
			{},
			[
				Ui.menu_button(
					"Options",
					{
						items: [
							Ui.menu(
								"More",
								[
									Ui.menu_action({
										title: "Apply",
										key: Key(Ui.command_key("9")),
										on_run: Signals.handle(|_| [cells.last.set("Applied")]),
									}),
								],
							),
						],
					},
				),
				Ui.menu_button("Empty", { items: [] }),
				Ui.menu_button("Unavailable", { items: [action("Choose", "Unavailable chosen")], enabled: Signals.const(Bool.False) }),
			],
		),
		Ui.button("Remove First Soon", { on_press: Signals.does([cells.removing.set(Bool.True)]) }),
		Signals.watch_latest(
			cells.removing.signal(),
			|removing| if (removing) [Clock.timer(1000)] else [],
			Signals.react(|_, _| [cells.names.update(|names| names.drop_if(|name| name == "First"))]),
		),
		Ui.list(
			{ label: "Menu rows", opening_height: 180 },
			Signals.each(
				cells.names.signal().map(|names| Signals.Rows.distinct(names, |name| name)),
				|row| menu_row(row.item()),
			),
		),
		Ui.text(cells.last.signal(), {}),
	],
)

menu_row : Signals.Signal(ctx, Str) -> Signals.Elem(ctx)
	where [ctx.store : () -> Signals.Reach(ctx, _)]
menu_row = |name| {
	Ui.context_menu(
		[
			Ui.menu_action({
				title: "Choose",
				on_run: Signals.handle_by(name, |title, _| [cells.last.set("Chose ${title}")]),
			}),
			Ui.menu_action({
				title: "Remove",
				on_run: Signals.handle_by(name, |title, _| [cells.names.update(|names| names.drop_if(|other| other == title)), cells.last.set("Removed ${title}")]),
			}),
		],
		Ui.row({ selected: Signals.const(Unselected), on_select: Signals.handle(|_| []) }, [Ui.text(name, {})]),
	)
}

## Two status items beside each other. One goes from its own menu, or a second
## after the button, and the other makes way for one that has its key.
status_items_page : () -> Signals.Elem(Signals.StoreRoot(_))
status_items_page = || Ui.vstack(
	{ spacing: 10, padding: All(16), width: AtLeast(360) },
	[
		Ui.button("Take Tools Away Soon", { on_press: Signals.does([cells.removing.set(Bool.True)]) }),
		Ui.button("Bring Tools Back", { on_press: Signals.does([cells.removing.set(Bool.False), cells.shown.set(Bool.False)]) }),
		Ui.button("Replace Ring", { on_press: Signals.handle(|_| [cells.trailing.update(|on| !on)]) }),
		Signals.watch_latest(
			cells.removing.signal(),
			|removing| if (removing) [Clock.timer(1000)] else [],
			Signals.react(|_, _| [cells.shown.set(Bool.True)]),
		),
		Signals.when(cells.shown.signal(), Ui.empty, tools_item),
		Signals.when(cells.trailing.signal(), || ring_item("second ring"), || ring_item("ring")),
		Ui.text(cells.last.signal(), {}),
	],
)

tools_item : () -> Signals.Elem(Signals.StoreRoot(_))
tools_item = || Ui.status_item(
	"Tools",
	{ icon: Signals.const(Symbol("hammer")), title: cells.checked.signal().map(|on| if (on) "Busy" else "") },
	Menu([
		action("Choose", "Tools chosen"),
		Ui.menu("More", [Ui.menu_toggle("Busy", { checked: cells.checked.signal(), on_toggle: Signals.handle(|on| [cells.checked.set(on)]) })]),
		Ui.menu_separator(),
		Ui.menu_action({ title: "Take Away", on_run: Signals.does([cells.shown.set(Bool.True), cells.last.set("Taken away")]) }),
	]),
)

ring_item : Str -> Signals.Elem(Signals.StoreRoot(_))
ring_item = |name| Ui.status_item(
	Signals.const("The ${name}"),
	{ icon: Signals.const(Asset("icon.png")), key: "ring" },
	Press(Signals.handle(|_| [cells.last.set("Rang the ${name}")])),
)

## A menu for the selected rows, in a list for many of them and one for a single row.
selected_menus_page : () -> Signals.Elem(Signals.StoreRoot(_))
selected_menus_page = || {
	# tag::selected-menu[]
	remove = |table, keys| [
		Ui.menu_action({
			title: keys.map(|found| if (found.len() == 1) "Remove Song" else "Remove ${found.len().to_str()} Songs"),
			on_run: Signals.handle_by(
				keys,
				|found, _| [
					table.rows.update(|rows| rows.apply(List.map(found, |key| Remove(key)))),
					cells.last.set("Removed ${Str.join_with(List.map(found, U64.to_str), ", ")}"),
				],
			),
		}),
	]
	# end::selected-menu[]
	plan = |query| { keep: |_, title| title.contains(query), sort: |key, _| key }
	Ui.vstack(
		{ spacing: 10, padding: All(16), width: AtLeast(360), align: Fill },
		[
			Ui.search_field(cells.query.signal(), { label: "Find songs", on_input: Signals.handle(|text| [cells.query.set(text)]) }),
			Ui.button("Remove Song 2 Soon", { on_press: Signals.does([cells.removing.set(Bool.True)]) }),
			Signals.watch_latest(
				cells.removing.signal(),
				|removing| if (removing) [Clock.timer(1000)] else [],
				Signals.react(|_, _| [cells.songs.rows.update(|rows| rows.remove(2))]),
			),
			Ui.table_list(
				{ label: "Songs", opening_height: 180 },
				SelectMany({ table: cells.songs, menu: |keys| remove(cells.songs, keys) }),
				{ query: cells.query.signal(), plan },
				song_row,
			),
			Ui.table_list(
				{ label: "One song", opening_height: 120 },
				SelectOne({ table: cells.single, menu: |keys| remove(cells.single, keys) }),
				{ query: cells.query.signal(), plan },
				song_row,
			),
			Ui.text(cells.last.signal(), {}),
		],
	)
}

song_row = |_, title| Ui.table_row({ kind: title.signal().map(|text| if (text == "Side B") SectionHeader else Item) }, [Ui.text(title.signal(), {})])

## Rows of an outline can have a menu, a tooltip and a hover handler.
outline_menus_page : () -> Signals.Elem(Signals.StoreRoot(_))
outline_menus_page = || Ui.vstack(
	{ spacing: 10, padding: All(16), width: AtLeast(360), align: Fill },
	[
		Ui.outline(
			{ label: "Folders", opening_height: 180 },
			Signals.each(
				Signals.const(Signals.Rows.distinct(["Documents", "Pictures", "Music"], |name| name)),
				|row| {
					name = row.item()
					Ui.tooltip(
						name.map(|title| "The folder ${title}"),
						Ui.hover(
							{ on_hover: Signals.handle_by(name, |title, inside| [cells.last.set(if (inside) "Over ${title}" else "Left ${title}")]) },
							Ui.context_menu(
								[Ui.menu_action({ title: "Open", on_run: Signals.handle_by(name, |title, _| [cells.last.set("Opened ${title}")]) })],
								Ui.outline_row(
									{
										depth: name.map(|title| if (title == "Pictures") 1 else 0),
										disclosure: name.map(|title| if (title == "Documents") Expanded else Leaf),
										on_disclose: Signals.handle(|_| []),
										selected: name.map2(cells.folder.signal(), |title, chosen| if (title == chosen) Selected else Unselected),
										on_select: Signals.handle_by(name, |title, _| [cells.folder.set(title)]),
									},
									[Ui.text(name, {})],
								),
							),
						),
					)
				},
			),
		),
		Ui.text(cells.folder.signal().map(|name| "Selected ${name}"), {}),
		Ui.text(cells.last.signal(), {}),
	],
)

all_trees : Trees
all_trees = { names: ["Ash", "Birch", "Cedar"], chosen: "", undo: [], redo: [], key: Bool.False }

## Undo, Redo and Delete of the Edit menu, beside controls that use the same keys.
edit_commands_page : () -> Signals.Elem(Signals.StoreRoot(_))
edit_commands_page = || {
	trees = cells.trees.signal()
	Ui.vstack(
		{ spacing: 10, padding: All(16), width: AtLeast(360), align: Fill },
		[
			Ui.edit_command(
				Undo,
				{
					on_run: Signals.handle(|_| [cells.trees.update(put_back)]),
					enabled: trees.map(|now| !now.undo.is_empty()),
					title: Titled(trees.map(|now| title_of("Undo", now.undo))),
				},
			),
			Ui.edit_command(
				Redo,
				{
					on_run: Signals.handle(|_| [cells.trees.update(remove_again)]),
					enabled: trees.map(|now| !now.redo.is_empty()),
					title: Titled(trees.map(|now| title_of("Redo", now.redo))),
				},
			),
			Ui.edit_command(
				Delete,
				{
					on_run: Signals.handle(|_| [cells.trees.update(remove_chosen)]),
					enabled: trees.map(|now| now.names.contains(now.chosen)),
				},
			),
			Ui.list(
				{ label: "Trees", opening_height: 120 },
				Signals.each(
					trees.map(|now| Signals.Rows.distinct(now.names, |name| name)),
					|row| tree_row(row.item()),
				),
			),
			Ui.text(trees.map(|now| "Trees: ${Str.join_with(now.names, ", ")}"), {}),
			Ui.text_field(cells.title.signal(), { label: "Document title", on_input: Signals.handle(|title| [cells.title.set(title)]), bezel: Rounded }),
			Ui.slider(Signals.const(5), { label: "Height", range: Signals.const({ min: 0, max: 9 }), on_input: Signals.handle(|_| []) }),
			Ui.button("Use the Delete key", { on_press: Signals.handle(|_| [cells.trees.update(|now| { ..now, key: Bool.True })]) }),
			Signals.when(trees.map(|now| now.key), || Ui.shortcut([Ui.plain_key("Backspace")], { on_key: Signals.handle(|_| [cells.last.set("Shortcut")]) }), Ui.empty),
			Ui.text(cells.last.signal(), {}),
		],
	)
}

tree_row : Signals.Signal(ctx, Str) -> Signals.Elem(ctx)
	where [ctx.store : () -> Signals.Reach(ctx, _)]
tree_row = |name| Ui.row(
	{
		selected: name.map2(cells.trees.signal(), |own, now| if (own == now.chosen) Selected else Unselected),
		on_select: Signals.handle_by(name, |own, _| [cells.trees.update(|now| { ..now, chosen: own })]),
	},
	[Ui.text(name, {})],
)

## What was removed, and the place where it was.
Removed : { name : Str, place : U64 }

## `undo` and `redo` hold the changes that can be taken back or made again, the
## last one at the end.
Trees : { names : List(Str), chosen : Str, undo : List(Removed), redo : List(Removed), key : Bool }

title_of : Str, List(Removed) -> Str
title_of = |word, changes| match changes.last() {
	Ok({ name, .. }) => "${word} Remove ${name}"
	Err(_) => word
}

remove_chosen : Trees -> Trees
remove_chosen = |now| match now.names.find_first_index(|name| name == now.chosen) {
	Ok(place) => { ..now, names: now.names.drop_at(place), undo: now.undo.append({ name: now.chosen, place }), redo: [] }
	Err(_) => now
}

## The row that comes back is selected.
put_back : Trees -> Trees
put_back = |now| match now.undo.last() {
	Ok(change) => {
		before = now.names.take_first(change.place)
		names = before.append(change.name).concat(now.names.drop_first(change.place))
		{ ..now, names, chosen: change.name, undo: now.undo.drop_last(1), redo: now.redo.append(change) }
	}
	Err(_) => now
}

remove_again : Trees -> Trees
remove_again = |now| match now.redo.last() {
	Ok(change) => { ..now, names: now.names.drop_at(change.place), undo: now.undo.append(change), redo: now.redo.drop_last(1) }
	Err(_) => now
}

## A command can be run from the menu bar or the toolbar.
toolbar_page : () -> Signals.Elem(Signals.StoreRoot(_))
toolbar_page = || {
	# tag::shared-command[]
	add : Ui.Command(Signals.StoreRoot(_))
	add = {
		title: cells.checked.signal().map(|pinned| if (pinned) "New Pinned Note" else "New Note"),
		icon: Symbol("plus"),
		key: Key(Ui.command_key("n")),
		enabled: cells.shown.signal(),
		on_run: Signals.handle(|_| [cells.last.set("Added")]),
	}
	# end::shared-command[]
	Ui.window(
		{ title: Signals.const(Title("Notes")), startup: { size: Size({ width: 780, height: 300 }) } },
		Ui.vstack(
			{ spacing: 12 },
			[
				# tag::shared-menu[]
				Ui.menu_bar({ file: [Ui.menu_action(add)] }, []),
				# end::shared-menu[]
				Signals.switch(cells.toolbar_layout.signal(), [0, 1, 2, 3, 4], |index| toolbar_for(index, add)),
				Ui.button("Enable", { on_press: Signals.handle(|_| [cells.shown.update(|enabled| !enabled)]) }),
				Ui.button("Pin", { on_press: Signals.handle(|_| [cells.checked.update(|on| !on)]) }),
				Ui.button("Move", { on_press: Signals.handle(|_| [cells.trailing.update(|on| !on)]) }),
				Ui.button("Next toolbar", { on_press: Signals.handle(|_| [cells.toolbar_layout.update(|n| (n + 1) % 5)]) }),
				Ui.text(cells.last.signal(), {}),
			],
		),
	)
}

toolbar_for : U8, Ui.Command(Signals.StoreRoot(_)) -> Signals.Elem(Signals.StoreRoot(_))
toolbar_for = |index, add| {
	props = match index {
		0 => Ui.ToolbarProps.{ style: Unified }
		1 => Ui.ToolbarProps.{ style: UnifiedCompact, display: IconOnly }
		2 => Ui.ToolbarProps.{ style: Expanded, display: IconAndLabel }
		3 => Ui.ToolbarProps.{ style: Automatic, display: LabelOnly }
		_ => return Ui.empty()
	}
	# tag::shared-button[]
	button = || Ui.toolbar_button(add, { key: "add" })
	# end::shared-button[]
	Ui.toolbar(
		props,
		[
			Signals.when(cells.trailing.signal(), Ui.empty, button),
			Ui.toolbar_space(),
			Ui.toolbar_space(),
			Ui.toolbar_flexible_space(),
			Ui.toolbar_menu(
				"Sort",
				{
					key: "sort",
					icon: Symbol("arrow.up.arrow.down"),
					enabled: cells.shown.signal(),
					items: [action("By Name", "Sorted by name"), Ui.menu_separator(), action("By City", "Sorted by city")],
				},
			),
			Signals.when(cells.trailing.signal(), button, Ui.empty),
		],
	)
}

## Find edits the query that supplies the field's text.
search_page : () -> Signals.Elem(Signals.StoreRoot(_))
search_page = || {
	pin = || Ui.toolbar_button({ title: "Pin", enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| [cells.last.set("Pinned")]) }, { key: "pin" })
	Ui.window(
		{ title: Signals.const(Title("Find Notes")), startup: { size: Size({ width: 640, height: 260 }) }, close: stays_open },
		Ui.vstack(
			{ spacing: 12 },
			[
				Ui.toolbar(
					{ style: Unified },
					[
						Signals.when(cells.trailing.signal(), Ui.empty, pin),
						Ui.toolbar_flexible_space(),
						Signals.when(
							cells.shown.signal(),
							Ui.empty,
							|| Ui.toolbar_search(
								cells.query.signal(),
								{
									label: "Notes",
									on_input: Signals.handle(|text| [cells.query.set(text)]),
									on_submit: Handled(Signals.handle_by(cells.query.signal(), |query, _| [cells.last.set("Opened [${query}]")])),
									placeholder: "Find a note",
								},
							),
						),
						Signals.when(cells.trailing.signal(), pin, Ui.empty),
					],
				),
				Ui.button("Move pin", { on_press: Signals.handle(|_| [cells.trailing.update(|on| !on)]) }),
				Ui.button("Remove search", { on_press: Signals.handle(|_| [cells.shown.set(Bool.True)]) }),
				Ui.button("Set query", { on_press: Signals.handle(|_| [cells.query.set("Outside")]) }),
				Ui.text(cells.query.signal().map(|query| "Query: [${query}]"), {}),
				Ui.shortcut([Ui.plain_key("n")], { on_key: Signals.handle(|_| [cells.last.set("Plain shortcut")]) }),
				Ui.text(cells.last.signal(), {}),
			],
		),
	)
}

stays_open = Handle(Signals.handle(|_| []))

read_window : () -> Signals.Elem(Signals.StoreRoot(_))
read_window = || Ui.window(
	{ title: Signals.const(Title("Read Notes")), close: stays_open },
	Ui.vstack(
		{},
		[
			Ui.shortcut([Ui.command_key("f")], { on_key: Signals.handle(|_| [cells.last.set("Shortcut")]) }),
			Ui.text(cells.last.signal(), {}),
		],
	),
)

# TODO(omitted-signals)
primary_bar : () -> Signals.Elem(Signals.StoreRoot(_))
primary_bar = ||
	Ui.menu_bar(
		{
			application: [Ui.menu_action({ title: "Settings…", key: Key(Ui.command_key(",")), enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| [cells.last.set("Settings")]) })],
			file: [
				Ui.menu(
					"Open Recent",
					[
						Signals.each(
							cells.names.signal().map(|names| Signals.Rows.distinct(names, |name| name)),
							|row| Ui.menu_action({
								title: row.item(),
								key: Key(Ui.command_key("1")),
								enabled: Signals.const(Bool.True),
								on_run: Signals.handle_by(row.item(), |name, _| [cells.last.set(name)]),
							}),
						),
					],
				),
			],
			edit: [
				Ui.menu_action({ title: "Backward", enabled: Signals.const(Bool.True), key: Key(Ui.command_key("Backspace")), on_run: Signals.handle(|_| [cells.last.set("Backward")]) }),
				Ui.menu_action({ title: "Forward", enabled: Signals.const(Bool.True), key: Key(Ui.command_key("Delete")), on_run: Signals.handle(|_| [cells.last.set("Forward")]) }),
			],
			view: [
				Ui.menu_toggle("Pinned", { checked: cells.checked.signal(), enabled: Signals.const(Bool.True), on_toggle: Signals.handle(|on| [cells.checked.set(on)]) }),
			],
			window: [action("Other Window", "Other Window")],
			help: [action("Guide", "Guide")],
		},
		[
			Ui.menu(
				"Tools",
				[
					Ui.menu_action({
						title: cells.checked.signal().map(|on| if (on) "Ready" else "Unavailable"),
						enabled: cells.checked.signal(),
						on_run: Signals.handle(|_| [cells.last.set("Ran")]),
					}),
					Ui.menu_separator(),
					Signals.when(cells.checked.signal(), || action("Conditional", "Condition met"), Ui.empty),
					Ui.menu("More", [Ui.menu("Deep", [action("Apply", "Applied")])]),
				],
			),
		],
	)

alternate_bar : () -> Signals.Elem(Signals.StoreRoot(_))
alternate_bar = || Ui.menu_bar({}, [Ui.menu("Alternate", [Ui.menu_action({ title: "Choose", enabled: Signals.const(Bool.True), key: Key(Ui.command_key("r")), on_run: Signals.handle(|_| [cells.last.set("Alternate")]) })])])

action : Str, Str -> Signals.Elem(Signals.StoreRoot(_))
action = |title, result| Ui.menu_action({ title: Signals.const(title), enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| [cells.last.set(result)]) })

## The compact toolbar uses icons alone.
expect Ui.encode_toolbar_style(UnifiedCompact) == "unified-compact"
	and Ui.decode_toolbar_style("unified-compact") == Ok(UnifiedCompact)
	and Ui.encode_toolbar_display(IconOnly) == "icon-only"
	and Ui.decode_toolbar_display("icon-only") == Ok(IconOnly)
