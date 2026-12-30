app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## A pane keeps its place, so it needs an element that stays.
main : App.Program(_)
main = Signals.program_boot({}, |_| Ui.panes({ sidebar: Pane({}, Ui.empty()) }, Ui.text("Page", {})))
