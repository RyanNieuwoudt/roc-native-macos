app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

main : App.Program(_)
main = Signals.program(
	||
		Ui.outline(
			{ label: "Invalid depth" },
			Signals.each(
				Signals.const(Signals.Rows.distinct([{ name: "Parent", depth: 0.U32, disclosure: Expanded }, { name: "Skipped depth", depth: 2.U32, disclosure: Leaf }], |row| row.name)),
				|row| Ui.outline_row(
					{
						depth: row.item().map(|item| item.depth),
						disclosure: row.item().map(|item| item.disclosure),
						on_disclose: Signals.handle(|_| []),
						selected: Signals.const(Unselected),
						on_select: Signals.does([]),
					},
					[Ui.text(row.item().map(|item| item.name), {})],
				),
			),
		),
)
