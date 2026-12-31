app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Files exposing [File]
import pf.Grants
import pf.Sqlite
import pf.Tcp
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers, Grants.files, Grants.sqlite, Grants.tcp({ endpoints: [Exact("127.0.0.1", 47_017)] })])

## What the platform does with files and databases, for a run in the App
## Sandbox. Each action adds what happened to one report. The same app runs
## outside the sandbox, where every line must be the same.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view }).with_workers([own.registration(), server.registration(), given.registration(), read_back.registration()])

## The app's own places, which are in its container inside the sandbox.
own : Worker.Task({}, List(Str), Worker.Never)
own = Worker.task({
	name: "roc-native-macos.fixture/sandbox/own",
	run!: |_| Ok([
		"Own database: ${own_database!()}",
		"Large sort: ${large_sort!()}",
		"Built and stored: ${built_and_stored!()}",
	]),
})

## The server of the checks (tests/tool/tcp_server.zig), on this Mac. HTTP needs
## the same entitlement.
server : Worker.Task({}, List(Str), Worker.Never)
server = Worker.task({
	name: "roc-native-macos.fixture/sandbox/server",
	run!: |_| Ok(["Local server: ${greeted!()}"]),
})

greeted! : () => Str
greeted! = ||
	match Tcp.connect!({ host: "127.0.0.1", port: 47_017 }) {
		Err(problem) => Str.inspect(problem)
		Ok(connection) => match connection.write!("greet\n".to_utf8()) {
			Err(problem) => Str.inspect(problem)
			Ok(_) => match connection.read!(4096) {
				Ok(bytes) => Str.from_utf8_lossy(bytes).trim()
				Err(problem) => Str.inspect(problem)
			}
		}
	}

own_database! : () => Str
own_database! = || {
	db = match Sqlite.open_app_db!({ name: "own" }) {
		Ok(found) => found
		Err(problem) => return Str.inspect(problem)
	}
	made = db.execute!({ sql: "CREATE TABLE IF NOT EXISTS notes (note TEXT NOT NULL)" }).map_ok(|_| {})
	added = db.execute!({ sql: "INSERT INTO notes VALUES (?1)", params: [Text("A note")] }).map_ok(|_| {})
	if (made.is_ok() and added.is_ok()) "written" else Str.inspect((made, added))
}

## More than SQLite keeps in memory, so it needs a temporary file.
large_sort! : () => Str
large_sort! = ||
	match Sqlite.open_app_db!({ name: "own" }) {
		Err(problem) => Str.inspect(problem)
		Ok(db) => {
			match db.query!({ sql: "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 40000) SELECT count(DISTINCT printf('%0200d', i)) FROM n" }) {
				Ok(found) => Str.inspect(found.rows)
				Err(problem) => Str.inspect(problem)
			}
		}
	}

built_and_stored! : () => Str
built_and_stored! = || {
	out = Files.build!({ name: "built.txt" })
	match out.append!("built in a job\n".to_utf8()) {
		Ok(_) => {}
		Err(problem) => return Str.inspect(problem)
	}
	match Files.store!("built", out.finish!()) {
		Ok({}) => {}
		Err(problem) => return Str.inspect(problem)
	}
	match Files.stored!("built") {
		Ok(file) => contents!(file)
		Err(problem) => Str.inspect(problem)
	}
}

## What an app does with a file that a person gives it.
given : Worker.Task(List(File), List(Str), Worker.Never)
given = Worker.task({
	name: "roc-native-macos.fixture/sandbox/given",
	run!: |files| {
		var $lines = []
		for file in files {
			$lines = $lines.append("${file.name()} read: ${contents!(file)}").append("${file.name()} stored: ${stored!(file)}")
			if file.name().ends_with(".db") {
				$lines = $lines.append("${file.name()} as a database: ${database!(file)}")
			}
		}
		Ok($lines)
	},
})

stored! : File => Str
stored! = |file|
	match Files.store!("given", file) {
		Err(problem) => Str.inspect(problem)
		Ok({}) => match Files.stored!("given") {
			Ok(copy) => "${copy.size().to_str()} bytes"
			Err(problem) => Str.inspect(problem)
		}
	}

database! : File => Str
database! = |file|
	match Sqlite.open_readonly_file!(file) {
		Err(problem) => Str.inspect(problem)
		Ok(db) => match db.query!({ sql: "SELECT * FROM notes" }) {
			Ok(found) => Str.inspect(found.rows)
			Err(problem) => Str.inspect(problem)
		}
	}

