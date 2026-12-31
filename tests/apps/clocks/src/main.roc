app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.System
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers])

## The clocks and random bytes that a worker job reads.
main : Tea.Program(Model, Msg)
main =
	Tea.program({ init, update, view })
		.with_workers([
			read.registration(),
			since.registration(),
			until.registration(),
			lead.registration(),
			follow.registration(),
			stamps.registration(),
			limits.registration(),
			prepared.registration([ask_prepared.registration()]),
		])

## The wall clock, how long a sleep of 10 ms took and two draws of random
## bytes, with the mark after them.
Reading : { lines : List(Str), mark : System.Mark }

read : Worker.Task({}, Reading, Worker.Never)
read = Worker.task({
	name: "roc-native-macos.fixture/clocks/read",
	run!: |_| {
		wall = Str.inspect(System.read_wall_clock!())
		before = System.mark_time!()
		_ = System.sleep!(10)
		after = System.mark_time!()
		first = Str.inspect(System.draw_random_bytes!(4))
		second = Str.inspect(System.draw_random_bytes!(4))
		match (before, after) {
			(Ok(start), Ok(mark)) => Ok({ lines: ["wall ${wall}", "slept ${Str.inspect(mark.elapsed_ms_since(start))} ms", first, second], mark })
			_ => crash "a task may read the clock"
		}
	},
})

## How long ago an earlier job took its mark.
since : Worker.Task(System.Mark, List(Str), Worker.Never)
since = Worker.task({
	name: "roc-native-macos.fixture/clocks/since",
	run!: |earlier| Ok(
		match System.mark_time!() {
			Ok(now) => ["since then ${Str.inspect(now.elapsed_ms_since(earlier))}"]
			Err(problem) => [Str.inspect(problem)]
		},
	),
})

## A job whose answer asks for another.
lead : Worker.Task({}, {}, Worker.Never)
lead = Worker.task({ name: "roc-native-macos.fixture/clocks/lead", run!: |_| Ok({}) })

## The other: its random bytes follow from the answer that asked for it.
follow : Worker.Task({}, List(Str), Worker.Never)
follow = Worker.task({
	name: "roc-native-macos.fixture/clocks/follow",
	run!: |_| Ok([Str.inspect(System.draw_random_bytes!(4))]),
})

## A stream that sends a mark from 5 ms after its start, and then sleeps.
stamps : Worker.StreamTask({}, System.Mark, Worker.Never)
stamps = Worker.stream({
	name: "roc-native-macos.fixture/clocks/stamps",
	run!: |{}| Ok(
		Stream.custom(
			Bool.False,
			Ok(1),
			|sent| if sent {
				_ = System.sleep!(10)
				Err(NoMore)
			} else {
				start = System.mark_time!() ?? crash "a task may read the clock"
				var $mark = start
				while $mark.elapsed_ms_since(start) ?? 0 < 5 {
					$mark = System.mark_time!() ?? crash "a task may read the clock"
				}
				Ok((Ok($mark), Bool.True))
			},
		),
	),
})

## Read the clock until 5 ms have passed, as a retry loop does.
until : Worker.Task({}, List(Str), Worker.Never)
until = Worker.task({
	name: "roc-native-macos.fixture/clocks/until",
	run!: |_| {
		start = System.mark_time!() ?? crash "a task may read the clock"
		var $reads = 1.U64
		while (System.mark_time!() ?? crash "a task may read the clock").elapsed_ms_since(start) ?? 0 < 5 {
			$reads = $reads + 1
		}
		Ok(["5 ms passed after ${$reads.to_str()} reads"])
	},
})

## The smallest and largest draws, and one byte more.
limits : Worker.Task({}, List(Str), Worker.Never)
limits = Worker.task({
	name: "roc-native-macos.fixture/clocks/limits",
	run!: |_| Ok([
		Str.inspect(System.draw_random_bytes!(0)),
		Str.inspect(System.draw_random_bytes!(65_536).map_ok(List.len)),
		Str.inspect(System.draw_random_bytes!(65_537).map_ok(List.len)),
	]),
})

