import pf.Tea
import pf.TeaUi as Ui
import Samples
import State
import Theme

## The material, the title bar and the size limits of a window, tried on a second
## window, and what the person has set for the whole system.
Appearance := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| Samples.page(
		model,
		[
			|theme| Samples.columns(
				theme,
				[
					[Samples.group(theme, 0, "A window to try", |own| [settings(own, model), saving(own, model)])],
					[Samples.group(theme, 1, "Settings of the system", |own| [facts(own, model)])],
				],
			),
		],
	)

	settings : Theme, State.Model -> Ui.View(State.Msg)
	settings = |theme, model| {
		look = model.preview
		Ui.form_grid(
			{ row_spacing: theme.space.rows },
			[
				Ui.form_row([
					Samples.label(theme, "Background"),
					Ui.dropdown(
						Ui.encode_window_background(look.background),
						{
							label: "Background",
							size: theme.control.size,
							bezel: theme.control.menu,
							choices: backgrounds.map(|(label, background)| { key: Ui.encode_window_background(background), label }),
							on_change: |key| PreviewChanged({ ..look, background: Ui.decode_window_background(key) ?? look.background }),
						},
					),
				]),
				Ui.form_row([
					Samples.label(theme, "Title bar"),
					Ui.radio_group(
						Ui.encode_window_title_bar(look.title_bar),
						{
							label: "Title bar",
							size: theme.control.size,
							tint: theme.control.bezel,
							choices: [("Standard", Standard), ("Transparent", Transparent), ("Over the content", OverContent)].map(|(label, title_bar)| { key: Ui.encode_window_title_bar(title_bar), label }),
							on_change: |key| PreviewChanged({ ..look, title_bar: Ui.decode_window_title_bar(key) ?? look.title_bar }),
						},
					),
				]),
				Ui.form_row([
					Samples.label(theme, "Size"),
					Ui.segmented(
						State.limits_word(look.limits),
						{
							label: "Size",
							size: theme.control.size,
							tint: theme.control.bezel,
							choices: [{ key: "compact", label: "Compact" }, { key: "standard", label: "Standard" }, { key: "any", label: "Any" }],
							on_change: |key| PreviewChanged({ ..look, limits: State.limits_from(key) ?? look.limits }),
						},
					),
				]),
			],
		)
	}

	## What is saved comes back at the next launch, and with Revert.
	saving : Theme, State.Model -> Ui.View(State.Msg)
	saving = |theme, model| {
		is_changed = model.preview != model.saved_preview
		Ui.hstack(
			{},
			[
				if model.is_preview_open {
					Ui.button("Close Window", { bezel: theme.control.button, size: theme.control.size, on_press: PreviewOpen(Bool.False) })
				} else {
					Ui.button("Open Window", { bezel: theme.control.button, size: theme.control.size, on_press: PreviewOpen(Bool.True) })
				},
				Ui.spacer(),
				Ui.button("Save", { bezel: theme.control.button, size: theme.control.size, on_press: PreviewSave, enabled: is_changed }),
				Ui.button("Revert", { bezel: theme.control.button, size: theme.control.size, on_press: PreviewRevert, enabled: is_changed }),
				Ui.button("Reset", { bezel: theme.control.button, size: theme.control.size, on_press: PreviewReset, enabled: model.preview != State.usual_preview }),
			],
		)
	}

	## They change while the app runs. AppKit's own controls follow them by themselves.
	facts : Theme, State.Model -> Ui.View(State.Msg)
	facts = |theme, model| {
		{ scheme, contrast, motion, transparency, colors, differentiate } = model.facts
		line = |title, says| Ui.form_row([Samples.label(theme, title), Ui.text(says, theme.type.quiet)])
		Ui.form_grid(
			{ row_spacing: theme.space.details },
			[
				line("Appearance", if (scheme == Dark) "Dark" else "Light"),
				line("Contrast", if (contrast == Increased) "Increased" else "Standard"),
				line("Motion", if (motion == Reduced) "Reduced" else "Full"),
				line("Transparency", if (transparency == Reduced) "Reduced" else "Full"),
				line("Colours", if (colors == Inverted) "Inverted" else "Normal"),
				line("Differentiate without colour", if (differentiate == Differentiate) "On" else "Off"),
			],
		)
	}

	## The second window. It has the scheme of the gallery and the look that is
	## chosen here.
	window : State.Model -> Ui.View(State.Msg)
	window = |model| {
		{ background, title_bar, limits } = model.preview
		size = size_text(limits)
		subtitle = match model.preview_state {
			Zoomed => "Zoomed. ${size}"
			FullScreen => "Full screen. ${size}"
			_ => size
		}
		Tea.keyed(
			"preview",
			Ui.window(
				{
					title: Title("Preview"),
					startup: { size: Size({ width: 560, height: 420 }) },
					appearance: Ui.WindowAppearance.{ scheme: model.scheme, background, title_bar },
					min_size: bounds(limits).min,
					max_size: bounds(limits).max,
					on_state_change: Handle(|presented| PreviewStateChanged(presented)),
					close: Handle(|_| PreviewOpen(Bool.False)),
				},
				Ui.vstack(
					{ padding: All(40), align: Leading, width: Fill, height: Fill },
					[
						Samples.text(model, "Harbour", |theme| { ..theme.type.title, color: theme.type.name.color }),
						Samples.text(model, "The background and the title bar are the ones that you choose in the gallery.", |theme| { ..theme.type.body, overflow: Wrap, width: Fill }),
						Samples.text(model, subtitle, |theme| theme.type.quiet),
					],
				),
			),
		)
	}
}

backgrounds : List((Str, Ui.WindowBackground))
backgrounds = [
	("Opaque", Opaque),
	("Paper", Solid(Adaptive({ light: 0xfaf3e3, dark: 0x2a2118 }))),
	("Under the window", Material(UnderWindowBackground)),
	("Content", Material(ContentBackground)),
	("Sidebar", Material(Sidebar)),
	("Header", Material(HeaderView)),
	("Heads-up display", Material(HudWindow)),
]

## The smallest and the largest size, in points. The window and its text read the same numbers.
sizes : State.Limits -> [Any, Between({ least : (U32, U32), most : (U32, U32) })]
sizes = |limits| match limits {
	Compact => Between({ least: (520, 420), most: (820, 640) })
	Standard => Between({ least: (720, 520), most: (1280, 900) })
	AnySize => Any
}

bounds : State.Limits -> { min : Ui.WindowBounds, max : Ui.WindowBounds }
bounds = |limits| {
	size = |(width, height)| Constrained({ width: Points(width), height: Points(height) })
	match sizes(limits) {
		Between({ least, most }) => { min: size(least), max: size(most) }
		Any => { min: Unbounded, max: Unbounded }
	}
}

size_text : State.Limits -> Str
size_text = |limits| {
	size = |(width, height)| "${width.to_str()} × ${height.to_str()}"
	match sizes(limits) {
		Between({ least, most }) => "${size(least)} to ${size(most)} points"
		Any => "Any size"
	}
}
