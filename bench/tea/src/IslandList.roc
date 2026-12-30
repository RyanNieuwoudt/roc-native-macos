import pf.Signals as Engine exposing [Elem, OrderedTable, OrderedWrite, Signal]
import pf.SignalsUi as Ui
import pf.Tea

## A Signals `ordered_list` island embedded inside the TEA bench app.
##
## Outer TEA owns the source of truth (`OrderedTable(U64, Item)`) and pushes
## O(changed) `Apply` deltas across the `Wire.Sendable` boundary. Selection
## changes inside the list are emitted back to TEA via `Tea.emit_to_tea`.
IslandList := [].{

	Item : { title : Str, done : Bool }

	PackedRow : (U64, Str, Bool)

	RowChange : OrderedWrite(U64, Item)

	Sync : [
		Same,
		Reset(List(PackedRow)),
		Apply({ base_rev : U64, changes : List(RowChange) }),
	]

	Props : {
		rev : U64,
		sync : Sync,
	}

	Event : [
		NeedSync,
		SelectionChanged([One(U64), NotOne]),
		Toggled(U64, Bool),
	]

	pack_rows : List({ key : U64, row : Item }) -> List(PackedRow)
	pack_rows = |rows| rows.map(|{ key, row }| (key, row.title, row.done))

	mount : Tea.Island(Props, Event)
	mount = Tea.island_store({
		start: || island_store.sending([
			island_cells.emit.sent_by(
				Engine.on_post(
					|event| [Engine.command(Tea.emit_to_tea(event))],
					Engine.ignore({}),
				),
			),
		]),
		view: island_view,
		on_props: Engine.handle_by(island_cells.rev.signal(), apply_props),
	})
}

IslandTag := [BenchIslandList]

island_store = Engine.store(
	IslandTag.BenchIslandList,
	{
		rows: Engine.selectable_ordered_table({ rows: OrderedTable.empty({}), selectable: |_, _| Bool.True }),
		rev: Engine.cell(0.U64),
		emit: Engine.outbox_cell({}),
	}.Engine.Cells,
)

# TODO(open-top-level)
island_cells : {
	rows : Engine.SelectableOrderedTable(_, U64, IslandList.Item),
	rev : Engine.Cell(_, U64),
	emit : Engine.OutboxCell(_, IslandList.Event),
}
island_cells = island_store.cells()

emit_event : IslandList.Event -> Engine.Write(_)
emit_event = |event| island_cells.emit.post(event)

apply_props : U64, IslandList.Props -> List(Engine.Write(_))
apply_props = |held_rev, props|
	if props.rev == held_rev {
		[]
	} else {
		match props.sync {
			Reset(packed) => {
				rows = packed.map(|(key, title, done)| { key, row: { title, done } })
				[
					island_cells.rows.rows.set(OrderedTable.from_list(rows) ?? crash "IslandList: duplicate row key"),
					island_cells.rev.set(props.rev),
				]
			}
			Apply({ base_rev, changes }) if held_rev == base_rev =>
				if changes.is_empty() {
					[island_cells.rev.set(props.rev)]
				} else {
					[
						island_cells.rows.rows.update(|table| table.apply(changes)),
						island_cells.rev.set(props.rev),
					]
				}
			Same | Apply(_) => [emit_event(NeedSync)]
		}
	}

island_view : () -> Elem(Engine.StoreRoot(_))
island_view = || Ui.vstack(
	{ spacing: 0, align: Fill, width: Fill, height: Fill },
	[
		Ui.ordered_list(
			{ label: "Island items", opening_height: 360, height: Fill, width: Fill },
			SelectOne({ table: island_cells.rows }),
			{ query: Engine.const({}), keep: |_| |_, _| Bool.True },
			|key, item| row(key, item.signal()),
		),
		Engine.selected_in_ordered(
			island_cells.rows,
			{ query: Engine.const({}), keep: |_| |_, _| Bool.True },
			|{ only, .. }| Engine.watch_changes(only, |picked| [Engine.command(Tea.emit_to_tea(SelectionChanged(picked)))], Engine.ignore({})),
		),
	],
)

row : Signal(r, U64), Signal(r, IslandList.Item) -> Ui.TableRow(r)
	where [r.store : () -> Engine.Reach(r, _)]
row = |key, item| {
	title = item.map(|it| it.title)
	done = item.map(|it| it.done)
	label = title.map2(done, |t, is_done| if (is_done) "${t} (done)" else t)
	Ui.table_row(
		{ spacing: 8 },
		[
			Ui.checkbox(
				title,
				{
					checked: done,
					title_display: Hidden,
					on_change: Engine.handle_by(key, |id, checked| [emit_event(Toggled(id, checked))]),
				},
			),
			Ui.text(label, {}),
		],
	)
}