## A preparation reads nothing: what it keeps depends on its input alone.
prepared : Worker.Preparation({}, List(Str), Worker.Never)
prepared = Worker.preparation({
	name: "roc-native-macos.fixture/clocks/prepared",
	prepare!: |_| Ok([
		Str.inspect(System.read_wall_clock!()),
		Str.inspect(System.mark_time!()),
		Str.inspect(System.draw_random_bytes!(65_537)),
	]),
})

ask_prepared = prepared.task({ name: "roc-native-macos.fixture/clocks/prepared/ask", run!: |read_there, _| Ok(read_there) })

# ------------------------------------------------------------------ the page

Scene : [Nothing, Reading, Since, Until, Limits, Preparing, Chain, Stamping]

Last : [NoMark, Marked(System.Mark)]

Model : {
	last : Last,
	told : List(Str),
}

Msg : [
	Ask(Scene),
	ReadDone(Try(Reading, Worker.Error(Worker.Never))),
	ToldDone(Try(List(Str), Worker.Error(Worker.Never))),
	LeadDone(Try({}, Worker.Error(Worker.Never))),
	StampsUpdate(Try(Worker.Frame(System.Mark), Worker.StreamError(Worker.Never))),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ last: NoMark, told: [] }, Tea.none())

cancel_all : List(Tea.Cmd(Msg))
cancel_all = [
	Tea.cancel("read"),
	Tea.cancel("work"),
	Tea.cancel("lead"),
	Tea.cancel("follow"),
	Tea.cancel("stamps"),
	Tea.cancel("stamp-since"),
]

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	Ask(scene) => {
		cleared = { ..model, told: [] }
		cmd = match scene {
			Nothing => Tea.batch(cancel_all)
			Reading => Tea.batch(cancel_all.append(Tea.latest("read", read.ask({}), |res| ReadDone(res))))
			Since => match model.last {
				Marked(mark) => Tea.batch(cancel_all.append(Tea.latest("work", since.ask(mark), |res| ToldDone(res))))
				NoMark => Tea.batch(cancel_all)
			}
			Until => Tea.batch(cancel_all.append(Tea.latest("work", until.ask({}), |res| ToldDone(res))))
			Limits => Tea.batch(cancel_all.append(Tea.latest("work", limits.ask({}), |res| ToldDone(res))))
			Preparing => Tea.batch(cancel_all.append(Tea.latest("work", ask_prepared.ask({ init: Value({}), input: {} }), |res| ToldDone(res))))
			Chain => Tea.batch(cancel_all.append(Tea.latest("lead", lead.ask({}), |res| LeadDone(res))))
			Stamping => Tea.batch(cancel_all.append(Tea.latest("stamps", stamps.ask({}), |res| StampsUpdate(res))))
		}
		(cleared, cmd)
	}
	ReadDone(result) => match result {
		Ok({ lines, mark }) => ({ told: lines, last: Marked(mark) }, Tea.none())
		Err(problem) => ({ ..model, told: [Str.inspect(problem)] }, Tea.none())
	}
	ToldDone(result) => (
		{
			..model,
			told: match result {
				Ok(lines) => lines
				Err(problem) => [Str.inspect(problem)]
			},
		},
		Tea.none(),
	)
	LeadDone(_) => (model, Tea.latest("follow", follow.ask({}), |res| ToldDone(res)))
	StampsUpdate(result) => match result {
		Ok(Updates(marks)) => match marks.last() {
			Ok(mark) => (model, Tea.latest("stamp-since", since.ask(mark), |res| ToldDone(res)))
			Err(_) => (model, Tea.none())
		}
		_ => (model, Tea.none())
	}
}

view : Model -> Tea.View(Msg)
view = |model|
	Ui.vstack(
		{ padding: All(16), align: Fill },
		[
			Ui.button("Read", { on_press: Ask(Reading) }),
			Ui.button("Since", { on_press: Ask(Since) }),
			Ui.button("Until 5 ms", { on_press: Ask(Until) }),
			Ui.button("Limits", { on_press: Ask(Limits) }),
			Ui.button("In a preparation", { on_press: Ask(Preparing) }),
			Ui.button("Chain", { on_press: Ask(Chain) }),
			Ui.button("Stamp", { on_press: Ask(Stamping) }),
			Ui.text(Str.join_with(model.told, "\n"), { overflow: Wrap }),
		],
	)