read_back : Worker.Task(File, Str, Worker.Never)
read_back = Worker.task({
	name: "roc-native-macos.fixture/sandbox/read-back",
	run!: |file| Ok("Saved ${file.name()}: ${contents!(file)}"),
})

## A short text as it is, and of anything else the size.
contents! : File => Str
contents! = |file|
	match file.contents!({}) {
		Err(problem) => Str.inspect(problem)
		Ok(bytes) => match Str.from_utf8(bytes) {
			Ok(text) if text.count_utf8_bytes() < 80 => text.trim()
			_ => "${bytes.len().to_str()} bytes"
		}
	}

Model : {
	lines : List(Str),
	held : List(File),
}

Msg : [
	LookOwn,
	AskServer,
	Take(Files.Received),
	LookAgain,
	SaveFirst,
	RememberFirst,
	OpenRemembered,
	JobLines(Try(List(Str), Worker.Error(Worker.Never))),
	ReadBackDone(Try(Str, Worker.Error(Worker.Never))),
	Saved(Try(Files.SaveResult, Files.SaveError)),
	Remembered(Try({}, Files.RememberError)),
	Reopened(Try(File, Files.RememberedError)),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ lines: [], held: [] }, Tea.none())

append_lines : Model, List(Str) -> Model
append_lines = |model, more| { ..model, lines: model.lines.concat(more) }

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	LookOwn => (model, Tea.send(own.ask({}), |result| JobLines(result)))
	AskServer => (model, Tea.send(server.ask({}), |result| JobLines(result)))
	Take({ files, refused, .. }) => (
		{ held: files, lines: model.lines.append("Given ${files.len().to_str()}, refused ${refused.to_str()}") },
		if (files.is_empty()) Tea.none() else Tea.send(given.ask(files), |result| JobLines(result)),
	)
	LookAgain => (
		model,
		if (model.held.is_empty()) Tea.none() else Tea.send(given.ask(model.held), |result| JobLines(result)),
	)
	SaveFirst => match model.held.first() {
		Ok(file) => (model, Tea.send(Files.save_file(file, { suggested_name: "Saved ${file.name()}" }), |result| Saved(result)))
		Err(_) => (model, Tea.none())
	}
	RememberFirst => match model.held.first() {
		Ok(file) => (model, Tea.send(Files.remember("first", file), |result| Remembered(result)))
		Err(_) => (model, Tea.none())
	}
	OpenRemembered => (model, Tea.send(Files.remembered("first"), |result| Reopened(result)))
	JobLines(Ok(more)) => (append_lines(model, more), Tea.none())
	JobLines(Err(_)) => (append_lines(model, ["The job was lost"]), Tea.none())
	ReadBackDone(Ok(line)) => (append_lines(model, [line]), Tea.none())
	ReadBackDone(Err(_)) => (append_lines(model, ["The job was lost"]), Tea.none())
	Saved(Ok(Saved(file))) => (model, Tea.send(read_back.ask(file), |result| ReadBackDone(result)))
	Saved(Ok(Canceled)) => (append_lines(model, ["Not saved"]), Tea.none())
	Saved(Err(problem)) => (append_lines(model, ["Not saved: ${Str.inspect(problem)}"]), Tea.none())
	Remembered(result) => (append_lines(model, ["Remembered: ${Str.inspect(result)}"]), Tea.none())
	Reopened(Ok(file)) => ({ ..model, held: [file] }, Tea.send(given.ask([file]), |result| JobLines(result)))
	Reopened(Err(problem)) => (append_lines(model, ["Not opened again: ${Str.inspect(problem)}"]), Tea.none())
}

view : Model -> Tea.View(Msg)
view = |model|
	Ui.vstack(
		{ spacing: 10, align: Fill, width: AtLeast(640) },
		[
			Ui.text("Press each button from the top. Look Again uses the files that were given last.", {}),
			Ui.button("Look at Own Places", { on_press: LookOwn }),
			Ui.button("Ask Local Server", { on_press: AskServer }),
			Ui.file_button("Choose Files…", { selection: MultipleFiles, on_files: |received| Take(received) }),
			Ui.drop_zone({ on_drop: |received| Take(received) }, Ui.text("Drop files here", {})),
			Ui.button("Look Again", { on_press: LookAgain }),
			Ui.button("Save First File…", { on_press: SaveFirst }),
			Ui.button("Remember First File", { on_press: RememberFirst }),
			Ui.button("Open Remembered File", { on_press: OpenRemembered }),
			Ui.text(Str.join_with(model.lines, "\n"), {}),
		],
	)
