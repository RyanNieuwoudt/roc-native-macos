app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## Each window inside Ui.windows must be able to accept or decline close.
main : App.Program(_)
main = Signals.program(|| Ui.windows([Ui.window({}, Ui.text("Missing close", {}))]))
