app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

## The host rejects a presented sheet inside another sheet's content.
main : App.Program(_)
main = Signals.program_boot(
	{},
	|_| Ui.sheet(
		{ presentation: Signals.const(Presented), on_cancel: Signals.handle(|_| []), label: "Outer" },
		Ui.vstack(
			{},
			[
				Ui.text("Outer content", {}),
				Ui.sheet(
					{ presentation: Signals.const(Presented), on_cancel: Signals.handle(|_| []), label: "Inner" },
					Ui.text("Inner content", {}),
				),
			],
		),
	),
)
