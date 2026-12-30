app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## A window cannot own another window as its content.
main : App.Program(_)
main = Signals.program(
	|| Ui.windows([
		Ui.window(
			{ close: Handle(Signals.handle(|_| [])) },
			Ui.window({ close: Handle(Signals.handle(|_| [])) }, Ui.text("Nested", {})),
		),
	]),
)
