## A gallery of the controls that a Mac app can use. Choose a category to try its
## controls, in light and dark and at each size, and keep a palette of colours.
## Start at main for the window. Each category is a module that reads from top to
## bottom, and the logic package describes the controls.
app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
	time: "https://github.com/lukewilliamboswell/roc-time/releases/download/0.6.1/roc-time-BXJSgpnY5WHHL3ww6LnqE4M8K3uYU8p9G5bvvn2pdQAb.tar.zst",
}
import logic.Catalog
import logic.Palette
import pf.App
import pf.Clipboard
import pf.Clock
import pf.Grants
import pf.Look
import pf.Storage
import pf.SystemFacts
import pf.Tea
import pf.TeaUi as Ui
import Appearance
import Buttons
import Collections
import Feedback
import Inputs
import Layout
import Samples
import Selection
import State
import Theme
import Tokens

## Copy puts a colour or the name of a token on the clipboard. The gallery reads no
## file and no network.
grants = Grants.use([Grants.clipboard])

expect Grants.check(grants) == Ok({})

main : Tea.Program(State.Model, State.Msg)
main = Tea.program_boot(
	{ storage_keys: ["palette", "scheme", "theme", "preview"], media: SystemFacts.queries },
	{ init, update, view, subscriptions },
)

## The palette, the theme and the appearance come back as the person left them.
init : App.Boot -> (State.Model, Tea.Cmd(State.Msg))
init = |boot| {
	palette = App.boot_storage(boot, "palette").map_ok(Palette.from_text) ?? { colors: Palette.starting, others: [] }
	preview = State.preview_from_text(App.boot_storage(boot, "preview") ?? "")
	model : State.Model
	model = {
		category: Collections,
		search: "",
		are_samples_on: Bool.True,
		scheme: Look.decode_window_scheme(App.boot_storage(boot, "scheme") ?? "") ?? FollowSystem,
		theme: Theme.from_word(App.boot_storage(boot, "theme") ?? "") ?? System,
		facts: SystemFacts.at_boot(boot) ?? SystemFacts.usual,
		token_rows: Tokens.rows,
		token_search: "",
		token_sort: Unsorted,
		selected_token: NotOne,
		token_sizes: State.initial_token_sizes,
		colors: palette.colors,
		other_lines: palette.others,
		history: Palette.History.none,
		selected_color: NotOne,
		palette_layout: AsList,
		palette_order: 1,
		palette_answer: "",
		palette_lifted: None,
		palette_menu_asked: 0,
		palette_menu_target: NotOne,
		controls_tree: State.initial_tree,
		said: "",
		project: State.new_project,
		preview,
		saved_preview: preview,
		is_preview_open: Bool.False,
		preview_state: Normal,
		buttons: State.initial_buttons,
		selection: State.initial_selection,
		layout_sample: State.initial_layout,
		feedback: State.initial_feedback,
		export_seq: 0,
		settle_seq: 0,
	}
	(model, Tea.none())
}

## The settings of the system can change while the app runs.
subscriptions : State.Model -> Tea.Sub(State.Msg)
subscriptions = |_| Tea.sub_many(
	SystemFacts.changes().map_with_index(|ask, i| Tea.sub("facts-${i.to_str()}", ask, |heard| FactsChanged(heard))),
)

