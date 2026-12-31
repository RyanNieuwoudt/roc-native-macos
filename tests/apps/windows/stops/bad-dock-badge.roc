app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants

grants = Grants.none

## A raw element cannot bypass the badge word grammar.
main : App.Program(_)
main = Signals.program(|| Signals.element("ui-dock-tile", [Signals.attr("badge", "no-prefix")], []))
