app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## The host must reject this invalid toolbar declaration.
main : App.Program(_)
main = Signals.program(|| Ui.vstack({}, [Ui.toolbar({}, []), Ui.toolbar({}, [])]))
