import logic.Fields
import pf.TeaUi as Ui
import Samples
import State
import Theme

## The details of a project, with a field for each kind of text, date and time.
## The model holds them, so they are here again after a look at another category.
Inputs := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| Samples.page(
		model,
		[
			|theme| Samples.group(theme, 0, "One line", |own| [lines(own, model)]),
			|theme| Samples.group(theme, 1, "Several words or lines", |own| [longer(own, model)]),
			|theme| Samples.columns(
				theme,
				[
					[
						Samples.group(theme, 2, "Dates and times", |own| [dates(own, model)]),
						Samples.group(theme, 3, "In colours of the app’s own", |own| [plain(own, model)]),
					],
					[Samples.group(theme, 4, "A day in the calendar", |own| [calendar(own, model)])],
				],
			),
		],
	)

	## What is wrong stands beside the field, and changes as the person types.
	lines : Theme, State.Model -> Ui.View(State.Msg)
	lines = |theme, model| {
		project = model.project
		enabled = model.are_samples_on
		about_name = Fields.name_note(project.name)
		strength = Fields.strength(project.password)
		Ui.form_grid(
			{ columns: [Trailing, Fill, Leading], row_spacing: theme.space.rows, width: Fill },
			[
				Ui.form_row([
					Samples.control_label(theme, enabled, "Project name"),
					Samples.field(theme, |border| Ui.text_field(project.name, { label: "Project name", size: theme.control.size, border, tint: theme.control.tint, on_input: |name| ProjectChanged({ ..project, name }), enabled, width: Fill })),
					Ui.text(
						match about_name {
							Fine(text) => text
							Wrong(text) => text
						},
						match about_name {
							Fine(_) => theme.type.quiet
							Wrong(_) => { ..theme.type.quiet, color: theme.palette.danger }
						},
					),
				]),
				Ui.form_row([
					Samples.control_label(theme, enabled, "Password"),
					Samples.field(theme, |border| Ui.secure_field(project.password, { label: "Password", size: theme.control.size, border, tint: theme.control.tint, on_input: |password| ProjectChanged({ ..project, password }), enabled, width: Fill })),
					Ui.hstack(
						{},
						[
							Ui.level_indicator(strength, { label: "Strength of the password", size: theme.control.size, tint: theme.control.tint, range: { min: 0, max: 4 }, style: DiscreteCapacity, enabled, width: Fixed(80) }),
							Samples.beside(enabled, Fields.strength_name(strength), theme.type.quiet),
						],
					),
				]),
				Ui.form_row([
					Samples.control_label(theme, enabled, "Font"),
					Samples.field(theme, |border| Ui.combo_box(project.font, { label: "Font", size: theme.control.size, border, tint: theme.control.tint, suggestions: ["SF Pro", "SF Mono", "New York", "Avenir Next", "Georgia"], on_input: |font| ProjectChanged({ ..project, font }), enabled, width: Fill })),
					Ui.empty(),
				]),
			],
		)
	}

	## Without its bezel a field shows the box behind it, which gives it a colour, a
	## shape and room at its edges. Both colours have a form for light and for dark,
	## because AppKit draws the arrows for the appearance of the window.
	plain : Theme, State.Model -> Ui.View(State.Msg)
	plain = |theme, model| {
		project = model.project
		enabled = model.are_samples_on
		size = theme.control.size
		Ui.vstack(
			{ spacing: theme.space.controls, align: Fill, width: Fill },
			[
				Samples.plain_field(theme, |border| Ui.text_field(project.client, { label: "Client", placeholder: "Client", size, border, on_input: |client| ProjectChanged({ ..project, client }), enabled, width: Fill })),
				Samples.plain_field(theme, |border| Ui.combo_box(project.font, { label: "Font for the client", size, border, placeholder: "Font", suggestions: ["SF Pro", "New York", "Georgia"], on_input: |font| ProjectChanged({ ..project, font }), enabled, width: Fill })),
			],
		)
	}

	## A comma or Return ends a tag. One that is there already goes away.
	longer : Theme, State.Model -> Ui.View(State.Msg)
	longer = |theme, model| {
		project = model.project
		enabled = model.are_samples_on
		usual = ["Brand", "Poster", "Print", "Website"]
		Ui.form_grid(
			{ columns: [Trailing, Fill], row_spacing: theme.space.rows, width: Fill },
			[
				Ui.form_row([
					Samples.control_label(theme, enabled, "Tags"),
					Samples.field(
						theme,
						|border| Ui.token_field(
							project.tags,
							{
								label: "Tags",
								size: theme.control.size,
								border,
								style: theme.control.tokens,
								on_change: |tags| ProjectChanged({ ..project, tags: Fields.tags(tags) }),
								completions: Completing({
									matches: usual.keep_if(|tag| !project.tags.contains(tag) and tag.with_ascii_lowercased().starts_with(project.typing.with_ascii_lowercased())),
									on_typing: |typing| ProjectChanged({ ..project, typing }),
								}),
								enabled,
							},
						),
					),
				]),
				Ui.form_row([
					Samples.control_label(theme, enabled, "Notes"),
					Samples.writing(theme, enabled, project.notes, { label: "Notes", on_input: |notes| ProjectChanged({ ..project, notes }) }),
				]),
			],
		)
	}

	dates : Theme, State.Model -> Ui.View(State.Msg)
	dates = |theme, model| {
		project = model.project
		enabled = model.are_samples_on
		Ui.form_grid(
			{ row_spacing: theme.space.rows },
			[
				Ui.form_row([Samples.control_label(theme, enabled, "Launch"), Samples.field(theme, |border| day(project, enabled, "Launch", FieldAndStepper, theme, border))]),
				Ui.form_row([Samples.control_label(theme, enabled, "Doors open"), Samples.field(theme, |border| Ui.time_picker(project.time, { label: "Doors open", size: theme.control.size, border, on_change: |time| ProjectChanged({ ..project, time }), enabled }))]),
			],
		)
	}

	## The same day as in the field.
	calendar : Theme, State.Model -> Ui.View(State.Msg)
	calendar = |theme, model| Ui.vstack({ align: Leading }, [day(model.project, model.are_samples_on, "Launch in the calendar", Calendar, theme, if (theme.field.every) theme.field.border else Bezel)])
}

day : State.Project, Bool, Str, Ui.DatePickerStyle, Theme, Ui.FieldBorder -> Ui.View(State.Msg)
day = |project, enabled, label, style, theme, border| Ui.date_picker(
	project.day,
	{ label, style, border, size: theme.control.size, min: Limit(State.launch), on_change: |chosen| ProjectChanged({ ..project, day: chosen }), enabled },
)
