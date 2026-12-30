app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Files
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.files, Grants.workers])

## A list of files. Space shows the selected one in Quick Look and closes it again, and
## the arrows go to the next one while it is open.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view }).with_workers([build.registration()])

Model : {
	files : List(Files.File),
	chosen : U64,
	is_open : Bool,
	has_sheet : Bool,
	list_says : { times : U64, answer : Str },
	other_says : { times : U64, answer : Str },
}

Msg : [
	FilesChosen(Files.Received),
	AddBuilt,
	BuiltDone(Try(Files.File, Worker.Error([Unwritable]))),
	RemoveAll,
	ShowSheet,
	CloseSheet,
	PreviewElsewhere,
	Select(U64),
	TogglePreview,
	ListClosed(Try([Closed], Files.QuickLookError)),
	OtherClosed(Try([Closed], Files.QuickLookError)),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || (
	{
		files: [],
		chosen: 0,
		is_open: Bool.False,
		has_sheet: Bool.False,
		list_says: { times: 0, answer: "" },
		other_says: { times: 0, answer: "" },
	},
	Tea.none(),
)

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	FilesChosen({ files, .. }) => ({ ..model, files: model.files.concat(files) }, Tea.none())
	AddBuilt => (model, Tea.send(build.ask({}), |res| BuiltDone(res)))
	BuiltDone(answer) => match answer {
		Ok(file) => ({ ..model, files: model.files.append(file) }, Tea.none())
		Err(_) => (model, Tea.none())
	}
	RemoveAll => ({ ..model, files: [], is_open: Bool.False }, Tea.cancel("list-ql"))
	ShowSheet => ({ ..model, has_sheet: Bool.True }, Tea.none())
	CloseSheet => ({ ..model, has_sheet: Bool.False }, Tea.none())
	PreviewElsewhere => match model.files.first() {
		Ok(file) => (model, Tea.latest("other-ql", Files.quick_look(file), |res| OtherClosed(res)))
		Err(_) => (model, Tea.none())
	}
	Select(index) =>
		if model.is_open and index != model.chosen {
			match model.files.get(index) {
				Ok(file) => ({ ..model, chosen: index }, Tea.latest("list-ql", Files.quick_look(file), |res| ListClosed(res)))
				Err(_) => ({ ..model, chosen: index }, Tea.none())
			}
		} else {
			({ ..model, chosen: index }, Tea.none())
		}
	# tag::space-asks[]
	TogglePreview =>
		if model.is_open {
			({ ..model, is_open: Bool.False }, Tea.cancel("list-ql"))
		} else {
			match model.files.get(model.chosen) {
				Ok(file) => ({ ..model, is_open: Bool.True }, Tea.latest("list-ql", Files.quick_look(file), |res| ListClosed(res)))
				Err(_) => (model, Tea.none())
			}
		}
	# end::space-asks[]
	ListClosed(answer) => (
		{
			..model,
			is_open: Bool.False,
			list_says: { times: model.list_says.times + 1, answer: Str.inspect(answer) },
		},
		Tea.none(),
	)
	OtherClosed(answer) => (
		{
			..model,
			other_says: { times: model.other_says.times + 1, answer: Str.inspect(answer) },
		},
		Tea.none(),
	)
}

view : Model -> Tea.View(Msg)
view = |model| Ui.vstack(
	{ spacing: 10, padding: All(12), width: AtLeast(400), align: Fill },
	[
		Ui.hstack(
			{},
			[
				Ui.file_button("Choose Files…", { on_files: |r| FilesChosen(r), selection: MultipleFiles }),
				Ui.button("Add a Built File", { on_press: AddBuilt }),
				Ui.button("Remove All", { on_press: RemoveAll }),
				Ui.button("Show Sheet", { on_press: ShowSheet }),
				Ui.button("Preview Elsewhere", { on_press: PreviewElsewhere }),
			],
		),
		file_list(model),
		Ui.text("List ${model.list_says.times.to_str()}: ${model.list_says.answer}", {}),
		Ui.text("Elsewhere ${model.other_says.times.to_str()}: ${model.other_says.answer}", {}),
		# tag::space-previews[]
		Ui.shortcut([Ui.plain_key(" ")], { on_key: TogglePreview }),
		# end::space-previews[]
		Ui.sheet(
			{
				presentation: if (model.has_sheet) Presented else Dismissed,
				on_cancel: Handled(CloseSheet),
				label: "Sheet",
			},
			Ui.vstack(
				{ padding: All(20) },
				[
					Ui.button("Preview from the Sheet", { on_press: TogglePreview }),
					Ui.button("Done", { on_press: CloseSheet }),
				],
			),
		),
	],
)

file_list : Model -> Tea.View(Msg)
file_list = |model| Ui.list(
	{ label: "Files", opening_height: 120 },
	model.files.map_with_index(
		|file, index| Ui.row(
			{
				key: Key(index.to_str()),
				selected: if (index == model.chosen) Selected else Unselected,
				on_select: Handled(Select(index)),
			},
			[Ui.text(file.name(), {})],
		),
	),
)

build : Worker.Task({}, Files.File, [Unwritable])
build = Worker.task({
	name: "roc-native-macos.fixture/quick-look/build",
	run!: |_| {
		out = Files.build!({ name: "built.txt" })
		out.append!("built".to_utf8()).map_err(|_| Unwritable)?
		Ok(out.finish!())
	},
})
