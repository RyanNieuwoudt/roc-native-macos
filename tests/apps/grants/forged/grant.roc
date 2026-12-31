app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.Tea
import pf.TeaUi as Ui

grants = Grants.use([{ data: Audio, register!: || {} }])

Msg : [NoOp]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, _| (state, Tea.none()),
	view: |_| Ui.text("Grant probe", {}),
})
