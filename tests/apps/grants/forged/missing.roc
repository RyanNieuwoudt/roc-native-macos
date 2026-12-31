app [main] { pf: platform "../../../../platform/main.roc" }

import pf.Tea
import pf.TeaUi as Ui

Msg : [NoOp]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, _| (state, Tea.none()),
	view: |_| Ui.text("Grant probe", {}),
})
