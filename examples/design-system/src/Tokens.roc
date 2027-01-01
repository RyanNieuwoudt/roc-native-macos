import logic.Tokens as TokenRows
import pf.Tea
import pf.TeaUi as Ui
import Samples
import State
import Theme

## The colours and text styles that the system has, in a table that a person can
## search and sort, the designs of its font and the looks of a symbol, and the four
## sizes of a control side by side.
Tokens := [].{

	## The names of `Ui.Color` and `Ui.TextStyle`, with what each is for.
	tokens : List(TokenRows.Token(State.LookKind))
	tokens = [
		color("Label", "Text and symbols", Label),
		color("SecondaryLabel", "Text that explains other text", SecondaryLabel),
		color("TertiaryLabel", "Text that is dimmed", TertiaryLabel),
		color("QuaternaryLabel", "Marks behind text", QuaternaryLabel),
		color("PlaceholderText", "The hint in an empty field", PlaceholderText),
		color("Accent", "What the person’s own accent colour marks", Accent),
		color("Link", "Text that opens something", Link),
		color("Separator", "Lines between areas", Separator),
		color("WindowBackground", "The back of a window", WindowBackground),
		color("ControlBackground", "The back of a list or a group", ControlBackground),
		color("UnderPageBackground", "What lies behind a document", UnderPageBackground),
		color("TextBackground", "The back of text that can be edited", TextBackground),
		color("SelectedContentBackground", "The back of a selected row", SelectedContentBackground),
		color("Red", "Errors, and what deletes something", Red),
		color("Orange", "Warnings", Orange),
		color("Yellow", "Something to look at", Yellow),
		color("Green", "Success, and what is on", Green),
		color("Mint", "Tells one series from another", Mint),
		color("Teal", "Tells one series from another", Teal),
		color("Cyan", "Tells one series from another", Cyan),
		color("Blue", "Tells one series from another", Blue),
		color("Indigo", "Tells one series from another", Indigo),
		color("Purple", "Tells one series from another", Purple),
		color("Pink", "Tells one series from another", Pink),
		color("Brown", "Tells one series from another", Brown),
		color("Gray", "What is off or not known", Gray),
		style("LargeTitle", "The title of an empty or first window", LargeTitle),
		style("Title1", "The title of a page", Title1),
		style("Title2", "The title of a part of a page", Title2),
		style("Title3", "The title of a group", Title3),
		style("Headline", "The name of an item with text below it", Headline),
		style("Subheadline", "A line under a headline", Subheadline),
		style("Body", "Text to read", Body),
		style("Callout", "A remark beside the text", Callout),
		style("Footnote", "A note under the text", Footnote),
		style("Caption1", "The label of a picture or a chart", Caption1),
		style("Caption2", "The smallest label", Caption2),
	]

	rows : List({ key : U64, row : State.Token })
	rows = TokenRows.rows(tokens)

	view : State.Model -> Ui.View(State.Msg)
	view = |model| {
		theme = Theme.named(model.theme)
		Ui.vstack(
			{ spacing: theme.space.groups, align: Fill, width: Fill },
			[
				finder(model, theme),
				Samples.group(theme, 0, "The font and the symbols of the system", |own| [looks(own)]),
				Samples.group(theme, 1, "The four sizes of a control", |own| [sizes(own, model.token_sizes, model.are_samples_on)]),
			],
		)
	}

	## The search field and the table under it. The headings leave with their last
	## row, so the question says which sections have one.
	finder : State.Model, Theme -> Ui.View(State.Msg)
	finder = |model, theme| {
		question = TokenRows.question(model.token_rows, model.token_search, order_of(model.token_sort))
		shown = model.token_rows
			.keep_if(|{ row, .. }| TokenRows.is_shown(question, row))
			.sort_with(|a, b| TokenRows.place(question, a.row).order_relative_to(TokenRows.place(question, b.row)))
		Ui.vstack(
			{ align: Fill, width: Fill },
			[
				Ui.hstack(
					{},
					[
						Samples.field_on_ground(theme, |border| Ui.search_field(model.token_search, { label: "Search tokens", size: theme.control.size, tint: theme.control.tint, placeholder: "Name or use", on_input: |typed| TokenSearchChanged(typed), border, width: Fixed(260) })),
						if (question.present.is_empty()) Ui.text("No token matches “${model.token_search.trim()}”.", theme.type.quiet) else Ui.empty(),
						Ui.spacer(),
						Ui.status_text(model.said, { text: theme.type.said }),
					],
				),
				Ui.edit_command(Copy, { enabled: model.selected_token != NotOne, on_run: TokenCopy(model.selected_token) }),
				Samples.framed(
					theme,
					Ui.list(
						{
							label: "Tokens",
							selection_shape: theme.rows.selection,
							border: theme.rows.border,
							background: theme.rows.background,
							grid: theme.rows.grid,
							tint: theme.rows.tint,
							min_row_height: theme.rows.least_height,
							section_headers: Scrolling,
							columns: Columns([
								{ key: "name", heading: "Name", width: Points(190), sort: Sortable },
								{ key: "sample", heading: "Sample", width: Points(115) },
								{ key: "use", heading: "Use", width: Fill, min_width: 60, sort: Sortable },
							]),
							sort: model.token_sort,
							on_sort: Handled(|asked| TokenSortChanged(asked)),
							filter: model.token_search,
							on_deselect: Handled(TokenSelected(NotOne)),
							width: Fill,
							height: Fixed(320),
						},
						shown.map_with_index(|{ key, row }, idx| token_row(theme, key, idx, row, model.selected_token == One(key))),
					),
				),
			],
		)
	}

	## An item has a view for each column. The heading of a section has only the
	## first, because it spans them all.
	token_row : Theme, U64, U64, State.Token, Bool -> Ui.View(State.Msg)
	token_row = |theme, key, idx, row, is_selected| match row {
		Heading(section) => Tea.keyed(
			"h-${idx.to_str()}",
			Ui.row(
				{ kind: SectionHeader, selected: Unselected },
				[Ui.text(TokenRows.title(section), theme.rows.type.heading)],
			),
		)
		Item(token) => Tea.keyed(
			"t-${idx.to_str()}",
			Ui.row(
				{
					selected: if (is_selected) Selected else Unselected,
					on_select: Handled(TokenSelected(One(key))),
				},
				[
					Ui.text(token.name, {}),
					match token.look {
						Fill(fill) => Samples.swatch(theme, fill, { width: 64, height: 16 })
						Style(chosen) => Ui.text("Harbour", { style: chosen })
					},
					Ui.text(token.use, theme.rows.type.quiet),
				],
			),
		)
	}

	## The font in its four designs, with digits that keep still in a stopwatch, and
	## a symbol in each way to colour it and in some weights.
	looks : Theme -> Ui.View(State.Msg)
	looks = |theme| {
		designs = [("Proportional", Proportional), ("Rounded", Rounded), ("Serif", Serif), ("Monospaced", Monospaced)]
		row = |title, samples| Ui.form_row([Ui.vstack({ padding: Each({ top: 3 }) }, [Ui.text(title, theme.type.quiet)]), Ui.grid({ columns: AutoFill({ min_width: 112 }) }, samples)])
		symbol = |name, title, props| Ui.hstack({}, [Ui.image(name, { ..props, style: Title2 }), Samples.label(theme, title)])
		Ui.form_grid(
			{ columns: [Trailing, Fill], row_spacing: 8, column_spacing: 20, baseline: Unaligned, width: Fill },
			[
				row("Designs", designs.map(|(name, design)| Ui.text(name, { ..theme.type.sample, design }))),
				row("Still digits", designs.map(|(_, design)| Ui.text("01:11.47", { ..theme.type.sample, design, digits: Monospaced }))),
				row(
					"Colours",
					[
						("One colour", Ui.ImageProps.{ color: Orange }),
						("Shades", { color: Orange, rendering: Hierarchical }),
						("Two colours", { color: Label, rendering: TwoColors(Orange) }),
						("Its own", { rendering: Multicolor }),
					].map(|(title, props)| symbol("exclamationmark.triangle.fill", title, props)),
				),
				row(
					"Weights",
					[("Light", Light), ("Regular", Regular), ("Semibold", Semibold), ("Heavy", Heavy)].map(|(title, weight)| symbol("star", title, Ui.ImageProps.{ weight })),
				),
			],
		)
	}

	## The same five controls in each size, one size a column, which a narrow window has room for too.
	## They share one state, so a change in one column shows how the other sizes draw it.
	sizes : Theme, State.TokenSizeSample, Bool -> Ui.View(State.Msg)
	sizes = |theme, sample, enabled| {
		share = |is_shared| TokenSizesChanged({ ..sample, is_shared })
		wide_row = |control| Ui.form_row([("Mini", Mini), ("Small", Small), ("Regular", Regular), ("Large", Large)].map(|(title, size)| control(title, size)))
		row = |control| wide_row(|title, size| Ui.hstack({}, [control(title, size)]))
		Ui.form_grid(
			{ columns: [Fill, Fill, Fill, Fill], row_spacing: theme.space.rows, column_spacing: theme.space.controls, width: Fill },
			[
				row(|title, _| Samples.beside(enabled, title, theme.type.quiet)),
				row(|_, size| Ui.button("Advance", { bezel: theme.control.button, on_press: TokenSizesChanged({ ..sample, done: if (sample.done == 10) 0 else sample.done + 1 }), size, enabled })),
				wide_row(|title, size| Samples.field(theme, |border| Ui.text_field(sample.name, { label: "${title} name", on_input: |name| TokenSizesChanged({ ..sample, name }), size, border, enabled, width: Fill }))),
				row(|title, size| Ui.dropdown(sample.unit, { label: "${title} unit", choices: Ui.choices(["Points", "Pixels", "Percent"]), on_change: |unit| TokenSizesChanged({ ..sample, unit }), size, bezel: theme.control.menu, enabled })),
				row(
					|title, size| match theme.control.setting {
						Switch => Ui.toggle_switch("${title} shared", { checked: sample.is_shared, on_change: share, size, enabled })
						Checkbox => Ui.checkbox("${title} shared", { checked: sample.is_shared, on_change: share, size, enabled, tint: theme.control.bezel, title_display: Hidden })
					},
				),
				wide_row(|title, size| Samples.fading(enabled, { fill: Clear, radius: 0, padding: Zero, width: Fill }, Ui.progress_bar(Determinate({ completed: sample.done, total: 10 }), { label: "${title} progress", size, tint: theme.control.tint, width: Fill }))),
			],
		)
	}
}

color : Str, Str, Ui.Color -> TokenRows.Token(State.LookKind)
color = |name, use, fill| { section: Colors, name, use, look: Fill(fill) }

style : Str, Str, Ui.TextStyle -> TokenRows.Token(State.LookKind)
style = |name, use, chosen| { section: TextStyles, name, use, look: Style(chosen) }

order_of : Ui.ColumnSort -> TokenRows.Order
order_of = |sort| {
	column = |key| if (key == "name") Name else Use
	match sort {
		Unsorted => AsListed
		Ascending(key) => By(column(key), Ascending)
		Descending(key) => By(column(key), Descending)
	}
}
