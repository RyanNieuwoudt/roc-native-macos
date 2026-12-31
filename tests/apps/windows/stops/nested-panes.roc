app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## Panes are the whole of a window, and not a part of its page.
main : App.Program(_)
main = Signals.program_boot(
	{},
	|_| Ui.window({}, Ui.vstack({}, [Ui.panes({}, Ui.text("Nested", {}))])),
)
