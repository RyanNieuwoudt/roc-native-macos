app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## Two window declarations cannot claim the same saved frame.
main : App.Program(_)
main = Signals.program(
	|| Signals.each(
		Signals.const(Signals.Rows.by_position(["First", "Second"])),
		|row| Ui.window({ frame: Remember("main") }, Ui.text(row.item(), {})),
	),
)
