app [grants, main] { pf: platform "../../../platform/main.roc" }

import pf.App
import pf.Grants
import pf.Signals
import pf.SignalsUi as Ui

## One store of 64 cells in one record, to show what a write costs by where its
## cell stands (README.adoc). `Write` writes the last of as many cells as the
## boot storage says, and `Write the first` the first of all.
main : App.Program(_)
main = Signals.program_store({ storage_keys: [size_key] }, |_| store, |boot| view(U64.from_str(App.boot_storage(boot, size_key) ?? "") ?? 64))

grants = Grants.none

size_key = "cells-count"

## Eight cells before those of `rest`, in one record with them. The record
## builder nests to the right as this does, so the store is the same as that of
## one record with a field for each cell.
before = |rest| {
	a: Signals.cell(0.U64),
	b: Signals.cell(0.U64),
	c: Signals.cell(0.U64),
	d: Signals.cell(0.U64),
	e: Signals.cell(0.U64),
	f: Signals.cell(0.U64),
	g: Signals.cell(0.U64),
	h: Signals.cell(0.U64),
	rest,
}.Signals.Cells.map(|x| [x.a, x.b, x.c, x.d, x.e, x.f, x.g, x.h].concat(x.rest))

last_eight = {
	a: Signals.cell(0.U64),
	b: Signals.cell(0.U64),
	c: Signals.cell(0.U64),
	d: Signals.cell(0.U64),
	e: Signals.cell(0.U64),
	f: Signals.cell(0.U64),
	g: Signals.cell(0.U64),
	h: Signals.cell(0.U64),
}.Signals.Cells.map(|x| [x.a, x.b, x.c, x.d, x.e, x.f, x.g, x.h])

store = Signals.store(Bench, before(before(before(before(before(before(before(last_eight))))))))

# TODO(open-top-level)
cells : List(Signals.Cell(_, U64))
cells = store.cells()

view : U64 -> Signals.Elem(Signals.StoreRoot(_))
view = |count| {
	first = cells.first() ?? crash "The store has 64 cells"
	last = cells.get(count - 1) ?? crash "The store has only 64 cells"
	Ui.vstack(
		{ padding: All(16), align: Leading },
		[
			Ui.button("Write", { on_press: Signals.does([last.update(|n| n + 1)]) }),
			Ui.button("Write the first", { on_press: Signals.does([first.update(|n| n + 1)]) }),
			Ui.text(last.signal().map2(first.signal(), |a, b| "Written ${a.to_str()} and ${b.to_str()} times"), {}),
		],
	)
}
