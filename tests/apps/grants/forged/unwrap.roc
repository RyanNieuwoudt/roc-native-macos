app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.Tea
import pf.TeaUi as Ui

grants = {
	{ data, register! } = Grants.audio
	Grants.use([{ data, register! }])
}

Msg : [NoOp]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, _| (state, Tea.none()),
	view: |_| Ui.text("Grant probe", {}),
})
