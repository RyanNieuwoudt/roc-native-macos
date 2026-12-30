app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Clipboard
import pf.Files exposing [File]
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers, Grants.files, Grants.clipboard])

## Store a chosen file under a key, open it and remove it, remember one, open it again and forget it, or open a file of `assets/` by
## its path there, from the page or from a worker job. The last line of the window is the latest answer.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view }).with_workers([job.registration(), copies.registration()])

Order := [StoreIt(Str, File), OpenIt(Str), OpenAssetIn(Str), RemoveIt(Str)].{
	encoder_for : _
	parser_for : _
	is_eq : _
}

## Copy each file it is sent so many times. Answer with every copy, or with
## the last alone, so that the others are dropped as the job goes.
Copies : { files : List(File), times : U64, keep : [Every, Last] }

copies : Worker.Task(Copies, List(File), [Full])
copies = Worker.task({ name: "roc-native-macos.tests/stored-files/copies", run!: copy! })

copy! : Copies => Try(List(File), [Full])
copy! = |{ files, times, keep }| {
	var $made = []
	for file in files {
		for _ in (0.U64).until(times) {
			out = Files.build!({ name: "Copy of ${file.name()}", start_from: From(file) })
			out.append!("copied\n".to_utf8()) ? |_| Full
			made = out.finish!()
			$made = match keep {
				Every => $made.append(made)
				Last => [made]
			}
		}
	}
	Ok($made)
}

## The same three operations in a worker. A quit lets the job finish.
job : Worker.Task(Order, Str, Worker.Never)
job = Worker.task({ name: "roc-native-macos.tests/stored-files", run!: run!, on_quit: Finish })

run! : Order => Try(Str, Worker.Never)
run! = |order| Ok(
	match order {
		StoreIt(key, file) => match Files.store!(key, file) {
			Ok({}) => "Job stored"
			Err(error) => "Job: ${Str.inspect(error)}"
		}
		OpenIt(key) => match Files.stored!(key) {
			Ok(file) => contents!(file)
			Err(error) => "Job: ${Str.inspect(error)}"
		}
		OpenAssetIn(name) => match Files.asset!(name) {
			Ok(file) => contents!(file)
			Err(error) => "Job: ${Str.inspect(error)}"
		}
		RemoveIt(key) => match Files.remove!(key) {
			Ok({}) => "Job removed"
			Err(error) => "Job: ${Str.inspect(error)}"
		}
	},
)

contents! : File => Str
contents! = |file| "Job opened ${file.name()} (${file.mime()}): ${file.contents_utf8!({}) ?? "unreadable"}"

Model : {
	key : Str,
	held : [Nothing, Held(File)],
	answer : Str,
	made : List(File),
}

