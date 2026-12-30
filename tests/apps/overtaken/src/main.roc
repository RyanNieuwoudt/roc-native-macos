app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.App
import pf.Grants
import pf.Signals
import pf.SignalsUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers])

## A search in a job for each text that a person types. The answer to an early text can
## come after that to a later one. One line shows whatever came last, which is the
## fault that a spec has to find. The other shows only the answer to the text in the
## field.
main : App.Program(_)
main =
	Signals.program_store({}, |_boot| store, |_boot| view())
		.with_workers([search.registration()])

search : Worker.Task(Str, Str, Worker.Never)
search = Worker.task({
	name: "roc-native-macos.fixture/overtaken/search",
	run!: |text| if text == "bad" {
		crash "this search always fails"
	} else Ok("Results for ${text}"),
})

store = Signals.store(
	Overtaken,
	{
		text: Signals.cell(""),
		last: Signals.cell("Nothing yet"),
		right: Signals.cell("Nothing yet"),
	}.Signals.Cells,
)

# TODO(open-top-level)
cells : {
	text : Signals.Cell(_, Str),
	last : Signals.Cell(_, Str),
	right : Signals.Cell(_, Str),
}
cells = store.cells()

view : () -> Signals.Elem(Signals.StoreRoot(_))
view = || Ui.vstack(
	{ padding: All(16), align: Fill },
	[
		Ui.text_field(cells.text.signal(), { label: "Search", on_input: Signals.handle(|text| [cells.text.set(text)]) }),
		Ui.text(cells.last.signal().map(|shown| "Came last: ${shown}"), {}),
		Ui.text(cells.right.signal().map(|shown| "For this text: ${shown}"), {}),
		# `watch` keeps every request, and `watch_latest` would hide the fault.
		Signals.watch(
			cells.text.signal(),
			|text| if (text.is_empty()) [] else [search.ask(text)],
			Signals.react_by(cells.text.signal(), found),
		),
	],
)

found : Str, Str, Try(Str, Worker.Error(Worker.Never)) -> List(Signals.Write(_))
found = |now, asked, answer| {
	results = answer ?? "No results"
	if (now == asked) [cells.last.set(results), cells.right.set(results)] else [cells.last.set(results)]
}
