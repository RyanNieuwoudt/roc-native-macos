# tag::shared-date[]
app [grants, main] {
	pf: platform "../../../../platform/main.roc",
	time: "https://github.com/lukewilliamboswell/roc-time/releases/download/0.6.1/roc-time-BXJSgpnY5WHHL3ww6LnqE4M8K3uYU8p9G5bvvn2pdQAb.tar.zst",
}

import pf.Grants
import pf.Signals exposing [Elem, State, Table]
import pf.SignalsUi as Ui
import time.GregorianDate
# end::shared-date[]
import "../tests/fixtures/start-date.txt" as start_date : Str

grants = Grants.none

## The app constructs the dates. Ui.table_list receives the dates themselves,
## and each row renders the value it gets back through the platform.
main = Signals.program_store({}, |_boot| store.with_initial(cells.dates, dates()), |_boot| view())

leap_day : GregorianDate
leap_day = GregorianDate.parse(start_date.trim()) ?? crash "Invalid leap day"

dates : () -> Table(U64, GregorianDate)
dates = || {
	next_day = leap_day.add_days(1) ?? crash "Invalid next day"
	Table.empty({}).insert(0, leap_day).insert(1, next_day)
}

store = Signals.store(Calendar, { dates: Signals.table(Table.empty({})), start: Signals.cell(leap_day) }.Signals.Cells)

# TODO(open-top-level)
cells : {
	dates : Signals.Cell(_, Table(U64, GregorianDate)),
	start : Signals.Cell(_, GregorianDate),
}
cells = store.cells()

# TODO(omitted-signals)
view : () -> Elem(Signals.StoreRoot(_))
view = ||
	Ui.table_list(
		{ sort: Signals.const(Unsorted), label: "Dates", width: Fixed(220), opening_height: 120 },
		Rows(cells.dates),
		{ query: cells.start.signal(), plan },
		|_, date| Ui.table_row({}, [row(date)]),
	)

row : State(ctx, GregorianDate) -> Elem(ctx)
row = |date| Ui.text(date.signal().map(GregorianDate.to_text), {})

## A date is also the query key. The platform compares dates directly.
plan : GregorianDate -> Signals.QueryPlan(U64, GregorianDate, U64)
plan = |start|
	{ keep: |_, date| date.order_relative_to(start) != Before, sort: |key, _| key }
