app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.Tea
import pf.TeaUi as Ui

grants = Grants.none

Msg : [Picked]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, _| (state, Tea.none()),
	view: |_| Ui.vstack({}, [Ui.text("Grant probe", {}), Ui.file_button("Choose…", { on_files: |_| Picked })]),
})