Msg : [
	SetKey(Str),
	Chosen(Files.Received),
	Store,
	Open,
	Remove,
	StoreInJob,
	OpenInJob,
	RemoveInJob,
	Remember,
	Reopen,
	Forget,
	OpenAsset,
	OpenAssetInJob,
	Copy,
	MakeCopies(U64, [Every, Last]),
	CopyTheCopies,
	Stored(Try({}, Files.StoreError)),
	Opened(Try(File, Files.StoredError)),
	AssetOpened(Try(File, Files.AssetError)),
	Remembered(Try({}, Files.RememberError)),
	Reopened(Try(File, Files.RememberedError)),
	Forgotten(Try({}, Files.ForgetError)),
	Removed(Try({}, Files.RemoveError)),
	Copied(Try({}, Clipboard.CopyFilesError)),
	JobDone(Try(Str, Worker.Error(Worker.Never))),
	CopiesDone(Try(List(File), Worker.Error([Full]))),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ key: "note.txt", held: Nothing, answer: "Nothing asked", made: [] }, Tea.none())

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	SetKey(key) => ({ ..model, key }, Tea.none())
	Chosen({ files, .. }) => ({ ..model, held: first_held(files) }, Tea.none())
	Store => match model.held {
		Held(file) => (model, Tea.send(Files.store(model.key, file), |result| Stored(result)))
		Nothing => (model, Tea.none())
	}
	Open => (model, Tea.send(Files.stored(model.key), |result| Opened(result)))
	Remove => (model, Tea.send(Files.remove(model.key), |result| Removed(result)))
	StoreInJob => match model.held {
		Held(file) => (model, Tea.send(job.ask(StoreIt(model.key, file)), |result| JobDone(result)))
		Nothing => (model, Tea.none())
	}
	OpenInJob => (model, Tea.send(job.ask(OpenIt(model.key)), |result| JobDone(result)))
	RemoveInJob => (model, Tea.send(job.ask(RemoveIt(model.key)), |result| JobDone(result)))
	Remember => match model.held {
		Held(file) => (model, Tea.send(Files.remember(model.key, file), |result| Remembered(result)))
		Nothing => (model, Tea.none())
	}
	Reopen => (model, Tea.send(Files.remembered(model.key), |result| Reopened(result)))
	Forget => (model, Tea.send(Files.forget(model.key), |result| Forgotten(result)))
	OpenAsset => (model, Tea.send(Files.asset(model.key), |result| AssetOpened(result)))
	OpenAssetInJob => (model, Tea.send(job.ask(OpenAssetIn(model.key)), |result| JobDone(result)))
	Copy => match model.held {
		Held(file) => (model, Tea.send(Clipboard.copy_files([file]), |result| Copied(result)))
		Nothing => (model, Tea.none())
	}
	MakeCopies(times, keep) => match model.held {
		Held(file) => (model, Tea.send(copies.ask({ files: [file], times, keep }), |result| CopiesDone(result)))
		Nothing => (model, Tea.none())
	}
	CopyTheCopies => (model, Tea.send(copies.ask({ files: model.made, times: 1, keep: Every }), |result| CopiesDone(result)))
	Stored(result) => ({ ..model, answer: shown(result, |{}| "Stored") }, Tea.none())
	Opened(result) => ({ ..model, answer: shown(result, opened_text), held: if_held(result) }, Tea.none())
	AssetOpened(result) => ({ ..model, answer: shown(result, opened_text), held: if_held(result) }, Tea.none())
	Remembered(result) => ({ ..model, answer: shown(result, |{}| "Remembered") }, Tea.none())
	Reopened(result) => ({ ..model, answer: shown(result, opened_text), held: if_held(result) }, Tea.none())
	Forgotten(result) => ({ ..model, answer: shown(result, |{}| "Forgotten") }, Tea.none())
	Removed(result) => ({ ..model, answer: shown(result, |{}| "Removed") }, Tea.none())
	Copied(result) => ({ ..model, answer: shown(result, |_| "Copied") }, Tea.none())
	JobDone(result) => (
		{
			..model,
			answer: match result {
				Ok(text) => text
				Err(_) => "The job was lost"
			},
		},
		Tea.none(),
	)
	CopiesDone(result) => match result {
		Ok(made) => ({ ..model, answer: "${made.len().to_str()} copied, the last ${size_of_last(made)} bytes", made }, Tea.none())
		Err(error) => ({ ..model, answer: Str.inspect(error) }, Tea.none())
	}
}

opened_text : File -> Str
opened_text = |file| "Opened ${file.name()} (${file.mime()}), ${file.size().to_str()} bytes"

view : Model -> Tea.View(Msg)
view = |model|
	Ui.vstack(
		{ spacing: 10, align: Fill, width: AtLeast(480) },
		[
			Ui.text_field(model.key, { label: "Key", on_input: |text| SetKey(text) }),
			Ui.file_button("Choose File…", { on_files: |received| Chosen(received) }),
			Ui.hstack(
				{},
				[
					Ui.button("Store", { on_press: Store }),
					Ui.button("Open", { on_press: Open }),
					Ui.button("Remove", { on_press: Remove }),
				],
			),
			Ui.hstack(
				{},
				[
					Ui.button("Store in job", { on_press: StoreInJob }),
					Ui.button("Open in job", { on_press: OpenInJob }),
					Ui.button("Remove in job", { on_press: RemoveInJob }),
				],
			),
			Ui.hstack(
				{},
				[
					Ui.button("Remember", { on_press: Remember }),
					Ui.button("Reopen", { on_press: Reopen }),
					Ui.button("Forget", { on_press: Forget }),
				],
			),
			Ui.hstack(
				{},
				[
					Ui.button("Open asset", { on_press: OpenAsset }),
					Ui.button("Open asset in job", { on_press: OpenAssetInJob }),
					Ui.button("Copy", { on_press: Copy }),
				],
			),
			Ui.hstack(
				{},
				[
					Ui.button("64 copies", { on_press: MakeCopies(64, Every) }),
					Ui.button("65 copies", { on_press: MakeCopies(65, Every) }),
					Ui.button("Last of 300", { on_press: MakeCopies(300, Last) }),
					Ui.button("Copy the copies", { on_press: CopyTheCopies }),
				],
			),
			Ui.text(model.answer, {}),
		],
	)

size_of_last : List(File) -> Str
size_of_last = |files| match files.last() {
	Ok(file) => file.size().to_str()
	Err(_) => "0"
}

shown = |result, show| match result {
	Ok(value) => show(value)
	Err(error) => Str.inspect(error)
}

first_held = |files| if_held(files.first())

if_held = |result| match result {
	Ok(file) => Held(file)
	Err(_) => Nothing
}
