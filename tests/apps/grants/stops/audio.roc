app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Audio
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui

grants = Grants.none

Msg : [Stop]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, Stop| (state, Tea.exec(Audio.send(Stop))),
	view: |_| Ui.vstack({}, [Ui.button("Stop", { on_press: Stop })]),
})
