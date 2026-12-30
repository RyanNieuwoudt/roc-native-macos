app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Clipboard
import pf.Clock
import pf.Files exposing [File, Received]
import pf.Format
import pf.Grants
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker
import pf.Workspace

grants = Grants.use([Grants.workers, Grants.files, Grants.clipboard, Grants.open_files, Grants.open_urls({ schemes: ["https", "mailto"] })])

## Pick files with the open panel or drop them from Finder. The list
## stores `File` handles, and a job reads what Inspect shows of them.
## Inspect shows the SHA-256 digest, preview and file URL.
## Keep Open holds each file for a second longer than the one after it.
## The first file can be dragged out, with each answer that an app can give.
## Save Copy… opens a save panel. Clear empties the list and selection.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view }).with_workers([look.registration(), build.registration(), begun.registration([in_parts.registration()])])

## The file whose details the app is showing.
Selected : [Nothing, Picked(File)]

## What the app does when somebody takes the first file.
DropAnswer : [Give, Refuse, Forget, GiveTwice]

Model : {
	files : List(File),
	refused : U64,
	second_zone : Bool,
	selected : Selected,
	digest : Str,
	look : Look,
	url : Str,
	in_parts : Str,
	saved : Str,
	copied : Str,
	handed_over : Str,
	drop_answer : DropAnswer,
	dropped : Str,
}

