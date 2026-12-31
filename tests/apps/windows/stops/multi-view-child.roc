app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## A view-bearing element needs its own window.
main : App.Program(_)
main = Signals.program(
	|| Ui.windows([
		Ui.window({ close: Handle(Signals.handle(|_| [])) }, Ui.text("First", {})),
		Ui.text("Outside a window", {}),
	]),
)
