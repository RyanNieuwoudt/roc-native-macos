app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Files
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers, Grants.files])

## Choose or drop a folder, list it, and try a path in it. The last text of the window is
## the latest answer. A folder that a job opened takes the place of the one before.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view }).with_workers([list.registration(), open.registration(), hold.registration()])

Order : { folder : Files.Folder, path : Str, wanted : [AFile, AFolder] }

# tag::list-folder[]
## Each update has the lines of one piece.
list : Worker.StreamTask({ folder : Files.Folder, all : Bool }, List(Str), Files.ListError)
list = Worker.stream({
	name: "roc-native-macos.tests/folders/list",
	run!: |{ folder, all }| Ok(folder.entries({ hidden: if (all) List else Skip }).map(|piece| piece.map_ok(lines_of))),
})

lines_of : Files.Entries -> List(Str)
lines_of = |{ list: entries, unreadable, hidden }| entries.map(line_of).append("${hidden.to_str()} hidden, ${unreadable.to_str()} unreadable")

# end::list-folder[]

line_of : Files.Entry -> Str
line_of = |{ name, kind, is_hidden }| {
	what = match kind {
		File({ size }) => "file of ${size.to_str()}"
		Folder => "folder"
		Link => "link"
		Other => "other"
	}
	"${name}: ${what}${if (is_hidden) ", hidden" else ""}"
}

# tag::open-in-folder[]
## A file's text comes back, or the folder itself.
open : Worker.Task(Order, [Text(Str), Inside(Files.Folder)], [Unopened(Files.OpenError), Unread])
open = Worker.task({
	name: "roc-native-macos.tests/folders/open",
	run!: |{ folder, path, wanted }| match wanted {
		AFile => {
			file = folder.open_file!(path) ? |why| Unopened(why)
			text = file.contents_utf8!({}) ? |_| Unread
			Ok(Text("${file.name()}, ${file.mime()}: ${text.trim()}"))
		}
		AFolder => Ok(Inside(folder.open_folder!(path) ? |why| Unopened(why)))
	},
})

# end::open-in-folder[]

## Open the folder's `sub` until the app may hold no more. Then let them go, and open it
## once more.
hold : Worker.Task(Files.Folder, Str, Worker.Never)
hold = Worker.task({
	name: "roc-native-macos.tests/folders/hold",
	run!: |folder| {
		var $held = []
		while True {
			match folder.open_folder!("sub") {
				Ok(inside) => {
					$held = $held.append(inside)
				}
				Err(why) => {
					count = $held.len()
					$held = []
					after = match folder.open_folder!("sub") {
						Ok(_) => "opened again"
						Err(still) => Str.inspect(still)
					}
					return Ok("${count.to_str()} held, then ${Str.inspect(why)}, then ${after}")
				}
			}
		}
	},
})

Model : {
	path : Str,
	folder : [Nothing, Held(Files.Folder)],
	asked : [Idle, Listing(Files.Folder, Bool), Opening(Order), Holding(Files.Folder)],
	lines : List(Str),
	answer : Str,
}

Action : [ListDir(Bool), OpenFile, OpenFolder, Hold]

