app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.none

Msg : [NoOp]

main : Tea.Program({}, Msg)
main = Tea.program({
	init: || ({}, Tea.none()),
	update: |state, _| (state, Tea.none()),
	view: |_| Ui.text("Grant probe", {}),
}).with_workers([task.registration()])

task : Worker.Task(U64, U64, Worker.Never)
task = Worker.task({ name: "roc-native-macos.tests/grant-probe", run!: |value| Ok(value) })
