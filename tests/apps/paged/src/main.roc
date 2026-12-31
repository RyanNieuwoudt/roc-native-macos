app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.App
import pf.Clock
import pf.Grants
import pf.RowSet
import pf.Signals exposing [Elem]
import pf.SignalsUi as Ui
import pf.System
import pf.Worker

grants = Grants.use([Grants.workers])

## A long list whose rows stay in a worker. The page holds the rows near
## those in sight and asks the worker for others as the user scrolls. The
## selection is a `RowSet`, and the worker decides what the page can't.
## `records` in local storage sets how many rows the worker prepares.
## *Change Records* takes the first record away and adds one at the end.
# tag::paged-program[]
main : App.Program(_)
main =
	Signals.program_store(
		{ storage_keys: ["records", "delete", "again", "clock", "next", "single"] },
		|_| store,
		|boot| {
			flag = |key, part| if (App.boot_storage(boot, key).is_ok()) [part()] else []
			view(
				U64.from_str(App.boot_storage(boot, "records") ?? "") ?? 1000,
				if (App.boot_storage(boot, "single").is_ok()) One else Many,
				[flag("delete", deleting), flag("again", reading_again), flag("clock", counting), flag("next", selecting_next)].join(),
			)
		},
	).with_workers([records.registration([find.registration(), choose.registration()])])

# end::paged-program[]

Record : { id : U64, name : Str }

# tag::records[]
## The records' owner counts up `version` at every change.
Source : { count : U64, version : U64 }

Prepared : { version : U64, all : List(Record) }

## Everything that decides which records are shown and in what order.
Question : { search : Str, order : [Oldest, Newest] }

Page : Ui.ListPage(Question, Record)

Failure : [DiskUnavailable]

## The prepared rows never cross to the page.
records : Worker.Preparation(Source, Prepared, Failure)
records = Worker.preparation({ name: "roc-native-macos.fixture/paged/records", prepare!: |source| Ok(prepared(source)) })

## `Finish` keeps the worker, and the rows it prepared, when a newer
## question replaces this one. The answer repeats its question.
find : Worker.PreparedTask(Source, Prepared, { question : Question, window : Signals.Window }, Page, Failure)
find = records.task({
	name: "roc-native-macos.fixture/paged/find",
	run!: |data, { question, window }|
		# Stand in for a disk that cannot be read.
		if (question.search == "fail") Err(DiskUnavailable) else Ok(page_of(data, question, window)),
	on_cancel: Finish,
})

## Decide the gestures that wait. Any line of the list is here, so read only the
## ones asked for, and say which version they are from.
choose : Worker.PreparedTask(Source, Prepared, { chosen : RowSet(Question), search : Str }, RowSet.Applied(Question), Failure)
choose = records.task({
	name: "roc-native-macos.fixture/paged/choose",
	run!: |data, { chosen, search }| {
		# Stand in for a job that never ends.
		_ = if (search == "stuck") System.sleep!(3_600_000) else Ok({})
		chosen.applied!(
			|{ question, start, count, .. }| if (search == "fail") Err(DiskUnavailable) else {
				found = matches(data.all, question)
				Ok({ version: data.version, total: found.len(), lines: found.sublist({ start, len: count }).map(line_of) })
			},
		)
	},
	on_cancel: Finish,
})

line_of : Record -> RowSet.Line
line_of = |{ id, .. }| Row(id)

page_of : Prepared, Question, Signals.Window -> Page
page_of = |{ version, all }, question, window| {
	found = matches(all, question)
	total = found.len()
	# A window past the end of a shorter list gives its last rows.
	start = U64.min(window.start, total - U64.min(window.count, total))
	{ question, version, total, start, rows: found.sublist({ start, len: window.count }) }
}

# end::records[]

matches : List(Record), Question -> List(Record)
matches = |all, { search, order }| {
	found = if (search.is_empty()) all else all.keep_if(|{ name, .. }| name.contains(search))
	match order {
		Oldest => found
		Newest => found.rev()
	}
}

prepared : Source -> Prepared
prepared = |{ count, version }| {
	var $all = List.with_capacity(count)
	for id in version..<(version + count) {
		$all = $all.append({ id, name: "Record ${id.to_str()}" })
	}
	{ version, all: $all }
}

