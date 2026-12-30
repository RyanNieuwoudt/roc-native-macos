import logic.Reminders
import logic.Todos
import pf.Format
import pf.Signals as Engine exposing [Elem, HandlerOf, OrderedTable, Signal]
import pf.SignalsUi as Ui
import pf.Tea
import time.ClockTime
import time.GregorianDate
import Look

## The drag-reorderable task list as a Signals island inside the TEA app.
##
## Outer TEA owns the source of truth (`Model.todos`, undo/redo, SQLite workers,
## notifications, clipboard, menus, popovers' unsaved notes). This island embeds
## `SignalsUi.ordered_list` with `Tea.island_store`, receiving typed `Wire.Sendable`
## `Props` from TEA and emitting typed `Event` values back via `Tea.emit_to_tea`.
TaskListIsland := [].{

	## A programmatic selection or scroll request from TEA.
	SelectCmd : {
		seq : U64,
		select : [Keep, Only(U64), Clear],
		show : [NoShow, Show(U64)],
	}

	## Pack ordered-table rows into a single length-framed UTF-8 `Str` for bulk
	## reset transfer into the island. `Wire.Sendable` encodes `Str` as one CBOR
	## text string (O(1) CBOR items) instead of per-element generic encoding.
	# TODO(generic-record-write)
	pack_rows : List({ key : U64, row : Todos.Todo }) -> Str
	pack_rows = |rows| {
		var $out = put_ascii_u64(List.with_capacity(rows.len() * 48 + 16), rows.len()).append('\n')
		for { key, row } in rows {
			due_code = match row.due {
				NoDueDate => 0.I64
				Due(day) => {
					f = day.to_fields()
					(f.year + 1_000_000) * 512 + f.month.to_i64() * 32 + f.day.to_i64()
				}
			}
			rem_code = match row.reminder {
				NoReminder => -1.I64
				Reminder(clock) => clock.to_microseconds_since_midnight()
			}
			title_len = row.title.count_utf8_bytes()
			notes_len = row.notes.count_utf8_bytes()
			$out = $out
				|> put_ascii_u64(key)
				|> List.append(' ')
				|> List.append(if (row.state == Done) '1' else '0')
				|> List.append(' ')
				|> put_ascii_i64(due_code)
				|> List.append(' ')
				|> put_ascii_i64(rem_code)
				|> List.append(' ')
				|> put_ascii_u64(title_len)
				|> List.append(' ')
				|> put_ascii_u64(notes_len)
				|> List.append('\n')
				|> Json.append_json_string_bytes(row.title)
				|> Json.append_json_string_bytes(row.notes)
		}
		Str.from_utf8_lossy($out)
	}

	## Incremental row synchronization from TEA into the island's ordered table.
	TodosSync : [
		Same,
		Reset(Str),
		Apply({ base_rev : U64, changes : List(Todos.Change) }),
	]

	## What TEA pushes into the island whenever list data or view props change.
	Props : {
		todos_rev : U64,
		todos_sync : TodosSync,
		filter : Todos.Filter,
		notes : Dict(U64, Str),
		reminder_notes : Dict(U64, Reminders.Note),
		today : GregorianDate,
		next_morning : GregorianDate,
		region : Format.Region,
		select_cmd : SelectCmd,
	}

	## What the island emits back to TEA.
	Event : [
		NeedSync,
		SelectionChanged([One(U64), NotOne]),
		Moved({ keys : List(U64), place : Todos.Place }),
		Toggle(U64, Bool),
		Retitle(U64, Str),
		Remove(U64),
		OpenDetails(U64),
		CloseDetails(U64),
		DiscardDetails(U64),
		WriteNotes(U64, Str),
		SaveNotes(U64),
		SetDue(U64, Todos.DueDate),
		SetRemind(U64, [Never, Morning(GregorianDate)]),
		SetReminderTime(U64, ClockTime),
		AllowNotifications,
	]

	## The typed mount handle passed to `Tea.island`.
	# tag::todos-island[]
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
		on_props: Engine.handle_by(
			{
				rev: island_cells.todos_rev.signal(),
				select_seq: island_cells.select_seq.signal(),
			}.Signal.map(|at| at),
			apply_props,
		),
	})
	# end::todos-island[]

	## Format the due date and optional reminder time as the user's region writes them.
	# tag::due-text[]
	due_text : Todos.Todo, { today : GregorianDate, region : Format.Region } -> Str
	due_text = |task, { today, region }| match task.due {
		NoDueDate => ""
		Due(day) => {
			date = Format.date(day, region)
			moment = match task.reminder {
				Reminder(time) => "${date}, ${Format.time(time, region)}"
				NoReminder => date
			}
			if (Todos.overdue(task, today)) "Overdue · ${moment}" else "Due ${moment}"
		}
	}
	# end::due-text[]
}

