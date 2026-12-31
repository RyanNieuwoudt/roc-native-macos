app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.System
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker

grants = Grants.use([Grants.workers])

## Streams that end, fail, wait and never end, and what the page was given.
main : Tea.Program(Model, Msg)
main =
	Tea.program({ init, update, view })
		.with_workers([count.registration(), ticks.registration(), endless.registration(), large.registration()])

Problem : [NoStart, Broken(U64), WrongContext]

## The numbers below `wanted`, as fast as the job can. It ends with an error
## after `broken_at` of them.
Counting : { wanted : U64, broken_at : [Never, At(U64)] }

count : Worker.StreamTask(Counting, U64, Problem)
count = Worker.stream({
	name: "roc-native-macos.fixture/streams/count",
	run!: |{ wanted, broken_at }| if (wanted == 0) Err(NoStart) else Ok(numbers(wanted, broken_at)),
})

numbers : U64, [Never, At(U64)] -> Stream(Try(U64, Problem))
numbers = |wanted, broken_at| Stream.custom(
	0.U64,
	Ok(wanted),
	|n| if (At(n) == broken_at) Ok((Err(Broken(n)), n + 1)) else if (n >= wanted) Err(NoMore) else Ok((Ok(n), n + 1)),
)

## A number each minute, so a spec's clock decides when they come.
ticks : Worker.StreamTask(U64, U64, Problem)
ticks = Worker.stream({
	name: "roc-native-macos.fixture/streams/ticks",
	run!: |wanted| Ok(
		Stream.custom(
			0.U64,
			Ok(wanted),
			|n| if (n >= wanted) Err(NoMore) else Ok((System.sleep!(60_000).map_ok(|_| n), n + 1)),
		),
	),
})

endless : Worker.StreamTask({}, U64, Problem)
endless = Worker.stream({ name: "roc-native-macos.fixture/streams/endless", run!: |{}| Ok(numbers(U64.highest, Never)) })

## One update of this many bytes.
large : Worker.StreamTask(U64, Str, Problem)
large = Worker.stream({ name: "roc-native-macos.fixture/streams/large", run!: |size| Ok(Stream.custom(False, Ok(1), |sent| if (sent) Err(NoMore) else Ok((Ok("a".repeat(size)), True)))) })

Scene : [Nothing, Counting(Counting), Ticking, Endless, Sending(U64)]

## `next` is the number that must come next. A lost, repeated or late one
## leaves it behind for good.
Seen : { next : U64, frames : U64 }

Model : {
	scene : Scene,
	seen : Seen,
	state : Str,
}

Msg : [
	AskFor(Scene),
	Received(Try(Worker.Frame(U64), Worker.StreamError(Problem))),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ scene: Nothing, seen: { next: 0, frames: 0 }, state: "Idle" }, Tea.none())

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	AskFor(scene) => {
		next_model = { scene, seen: { next: 0, frames: 0 }, state: if (scene == Nothing) "Idle" else "Open" }
		cmd = match scene {
			Nothing => Tea.cancel("scene")
			Counting(wanted) => Tea.latest("scene", count.ask(wanted), |res| Received(res))
			Ticking => Tea.latest("scene", ticks.ask(3), |res| Received(res))
			Endless => Tea.latest("scene", endless.ask({}), |res| Received(res))
			Sending(size) => Tea.latest("scene", large.ask(size).map_ok(sizes), |res| Received(res))
		}
		(next_model, cmd)
	}
	Received(result) => match result {
		Ok(Updates(updates)) =>
			({ ..model, seen: { next: updates.fold(model.seen.next, |next, n| if (n == next) next + 1 else next), frames: model.seen.frames + 1 } }, Tea.none())
		Ok(Ended) => ({ ..model, state: "Ended" }, Tea.none())
		Err(NotStarted(_)) => ({ ..model, state: "Not started" }, Tea.none())
		Err(Failed(Broken(n))) => ({ ..model, state: "Broken at ${n.to_str()}" }, Tea.none())
		Err(Lost(Contract)) => ({ ..model, state: "Refused by contract" }, Tea.none())
		Err(_) => ({ ..model, state: "Lost" }, Tea.none())
	}
}

view : Model -> Tea.View(Msg)
view = |model| Ui.vstack(
	{ padding: All(16), align: Fill },
	[
		Ui.button("Count to 3", { on_press: AskFor(counting(3)) }),
		Ui.button("Count to 256", { on_press: AskFor(counting(256)) }),
		Ui.button("Count to 1024", { on_press: AskFor(counting(1024)) }),
		Ui.button("Count to 4096", { on_press: AskFor(counting(4096)) }),
		Ui.button("Never start", { on_press: AskFor(counting(0)) }),
		Ui.button("Break after 2", { on_press: AskFor(Counting({ wanted: 9, broken_at: At(2) })) }),
		Ui.button("Three ticks", { on_press: AskFor(Ticking) }),
		Ui.button("Never end", { on_press: AskFor(Endless) }),
		Ui.button("Send 64 KiB", { on_press: AskFor(Sending(65_000)) }),
		Ui.button("Send more", { on_press: AskFor(Sending(65_536)) }),
		Ui.button("Stop", { on_press: AskFor(Nothing) }),
		Ui.text("Seen: ${model.seen.next.to_str()}", {}),
		Ui.text(model.state, {}),
	],
)

counting : U64 -> Scene
counting = |wanted| Counting({ wanted, broken_at: Never })

sizes : Worker.Frame(Str) -> Worker.Frame(U64)
sizes = |frame| match frame {
	Updates(updates) => Updates(updates.map(|text| if (text.count_utf8_bytes() == 65_000) 0 else 1))
	Ended => Ended
}