update : State.Model, State.Msg -> (State.Model, Tea.Cmd(State.Msg))
update = |model, msg| match msg {
	Quit => (model, Tea.exec(App.quit()))
	ShowCategory(category) => (State.show(model, category), Tea.cancel("export-tick"))
	SearchChanged(search) => ({ ..model, search }, Tea.none())
	SearchSubmitted => (Catalog.first_match(model.search).map_ok(|category| State.show(model, category)) ?? model, Tea.none())
	SamplesToggled(are_samples_on) => ({ ..model, are_samples_on }, Tea.none())
	ThemeChanged(theme) => ({ ..model, theme }, save_key("theme", Theme.word(theme)))
	SchemeChanged(scheme) => ({ ..model, scheme }, save_key("scheme", Look.encode_window_scheme(scheme)))
	FactsChanged(Ok(change)) => ({ ..model, facts: model.facts.apply(change) }, Tea.none())
	FactsChanged(Err(_)) => (model, Tea.none())
	Copied(text, Ok({})) => ({ ..model, said: "Copied ${text}" }, Tea.none())
	Copied(text, Err(_)) => ({ ..model, said: "${text} could not be copied. Try again." }, Tea.none())
	# Appearance
	PreviewChanged(preview) => ({ ..model, preview }, Tea.none())
	PreviewSave => ({ ..model, saved_preview: model.preview }, save_key("preview", State.preview_to_text(model.preview)))
	PreviewRevert => ({ ..model, preview: model.saved_preview }, Tea.none())
	PreviewReset => ({ ..model, preview: State.usual_preview }, Tea.none())
	PreviewOpen(is_preview_open) => ({ ..model, is_preview_open }, Tea.none())
	PreviewStateChanged(preview_state) => ({ ..model, preview_state }, Tea.none())
	# Buttons
	ButtonsChanged(buttons) => ({ ..model, buttons }, Tea.none())
	# Selection
	SelectionChanged(selection) => ({ ..model, selection }, Tea.none())
	# Inputs
	ProjectChanged(project) => ({ ..model, project }, Tea.none())
	# Collections / Palette
	PaletteLayoutChanged(palette_layout) => ({ ..model, palette_layout }, Tea.none())
	PaletteAdd(only) => add_color(model, only)
	PaletteRename(only, name) => rename_color(model, only, name)
	PaletteRecolour(only, rgb) => recolour_color(model, only, rgb)
	PaletteDelete(only) => delete_color(model, only)
	PaletteCopy(only) => copy_color(model, only)
	PaletteMoveBy(only, way) => move_color_by(model, only, way)
	PaletteSelect(selected_color) => ({ ..model, selected_color }, Tea.none())
	PaletteGesture(asked) => handle_palette_gesture(model, asked)
	PaletteHistory(way) => apply_palette_history(model, way)
	ColorSettled(seq) =>
		if seq == model.settle_seq {
			({ ..model, history: model.history.settled() }, Tea.none())
		} else {
			(model, Tea.none())
		}
	ControlsTreeChanged(controls_tree) => ({ ..model, controls_tree }, Tea.none())
	ControlsActivate(category) => (State.show(model, category), Tea.cancel("export-tick"))
	# Layout
	LayoutChanged(layout_sample) => ({ ..model, layout_sample }, Tea.none())
	# Feedback
	FeedbackChanged(feedback) => ({ ..model, feedback }, Tea.none())
	FeedbackStartExport => {
		seq = model.export_seq + 1
		(
			{ ..model, export_seq: seq, feedback: { ..model.feedback, export: Running(0) } },
			Tea.latest("export-tick", Clock.timer(400), |_| FeedbackExportTick(seq)),
		)
	}
	FeedbackStopExport => (
		{ ..model, export_seq: model.export_seq + 1, feedback: { ..model.feedback, export: Ready } },
		Tea.cancel("export-tick"),
	)
	FeedbackExportTick(seq) =>
		if seq == model.export_seq and Feedback.is_under_way(model.feedback.export) {
			next_export = Feedback.further(model.feedback.export)
			cmd = if (Feedback.is_under_way(next_export)) Tea.latest("export-tick", Clock.timer(400), |_| FeedbackExportTick(seq)) else Tea.none()
			({ ..model, feedback: { ..model.feedback, export: next_export } }, cmd)
		} else {
			(model, Tea.none())
		}
	FeedbackOpenNewPage => (
		{ ..model, feedback: { ..model.feedback, asks: NewPage, typed: "" } },
		Tea.focus("page-title"),
	)
	FeedbackAddPage => ({ ..model, feedback: Feedback.with_page(model.feedback) }, Tea.none())
	# Tokens
	TokenSearchChanged(token_search) => ({ ..model, token_search }, Tea.none())
	TokenSortChanged(token_sort) => ({ ..model, token_sort }, Tea.none())
	TokenSelected(selected_token) => ({ ..model, selected_token }, Tea.none())
	TokenCopy(only) => copy_token(model, only)
	TokenSizesChanged(token_sizes) => ({ ..model, token_sizes }, Tea.none())
}