# --- Island store & SignalsUi.ordered_list view ---

IslandTag := [TodoListIsland]

default_day : GregorianDate
default_day = GregorianDate.parse("1970-01-01") ?? crash "TaskListIsland: invalid epoch"

island_store = Engine.store(
	IslandTag.TodoListIsland,
	{
		todos: Engine.selectable_ordered_table({ rows: OrderedTable.empty({}), selectable: |_, _| Bool.True }),
		filter: Engine.cell(All),
		notes: Engine.cell(Dict.empty()),
		reminder_notes: Engine.cell(Dict.empty()),
		today: Engine.cell(default_day),
		next_morning: Engine.cell(default_day),
		region: Engine.cell(Format.en_us),
		todos_rev: Engine.cell(0.U64),
		select_seq: Engine.cell(0.U64),
		emit: Engine.outbox_cell({}),
	}.Engine.Cells,
)

island_cells : {
	todos : Engine.SelectableOrderedTable(_, U64, Todos.Todo),
	filter : Engine.Cell(_, Todos.Filter),
	notes : Engine.Cell(_, Dict(U64, Str)),
	reminder_notes : Engine.Cell(_, Dict(U64, Reminders.Note)),
	today : Engine.Cell(_, GregorianDate),
	next_morning : Engine.Cell(_, GregorianDate),
	region : Engine.Cell(_, Format.Region),
	todos_rev : Engine.Cell(_, U64),
	select_seq : Engine.Cell(_, U64),
	emit : Engine.OutboxCell(_, TaskListIsland.Event),
}
island_cells = island_store.cells()

emit_event : TaskListIsland.Event -> Engine.Write(_)
emit_event = |event| island_cells.emit.post(event)

apply_props : { rev : U64, select_seq : U64 }, TaskListIsland.Props -> List(Engine.Write(_))
apply_props = |held, props| {
	row_writes =
		if props.todos_rev == held.rev {
			[]
		} else {
			match props.todos_sync {
				Reset(packed) => {
					rows = unpack_rows(packed)
					[
						island_cells.todos.rows.set(OrderedTable.from_list(rows) ?? crash "TaskListIsland: duplicate task id"),
						island_cells.todos_rev.set(props.todos_rev),
					]
				}
				Apply({ base_rev, changes }) if held.rev == base_rev =>
					if changes.is_empty() {
						[island_cells.todos_rev.set(props.todos_rev)]
					} else {
						[
							island_cells.todos.rows.update(|table| table.apply(changes)),
							island_cells.todos_rev.set(props.todos_rev),
						]
					}
				Same | Apply(_) => return [emit_event(NeedSync)]
			}
		}
	select_writes =
		if props.select_cmd.seq == held.select_seq {
			[]
		} else {
			pick = match props.select_cmd.select {
				Keep => []
				Only(id) => [island_cells.todos.selection.select([id])]
				Clear => [island_cells.todos.selection.select([])]
			}
			shown = match props.select_cmd.show {
				NoShow => []
				Show(id) => [island_cells.todos.selection.show(id)]
			}
			pick.concat(shown).append(island_cells.select_seq.set(props.select_cmd.seq))
		}
	row_writes
		.concat([
			island_cells.filter.set(props.filter),
			island_cells.notes.set(props.notes),
			island_cells.reminder_notes.set(props.reminder_notes),
			island_cells.today.set(props.today),
			island_cells.next_morning.set(props.next_morning),
			island_cells.region.set(props.region),
		])
		.concat(select_writes)
}

