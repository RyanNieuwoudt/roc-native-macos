import pf.TeaUi as Ui
import Samples
import State
import Theme

## The settings of a drawing, each with the control that suits it.
Selection := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| {
		sample = model.selection
		enabled = model.are_samples_on
		Samples.page(
			model,
			[
				|theme| Samples.columns(
					theme,
					[
						[
							Samples.group(theme, 0, "On or off", |own| [switches(own, sample, enabled)]),
							Samples.group(theme, 1, "A value in a range", |own| [ranges(own, sample, enabled)]),
						],
						[
							Samples.group(theme, 2, "One of several", |own| [choices(own, sample, enabled)]),
							Samples.group(theme, 3, "How much there is", |own| [levels(own, sample, enabled)]),
							Samples.group(theme, 4, "A colour of the app’s own", |own| [tinted(own, sample, enabled)]),
						],
					],
				),
			],
		)
	}

	## The first checkbox stands for the three below it. It shows a dash while only
	## some of them are on.
	switches : Theme, State.SelectionSample, Bool -> Ui.View(State.Msg)
	switches = |theme, sample, enabled| {
		part = |title, checked, set| Ui.checkbox(title, { size: theme.control.size, tint: theme.control.bezel, checked, on_change: |on| SelectionChanged(set(sample, on)), enabled })
		Ui.vstack(
			{ spacing: theme.space.lines, align: Leading },
			[
				Ui.aggregate_checkbox(
					"Helpers on the canvas",
					{
						size: theme.control.size,
						tint: theme.control.bezel,
						state: Ui.check_state([sample.grid, sample.guides, sample.rulers]),
						on_change: |on| SelectionChanged({ ..sample, grid: on, guides: on, rulers: on }),
						enabled,
					},
				),
				Ui.vstack(
					{ spacing: theme.space.lines, align: Leading, padding: Each({ top: 0, leading: 20, bottom: 0, trailing: 0 }) },
					[
						part("Grid", sample.grid, |held, grid| { ..held, grid }),
						part("Guides", sample.guides, |held, guides| { ..held, guides }),
						part("Rulers", sample.rulers, |held, rulers| { ..held, rulers }),
					],
				),
				Ui.hstack({ align: FirstBaseline }, [Samples.control_label(theme, enabled, "Snap to the grid"), Ui.toggle_switch("Snap to the grid", { size: theme.control.size, checked: sample.snaps, on_change: |snaps| SelectionChanged({ ..sample, snaps }), enabled })]),
			],
		)
	}

	choices : Theme, State.SelectionSample, Bool -> Ui.View(State.Msg)
	choices = |theme, sample, enabled| Ui.form_grid(
		{ row_spacing: theme.space.rows },
		[
			Ui.form_row([
				Samples.control_label(theme, enabled, "Align"),
				Ui.radio_group(sample.align, { label: "Align", size: theme.control.size, tint: theme.control.bezel, choices: Ui.choices(["Leading", "Centre", "Trailing"]), direction: Horizontal, on_change: |align| SelectionChanged({ ..sample, align }), enabled }),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "View"),
				Ui.segmented(sample.view, { label: "View", size: theme.control.size, tint: theme.control.bezel, choices: Ui.choices(["Canvas", "Outline", "Preview"]), on_change: |shown| SelectionChanged({ ..sample, view: shown }), enabled }),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "Units"),
				Ui.dropdown(sample.unit, { label: "Units", size: theme.control.size, bezel: theme.control.menu, choices: Ui.choices(["Points", "Pixels", "Millimetres", "Inches"]), on_change: |unit| SelectionChanged({ ..sample, unit }), enabled }),
			]),
		],
	)

	## Only what is on has the colour, and the titles stay as they are. A dropdown
	## without a bezel has it on its title and its arrows.
	tinted : Theme, State.SelectionSample, Bool -> Ui.View(State.Msg)
	tinted = |theme, sample, enabled| {
		size = theme.control.size
		tint = Tinted(theme.palette.brand_bezel)
		Ui.form_grid(
			{ row_spacing: theme.space.rows },
			[
				Ui.form_row([
					Samples.control_label(theme, enabled, "Paper"),
					Ui.radio_group(sample.paper, { label: "Paper", choices: Ui.choices(["A4", "Letter"]), direction: Horizontal, on_change: |paper| SelectionChanged({ ..sample, paper }), size, tint, enabled }),
				]),
				Ui.form_row([
					Samples.control_label(theme, enabled, "Tray"),
					Ui.dropdown(sample.tray, { label: "Tray", choices: Ui.choices(["Upper tray", "Lower tray"]), on_change: |tray| SelectionChanged({ ..sample, tray }), bezel: Borderless, size, tint: Tinted(theme.palette.brand), enabled }),
				]),
				Ui.form_row([
					Samples.control_label(theme, enabled, "Options"),
					Ui.checkbox("Print a proof", { checked: sample.proof, on_change: |proof| SelectionChanged({ ..sample, proof }), size, tint, enabled }),
				]),
			],
		)
	}

	## The marks of the second slider are the only values that it takes.
	ranges : Theme, State.SelectionSample, Bool -> Ui.View(State.Msg)
	ranges = |theme, sample, enabled| Ui.form_grid(
		{ columns: [Trailing, Fill, Trailing], row_spacing: theme.space.rows, width: Fill },
		[
			Ui.form_row([
				Samples.control_label(theme, enabled, "Opacity"),
				Ui.slider(sample.opacity, { label: "Opacity", size: theme.control.size, tint: theme.control.tint, range: { min: 0, max: 100 }, spoken: percent(sample.opacity), on_input: |opacity| SelectionChanged({ ..sample, opacity }), enabled, width: Fill }),
				Samples.beside(enabled, percent(sample.opacity), theme.type.number),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "Zoom"),
				Ui.slider(sample.zoom, { label: "Zoom", size: theme.control.size, tint: theme.control.tint, range: { min: 50, max: 250 }, ticks: StopAtTicks(5), spoken: percent(sample.zoom), on_input: |zoom| SelectionChanged({ ..sample, zoom }), enabled, width: Fill }),
				Samples.beside(enabled, percent(sample.zoom), theme.type.number),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "Copies"),
				Ui.hstack({ width: Fill, spacing: theme.space.controls }, [Ui.stepper(sample.copies, { label: "Copies", size: theme.control.size, range: { min: 1, max: 9 }, on_change: |copies| SelectionChanged({ ..sample, copies }), enabled }), Samples.beside(enabled, sample.copies.to_str(), theme.type.number), Ui.spacer()]),
				Ui.empty(),
			]),
		],
	)

	## The first two follow the number of copies. A person can set the stars.
	levels : Theme, State.SelectionSample, Bool -> Ui.View(State.Msg)
	levels = |theme, sample, enabled| Ui.form_grid(
		{ columns: [Trailing, Fill], row_spacing: theme.space.rows, width: Fill },
		[
			Ui.form_row([
				Samples.control_label(theme, enabled, "Ink for the copies"),
				Ui.level_indicator(sample.copies, { label: "Ink for the copies", size: theme.control.size, tint: theme.control.tint, range: { min: 0, max: 9 }, warning: From(6), critical: From(8), enabled, width: Fill }),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "Sheets in the tray"),
				Ui.level_indicator(9 - sample.copies, { label: "Sheets in the tray", size: theme.control.size, tint: theme.control.tint, range: { min: 0, max: 9 }, style: DiscreteCapacity, enabled, width: Fill }),
			]),
			Ui.form_row([
				Samples.control_label(theme, enabled, "Rating"),
				Ui.level_indicator(sample.stars, { label: "Rating", size: theme.control.size, tint: theme.control.tint, range: { min: 0, max: 5 }, style: Rating, on_change: Handled(|stars| SelectionChanged({ ..sample, stars })), enabled }),
			]),
		],
	)
}

percent : I64 -> Str
percent = |value| "${value.to_str()}%"
