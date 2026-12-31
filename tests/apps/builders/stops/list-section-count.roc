app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

# TODO(omitted-signals)
main : App.Program(_)
main = Signals.program(
	||
		Ui.list(
			{ sort: Signals.const(Unsorted), label: "Section count check", columns: Columns([{ key: "one", heading: "One" }, { key: "two", heading: "Two" }]) },
			Ui.row({ kind: Signals.const(SectionHeader), selected: Signals.const(Unselected), on_select: Signals.does([]) }, [Ui.text("First heading", {}), Ui.text("Second heading", {})]),
		),
)