Msg : [
	ChooseFolder,
	ChooseMixed,
	MixedChosen(Try(Files.PickFilesResult, Files.PickFilesError)),
	FolderChosen(Try(Files.PickFolderResult, Files.PickFolderError)),
	Given(Files.Received),
	SetPath(Str),
	Ask(Action),
	Listed(Try(Worker.Frame(List(Str)), Worker.StreamError(Files.ListError))),
	Opened(Try([Text(Str), Inside(Files.Folder)], Worker.Error([Unopened(Files.OpenError), Unread]))),
	HeldResult(Try(Str, Worker.Error(Worker.Never))),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ path: "", folder: Nothing, asked: Idle, lines: [], answer: "Nothing asked" }, Tea.none())

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	ChooseMixed => (model, Tea.send(Files.pick_files({ selection: MultipleFiles, filters: ["txt"], folders: Take }), |answer| MixedChosen(answer)))
	MixedChosen(Ok(PickedFiles(received))) => update(model, Given(received))
	MixedChosen(Ok(Canceled)) => ({ ..model, answer: "Canceled" }, Tea.none())
	MixedChosen(Err(why)) => ({ ..model, answer: "No files: ${Str.inspect(why)}" }, Tea.none())
	# tag::pick-folder[]
	ChooseFolder => (model, Tea.send(Files.pick_folder(), |answer| FolderChosen(answer)))
	FolderChosen(Ok(PickedFolder(folder))) => ({ ..model, folder: Held(folder), answer: "Chose ${folder.name()}" }, Tea.none())
	FolderChosen(Ok(Canceled)) => ({ ..model, answer: "Canceled" }, Tea.none())
	FolderChosen(Err(why)) => ({ ..model, answer: "No folder: ${Str.inspect(why)}" }, Tea.none())
	# end::pick-folder[]
	# tag::given-folders[]
	## The first folder is the one to list, and the answer names all that came.
	Given({ files, folders, refused }) => {
		names = files.map(|file| file.name()).concat(folders.map(|folder| "${folder.name()}/"))
		next_folder = match folders.first() {
			Ok(folder) => Held(folder)
			Err(_) => model.folder
		}
		({ ..model, folder: next_folder, answer: "Got ${if (names.is_empty()) "nothing" else Str.join_with(names, ", ")}, ${refused.to_str()} refused" }, Tea.none())
	}
	# end::given-folders[]
	SetPath(path) => ({ ..model, path }, Tea.none())
	Ask(action) => match model.folder {
		Nothing => (model, Tea.none())
		Held(folder) => {
			(asked, cmd) = match action {
				ListDir(all) => (Listing(folder, all), Tea.latest("ask", list.ask({ folder, all }), |frame| Listed(frame)))
				OpenFile => {
					order = { folder, path: model.path, wanted: AFile }
					(Opening(order), Tea.latest("ask", open.ask(order), |answer| Opened(answer)))
				}
				OpenFolder => {
					order = { folder, path: model.path, wanted: AFolder }
					(Opening(order), Tea.latest("ask", open.ask(order), |answer| Opened(answer)))
				}
				Hold => (Holding(folder), Tea.latest("ask", hold.ask(folder), |answer| HeldResult(answer)))
			}
			({ ..model, asked, lines: [] }, cmd)
		}
	}
	Listed(Ok(Updates(pieces))) => ({ ..model, lines: pieces.fold(model.lines, |all, piece| all.concat(piece)) }, Tea.none())
	Listed(Ok(Ended)) => ({ ..model, answer: "Listed" }, Tea.none())
	Listed(Err(why)) => ({ ..model, answer: "Not listed: ${Str.inspect(why)}" }, Tea.none())
	Opened(Ok(Text(text))) => ({ ..model, answer: text }, Tea.none())
	Opened(Ok(Inside(folder))) => ({ ..model, folder: Held(folder), answer: "Now in ${Str.inspect(folder)}" }, Tea.none())
	Opened(Err(Failed(Unopened(why)))) => ({ ..model, answer: "Not opened: ${Str.inspect(why)}" }, Tea.none())
	Opened(Err(why)) => ({ ..model, answer: "Lost: ${Str.inspect(why)}" }, Tea.none())
	HeldResult(answer) => ({ ..model, answer: answer ?? "Lost" }, Tea.none())
}

view : Model -> Tea.View(Msg)
view = |model|
	Ui.vstack(
		{ spacing: 10, align: Fill, padding: All(12), width: AtLeast(420) },
		[
			Ui.button("Choose Folder…", { on_press: ChooseFolder }),
			Ui.button("Choose Mixed…", { on_press: ChooseMixed }),
			Ui.file_button("Choose Mixed Button…", { on_files: |received| Given(received), selection: MultipleFiles, filters: ["txt"], folders: Take }),
			# tag::drop-folders[]
			Ui.drop_zone({ on_drop: |received| Given(received), folders: Take }, Ui.text("Drop files or folders", {})),
			Ui.paste_files({ on_files: |received| Given(received), folders: Take }),
			# end::drop-folders[]
			Ui.drop_zone({ on_drop: |received| Given(received) }, Ui.text("Drop files", {})),
			Ui.text_field(model.path, { label: "Path", on_input: |text| SetPath(text) }),
			Ui.hstack(
				{},
				[
					Ui.button("List", { on_press: Ask(ListDir(False)) }),
					Ui.button("List All", { on_press: Ask(ListDir(True)) }),
					Ui.button("Open File", { on_press: Ask(OpenFile) }),
					Ui.button("Open Folder", { on_press: Ask(OpenFolder) }),
					Ui.button("Hold", { on_press: Ask(Hold) }),
				],
			),
			Ui.vstack({}, model.lines.map(|line| Ui.text(line, {}))),
			Ui.text(model.answer, {}),
		],
	)
