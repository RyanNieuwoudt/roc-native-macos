app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Cmd
import pf.Effect
import pf.Files
import pf.Grants
import pf.System
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

# tag::grant[]
grants = Grants.use([Grants.workers, Grants.files, Grants.cmd({ programs: ["/bin/cat", "/bin/echo", "/bin/sh", "/bin/sleep"] })])

# end::grant[]

## Jobs that run programs which every Mac has.
main : Tea.Program(Model, Msg)
main =
	Tea.program({ init, update, view })
		.with_workers([
			say.registration(),
			show.registration(),
			ends.registration(),
			listing.registration(),
			talking.registration(),
			killed.registration(),
			refused.registration(),
			held.registration(),
			endless.registration(),
			said_first.registration(),
			prepared.registration([ask_prepared.registration()]),
		])

# tag::say[]
## The program gets the text as it is, because no shell reads it.
say : Worker.Task(Str, List(Str), Problem)
say = Worker.task({
	name: "roc-native-macos.fixture/cmd/say",
	run!: |text| {
		done = Cmd.new("/bin/echo").args([text]).output!() ? |problem| Start(problem)
		Ok([Str.from_utf8_lossy(done.stdout).trim()])
	},
})

# end::say[]

## A file that a person dropped, by its path.
show : Worker.Task(Files.File, List(Str), Problem)
show = Worker.task({
	name: "roc-native-macos.fixture/cmd/show",
	run!: |file| {
		done = Cmd.new("/bin/cat").args(["--"]).arg_file(file).output!() ? |problem| Start(problem)
		Ok([Str.inspect(done.exit), Str.from_utf8_lossy(done.stdout).trim()])
	},
})

## A status and a signal are both answers, and each setting reaches the program.
ends : Worker.Task({}, List(Str), Problem)
ends = Worker.task({
	name: "roc-native-macos.fixture/cmd/ends",
	run!: |_| {
		script = |text| Cmd.new("/bin/sh").args(["-c", text])
		failed = script("echo out; echo err >&2; exit 3").output!() ? |problem| Start(problem)
		merged = script("echo out; echo err >&2").stderr(MergeStdout).output!() ? |problem| Start(problem)
		signalled = script("kill -KILL $$").output!() ? |problem| Start(problem)
		set = script("echo \"$NAME\"; pwd").env({ name: "NAME", value: "a b" }).cwd("/usr").output!() ? |problem| Start(problem)
		Ok([failed, merged, signalled, set].map(|{ exit, stdout, stderr }| "${Str.inspect(exit)} ${Str.inspect(Str.from_utf8_lossy(stdout))} ${Str.inspect(Str.from_utf8_lossy(stderr))}"))
	},
})

## Take each line as the program writes it, and then ask how it ended.
listing : Worker.Task(Str, List(Str), Problem)
listing = Worker.task({
	name: "roc-native-macos.fixture/cmd/listing",
	run!: |script| {
		program = Cmd.new("/bin/sh").args(["-c", script]).spawn!() ? |problem| Start(problem)
		var $lines = []
		for! line in program.stdout_lines() {
			$lines = $lines.append(line ? |problem| Line(problem))
		}
		exit = program.wait!() ? |problem| Talk(problem)
		Ok($lines.append(Str.inspect(exit)))
	},
})

# tag::talk[]
## Write a line, take the answer, and in the end close the input. `cat` ends then.
talking : Worker.Task(List(Str), List(Str), Problem)
talking = Worker.task({
	name: "roc-native-macos.fixture/cmd/talking",
	run!: |questions| {
		program = Cmd.new("/bin/cat").spawn!() ? |problem| Start(problem)
		var $answers = []
		for question in questions {
			program.write!("${question}\n".to_utf8()) ? |problem| Write(problem)
			for! line in program.stdout_lines() {
				$answers = $answers.append(line ? |problem| Line(problem))
				break
			}
		}
		_ = program.close_input!()
		exit = program.wait!() ? |problem| Talk(problem)
		Ok($answers.append(Str.inspect(exit)))
	},
})

# end::talk[]

## What it wrote before the kill can still be read.
killed : Worker.Task({}, List(Str), Problem)
killed = Worker.task({
	name: "roc-native-macos.fixture/cmd/killed",
	run!: |_| {
		program = Cmd.new("/bin/sh").args(["-c", "echo err >&2; echo out; sleep 600"]).stderr(Pipe).spawn!() ? |problem| Start(problem)
		var $errors = []
		for! chunk in program.stderr() {
			$errors = $errors.concat(chunk ? |problem| Talk(problem))
			if $errors.contains('\n') {
				break
			}
		}
		for! line in program.stdout_lines() {
			_ = line ? |problem| Line(problem)
			break
		}
		_ = program.kill!()
		exit = program.wait!() ? |problem| Talk(problem)
		closed = program.write!(['a'])
		Ok([Str.from_utf8_lossy($errors).trim(), Str.inspect(exit), Str.inspect(closed)])
	},
})

## Commands that the host turns down before it starts anything, and one that a spec
## without programs turns down.
refused : Worker.Task({}, List(Str), Problem)
refused = Worker.task({
	name: "roc-native-macos.fixture/cmd/refused",
	run!: |_| {
		asked = [
			Cmd.new("/bin/ls").output!(),
			Cmd.new("echo").output!(),
			Cmd.new("/bin/../bin/echo").output!(),
			Cmd.new("/bin/echo").args(["a", "b\u(0)c"]).output!(),
			Cmd.new("/bin/echo").cwd("bin").output!(),
			Cmd.new("/bin/echo").env({ name: "DYLD_INSERT_LIBRARIES", value: "/a" }).output!(),
			Cmd.new("/bin/echo").output!(),
		]
		Ok(asked.map(|result| Str.inspect(result.map_ok(|_| "Ran"))))
	},
})