Msg : [
	NoOp,
	Receive(Received),
	KeepOpen,
	ToggleSecondZone,
	Clear,
	FocusChoose,
	PastedText(Try(Str, [TooLarge, Unavailable])),
	CopyHtml,
	CopyPicture,
	CopyFiles,
	CopyBuiltFile,
	CopyBuilt(Try(File, Worker.Error([Unwritable]))),
	Copied(Try({}, Str)),
	OpenUrl(Str),
	OpenFirstFile,
	ShowInFinder,
	OpenBuiltFile,
	OpenBuilt(Try(File, Worker.Error([Unwritable]))),
	Opened(Try(Str, Str)),
	NextAnswer,
	DroppedOn(Files.DropPlace),
	DropFinished(Try({}, Files.FinishDropError)),
	FirstChunk(File),
	OtherChunks(File),
	PartsDone(Try(Str, Worker.Error(Worker.Never))),
	Inspect(File),
	Digested(Try(List(Files.Digested), [Refused])),
	Looked(Try(Look, Worker.Error(Worker.Never))),
	GotUrl(Try(Str, Files.FileError)),
	SaveCopy,
	Saved(Try(Files.SaveResult, Files.SaveError)),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || (
	{
		files: [],
		refused: 0,
		second_zone: Bool.False,
		selected: Nothing,
		digest: "",
		look: no_look,
		url: "",
		in_parts: "",
		saved: "",
		copied: "Nothing copied",
		handed_over: "Nothing opened",
		drop_answer: Give,
		dropped: "Nothing dropped",
	},
	Tea.none(),
)

## The looks the inspector shares.
Theme : {
	caption : Ui.TextProps,
	field : Ui.TextProps,
	panel : Ui.BoxProps,
}

theme : Theme
theme = {
	caption: { style: Caption1, color: SecondaryLabel },
	field: { style: Callout, design: Monospaced, overflow: TruncateMiddle, width: Fill, squeeze: Yield },
	panel: { border: Line({ color: Separator, width: 1 }), width: Fill },
}

build : Worker.Task({}, File, [Unwritable])
build = Worker.task({
	name: "roc-native-macos.fixture/files/build",
	run!: |_| {
		out = Files.build!({ name: "built.txt" })
		out.append!("built".to_utf8()).map_err(|_| Unwritable)?
		Ok(out.finish!())
	},
})

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	NoOp => (model, Tea.none())
	Receive({ files, refused, .. }) => ({ ..model, files: model.files.concat(files), refused: model.refused + refused }, Tea.none())
	# Only a request's own answer names its file, so after Clear each file stays open
	# until its timer fires, the last file's first.
	KeepOpen => (
		model,
		Tea.batch(
			model.files.map_with_index(
				|file, index| Tea.send(Clock.timer((model.files.len() - index).to_u32_wrap() * 1_000).map_ok(|_| file.name()), |_| NoOp),
			),
		),
	)
	ToggleSecondZone => ({ ..model, second_zone: !model.second_zone }, Tea.none())
	Clear => (
		{ ..model, files: [], selected: Nothing, refused: 0 },
		Tea.batch([Tea.cancel("digest"), Tea.cancel("look"), Tea.cancel("url")]),
	)
	FocusChoose => (model, Tea.focus("choose"))
	PastedText(pasted) => ({ ..model, copied: pasted.map_ok(|text| "Pasted ${text}") ?? "Nothing pasted" }, Tea.none())
	CopyHtml => (model, Tea.send(Clipboard.copy_html({ html: "<b>Tee ✓</b>", text: "Tee ✓" }).map_err(Str.inspect), |answer| Copied(answer)))
	CopyPicture => match model.files.first() {
		Ok(file) => (model, Tea.send(Clipboard.copy_png(file).map_err(Str.inspect), |answer| Copied(answer)))
		Err(_) => (model, Tea.none())
	}
	CopyFiles => (model, Tea.send(Clipboard.copy_files(model.files).map_err(Str.inspect), |answer| Copied(answer)))
	CopyBuiltFile => (model, Tea.send(build.ask({}), |answer| CopyBuilt(answer)))
	CopyBuilt(answer) => (model, Tea.send(Clipboard.copy_files(answer.map_ok(|file| [file]) ?? []).map_err(Str.inspect), |copied| Copied(copied)))
	Copied(Ok({})) => ({ ..model, copied: "Copied" }, Tea.none())
	Copied(Err(why)) => ({ ..model, copied: "Not copied: ${why}" }, Tea.none())
	OpenUrl(url) => (model, Tea.send(Workspace.open_url(url).map_ok(|_| "Opened").map_err(Str.inspect), |answer| Opened(answer)))
	OpenFirstFile => match model.files.first() {
		Ok(file) => (model, Tea.send(Workspace.open_file(file).map_ok(|_| "Opened").map_err(Str.inspect), |answer| Opened(answer)))
		Err(_) => (model, Tea.none())
	}
	ShowInFinder => (model, Tea.send(Workspace.show_in_finder(model.files).map_ok(|{ missing }| "Shown, ${missing.to_str()} missing").map_err(Str.inspect), |answer| Opened(answer)))
	OpenBuiltFile => (model, Tea.send(build.ask({}), |answer| OpenBuilt(answer)))
	OpenBuilt(Ok(file)) => (model, Tea.send(Workspace.open_file(file).map_ok(|_| "Opened").map_err(Str.inspect), |answer| Opened(answer)))
	OpenBuilt(Err(_)) => (model, Tea.none())
	Opened(Ok(done)) => ({ ..model, handed_over: done }, Tea.none())
	Opened(Err(why)) => ({ ..model, handed_over: "Not opened: ${why}" }, Tea.none())
	NextAnswer => ({ ..model, drop_answer: next_answer(model.drop_answer) }, Tea.none())
	DroppedOn(place) => {
		file = model.files.first().map_err(|_| NoFile)
		finish = |made| Tea.send(Files.finish_drop(place, made), |answer| DropFinished(answer))
		cmds = match model.drop_answer {
			Give => [finish(file)]
			Refuse => [finish(Err(NoFile))]
			Forget => []
			GiveTwice => [finish(file), finish(file)]
		}
		({ ..model, dropped: "Dropped" }, Tea.batch(cmds))
	}
	DropFinished(answer) => (
		{
			..model,
			dropped: "${model.dropped}, ${
				match answer {
					Ok({}) => "done"
					Err(why) => Str.inspect(why)
				}
			}",
		},
		Tea.none(),
	)
	FirstChunk(file) => (model, Tea.latest("parts", in_parts.ask({ init: Value(file), input: Bool.False }), |result| PartsDone(result)))
	OtherChunks(file) => (model, Tea.latest("parts", in_parts.ask({ init: Value(file), input: Bool.True }), |result| PartsDone(result)))
	PartsDone(result) => ({ ..model, in_parts: result ?? "no answer" }, Tea.none())
	Inspect(file) => (
		{
			..model,
			selected: Picked(file),
			digest: "…",
			look: { start: "…", whole: "…", chunks: "…", digest: "…" },
			url: "…",
		},
		Tea.batch([
			Tea.latest("digest", Files.sha256([file]), |result| Digested(result)),
			Tea.latest("look", look.ask(file), |result| Looked(result)),
			Tea.latest("url", Files.object_url(file), |result| GotUrl(result)),
		]),
	)
	Digested(result) => (
		{
			..model,
			digest: match result {
				Ok([{ digest: Ok(bytes), .. }]) => hex(bytes)
				Ok([{ digest: Err(e), .. }]) => "unavailable (${Str.inspect(e)})"
				_ => "refused"
			},
		},
		Tea.none(),
	)
	Looked(result) => (
		{
			..model,
			look: match result {
				Ok(seen) => seen
				Err(e) => { ..no_look, start: "no answer (${Str.inspect(e)})" }
			},
		},
		Tea.none(),
	)
	GotUrl(result) => (
		{
			..model,
			url: match result {
				Ok(url) => url
				Err(e) => "none (${Str.inspect(e)})"
			},
		},
		Tea.none(),
	)
	SaveCopy => match model.selected {
		Picked(f) => (model, Tea.send(Files.save_file(f, { suggested_name: "Copy of ${f.name()}" }), |result| Saved(result)))
		Nothing => (model, Tea.none())
	}
	Saved(result) => (
		{
			..model,
			saved: match result {
				Ok(Saved(f)) => "Saved ${f.name()}, ${Format.bytes(f.size(), Format.en_us)}."
				Ok(Canceled) => "Not saved."
				Err(why) => "Not saved: ${Str.inspect(why)}."
			},
		},
		Tea.none(),
	)
}

