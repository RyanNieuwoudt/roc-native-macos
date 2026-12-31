app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## AppKit cannot give a fixed-size window its own full-screen Space.
main : App.Program(_)
main = Signals.program(|| Ui.window({ resizing: FixedSize, startup: { state: FullScreen } }, Ui.text("Fixed", {})))
