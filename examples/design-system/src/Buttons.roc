import pf.TeaUi as Ui
import Samples
import State
import Theme

## The roles and the bezels of a button, and the menus that hold several actions.
Buttons := [].{

	view : State.Model -> Ui.View(State.Msg)
	view = |model| {
		sample = model.buttons
		enabled = model.are_samples_on
		Samples.page(
			model,
			[
				|theme| Samples.columns(
					theme,
					[
						[Samples.group(theme, 0, "What a button does", |own| [roles(own, sample, enabled), Ui.status_text("Last action: ${sample.did}", { text: own.type.quiet })])],
						[Samples.group(theme, 1, "Help and links", |own| [help(own, sample, enabled)])],
					],
				),
				|theme| Samples.group(theme, 2, "How a button is drawn", |own| [bezels(own, sample, enabled)]),
				|theme| Samples.group(theme, 3, "A colour of the app’s own", |own| [tints(own, sample, enabled)]),
				|theme| Samples.group(theme, 4, "Several actions", |own| [menus(own, sample, enabled)]),
			],
		)
	}

	## Return presses the default button and Escape the one that cancels.
	roles : Theme, State.ButtonsSample, Bool -> Ui.View(State.Msg)
	roles = |theme, sample, enabled| Ui.wrap(
		{ spacing_x: theme.space.controls, spacing_y: theme.space.controls, line_align: Center },
		[("Export", Default), ("Duplicate", Normal), ("Cancel", Cancel), ("Delete", Destructive)].map(
			|(title, role)| Ui.button(
				title,
				{
					role,
					bezel: if (role == Default) theme.control.main else theme.control.button,
					tint: if (role == Default) theme.control.bezel else Standard,
					size: theme.control.size,
					on_press: did(sample, title),
					enabled,
				},
			),
		),
	)

	## The bezels are on the first line, and the buttons with a symbol on the second.
	bezels : Theme, State.ButtonsSample, Bool -> Ui.View(State.Msg)
	bezels = |theme, sample, enabled| {
		line = |buttons| Ui.wrap({ spacing_x: theme.space.controls, spacing_y: theme.space.controls, line_align: Center }, buttons)
		Ui.vstack(
			{ spacing: theme.space.controls, align: Fill, width: Fill },
			[
				line(
					[("Push", Push), ("Flexible push", FlexiblePush), ("Toolbar", Toolbar), ("Accessory bar", AccessoryBar), ("Badge", Badge), ("Small square", SmallSquare), ("Borderless", Borderless)].map(
						|(title, bezel)| Ui.button(title, { bezel, size: theme.control.size, on_press: did(sample, title), enabled }),
					),
				),
				line([
					# A button without a title says its name in a tooltip.
					Ui.tooltip("Share", Ui.button("Share", { bezel: Circular, icon: Symbol("square.and.arrow.up"), title_display: Hidden, size: theme.control.size, on_press: did(sample, "Share"), enabled })),
					Ui.button("Add Page", { bezel: theme.control.button, icon: Symbol("plus"), size: theme.control.size, on_press: did(sample, "Add Page"), enabled }),
				]),
			],
		)
	}

	## The colour marks what belongs together here. AppKit writes a
	## white or a black title on it, and each control still says in words what it does.
	tints : Theme, State.ButtonsSample, Bool -> Ui.View(State.Msg)
	tints = |theme, sample, enabled| {
		tint = Tinted(theme.palette.brand)
		bezel_tint = Tinted(theme.palette.brand_bezel)
		size = theme.control.size
		Ui.wrap(
			{ spacing_x: theme.space.controls, spacing_y: theme.space.controls, line_align: Center },
			[
				Ui.button("Publish", { bezel: theme.control.main, tint: bezel_tint, size, on_press: did(sample, "Publish"), enabled }),
				Ui.button("Favourite", { tint, size, bezel: Borderless, icon: Symbol("star.fill"), on_press: did(sample, "Favourite"), enabled }),
				Ui.segmented(sample.span, { label: "Span", tint: bezel_tint, size, choices: Ui.choices(["Day", "Week", "Month"]), on_change: |span| ButtonsChanged({ ..sample, span }), enabled }),
				Ui.slider(sample.volume, { label: "Volume", tint, size, range: { min: 0, max: 100 }, on_input: |volume| ButtonsChanged({ ..sample, volume }), enabled, width: Fixed(140) }),
				Ui.level_indicator(sample.volume, { label: "Loudness", tint, size, range: { min: 0, max: 100 }, enabled, width: Fixed(100) }),
			],
		)
	}

	menus : Theme, State.ButtonsSample, Bool -> Ui.View(State.Msg)
	menus = |theme, sample, enabled| {
		items = |titles| titles.map(|title| Ui.menu_action({ title, on_run: did(sample, title), enabled }))
		Ui.wrap(
			{ spacing_x: theme.space.apart, spacing_y: theme.space.controls, line_align: Center },
			[
				Ui.menu_button("Export As", { items: items(["PNG Picture", "PDF Document"]).concat([Ui.menu_separator()]).concat(items(["SVG Drawing"])), bezel: theme.control.menu, size: theme.control.size, enabled }),
				Ui.context_menu(
					items(["Open", "Rename", "Move to Bin"]),
					Samples.fading(enabled, theme.card, Ui.hstack({}, [Ui.image("doc.richtext", { color: theme.palette.symbol }), Samples.label(theme, "Harbour poster"), Ui.text("Control-click for its commands", { ..theme.type.quiet, squeeze: Yield })])),
				),
			],
		)
	}

	help : Theme, State.ButtonsSample, Bool -> Ui.View(State.Msg)
	help = |theme, sample, enabled| Ui.hstack(
		{ spacing: theme.space.apart },
		[
			Ui.popover(
				{
					label: "Help for exporting",
					background: theme.popover(),
					presentation: if (sample.is_help_open) Presented else Dismissed,
					on_dismiss: Handled(ButtonsChanged({ ..sample, is_help_open: Bool.False })),
					content: || Ui.vstack({ padding: All(16), width: Fixed(260) }, [Ui.text("A picture has the size of the page. A drawing stays sharp at any size.", { ..theme.type.body, overflow: Wrap, width: Fill })]),
				},
				Ui.button("Help for exporting", { bezel: Help, size: theme.control.size, on_press: ButtonsChanged({ ..sample, is_help_open: !sample.is_help_open }), enabled }),
			),
			Ui.link("See the system’s colours", { size: theme.control.size, tint: theme.control.tint, on_press: ShowCategory(Tokens), enabled }),
		],
	)
}

did : State.ButtonsSample, Str -> State.Msg
did = |sample, title| ButtonsChanged({ ..sample, did: title })
