app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## The host must name the unsupported query before the first render.
main : App.Program(_)
main = Signals.program_boot(
	{ media: ["(min-width: 600px)"] },
	|_| Ui.text("Unsupported", {}),
)