view : Model -> Tea.View(Msg)
view = |model|
	Ui.vstack(
		{ spacing: 14, align: Fill, padding: All(6), width: AtLeast(520) },
		[
			Ui.hstack(
				{},
				[
					Ui.text("File inspector", { style: Title2, weight: Semibold }),
					Ui.spacer(),
					Ui.file_button("Choose Files…", { focus_name: Named("choose"), on_files: |received| Receive(received), selection: MultipleFiles, icon: Symbol("doc.badge.plus") }),
					Ui.button("Keep Open", { on_press: KeepOpen, enabled: !model.files.is_empty() }),
					Ui.button("Second Zone", { on_press: ToggleSecondZone }),
					Ui.button("Clear", { on_press: Clear, enabled: !model.files.is_empty() }),
				],
			),
			Ui.paste_files({ on_files: |received| Receive(received), pictures: Take }),
			Ui.paste_text({ on_text: |pasted| PastedText(pasted) }),
			Ui.shortcut([Ui.command_key("l")], { on_key: FocusChoose }),
			Ui.drop_zone(
				{ on_drop: |received| Receive(received), padding: All(24) },
				Ui.vstack(
					{ spacing: 4, align: Center, width: Fill },
					[
						Ui.image("arrow.down.doc", { style: Title1, color: Accent }),
						Ui.text("Drop files here", { style: Headline, color: SecondaryLabel }),
						Ui.text("Choose a file to see its digest, preview, and URL.", { style: Caption1, color: TertiaryLabel }),
					],
				),
			),
			if model.second_zone {
				Ui.drop_zone({ on_drop: |received| Receive(received) }, Ui.text("Or here", theme.caption))
			} else {
				Ui.empty()
			},
			Ui.text(summary({ files: model.files, refused: model.refused }), theme.caption),
			copy_buttons(model.copied),
			open_buttons(model.handed_over),
			drag_row(model),
			if model.files.is_empty() {
				Ui.empty()
			} else {
				Ui.box(
					{ ..theme.panel, padding: Axes({ horizontal: 10, vertical: 6 }) },
					Ui.vstack(
						{ spacing: 4, align: Fill },
						# The same file can occur more than once, once in each slot.
						model.files.map(
							|file| Ui.hstack(
								{},
								[
									Ui.image("doc", { style: Title3, color: Accent }),
									Ui.vstack(
										{ spacing: 1 },
										[
											Ui.text(file.name(), { overflow: TruncateMiddle }),
											Ui.text("${Format.bytes(file.size(), Format.en_us)} · ${kind(file)}", theme.caption),
										],
									),
									Ui.spacer(),
									Ui.button("First chunk", { on_press: FirstChunk(file), size: Small }),
									Ui.button("Other chunks", { on_press: OtherChunks(file), size: Small }),
									Ui.button("Inspect", { on_press: Inspect(file), size: Small }),
								],
							),
						),
					),
				)
			},
			match model.selected {
				Picked(f) =>
					Ui.box(
						{ ..theme.panel, fill: TextBackground, radius: 12, padding: All(16) },
						Ui.vstack(
							{ spacing: 8, align: Fill },
							[
								Ui.hstack(
									{},
									[
										Ui.image("doc.text.magnifyingglass", { style: Title2, color: Accent }),
										Ui.text(f.name(), { style: Headline, overflow: TruncateMiddle, squeeze: Yield }),
										Ui.spacer(),
										Ui.button("Save Copy…", { on_press: SaveCopy, icon: Symbol("square.and.arrow.down") }),
									],
								),
								Ui.divider(),
								detail("SHA-256", model.digest),
								detail("Starts", model.look.start),
								detail("Whole", model.look.whole),
								detail("Chunks", model.look.chunks),
								detail("In a job", model.look.digest),
								detail("URL", model.url),
								if (model.saved.is_empty()) Ui.empty() else Ui.text(model.saved, theme.caption),
							],
						),
					)
				Nothing => Ui.empty()
			},
			if (model.in_parts.is_empty()) Ui.empty() else Ui.text(model.in_parts, theme.caption),
		],
	)