save_key : Str, Str -> Tea.Cmd(State.Msg)
save_key = |key, value| Tea.exec(Storage.local_set({ key, value }))

save_palette : State.Model -> Tea.Cmd(State.Msg)
save_palette = |model| save_key("palette", Palette.to_text({ colors: model.colors, others: model.other_lines }))

## Every change goes through this, so that Undo can take it back. `says` replaces
## what was said about the last one.
record_palette : State.Model, { what : Str, key : U64, says : Str }, Palette.Colors -> (State.Model, Bool)
record_palette = |model, { what, key, says }, after|
	if after == model.colors {
		(model, Bool.False)
	} else {
		(
			{
				..model,
				history: model.history.add({ what, key, colors: model.colors }),
				colors: after,
				said: says,
				palette_order: model.palette_order + 1,
			},
			Bool.True,
		)
	}

scroll_to_color : U64 -> Tea.Cmd(State.Msg)
scroll_to_color = |key| Tea.exec(ScrollIntoView("palette-row-${key.to_str()}", { block: Nearest, inline: Nearest, behavior: Instant }))

add_color : State.Model, State.Chosen -> (State.Model, Tea.Cmd(State.Msg))
add_color = |model, only| {
	like = Collections.find_color(model.colors, only).map_ok(|{ rgb, .. }| rgb) ?? 0x0A84FF
	{ colors, key } = Palette.added(model.colors, like)
	(next, changed) = record_palette(model, { what: "Add Colour", key, says: "" }, colors)
	if changed {
		({ ..next, selected_color: One(key) }, Tea.batch([save_palette(next), scroll_to_color(key)]))
	} else {
		(next, Tea.none())
	}
}

rename_color : State.Model, State.Chosen, Str -> (State.Model, Tea.Cmd(State.Msg))
rename_color = |model, only, name| match only {
	One(key) => {
		(next, changed) = record_palette(model, { what: "Rename Colour", key, says: "" }, Palette.renamed(model.colors, key, name))
		(next, if (changed) save_palette(next) else Tea.none())
	}
	NotOne => (model, Tea.none())
}

recolour_color : State.Model, State.Chosen, U32 -> (State.Model, Tea.Cmd(State.Msg))
recolour_color = |model, only, rgb| match only {
	One(key) => {
		(next, changed) = record_palette(model, { what: "Change Colour", key, says: "" }, Palette.recoloured(model.colors, key, rgb))
		if changed {
			seq = next.settle_seq + 1
			(
				{ ..next, settle_seq: seq },
				Tea.batch([save_palette(next), Tea.latest("color-settle", Clock.timer(700), |_| ColorSettled(seq))]),
			)
		} else {
			(next, Tea.none())
		}
	}
	NotOne => (model, Tea.none())
}

delete_color : State.Model, State.Chosen -> (State.Model, Tea.Cmd(State.Msg))
delete_color = |model, only| match only {
	One(key) => {
		name = Collections.find_color(model.colors, only).map_ok(|c| c.name) ?? ""
		left = model.colors.drop_if(|held| held.key == key)
		selected_color = Collections.neighbour_key(model.colors, key)
		(next, changed) = record_palette(model, { what: "Delete Colour", key, says: "Deleted ${name}, ${left.len().to_str()} left." }, left)
		if changed {
			({ ..next, selected_color }, save_palette(next))
		} else {
			(next, Tea.none())
		}
	}
	NotOne => (model, Tea.none())
}

copy_color : State.Model, State.Chosen -> (State.Model, Tea.Cmd(State.Msg))
copy_color = |model, only| match Collections.find_color(model.colors, only) {
	Ok({ rgb, .. }) => {
		text = Palette.web(rgb)
		(model, Tea.send(Clipboard.copy_text(text), |answer| Copied(text, answer)))
	}
	Err(_) => (model, Tea.none())
}

copy_token : State.Model, State.Chosen -> (State.Model, Tea.Cmd(State.Msg))
copy_token = |model, only| match only {
	One(key) => match model.token_rows.find_first(|held| held.key == key) {
		Ok({ row: Item({ name, .. }), .. }) => (model, Tea.send(Clipboard.copy_text(name), |answer| Copied(name, answer)))
		_ => (model, Tea.none())
	}
	NotOne => (model, Tea.none())
}

