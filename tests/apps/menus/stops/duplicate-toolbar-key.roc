app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

# TODO(omitted-signals)
## The host must reject this invalid toolbar declaration.
main : App.Program(_)
main = Signals.program(|| Ui.toolbar({}, [Ui.toolbar_button({ title: "New", enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| []) }, { key: "new" }), Ui.toolbar_menu("Add", { key: "new", enabled: Signals.const(Bool.True), items: [] })]))