records_at : U64 -> Prepared
records_at = |count| prepared({ count, version: 0 })

everything : Question
everything = { search: "", order: Oldest }

expect {
	page = page_of(records_at(10), everything, { start: 4, count: 3 })
	page.total == 10 and page.start == 4 and page.rows.map(|{ id, .. }| id) == [4, 5, 6]
}
expect page_of(records_at(10), { search: "Record 7", order: Oldest }, { start: 4, count: 3 }).rows == [{ id: 7, name: "Record 7" }]
expect page_of(records_at(2), { search: "none", order: Newest }, { start: 4, count: 3 }).total == 0

# tag::paged-store[]
store = Signals.store(
	Paged,
	{
		question: Signals.cell(everything),
		wanted: Signals.cell(first_window),
		version: Signals.cell(0.U64),
		attempt: Signals.cell(0.U64),
		page: Signals.cell(no_page),
		page_failed: Signals.cell(Bool.False),
		choice_problem: Signals.cell(NoProblem),
		chosen: Signals.cell(no_rows),
		ticks: Signals.cell(0.U64),
	}.Signals.Cells,
)

# end::paged-store[]

# TODO(open-top-level)
cells : {
	question : Signals.Cell(_, Question),
	wanted : Signals.Cell(_, Signals.Window),
	version : Signals.Cell(_, U64),
	attempt : Signals.Cell(_, U64),
	page : Signals.Cell(_, Page),
	page_failed : Signals.Cell(_, Bool),
	choice_problem : Signals.Cell(_, [NoProblem, Unread, Changed]),
	chosen : Signals.Cell(_, RowSet(Question)),
	ticks : Signals.Cell(_, U64),
}
cells = store.cells()

## The list asks for nothing until it holds a row, so start with a window.
## A new search sends the list to its first row, and it asks for the rows there.
first_window : Signals.Window
first_window = { start: 0, count: 64 }

no_page : Page
no_page = { question: everything, version: 0, total: 0, start: 0, rows: [] }

no_rows : RowSet(Question)
no_rows = RowSet.none()

view : U64, [One, Many], List(Elem(Signals.StoreRoot(_))) -> Elem(Signals.StoreRoot(_))
view = |count, selects, more| Ui.vstack(
	{ padding: All(16), align: Fill, width: AtLeast(360) },
	[
		Ui.search_field(
			cells.question.signal().map(|{ search, .. }| search),
			{ label: "Find records", on_input: Signals.handle(|search| [cells.question.update(|question| { ..question, search })]) },
		),
		Ui.button("Reverse", { on_press: Signals.does([cells.question.update(|question| { ..question, order: if (question.order == Oldest) Newest else Oldest })]) }),
		Ui.button("Change Records", { on_press: Signals.does([cells.version.update(|version| version + 1)]) }),
		pages(count),
		choosing(count),
		list(selects),
		Ui.text(cells.chosen.signal().map(|set| "${set.count().to_str()} selected"), {}),
		Signals.when(
			cells.page_failed.signal().map2(cells.choice_problem.signal(), |page, choice| page or choice == Unread),
			|| Ui.hstack(
				{},
				[
					Ui.text("The records could not be read.", {}),
					Ui.button("Try Again", { on_press: Signals.does([cells.attempt.update(|n| n + 1)]) }),
				],
			),
			|| Ui.empty(),
		),
		Signals.when(
			cells.choice_problem.signal().map(|problem| problem == Changed),
			|| Ui.text("The records changed. Select the record again.", {}),
			|| Ui.empty(),
		),
	].concat(more),
)

# tag::paged-delete[]
## Delete says what it would remove, so that a spec can tell whether an
## earlier click came first. The line below says whether one still waits.
deleting : () -> Elem(Signals.StoreRoot(_))
deleting = || Signals.state(
	"",
	|deleted| Ui.vstack(
		{},
		[
			Ui.text(deleted.signal(), {}),
			Ui.text(cells.chosen.signal().map(|set| if (set.is_waiting()) "Waiting" else "Settled"), {}),
			Ui.shortcut(
				[Ui.plain_key("Backspace")],
				{
					on_key: deleted.update_by(
						cells.chosen.signal(),
						|_, set| match set.rows() {
							Ok(rows) => "Deleted ${set.count().to_str()} from ${(rows.runs().first() ?? { first: 0, count: 0 }).first.to_str()}"
							Err(Waiting) => "Nothing deleted"
							Err(RowsChanged) => "No record to delete"
						},
					),
				},
			),
		],
	),
)

