app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Clipboard
import pf.Files exposing [File]
import pf.Grants
import pf.Print
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker
import pf.Workspace

## A job builds a file here, but the app may not ask where to save it, copy, print, or open anything.
grants = Grants.use([Grants.workers])

Model : Str

Msg : [
	Save,
	Copy,
	PrintDoc,
	OpenUrl,
	Built(Try(File, Worker.Error([Full]))),
	Saved(Try(Files.SaveResult, Files.SaveError)),
	Copied(Try({}, Clipboard.CopyError)),
	Printed(Try(Print.Answer, Print.ShowError)),
	Opened(Try({}, [NotGranted, InvalidUrl, NotOpened, Refused])),
]

main : Tea.Program(Model, Msg)
main = Tea.program({
	init: || ("Nothing asked", Tea.none()),
	update,
	view,
}).with_workers([build.registration()])

expect Grants.check(grants) == Ok({})

build : Worker.Task(U64, File, [Full])
build = Worker.task({ name: "roc-native-macos.tests/grants/build", run!: build! })

build! : U64 => Try(File, [Full])
build! = |n| {
	out = Files.build!({ name: "report.txt", mime: Mime("text/plain") })
	out.append!(n.to_str().to_utf8()) ? |_| Full
	Ok(out.finish!())
}

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	Save => (model, Tea.send(build.ask(1), |answer| Built(answer)))
	Copy => (model, Tea.send(Clipboard.copy_text("1"), |answer| Copied(answer)))
	PrintDoc => (model, Tea.send(Print.show(Print.of([Text("1")]), { title: "Probe" }), |answer| Printed(answer)))
	OpenUrl => (model, Tea.send(Workspace.open_url("https://example.com/"), |answer| Opened(answer)))
	Built(Ok(file)) => (model, Tea.send(Files.save_file(file, { suggested_name: file.name() }), |answer| Saved(answer)))
	Built(Err(error)) => ("Not built: ${Str.inspect(error)}", Tea.none())
	Saved(Ok(_)) => ("Saved or canceled", Tea.none())
	Saved(Err(why)) => ("Not saved: ${Str.inspect(why)}", Tea.none())
	Copied(answer) => ("Copy: ${Str.inspect(answer)}", Tea.none())
	Printed(answer) => ("Print: ${Str.inspect(answer)}", Tea.none())
	Opened(answer) => ("Open: ${Str.inspect(answer)}", Tea.none())
}

view : Model -> Tea.View(Msg)
view = |answer| Ui.vstack(
	{},
	[
		Ui.text("Grant probe", {}),
		Ui.button("Save", { on_press: Save }),
		Ui.button("Copy", { on_press: Copy }),
		Ui.button("Print", { on_press: PrintDoc }),
		Ui.button("Open", { on_press: OpenUrl }),
		Ui.text(answer, {}),
	],
)