## Each button copies the files of the list, or one that a job built.
copy_buttons : Str -> Tea.View(Msg)
copy_buttons = |copied|
	Ui.hstack(
		{},
		[
			Ui.button("Copy HTML", { on_press: CopyHtml, size: Small }),
			Ui.button("Copy picture", { on_press: CopyPicture, size: Small }),
			Ui.button("Copy files", { on_press: CopyFiles, size: Small }),
			Ui.button("Copy a built file", { on_press: CopyBuiltFile, size: Small }),
			Ui.text(copied, theme.caption),
		],
	)

## Each button opens a URL, the first file of the list, or one that a job built.
open_buttons : Str -> Tea.View(Msg)
open_buttons = |handed_over|
	Ui.hstack(
		{},
		[
			Ui.button("Open page", { on_press: OpenUrl("https://example.com/a?b=c#d"), size: Small }),
			Ui.button("Write mail", { on_press: OpenUrl("MAILTO:ada@example.com?subject=Two%20words"), size: Small }),
			Ui.button("Open settings", { on_press: OpenUrl("x-apple.systempreferences:com.apple.Localization"), size: Small }),
			Ui.button("Open bad URL", { on_press: OpenUrl("https://example.com/two words"), size: Small }),
			Ui.button("Open file", { on_press: OpenFirstFile, size: Small }),
			Ui.button("Show in Finder", { on_press: ShowInFinder, size: Small }),
			Ui.button("Open a built file", { on_press: OpenBuiltFile, size: Small }),
			Ui.text(handed_over, theme.caption),
		],
	)

## The name says which answer comes, so each has a file of its own.
drag_row : Model -> Tea.View(Msg)
drag_row = |model|
	Ui.hstack(
		{},
		[
			match model.files.first() {
				Ok(file) =>
					Ui.drag_source(
						{
							name: "${Str.inspect(model.drop_answer)}/${file.name()}",
							on_drop: |place| DroppedOn(place),
						},
						Ui.hstack(
							{},
							[
								Ui.text("Drag the first file", {}),
								Ui.button("Next answer", { on_press: NextAnswer, size: Small }),
							],
						),
					)
				Err(_) => Ui.empty()
			},
			Ui.text("Answer: ${Str.inspect(model.drop_answer)}", theme.caption),
			Ui.text(model.dropped, theme.caption),
		],
	)

next_answer : DropAnswer -> DropAnswer
next_answer = |answer| match answer {
	Give => Refuse
	Refuse => Forget
	Forget => GiveTwice
	GiveTwice => Give
}

## One labelled line of the detail panel.
detail : Str, Str -> Tea.View(Msg)
detail = |label, value|
	Ui.hstack(
		{ align: FirstBaseline },
		[
			Ui.text(label, { ..theme.caption, align: Trailing, width: Fixed(64) }),
			Ui.text(value, theme.field),
		],
	)

## What each way to read a file answers, for people.
Look : { start : Str, whole : Str, chunks : Str, digest : Str }

no_look : Look
no_look = { start: "", whole: "", chunks: "", digest: "" }

