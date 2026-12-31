app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants

grants = Grants.none

## An embedded NUL is invalid even when the name is not empty.
main : App.Program(_)
main = Signals.program(|| Signals.element("ui-window", [Signals.attr("frame-name", "a\u(0000)b")], []))