move_color_by : State.Model, State.Chosen, State.MoveWay -> (State.Model, Tea.Cmd(State.Msg))
move_color_by = |model, only, way| match only {
	One(key) => match Collections.moved_by_one(model.colors, key, way) {
		Ok(after) => {
			(next, changed) = record_palette(model, { what: "Move Colour", key, says: "" }, after)
			if changed {
				(next, Tea.batch([save_palette(next), scroll_to_color(key)]))
			} else {
				(next, Tea.none())
			}
		}
		Err(Nowhere) => (model, Tea.none())
	}
	NotOne => (model, Tea.none())
}

handle_palette_gesture : State.Model, Look.AskedGesture -> (State.Model, Tea.Cmd(State.Msg))
handle_palette_gesture = |model, { number, order, gesture }| {
	answer_at = |place| "${number.to_str()} ${place.to_str()}"
	answer_none = number.to_str()
	key_at = |place| model.colors.get(place).map_ok(|held| held.key)
	select_place = |place| match key_at(place) {
		Ok(key) => ({ ..model, selected_color: One(key), palette_answer: answer_at(place) }, Tea.none())
		Err(_) => ({ ..model, palette_answer: answer_none }, Tea.none())
	}
	if order != model.palette_order {
		({ ..model, palette_answer: answer_none }, Tea.none())
	} else {
		match gesture {
			Only(place) | Extend(place) | Activate(At(place)) => select_place(place)
			Toggle(place) | ToggleAlone(place) => match key_at(place) {
				Ok(key) => {
					selected_color = if (model.selected_color == One(key)) NotOne else One(key)
					({ ..model, selected_color, palette_answer: answer_at(place) }, Tea.none())
				}
				Err(_) => ({ ..model, palette_answer: answer_none }, Tea.none())
			}
			ToggleFocus => ({ ..model, palette_answer: answer_none }, Tea.none())
			Drag({ to, .. }) => select_place(to)
			Everything => ({ ..model, palette_answer: answer_none }, Tea.none())
			Nothing => ({ ..model, selected_color: NotOne, palette_answer: answer_none }, Tea.none())
			Step({ by, .. }) =>
				if model.colors.is_empty() {
					({ ..model, selected_color: NotOne, palette_answer: answer_none }, Tea.none())
				} else {
					cur = match model.selected_color {
						One(key) => Collections.index_of(model.colors, key) ?? 0
						NotOne => 0
					}
					last = (model.colors.len() - 1).to_i64_wrap()
					next_idx = (cur.to_i64_wrap() + by).max(0).min(last).to_u64_wrap()
					select_place(next_idx)
				}
			Activate(Focus) => ({ ..model, palette_answer: answer_none }, Tea.none())
			Show => {
				palette_answer = match model.selected_color {
					One(key) => Collections.index_of(model.colors, key).map_ok(answer_at) ?? answer_none
					NotOne => answer_none
				}
				({ ..model, palette_answer }, Tea.none())
			}
			Menu(place) => {
				target = key_at(place).map_ok(|key| One(key)) ?? NotOne
				({ ..model, palette_menu_target: target, palette_menu_asked: model.palette_menu_asked + 1, palette_answer: answer_none }, Tea.none())
			}
			Lift(place) => {
				lifted = key_at(place).map_ok(|key| Lifted(key)) ?? None
				({ ..model, palette_lifted: lifted, palette_answer: answer_none }, Tea.none())
			}
			Drop(dest) => match model.palette_lifted {
				None => ({ ..model, palette_answer: answer_none }, Tea.none())
				Lifted(key) => {
					after = Collections.moved_to_gap(model.colors, key, dest)
					(next, changed) = record_palette({ ..model, palette_lifted: None }, { what: "Move Colour", key, says: "" }, after)
					palette_answer = Collections.index_of(next.colors, key).map_ok(answer_at) ?? answer_none
					if changed {
						({ ..next, palette_answer }, Tea.batch([save_palette(next), scroll_to_color(key)]))
					} else {
						({ ..next, palette_answer }, Tea.none())
					}
				}
			}
		}
	}
}