keep : Todos.Filter -> (U64, Todos.Todo -> Bool)
keep = |filter| |_, task| Todos.matches(task, filter)

island_view : () -> Elem(Engine.StoreRoot(_))
island_view = || Ui.vstack(
	{ spacing: 0, align: Fill, width: Fill, height: Fill },
	[
		# tag::ordered-list[]
		Ui.ordered_list(
			{
				label: "To-dos",
				style: Plain,
				opening_height: 220,
				height: Fill,
				width: Fill,
				border: NoBorder,
				background: Look.card,
				tint: Look.stamp,
				grid: Look.lines,
				filter: island_cells.filter.signal().map(Todos.filter_name),
			},
			# A task that the user drags is one step to undo, as with the menu.
			SelectOne({
				table: island_cells.todos,
				on_move: Handled(Engine.handle(|{ keys, place }| [emit_event(Moved({ keys, place }))])),
			}),
			{ query: island_cells.filter.signal(), keep },
			|key, todo| row(key, todo.signal()),
		),
		# end::ordered-list[]
		Engine.selected_in_ordered(
			island_cells.todos,
			{ query: island_cells.filter.signal(), keep },
			|{ only, .. }| Engine.watch_changes(only, |picked| [Engine.command(Tea.emit_to_tea(SelectionChanged(picked)))], Engine.ignore({})),
		),
	],
)

row : Signal(r, U64), Signal(r, Todos.Todo) -> Ui.TableRow(r)
	where [r.store : () -> Engine.Reach(r, _)]
row = |key, held| {
	title = held.map(|task| task.title)
	remove_title = title.map(|name| "Remove ${name}")
	done = held.map(|task| Todos.matches(task, Done))
	due_status = { task: held, clock: { today: island_cells.today.signal(), region: island_cells.region.signal() }.Signal.map(|c| c) }.Signal

	Ui.table_row(
		{ spacing: 10, padding: Look.row },
		[
			Ui.checkbox(
				title,
				{
					checked: done,
					on_change: Engine.handle_by(key, |id, checked| [emit_event(Toggle(id, checked))]),
					title_display: Hidden,
					tint: Look.stamp,
				},
			),
			# tag::rename-task[]
			Ui.editable_text(
				title,
				{
					on_commit: Engine.handle_by(key, |id, typed| [emit_event(Retitle(id, typed))]),
					color: done.map(|is_done| Look.task(if (is_done) Done else Open)),
					background: Clear,
					tint: Look.stamp,
					squeeze: Yield,
				},
			),
			# end::rename-task[]
			Engine.when(
				held.map(|task| task.due != NoDueDate),
				|| Ui.text_s(
					due_status.map(|{ task, clock }| TaskListIsland.due_text(task, clock)),
					due_status.map(|{ task, clock }| Look.due(if (Todos.overdue(task, clock.today)) Late else InTime)),
				),
				|| Ui.empty(),
			),
			Ui.tooltip(
				remove_title,
				Ui.button(
					remove_title,
					{
						on_press: Engine.handle_by(key, |id, _| [emit_event(Remove(id))]),
						icon: Symbol("trash"),
						title_display: Hidden,
						bezel: Borderless,
						size: Small,
					},
				),
			),
			details(key, held),
		],
	)
}

# tag::task-popover[]
details : Signal(r, U64), Signal(r, Todos.Todo) -> Elem(r)
	where [r.store : () -> Engine.Reach(r, _)]
