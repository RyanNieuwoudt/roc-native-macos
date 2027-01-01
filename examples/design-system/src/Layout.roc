import pf.Tea
import pf.TeaUi as Ui
import Samples
import State
import Theme

## The containers, each around something that it suits.
Layout := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| {
		sample = model.layout_sample
		enabled = model.are_samples_on
		Samples.page(
			model,
			[
				|theme| Samples.group(theme, 0, "Panes to divide", |own| [panes(own)]),
				|theme| Samples.group(theme, 1, "Up to the edges of a panel", |own| [edges(own, sample, enabled)]),
				|theme| Samples.columns(theme, [[Samples.group(theme, 2, "Settings", |own| [settings(own, sample, enabled)])], [Samples.group(theme, 3, "Pages of the same kind", |own| [pages(own, sample)])]]),
				|theme| Samples.group(theme, 4, "What fits in the window", |own| [flow(own), swatches(own)]),
				|theme| Samples.group(theme, 5, "Panels", |own| [panels(own)]),
				|theme| Samples.group(theme, 6, "Larger than its space", |own| [drawing(own)]),
			],
		)
	}

	## Drag the line between the panes. Neither gets narrower than its content needs.
	panes : Theme -> Ui.View(State.Msg)
	panes = |theme| Ui.split(
		{ divider_tint: theme.divider, opening_primary: 180, min_primary: 120, min_secondary: 200, height: Fixed(120), remember: Remember("sample-panes") },
		{
			primary: Ui.vstack({ padding: All(12), align: Leading }, ["Cover", "Contents", "Harbour map"].map(|title| Samples.label(theme, title))),
			secondary: Ui.vstack({ padding: All(12), align: Fill, width: Fill }, [Ui.text("Cover", theme.type.subheading), Ui.text("The first page has the title and a picture of the harbour.", theme.type.note)]),
		},
	)

	## Each panel draws the only frame. What is in it reaches the edges, and the panel's
	## colour shows behind it.
	edges : Theme, State.LayoutSample, Bool -> Ui.View(State.Msg)
	edges = |theme, sample, enabled| {
		panel = |content| Ui.box(theme.panel(), content)
		parts = [{ title: "Cover", pages: "1" }, { title: "Contents", pages: "2" }, { title: "Harbour map", pages: "4 and 5" }, { title: "Tide tables", pages: "6 to 11" }]
		Ui.hstack(
			{ spacing: 12, distribution: FillEqually, width: Fill },
			[
				panel(
					Ui.list(
						{ label: "Parts", style: FullWidth, grid: { rows: Solid }, min_row_height: 34, tint: Tinted(theme.palette.brand_bezel), border: NoBorder, background: Clear, width: Fill, height: Fixed(136) },
						parts.map(
							|{ title, pages: page_nums }| Tea.keyed(
								title,
								Ui.row(
									{
										selected: if (sample.part == title) Selected else Unselected,
										on_select: Handled(LayoutChanged({ ..sample, part: title })),
									},
									[Ui.text(title, {}), Ui.spacer(), Ui.text(page_nums, { ..theme.rows.type.quiet, digits: Monospaced })],
								),
							),
						),
					),
				),
				panel(
					Ui.vstack(
						{ padding: Each({ top: 6, leading: 7, bottom: 6, trailing: 7 }), width: Fill },
						[
							Ui.text_area(
								sample.remark,
								{ label: "Remarks", size: theme.control.size, color: theme.type.body.color, on_input: |remark| LayoutChanged({ ..sample, remark }), enabled, border: NoBorder, background: Clear, tint: theme.control.tint, width: Fill, height: Fixed(124) },
							),
						],
					),
				),
			],
		)
	}

	settings : Theme, State.LayoutSample, Bool -> Ui.View(State.Msg)
	settings = |theme, sample, enabled| Ui.vstack(
		{ align: Leading, spacing: theme.space.parts },
		[
			# The labels end on one line, and the controls start on the next.
			Ui.form_grid(
				{ row_spacing: theme.space.details },
				[
					Ui.form_row([
						Samples.control_label(theme, enabled, "Direction"),
						Ui.radio_group(
							if (sample.is_landscape) "Landscape" else "Portrait",
							{ label: "Direction", size: theme.control.size, tint: theme.control.bezel, choices: Ui.choices(["Portrait", "Landscape"]), direction: Horizontal, on_change: |key| LayoutChanged({ ..sample, is_landscape: key == "Landscape" }), enabled },
						),
					]),
					Ui.form_row([Samples.control_label(theme, enabled, "Size"), Samples.beside(enabled, if (sample.is_landscape) "297 × 210 mm" else "210 × 297 mm", theme.type.quiet)]),
				],
			),
			# What it holds is made when it opens.
			Ui.disclosure(
				{ title: "For the printer", size: theme.control.size, tint: theme.control.tint, expanded: sample.is_open, on_toggle: |is_open| LayoutChanged({ ..sample, is_open }), enabled },
				|| Ui.vstack({ padding: Each({ leading: 20 }) }, [Ui.checkbox("Let pictures run over the edge", { size: theme.control.size, tint: theme.control.bezel, checked: sample.has_bleed, on_change: |has_bleed| LayoutChanged({ ..sample, has_bleed }), enabled })]),
			),
		],
	)

	pages : Theme, State.LayoutSample -> Ui.View(State.Msg)
	pages = |theme, sample| Ui.tabs(
		sample.page,
		{
			label: "Parts of the document",
			size: theme.control.size,
			tint: theme.control.bezel,
			choices: Ui.choices(["Page", "Text", "Export"]),
			on_change: |page| LayoutChanged({ ..sample, page }),
			page: |key| Ui.text(
				match key {
					"Text" => "Body text has 11 points, and 14 from line to line."
					"Export" => "A document for the web has pictures of 144 dots per inch."
					_ => "The margins are 18 mm wide on each side."
				},
				theme.type.note,
			),
		},
	)

	## The words continue on the next line.
	flow : Theme -> Ui.View(State.Msg)
	flow = |theme| Ui.wrap(
		{ spacing_x: theme.space.controls, spacing_y: theme.space.controls, line_align: Center },
		["Brand", "Poster", "Print", "Website", "Photography", "Typography", "Wayfinding", "Exhibition", "Packaging"].map(
			|tag| Ui.box(theme.tag, Samples.label(theme, tag)),
		),
	)

	## As many columns as fit, all of the same width.
	swatches : Theme -> Ui.View(State.Msg)
	swatches = |theme| Ui.grid(
		{ columns: AutoFill({ min_width: 110 }) },
		[("Red", Red), ("Orange", Orange), ("Yellow", Yellow), ("Green", Green), ("Teal", Teal), ("Blue", Blue), ("Purple", Purple), ("Pink", Pink)].map(
			|(title, fill)| Ui.vstack({ spacing: 4, align: Fill, width: Fill }, [Ui.box({ radius: theme.card.radius, fill: Solid(fill), width: Fill, height: Fixed(32) }, Ui.empty()), Ui.text(title, theme.type.caption)]),
		),
	)

	## Most panels need no more than a fill and a line. A shadow lifts one off the page,
	## a line on one side marks it, and a gradient or a material sets it apart.
	panels : Theme -> Ui.View(State.Msg)
	panels = |theme| {
		radius = theme.card.radius
		panel = |look, title, use| Ui.box(
			{ ..look, width: Fill, height: Fixed(84) },
			Ui.vstack({ spacing: 2, width: Fill }, [Ui.text(title, theme.type.name), Ui.text(use, { ..theme.type.body, overflow: Wrap, width: Fill })]),
		)
		Ui.vstack(
			{ spacing: theme.space.groups, align: Fill, width: Fill },
			[
				Ui.grid(
					# A shadow takes no room, so the space between the panels leaves it some.
					{ columns: AutoFill({ min_width: 170 }), spacing_x: 16, spacing_y: 16 },
					[
						panel({ radius, fill: Solid(theme.palette.raised), shadow: DropShadow({ blur: 10, down: 3 }) }, "Raised", "A card that can be picked up."),
						panel({ radius, fill: Solid(theme.palette.raised), border: Sides({ colors: All(Orange), widths: { leading: 4 } }) }, "Marked", "A note to read first."),
						panel({ radius, fill: Gradient({ colors: [Adaptive({ light: 0xd8ecff, dark: 0x123a5c }), Adaptive({ light: 0xf1e4ff, dark: 0x3c2358 })], direction: ToBottomTrailing }) }, "Coloured", "A welcome, once in a window."),
						panel({ radius, fill: Solid(theme.palette.raised), border: Line({ color: theme.palette.line, width: 1 }), opacity: 0.5 }, "Faded", "A draft that is not in use."),
						panel({ fill: Clear, radius: 0, border: Sides({ colors: All(theme.palette.line), widths: { top: 1, bottom: 1 } }) }, "Ruled", "One part of a longer page."),
					],
				),
				# The material blurs the colours that it stands on.
				Ui.overlay(
					{ horizontal: Trailing, vertical: Center },
					Ui.box({ radius, fill: Gradient({ colors: [Teal, Indigo, Pink], direction: ToTrailing }), width: Fill, height: Fixed(96) }, Ui.empty()),
					Ui.box({ radius, fill: Material(Popover), shadow: DropShadow({}) }, Ui.text("A caption over a picture", theme.type.body)),
				),
			],
		)
	}

	## The sheet is wider and higher than the area that shows it.
	drawing : Theme -> Ui.View(State.Msg)
	drawing = |theme| {
		square = |row, column| Ui.box(
			{ fill: Solid(if ((row + column) % 2 == 0) theme.palette.board.one else theme.palette.board.other), radius: 0, padding: All(8), width: Fixed(120), height: Fixed(60) },
			Ui.text("${column.to_str()}, ${row.to_str()}", { ..theme.type.caption, color: Label }),
		)
		places : List(U64)
		places = [1, 2, 3, 4, 5, 6, 7, 8]
		Ui.scroll(
			{ axis: Both, height: Fixed(180), width: Fill },
			Ui.vstack({ spacing: 0 }, places.map(|row| Ui.hstack({ spacing: 0 }, places.map(|column| square(row, column))))),
		)
	}
}