apply_palette_history : State.Model, State.HistoryWay -> (State.Model, Tea.Cmd(State.Msg))
apply_palette_history = |model, way| {
	step = if (way == Undo) model.history.undone(model.colors) else model.history.redone(model.colors)
	match step {
		Ok({ history, colors, key }) => {
			selected_color = if (colors.any(|held| held.key == key)) One(key) else model.selected_color
			next = {
				..model,
				history,
				colors,
				said: "",
				selected_color,
				palette_order: model.palette_order + 1,
				settle_seq: model.settle_seq + 1,
			}
			cmds = [Tea.cancel("color-settle"), save_palette(next)]
			with_scroll = if (colors.any(|held| held.key == key)) cmds.append(scroll_to_color(key)) else cmds
			(next, Tea.batch(with_scroll))
		}
		Err(Nothing) => (model, Tea.none())
	}
}

view : State.Model -> Tea.View(State.Msg)
view = |model| {
	theme = Theme.named(model.theme)
	main_window = Tea.keyed(
		"gallery",
		Ui.window(
			{
				title: AppTitle,
				subtitle: Catalog.about(model.category).title,
				startup: { size: Size({ width: 1180, height: 760 }) },
				frame: Remember("gallery"),
				min_size: Constrained({ width: Points(900), height: Points(600) }),
				appearance: Ui.WindowAppearance.{ scheme: model.scheme, background: theme.window },
				status_bar: StatusBar(in_design(model, status_bar(model, theme))),
				close: Handle(|_| Quit),
			},
			in_design(
				model,
				Ui.panes(
					{
						sidebar: Pane({ width: Between({ min: 190, max: 300 }), background: theme.sidebar }, sidebar(model, theme)),
						inspector: Pane({ width: Between({ min: 220, max: 340 }) }, inspector(model, theme)),
						remember: Remember("gallery"),
					},
					content(model, theme),
				),
			),
		),
	)
	Ui.windows(
		[main_window]
			.concat(if (model.is_preview_open) [Appearance.window(model)] else [])
			.append(menus(model)),
	)
}

## All texts and controls of a part in the design of the theme.
in_design : State.Model, Ui.View(State.Msg) -> Ui.View(State.Msg)
in_design = |model, part| Ui.font({ design: Theme.named(model.theme).design }, part)

## The categories that answer the search, with the controls that do under each.
## The app keeps which one is chosen, so there is always one.
sidebar : State.Model, Theme -> Ui.View(State.Msg)
sidebar = |model, theme| {
	found = Catalog.search(model.search)
	if found.is_empty() {
		Ui.vstack({ padding: All(16), width: Fill }, [Ui.text("No control matches “${model.search.trim()}”.", { ..theme.type.quiet, overflow: Wrap, width: Fill })])
	} else {
		Ui.list(
			{ label: "Categories", style: SourceList, tint: theme.rows.tint, selection_shape: theme.rows.selection, min_row_height: theme.rows.least_height, focus_name: Named("categories"), width: Fill, height: Fill },
			found.map(
				|{ entry, matching }| Tea.keyed(
					entry.title,
					Ui.row(
						{
							selected: if (entry.category == model.category) Selected else Unselected,
							on_select: Handled(ShowCategory(entry.category)),
						},
						[
							Ui.image(Catalog.about(entry.category).symbol, { color: theme.at(Catalog.place(entry.category)).palette.symbol }),
							Ui.text(entry.title, {}),
							Ui.text(Str.join_with(matching, ", "), { ..theme.rows.type.quiet, style: Caption1 }),
						],
					),
				),
			),
		)
	}
}

## The samples of the category under the toolbar. Only those of the shown one are there.
content : State.Model, Theme -> Ui.View(State.Msg)
content = |model, theme| Ui.box(
	theme.desk,
	Ui.vstack(
		{ align: Fill, width: Fill, height: Fill, spacing: 0 },
		[
			toolbar(model),
			match model.category {
				Appearance => Appearance.view(model)
				Buttons => Buttons.view(model)
				Selection => Selection.view(model)
				Inputs => Inputs.view(model)
				Collections => Samples.tool_page(model, Whole, Collections.view(model))
				Layout => Layout.view(model)
				Feedback => Feedback.view(model)
				Tokens => Samples.tool_page(model, Flowing, Tokens.view(model))
			},
		],
	),
)