details = |key, task| {
	saved = task.map(|item| item.notes)
	typed = { key, notes: island_cells.notes.signal() }.Signal.map(|at| at.notes.get(at.key).map_err(|_| Closed))
	text = typed.map(|notes| notes ?? "")
	changed = { text, saved }.Signal.map(|at| at.text != at.saved)
	Ui.popover(
		{
			presentation: typed.map(|notes| if (notes.is_ok()) Presented else Dismissed),
			label: "Details",
			edge: Leading,
			on_dismiss: Engine.handle_by({ key, changed }.Signal.map(|at| at), |at, _| if (at.changed) [] else [emit_event(CloseDetails(at.key))]),
			content: || Ui.vstack(
				{ spacing: 8, padding: All(16), width: Fixed(300) },
				[
					Ui.text(task.map(|item| item.title), Look.details_title),
					schedule(key, task),
					Ui.text_area(text, { label: "Task notes", on_input: Engine.handle_by(key, |id, notes| [emit_event(WriteNotes(id, notes))]), tint: Look.stamp }),
					Ui.hstack(
						{ spacing: 8 },
						[
							Ui.button("Discard", { on_press: Engine.handle_by(key, |id, _| [emit_event(DiscardDetails(id))]) }),
							Ui.button(
								"Save Notes",
								{
									enabled: changed,
									on_press: Engine.handle_by(key, |id, _| [emit_event(SaveNotes(id))]),
								},
							),
						],
					),
				],
			),
		},
		Ui.button(
			task.map(|item| "Details for ${item.title}"),
			{
				icon: Symbol("info.circle"),
				title_display: Hidden,
				bezel: Borderless,
				size: Small,
				on_press: Engine.handle_by(key, |id, _| [emit_event(OpenDetails(id))]),
			},
		),
	)
}

# end::task-popover[]

# tag::todo-pickers[]
schedule : Signal(r, U64), Signal(r, Todos.Todo) -> Elem(r)
	where [r.store : () -> Engine.Reach(r, _)]
schedule = |key, task| {
	today = island_cells.today.signal()
	next_morning = island_cells.next_morning.signal()
	has_due = task.map(|item| item.due != NoDueDate)
	due = { due: task.map(|item| item.due), today }.Signal.map(
		|at| match at.due {
			NoDueDate => at.today
			Due(date) => date
		},
	)
	remind = task.map(|item| item.reminder != NoReminder)
	time = task.map(
		|item| match item.reminder {
			NoReminder => Todos.morning
			Reminder(value) => value
		},
	)
	Ui.vstack(
		{ spacing: 6 },
		[
			Ui.checkbox(
				"Has due date",
				{
					checked: has_due,
					tint: Look.stamp,
					on_change: Engine.handle_by({ key, today }.Signal.map(|at| at), |{ key: id, today: date }, active| [emit_event(SetDue(id, if (active) Due(date) else NoDueDate))]),
				},
			),
			Ui.date_picker(
				due,
				{
					label: "Due date",
					min: today.map(|date| Limit(date)),
					enabled: has_due,
					on_change: Engine.handle_by(key, |id, date| [emit_event(SetDue(id, Due(date)))]),
				},
			),
			Ui.checkbox(
				"Remind me",
				{
					checked: remind,
					tint: Look.stamp,
					on_change: Engine.handle_by({ key, next_morning }.Signal.map(|at| at), |{ key: id, next_morning: day }, active| [emit_event(SetRemind(id, if (active) Morning(day) else Never))]),
				},
			),
			Ui.time_picker(
				time,
				{
					label: "Remind at",
					enabled: remind,
					on_change: Engine.handle_by(key, |id, value| [emit_event(SetReminderTime(id, value))]),
				},
			),
			reminder_note(key),
		],
	)
}

# end::todo-pickers[]

# tag::reminder-note[]
reminder_note : Signal(r, U64) -> Elem(r)
	where [r.store : () -> Engine.Reach(r, _)]
reminder_note = |key| {
	note = { key, rnotes: island_cells.reminder_notes.signal() }.Signal.map(|at| at.rnotes.get(at.key) ?? Quiet)
	text = note.map(
		|why| match why {
			Quiet => ""
			NeedsDate => "A reminder needs a due date."
			NotAllowed => "Notifications are not allowed yet."
			Off => "Notifications are off for To-Do. Turn them on in System Settings."
			Passed => "The time of this reminder has passed."
		},
	)
	Ui.vstack(
		{ spacing: 6 },
		[
			Ui.status_text(text, { text: { style: Subheadline, color: SecondaryLabel, overflow: Wrap } }),
			Engine.when(
				note.map(|why| why == NotAllowed),
				|| Ui.button("Allow Notifications…", { on_press: Engine.handle(|_| [emit_event(AllowNotifications)]) }),
				|| Ui.empty(),
			),
		],
	)
}

