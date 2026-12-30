app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.App
import pf.Grants
import pf.Signals
import pf.SignalsUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers])

## Count words off the main thread through the three resource entry points.
main : App.Program(_)
main = Signals.program(|| Signals.state("", view)).with_workers([count.registration()])

## The same task is shared by independent resource sites.
count : Worker.Task(Str, U64, Worker.Never)
count = Worker.task({
	name: "roc-native-macos.fixture/workers/count",
	run!: |text| {
		if text == "internal:" {
			crash "internal: deliberate worker fixture failure"
		}
		Ok(text.split_on(" ").count_if(|word| !word.is_empty()))
	},
})

view : Signals.State(Signals.In(Signals.Root, Str), Str) -> Signals.Elem(Signals.In(Signals.Root, Str))
view = |cell| {
	input = cell.signal()
	Ui.vstack(
		{ padding: All(16), align: Fill },
		[
			Ui.text_field(input, { label: "Words", on_input: cell.set_value(|_, text| text), placeholder: "Words" }),
			Worker.resource(count, input, |remote|
				Ui.text(remote.map(|result| "Always: ${(result.answered() ?? 0).to_str()}"), {})),
			Worker.resource_when(count, input.map(|text| if (text.is_empty()) Skip else Run(text)), |remote|
				Ui.text(remote.map(|result| when_status(Worker.status(result))), {})),
			Worker.gather(count, input.map(|text| [text, "two words"]), |gathered|
				Ui.text(gathered.map(|result| "Gathered: ${Str.join_with((result.all.answered() ?? []).map(U64.to_str), ", ")}"), {})),
		],
	)
}

## A conditional resource distinguishes skipping from completing a job.
when_status : Worker.Status(U64, Worker.Never) -> Str
when_status = |status| match status {
	Unasked => "Conditional: skipped"
	Working => "Conditional: working"
	Answered(n) => "Conditional: ${n.to_str()}"
	Lost(Internal) => "Conditional: internal fault"
	_ => "Conditional: failed"
}
