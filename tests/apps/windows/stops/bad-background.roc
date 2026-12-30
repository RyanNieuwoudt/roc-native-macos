app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants

grants = Grants.none

## A raw ui-window must reject an unknown background word.
main : App.Program(_)
main = Signals.program(|| Signals.element("ui-window", [Signals.attr("background", "blur")], []))