# end::paged-delete[]

## The app selects the next record itself. The list doesn't scroll to it.
selecting_next : () -> Elem(Signals.StoreRoot(_))
selecting_next = || Ui.button(
	"Select Next",
	{
		on_press: Signals.does([
			cells.chosen.update(
				|set| match set.rows() {
					Ok(rows) => set.only(RowSet.Rows.of(rows.runs().map(|{ first, .. }| first + 1)))
					Err(_) => set
				},
			),
		]),
	},
)

## Ask for the same rows of the same records once more.
reading_again : () -> Elem(Signals.StoreRoot(_))
reading_again = || Ui.button("Read Again", { on_press: Signals.does([cells.attempt.update(|n| n + 1)]) })

## A clock that starts its own timer again. It has nothing to do with the records.
counting : () -> Elem(Signals.StoreRoot(_))
counting = || Signals.watch_latest(
	cells.ticks.signal(),
	|_| [Clock.timer(1000)],
	Signals.react(|_, _| [cells.ticks.update(|n| n + 1)]),
)

# tag::paged-list[]
## Ask again when the question, the version, the window or the attempt changes. The latest
## wins. A failure keeps the last page, so the list never empties.
pages : U64 -> Elem(Signals.StoreRoot(_))
pages = |count| Signals.watch_latest(
	{ question: cells.question.signal(), version: cells.version.signal(), window: cells.wanted.signal(), attempt: cells.attempt.signal() }.Signals.Signal,
	|{ question, version, window, .. }| [find.ask({ init: Value({ count, version }), input: { question, window } })],
	Signals.react(
		|_, answer| match answer {
			Ok(page) => [cells.page.set(page), cells.page_failed.set(Bool.False)]
			Err(_) => [cells.page_failed.set(Bool.True)]
		},
	),
)

list : [One, Many] -> Elem(Signals.StoreRoot(_))
list = |selects| {
	selecting = {
		chosen: cells.chosen.signal(),
		line: line_of,
		on_gesture: Signals.handle(|gesture| [cells.chosen.update(|set| set.asked(gesture)), cells.choice_problem.set(NoProblem)]),
		menu: |rows| [
			Ui.menu_action({
				title: "Select Only",
				on_run: Signals.handle_by(rows, |these, _| [cells.chosen.update(|set| set.only(these))]),
			}),
		],
	}
	Ui.paged_list(
		{
			label: "Records",
			# From the answer, so the list moves when the new rows arrive.
			filter: cells.page.signal().map(|{ question, .. }| question.search),
		},
		{
			page: cells.page.signal(),
			key: |{ id, .. }| id.to_str(),
			on_window: Signals.handle(|asked| [cells.wanted.set(asked)]),
			selection: if (selects == Many) SelectMany(selecting) else SelectOne(selecting),
		},
		|record| Ui.table_row({}, [Ui.text(record.item().map(|{ name, .. }| name), {})]),
	)
}

## Ask the worker while gestures wait. They stay in the set until they are
## decided, so a failure loses none, and the next click asks again for all.
choosing : U64 -> Elem(Signals.StoreRoot(_))
choosing = |count| Signals.watch_latest(
	{ chosen: cells.chosen.signal(), version: cells.version.signal(), search: cells.question.signal().map(|{ search, .. }| search), attempt: cells.attempt.signal() }.Signals.Signal,
	|{ chosen, version, search, .. }| if (chosen.is_waiting()) [choose.ask({ init: Value({ count, version }), input: { chosen, search } })] else [],
	Signals.react(
		|_, answer| match answer {
			Ok(Applied(set)) => [cells.chosen.update(|here| here.answered(set)), cells.choice_problem.set(NoProblem)]
			Ok(RowsChanged(set)) => [cells.chosen.update(|here| here.answered(set)), cells.choice_problem.set(Changed)]
			Err(_) => [cells.choice_problem.set(Unread)]
		},
	),
)
# end::paged-list[]