## Read the start of a file, all of it as text if it is short, all of it
## in chunks, and its SHA-256 digest.
look : Worker.Task(File, Look, Worker.Never)
look = Worker.task({
	name: "roc-native-macos.fixture/files/look",
	run!: |file| {
		start = match file.read!({ start: 0, len: file.size().min(200) }) {
			Ok(bytes) => as_text(bytes)
			Err(e) => "unreadable (${Str.inspect(e)})"
		}
		whole = match file.contents_utf8!({ max_bytes: 21 }) {
			Ok(text) => "${text.count_utf8_bytes().to_str()} bytes of text"
			Err(e) => Str.inspect(e)
		}
		chunks = described(count_chunks!(file.chunks(), no_chunks))
		digest = match file.sha256!() {
			Ok(bytes) => hex(bytes)
			Err(Unreadable) => "Unreadable"
		}
		Ok({ start, whole, chunks, digest })
	},
})

Chunks : Stream(Try(List(U8), [Unreadable]))

## The chunks that came, and how they ended.
Counted : { count : U64, bytes : U64, ended : Str }

no_chunks : Counted
no_chunks = { count: 0, bytes: 0, ended: "complete" }

count_chunks! : Chunks, Counted => Counted
count_chunks! = |chunks, before| {
	var $counted = before
	for! chunk in chunks {
		$counted = counted($counted, chunk)
	}
	$counted
}

counted : Counted, Try(List(U8), [Unreadable]) -> Counted
counted = |before, chunk| match chunk {
	Ok(bytes) => { ..before, count: before.count + 1, bytes: before.bytes + bytes.len() }
	Err(e) => { ..before, ended: Str.inspect(e) }
}

described : Counted -> Str
described = |{ count, bytes, ended }| "${count.to_str()} with ${bytes.to_str()} bytes, ${ended}"

## The worker keeps the stream between the two jobs, so a spec can change the
## file after one chunk of it has been read.
begun : Worker.Preparation(File, { first : Counted, others : Chunks }, Worker.Never)
begun = Worker.preparation({
	name: "roc-native-macos.fixture/files/begun",
	prepare!: |file| Ok(
		match file.chunks().next!() {
			One({ item, rest }) => { first: counted(no_chunks, item), others: rest }
			Skip({ rest }) => { first: no_chunks, others: rest }
			Done => { first: no_chunks, others: file.chunks() }
		},
	),
})

in_parts = begun.task({
	name: "roc-native-macos.fixture/files/in-parts",
	run!: |{ first, others }, goes_on| Ok(described(if (goes_on) count_chunks!(others, first) else first)),
})

summary : { files : List(File), refused : U64 } -> Str
summary = |{ files, refused }| {
	held = match files.len() {
		0 => "No files yet"
		1 => "1 file"
		n => "${n.to_str()} files"
	}
	if (refused == 0) held else "${held} (${refused.to_str()} refused)"
}

## A file's type as the host guessed it.
kind : File -> Str
kind = |f| if (f.mime().is_empty()) "unknown type" else f.mime()

## Lowercase hexadecimal.
hex : List(U8) -> Str
hex = |bytes| {
	digits = "0123456789abcdef".to_utf8()
	var $out = []
	for b in bytes {
		$out = $out.append(digits.get((b // 16).to_u64()) ?? '?').append(digits.get((b % 16).to_u64()) ?? '?')
	}
	Str.from_utf8($out) ?? ""
}

## Show trimmed UTF-8 text, allowing up to three trailing bytes to be
## discarded in case the preview ends mid-character. Show "binary" for a
## NUL byte or when no attempted prefix decodes.
as_text : List(U8) -> Str
as_text = |bytes| {
	if bytes.contains(0) {
		return "binary"
	}
	var $drop = 0.U64
	while $drop < 4 and $drop <= bytes.len() {
		match Str.from_utf8(bytes.take_first(bytes.len() - $drop)) {
			Ok(text) => return text.trim()
			Err(_) => {}
		}
		$drop = $drop + 1
	}
	"binary"
}

## Encode each byte as two lowercase hex digits.
expect hex([0, 15, 16, 255]) == "000f10ff"

## Trim trailing whitespace from the preview.
expect as_text("hello\n".to_utf8()) == "hello"

## A NUL byte marks the preview as binary.
expect as_text([104, 105, 0]) == "binary"

## Keep the readable prefix when the preview ends inside a character.
expect as_text([104, 105, 0xE2, 0x82]) == "hi"

## Show binary when no tested prefix is valid UTF-8.
expect as_text([0xFF, 0xFE, 0xFD, 0xFC, 0xFB]) == "binary"
