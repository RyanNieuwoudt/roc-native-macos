app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## The app starts with at least one mounted document window.
main : App.Program(_)
main = Signals.program(|| Ui.windows([]))