toolbar : State.Model -> Ui.View(State.Msg)
toolbar = |model| Ui.toolbar(
	{},
	[
		Ui.toolbar_toggle_sidebar(),
		Ui.toolbar_sidebar_separator(),
		Ui.toolbar_flexible_space(),
		Ui.toolbar_menu("Theme", { key: "theme", icon: Symbol("paintbrush"), items: themes(model) }),
		Ui.toolbar_menu("Appearance", { key: "appearance", icon: Symbol("circle.lefthalf.filled"), items: schemes(model) }),
		Ui.toolbar_search(
			model.search,
			{
				label: "Search controls",
				placeholder: "Control or builder",
				on_input: |typed| SearchChanged(typed),
				on_submit: Handled(SearchSubmitted),
			},
		),
		Ui.toolbar_inspector_separator(),
		Ui.toolbar_toggle_inspector(),
	],
)

## The View menu and the toolbar have the same choices.
themes : State.Model -> List(Ui.View(State.Msg))
themes = |model| Theme.names.map(
	|name| Ui.menu_toggle(Theme.word(name), { checked: model.theme == name, on_toggle: |_| ThemeChanged(name) }),
)

schemes : State.Model -> List(Ui.View(State.Msg))
schemes = |model| [("System", FollowSystem), ("Light", Light), ("Dark", Dark)].map(
	|(title, scheme)| Ui.menu_toggle(title, { checked: model.scheme == scheme, on_toggle: |_| SchemeChanged(scheme) }),
)

## The commands of the palette are here too, for the keyboard and for VoiceOver.
menus : State.Model -> Ui.View(State.Msg)
menus = |model| Ui.menu_bar(
	{ view: [Ui.menu("Theme", themes(model)), Ui.menu("Appearance", schemes(model))] },
	[
		Ui.menu("Palette", Collections.commands(model, model.selected_color)),
		Ui.menu(
			"Category",
			Catalog.entries.map_with_index(
				|{ category, title, .. }, index| Ui.menu_toggle(
					title,
					{
						checked: model.category == category,
						on_toggle: |_| ShowCategory(category),
						key: Key(Ui.command_key((index + 1).to_str())),
					},
				),
			),
		),
	],
)

## When to use each control of the category. The setting above turns its samples off, to
## see how a control looks when it can't be used.
inspector : State.Model, Theme -> Ui.View(State.Msg)
inspector = |model, theme| Ui.vstack(
	{ align: Fill, width: Fill, height: Fill, spacing: 16, padding: All(16) },
	[
		Samples.setting(theme, "Samples enabled", { checked: model.are_samples_on, enabled: Catalog.has_samples(model.category), on_change: |on| SamplesToggled(on) }),
		Ui.divider(),
		Ui.scroll(
			{ width: Fill, height: Fill },
			Ui.vstack(
				{ align: Fill, width: Fill, spacing: 14 },
				Catalog.about(model.category).controls.map(
					|{ name, builder, use }| Tea.keyed(
						builder,
						Ui.vstack(
							{ align: Fill, width: Fill, spacing: 2 },
							[
								Ui.text(name, theme.type.name),
								Ui.text("Ui.${builder}", theme.type.code),
								Ui.text(use, { ..theme.type.body, overflow: Wrap, width: Fill }),
							],
						),
					),
				),
			),
		),
	],
)

status_bar : State.Model, Theme -> Ui.View(State.Msg)
status_bar = |model, theme| {
	quiet = theme.type.caption
	count_text = match Catalog.about(model.category).controls.len() {
		1 => "1 control"
		many => "${many.to_str()} controls"
	}
	shown = match model.scheme {
		FollowSystem => "Light or dark as the system"
		Light => "Light"
		Dark => "Dark"
	}
	scheme_text = if (model.theme == System) shown else "${Theme.word(model.theme)}. ${shown}"
	Ui.hstack(
		{ width: Fill },
		[
			Ui.text(count_text, quiet),
			Ui.spacer(),
			Ui.text(scheme_text, quiet),
		],
	)
}
