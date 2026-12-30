app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## The host must stop before showing a page with two Dock declarations.
main : App.Program(_)
main = Signals.program(|| Ui.vstack({}, [tile(), Ui.vstack({}, [tile()])]))

# TODO(omitted-signals)
tile : () -> Signals.Elem(ctx)
tile = || Ui.dock_tile({ badge: Signals.const(NoBadge), progress: Signals.const(Idle) })