## It runs until the job is stopped.
held : Worker.Task({}, List(Str), Problem)
held = Worker.task({
	name: "roc-native-macos.fixture/cmd/held",
	run!: |_| {
		done = Cmd.new("/bin/sleep").args(["600"]).output!() ? |problem| Start(problem)
		Ok([Str.inspect(done.exit)])
	},
})

## It computes until it is stopped.
endless : Worker.Task({}, List(Str), Problem)
endless = Worker.task({
	name: "roc-native-macos.fixture/cmd/endless",
	run!: |_| Ok(never_ends(2)),
})

## It runs a program, waits, which a spec can see, and computes until it is stopped.
said_first : Worker.Task({}, List(Str), Problem)
said_first = Worker.task({
	name: "roc-native-macos.fixture/cmd/said-first",
	run!: |_| {
		done = Cmd.new("/bin/echo").args(["first"]).output!() ? |problem| Start(problem)
		_ = System.sleep!(10)
		Ok(never_ends(done.stdout.len()))
	},
})

never_ends : U64 -> List(Str)
never_ends = |start| {
	var $n = start + 2
	while $n != 1 {
		$n = if ($n > 1_000) 2 else $n + 1
	}
	[]
}

## A preparation starts no program.
prepared : Worker.Preparation({}, Str, Problem)
prepared = Worker.preparation({
	name: "roc-native-macos.fixture/cmd/prepared",
	prepare!: |_| Ok(Str.inspect(Cmd.new("/bin/echo").output!().map_ok(|_| "Ran"))),
})

ask_prepared = prepared.task({ name: "roc-native-macos.fixture/cmd/prepared/ask", run!: |ran, _| Ok([ran]) })

# ------------------------------------------------------------------ the page

Problem : [Start(Cmd.RunError), Talk(Cmd.IoError), Write(Cmd.WriteError), Line(Cmd.LineError)]

Scene : [Nothing, Saying, Showing(Files.File), Ending, Listing(Str), Talking, Killing, Refused, Held, Computing, Preparing]

Model : {
	told : List(Str),
	scene_slots : U64,
}

Msg : [
	Ask(Scene),
	Show(Files.Received),
	SayBeside,
	Received(Try(List(Str), Worker.Error(Problem))),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ told: [], scene_slots: 0 }, Tea.none())

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	Ask(scene) => {
		asks = plan(scene)
		var $cmds = []
		for slot in (asks.len()).until(model.scene_slots) {
			$cmds = $cmds.append(Tea.cancel("scene-${slot.to_str()}"))
		}
		({ told: [], scene_slots: asks.len() }, Tea.batch($cmds.concat(asks.map_with_index(|ask, slot| Tea.latest("scene-${slot.to_str()}", ask, |answer| Received(answer))))))
	}
	Show({ files, .. }) => match files {
		[file, ..] => {
			asks = plan(Showing(file))
			var $cmds = []
			for slot in (asks.len()).until(model.scene_slots) {
				$cmds = $cmds.append(Tea.cancel("scene-${slot.to_str()}"))
			}
			({ told: [], scene_slots: asks.len() }, Tea.batch($cmds.concat(asks.map_with_index(|ask, slot| Tea.latest("scene-${slot.to_str()}", ask, |answer| Received(answer))))))
		}
		[] => (model, Tea.none())
	}
	SayBeside => (model, Tea.latest("beside", say.ask("In between"), |answer| Received(answer)))
	Received(result) => (
		{
			..model,
			told: match result {
				Ok(lines) => lines
				Err(problem) => [Str.inspect(problem)]
			},
		},
		Tea.none(),
	)
}

view : Model -> Tea.View(Msg)
view = |model| Ui.vstack(
	{ padding: All(16), align: Fill },
	[
		Ui.button("Say", { on_press: Ask(Saying) }),
		Ui.file_button("Show", { on_files: |received| Show(received) }),
		Ui.button("Ends", { on_press: Ask(Ending) }),
		Ui.button("Lines", { on_press: Ask(Listing("printf 'one\\n\\nlast'")) }),
		Ui.button("Not text", { on_press: Ask(Listing("printf 'one\\n\\377\\n'")) }),
		Ui.button("Talk", { on_press: Ask(Talking) }),
		Ui.button("Kill", { on_press: Ask(Killing) }),
		Ui.button("Refused", { on_press: Ask(Refused) }),
		Ui.button("Hold", { on_press: Ask(Held) }),
		Ui.button("Say first, behind an endless job", { on_press: Ask(Computing) }),
		Ui.button("Say beside them", { on_press: SayBeside }),
		Ui.button("In a preparation", { on_press: Ask(Preparing) }),
		Ui.button("Cancel", { on_press: Ask(Nothing) }),
		Ui.text(Str.join_with(model.told, "\n"), {}),
	],
)

plan : Scene -> List(Effect.Ask(List(Str), Worker.Error(Problem)))
plan = |scene| match scene {
	Nothing => []
	Saying => [say.ask("$HOME; \"it's\" *")]
	Showing(file) => [show.ask(file)]
	Ending => [ends.ask({})]
	Listing(script) => [listing.ask(script)]
	Talking => [talking.ask(["a", "b"])]
	Killing => [killed.ask({})]
	Refused => [refused.ask({})]
	Held => [held.ask({})]
	Computing => [endless.ask({}), said_first.ask({})]
	Preparing => [ask_prepared.ask({ init: Value({}), input: {} })]
}
