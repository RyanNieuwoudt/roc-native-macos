app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants

grants = Grants.none

## The host also validates frame names sent by raw elements.
main : App.Program(_)
main = Signals.program(|| Signals.element("ui-window", [Signals.attr("frame-name", "")], []))
