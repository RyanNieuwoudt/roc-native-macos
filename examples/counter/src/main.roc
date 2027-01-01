app [grants, main] { pf: platform "../../../platform/main.roc" }
# Keep a tally of people, laps or stitches. See https://lukewilliamboswell.github.io/roc-native-macos/first-app.html#write-an-app
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui

## The unsigned tally shown in the window.
Model : U64

## User actions that change the tally.
Msg : [Increment, Decrement, Reset]

## Counter needs no optional services.
grants : Grants.Config
grants = Grants.none

# tag::counter-main[]
## Start a local unsigned count at zero and update it from messages.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view })

# end::counter-main[]
init : () -> (Model, Tea.Cmd(Msg))
init = || (0.U64, Tea.none())

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |count, msg| {
	next = match msg {
		Increment => count + 1
		Decrement => decrement(count)
		Reset => 0
	}
	(next, Tea.none())
}

## Show the current count with buttons and keyboard shortcuts.
view : Model -> Tea.View(Msg)
view = |count|
	Ui.vstack(
		{ spacing: 16, align: Center, padding: Axes({ horizontal: 24, vertical: 14 }), width: AtLeast(320) },
		[
			Ui.text("Counter", { style: Headline, color: SecondaryLabel }),
			Ui.box(
				{ fill: ControlBackground, border: Line({ color: Separator, width: 1 }), radius: 16, padding: All(16), width: Fill },
				# VoiceOver says each new count.
				Ui.status_text("${count.to_str()}", { label: "Count", text: { size: Fixed(72), weight: Medium, digits: Monospaced, align: Center, width: Fill } }),
			),
			Ui.hstack(
				{ spacing: 12 },
				[
					Ui.tooltip(
						"Decrease count",
						Ui.button("Decrease", { enabled: count > 0, on_press: Decrement, icon: Symbol("minus"), title_display: Hidden, size: Large }),
					),
					Ui.button("Reset", { on_press: Reset, size: Large, width: AtLeast(88) }),
					# tag::counter-tooltip[]
					Ui.tooltip(
						"Increase count",
						Ui.button("Increase", { on_press: Increment, icon: Symbol("plus"), title_display: Hidden, size: Large }),
					),
					# end::counter-tooltip[]
				],
			),
			# tag::counter-keys[]
			Ui.shortcut([Ui.plain_key("ArrowUp"), Ui.plain_key("=")], { on_key: Increment }),
			Ui.shortcut([Ui.plain_key("ArrowDown"), Ui.plain_key("-")], { on_key: Decrement }),
			Tea.memo(
				1,
				0,
				|| Ui.menu_bar(
					{
						edit: [
							Ui.menu_action({ title: "Reset", on_run: Reset, key: Key(Ui.command_key("r").with_shift()) }),
						],
					},
					[],
				),
			),
			# end::counter-keys[]
		],
	)

## Stop at zero so a decrement from the keyboard cannot underflow.
decrement : U64 -> U64
decrement = |n| if (n == 0) 0 else n - 1

expect (decrement(0), decrement(3), Grants.check(grants)) == (0, 2, Ok({}))