# end::reminder-note[]

# --- Monomorphic UTF-8 framing for bulk row reset ---

put_ascii_u64 : List(U8), U64 -> List(U8)
put_ascii_u64 = |bytes, value| Json.append_json_string_bytes(bytes, value.to_str())

put_ascii_i64 : List(U8), I64 -> List(U8)
put_ascii_i64 = |bytes, value| Json.append_json_string_bytes(bytes, value.to_str())

read_u64 : List(U8), U64 -> (U64, U64)
read_u64 = |bytes, start| {
	var $at = start
	var $acc = 0.U64
	while $at < bytes.len() {
		b = bytes.get($at) ?? 0
		if b >= '0' and b <= '9' {
			$acc = $acc * 10 + (b - '0').to_u64()
			$at = $at + 1
		} else {
			break
		}
	}
	($acc, $at + 1)
}

read_i64 : List(U8), U64 -> (I64, U64)
read_i64 = |bytes, start| {
	if bytes.get(start) == Ok('-') {
		(mag, next) = read_u64(bytes, start + 1)
		(0.I64 - mag.to_i64_wrap(), next)
	} else {
		(mag, next) = read_u64(bytes, start)
		(mag.to_i64_wrap(), next)
	}
}

unpack_rows : Str -> List({ key : U64, row : Todos.Todo })
unpack_rows = |packed| {
	bytes = packed.to_utf8()
	if bytes.is_empty() {
		return []
	}
	(count, after_count) = read_u64(bytes, 0)
	var $out = List.with_capacity(count)
	var $at = after_count
	var $i = 0.U64
	while $i < count {
		(key, a1) = read_u64(bytes, $at)
		done = bytes.get(a1) == Ok('1')
		(due_code, a2) = read_i64(bytes, a1 + 2)
		(rem_code, a3) = read_i64(bytes, a2)
		(title_len, a4) = read_u64(bytes, a3)
		(notes_len, a5) = read_u64(bytes, a4)
		title = Str.from_utf8_lossy(bytes.sublist({ start: a5, len: title_len }))
		notes = Str.from_utf8_lossy(bytes.sublist({ start: a5 + title_len, len: notes_len }))
		$at = a5 + title_len + notes_len
		due = if due_code == 0 {
			NoDueDate
		} else {
			year = due_code // 512 - 1_000_000
			rem = due_code % 512
			month = (rem // 32).to_u8_wrap()
			day = (rem % 32).to_u8_wrap()
			Due(GregorianDate.from_fields({ year, month, day }) ?? default_day)
		}
		reminder = if rem_code < 0 {
			NoReminder
		} else {
			Reminder(ClockTime.from_microseconds_since_midnight(rem_code) ?? Todos.morning)
		}
		$out = $out.append({ key, row: { title, state: if (done) Done else Open, notes, due, reminder } })
		$i = $i + 1
	}
	$out
}

## Round-trip packed rows expectation.
expect {
	today = GregorianDate.parse("2028-02-29") ?? crash "Invalid test date"
	noon = ClockTime.parse("12:00:00") ?? crash "Invalid test time"
	rows = [
		{ key: 1.U64, row: { title: "First", state: Open, notes: "", due: NoDueDate, reminder: NoReminder } },
		{ key: 99.U64, row: { title: "Second ✓", state: Done, notes: "Line 1\nLine 2", due: Due(today), reminder: Reminder(noon) } },
	]
	unpack_rows(TaskListIsland.pack_rows(rows)) == rows
}

## Round-trip due text expectation.
expect {
	today = GregorianDate.parse("2028-02-29") ?? crash "Invalid test date"
	noon = ClockTime.parse("12:00:00") ?? crash "Invalid test time"
	text = |due, reminder| TaskListIsland.due_text({ title: "Pack tea", state: Open, notes: "", due, reminder }, { today, region: Format.en_us })
	yesterday = today.add_days(-1) ?? crash "Invalid test date"
	[text(NoDueDate, NoReminder), text(Due(today), NoReminder), text(Due(yesterday), Reminder(noon))]
		== ["", "Due Feb 29, 2028", "Overdue · Feb 28, 2028, 12:00 PM"]
}
