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
## `SignalsUi.ordered_list` with `Tea.island_store`, receiving serialized `Props`
## from TEA and emitting compact `Event` messages back via `Tea.emit_to_tea`.
TaskListIsland := [].{

	## A programmatic selection or scroll request from TEA.
	SelectCmd : {
		seq : U64,
		select : [Keep, Only(U64), Clear],
		show : [NoShow, Show(U64)],
	}

	## What TEA pushes into the island whenever list data or view props change.
	Props : {
		todos_rev : U64,
		todos : List({ key : U64, row : Todos.Todo }),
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

	## The mount function passed to `Tea.island`.
	# tag::todos-island[]
	mount : Tea.IslandMount
	mount = Tea.island_store({
		start: || island_store.sending([
			island_cells.emit.sent_by(
				Engine.on_post(
					|payload| [Engine.command(Tea.emit_to_tea(payload))],
					Engine.ignore({}),
				),
			),
		]),
		view: island_view,
		decode_props: |bytes, _handles| decode_props(bytes),
		on_props: Engine.handle_by(
			{
				todos: island_cells.todos.rows.signal(),
				rev: island_cells.todos_rev.signal(),
				select_seq: island_cells.select_seq.signal(),
			}.Signal.map(|at| at),
			apply_props,
		),
	})
	# end::todos-island[]

	## Encode props for `Tea.island({ props: ..., ... })`.
	encode_props : Props -> List(U8)
	encode_props = |props| {
		var $out = List.with_capacity(256)
			|> put_u64(props.todos_rev)
			|> put_u8(filter_byte(props.filter))
			|> put_date(props.today)
			|> put_date(props.next_morning)
			|> put_region(props.region)
			|> put_select_cmd(props.select_cmd)
			|> put_u32(props.todos.len().to_u32_wrap())
		for { key, row } in props.todos {
			$out = $out |> put_u64(key) |> put_task(row)
		}
		notes_list = props.notes.to_list()
		$out = put_u32($out, notes_list.len().to_u32_wrap())
		for (id, text) in notes_list {
			$out = $out |> put_u64(id) |> put_str(text)
		}
		rnotes_list = props.reminder_notes.to_list()
		$out = put_u32($out, rnotes_list.len().to_u32_wrap())
		for (id, note) in rnotes_list {
			$out = $out |> put_u64(id) |> put_u8(note_byte(note))
		}
		$out
	}

	## Decode props pushed from TEA inside the island.
	decode_props : List(U8) -> Try(Props, Str)
	decode_props = |bytes| {
		var $at = 0.U64
		(todos_rev, a1) = take_u64(bytes, $at)?
		(fbyte, a2) = take_u8(bytes, a1)?
		filter = byte_filter(fbyte)?
		(today, a3) = take_date(bytes, a2)?
		(next_morning, a4) = take_date(bytes, a3)?
		(region, a5) = take_region(bytes, a4)?
		(select_cmd, a6) = take_select_cmd(bytes, a5)?
		(todo_count, a7) = take_u32(bytes, a6)?
		$at = a7
		var $todos = List.with_capacity(todo_count.to_u64())
		var $i = 0.U32
		while $i < todo_count {
			(key, k1) = take_u64(bytes, $at)?
			(row, k2) = take_task(bytes, k1)?
			$todos = $todos.append({ key, row })
			$at = k2
			$i = $i + 1
		}
		(note_count, a8) = take_u32(bytes, $at)?
		$at = a8
		var $notes = Dict.empty()
		var $n = 0.U32
		while $n < note_count {
			(id, n1) = take_u64(bytes, $at)?
			(text, n2) = take_str(bytes, n1)?
			$notes = $notes.insert(id, text)
			$at = n2
			$n = $n + 1
		}
		(rnote_count, a9) = take_u32(bytes, $at)?
		$at = a9
		var $rnotes = Dict.empty()
		var $r = 0.U32
		while $r < rnote_count {
			(id, r1) = take_u64(bytes, $at)?
			(nb, r2) = take_u8(bytes, r1)?
			note = byte_note(nb)?
			$rnotes = $rnotes.insert(id, note)
			$at = r2
			$r = $r + 1
		}
		if $at != bytes.len() {
			return Err("TaskListIsland: trailing prop bytes")
		}
		Ok({
			todos_rev,
			todos: $todos,
			filter,
			notes: $notes,
			reminder_notes: $rnotes,
			today,
			next_morning,
			region,
			select_cmd,
		})
	}

	## Encode an event sent from the island to TEA.
	encode_event : Event -> List(U8)
	encode_event = |event| match event {
		SelectionChanged(NotOne) => [1, 0]
		SelectionChanged(One(id)) => put_u64([1, 1], id)
		Moved({ keys, place }) => {
			var $out = put_u32([2], keys.len().to_u32_wrap())
			for key in keys {
				$out = put_u64($out, key)
			}
			put_place($out, place)
		}
		Toggle(id, checked) => put_u64([3], id).append(if (checked) 1 else 0)
		Retitle(id, text) => put_str(put_u64([4], id), text)
		Remove(id) => put_u64([5], id)
		OpenDetails(id) => put_u64([6], id)
		CloseDetails(id) => put_u64([7], id)
		DiscardDetails(id) => put_u64([8], id)
		WriteNotes(id, text) => put_str(put_u64([9], id), text)
		SaveNotes(id) => put_u64([10], id)
		SetDue(id, NoDueDate) => put_u64([11], id).append(0)
		SetDue(id, Due(day)) => put_date(put_u64([11], id).append(1), day)
		SetRemind(id, Never) => put_u64([12], id).append(0)
		SetRemind(id, Morning(day)) => put_date(put_u64([12], id).append(1), day)
		SetReminderTime(id, time) => put_time(put_u64([13], id), time)
		AllowNotifications => [14]
	}

	## Decode an event emitted from the island in TEA's `on_emit`.
	decode_event : List(U8) -> Try(Event, Str)
	decode_event = |bytes| {
		(tag, a1) = take_u8(bytes, 0)?
		match tag {
			1 => {
				(kind, a2) = take_u8(bytes, a1)?
				if kind == 0 {
					end_check(bytes, a2, SelectionChanged(NotOne))
				} else {
					(id, a3) = take_u64(bytes, a2)?
					end_check(bytes, a3, SelectionChanged(One(id)))
				}
			}
			2 => {
				(count, a2) = take_u32(bytes, a1)?
				var $at = a2
				var $keys = List.with_capacity(count.to_u64())
				var $i = 0.U32
				while $i < count {
					(key, k1) = take_u64(bytes, $at)?
					$keys = $keys.append(key)
					$at = k1
					$i = $i + 1
				}
				(place, a3) = take_place(bytes, $at)?
				end_check(bytes, a3, Moved({ keys: $keys, place }))
			}
			3 => {
				(id, a2) = take_u64(bytes, a1)?
				(flag, a3) = take_u8(bytes, a2)?
				end_check(bytes, a3, Toggle(id, flag != 0))
			}
			4 => {
				(id, a2) = take_u64(bytes, a1)?
				(text, a3) = take_str(bytes, a2)?
				end_check(bytes, a3, Retitle(id, text))
			}
			5 => {
				(id, a2) = take_u64(bytes, a1)?
				end_check(bytes, a2, Remove(id))
			}
			6 => {
				(id, a2) = take_u64(bytes, a1)?
				end_check(bytes, a2, OpenDetails(id))
			}
			7 => {
				(id, a2) = take_u64(bytes, a1)?
				end_check(bytes, a2, CloseDetails(id))
			}
			8 => {
				(id, a2) = take_u64(bytes, a1)?
				end_check(bytes, a2, DiscardDetails(id))
			}
			9 => {
				(id, a2) = take_u64(bytes, a1)?
				(text, a3) = take_str(bytes, a2)?
				end_check(bytes, a3, WriteNotes(id, text))
			}
			10 => {
				(id, a2) = take_u64(bytes, a1)?
				end_check(bytes, a2, SaveNotes(id))
			}
			11 => {
				(id, a2) = take_u64(bytes, a1)?
				(flag, a3) = take_u8(bytes, a2)?
				if flag == 0 {
					end_check(bytes, a3, SetDue(id, NoDueDate))
				} else {
					(day, a4) = take_date(bytes, a3)?
					end_check(bytes, a4, SetDue(id, Due(day)))
				}
			}
			12 => {
				(id, a2) = take_u64(bytes, a1)?
				(flag, a3) = take_u8(bytes, a2)?
				if flag == 0 {
					end_check(bytes, a3, SetRemind(id, Never))
				} else {
					(day, a4) = take_date(bytes, a3)?
					end_check(bytes, a4, SetRemind(id, Morning(day)))
				}
			}
			13 => {
				(id, a2) = take_u64(bytes, a1)?
				(time, a3) = take_time(bytes, a2)?
				end_check(bytes, a3, SetReminderTime(id, time))
			}
			14 => end_check(bytes, a1, AllowNotifications)
			_ => Err("TaskListIsland: unknown event tag ${tag.to_str()}")
		}
	}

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

	## Compute minimal ordered-table writes to turn `held` into `target_rows`.
	## Leaves untouched rows alone so inline edits do not recreate row views.
	reconcile_changes : OrderedTable(U64, Todos.Todo), List({ key : U64, row : Todos.Todo }) -> List(Todos.Change)
	reconcile_changes = |held, target_rows| {
		var $wanted = Dict.empty()
		for { key, row } in target_rows {
			$wanted = $wanted.insert(key, row)
		}
		var $changes = []
		var $sim = held
		for { key, .. } in held.to_list() {
			if !$wanted.contains(key) {
				$changes = $changes.append(Remove(key))
				$sim = $sim.apply([Remove(key)])
			}
		}
		var $next = Last
		for { key, row } in target_rows.rev() {
			already_here = match $sim.neighbours(key) {
				Ok({ after: Ok(after), .. }) => $next == Before(after)
				Ok({ after: Err(_), .. }) => $next == Last
				Err(_) => Bool.False
			}
			match $sim.get(key) {
				Err(_) => {
					step = Put(key, row, $next)
					$changes = $changes.append(step)
					$sim = $sim.apply([step])
				}
				Ok(old) => {
					if old != row {
						step = Put(key, row, Last)
						$changes = $changes.append(step)
						$sim = $sim.apply([step])
					}
					if !already_here {
						step = Move(key, $next)
						$changes = $changes.append(step)
						$sim = $sim.apply([step])
					}
				}
			}
			$next = Before(key)
		}
		$changes
	}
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
	emit : Engine.OutboxCell(_, List(U8)),
}
island_cells = island_store.cells()

emit_event : TaskListIsland.Event -> Engine.Write(_)
emit_event = |event| island_cells.emit.post(TaskListIsland.encode_event(event))

apply_props : { todos : OrderedTable(U64, Todos.Todo), rev : U64, select_seq : U64 }, TaskListIsland.Props -> List(Engine.Write(_))
apply_props = |held, props| {
	row_writes =
		if props.todos_rev == held.rev {
			[]
		} else if held.todos.len() == 0 {
			[
				island_cells.todos.rows.set(OrderedTable.from_list(props.todos) ?? crash "TaskListIsland: duplicate task id"),
				island_cells.todos_rev.set(props.todos_rev),
			]
		} else {
			changes = TaskListIsland.reconcile_changes(held.todos, props.todos)
			if changes.is_empty() {
				[island_cells.todos_rev.set(props.todos_rev)]
			} else {
				[
					island_cells.todos.rows.update(|table| table.apply(changes)),
					island_cells.todos_rev.set(props.todos_rev),
				]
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
			|{ only, .. }| Engine.watch_changes(only, |picked| [Engine.command(Tea.emit_to_tea(TaskListIsland.encode_event(SelectionChanged(picked))))], Engine.ignore({})),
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

# --- Compact binary wire codec for island props & events ---

put_u8 : List(U8), U8 -> List(U8)
put_u8 = |buf, v| buf.append(v)

put_u32 : List(U8), U32 -> List(U8)
put_u32 = |buf, v| buf
	.append(v.to_u8_wrap())
	.append(v.shr_zf_wrap(8).to_u8_wrap())
	.append(v.shr_zf_wrap(16).to_u8_wrap())
	.append(v.shr_zf_wrap(24).to_u8_wrap())

put_u64 : List(U8), U64 -> List(U8)
put_u64 = |buf, v| buf
	.append(v.to_u8_wrap())
	.append(v.shr_zf_wrap(8).to_u8_wrap())
	.append(v.shr_zf_wrap(16).to_u8_wrap())
	.append(v.shr_zf_wrap(24).to_u8_wrap())
	.append(v.shr_zf_wrap(32).to_u8_wrap())
	.append(v.shr_zf_wrap(40).to_u8_wrap())
	.append(v.shr_zf_wrap(48).to_u8_wrap())
	.append(v.shr_zf_wrap(56).to_u8_wrap())

put_i64 : List(U8), I64 -> List(U8)
put_i64 = |buf, v| put_u64(buf, v.to_u64_wrap())

put_str : List(U8), Str -> List(U8)
put_str = |buf, s| {
	bytes = s.to_utf8()
	put_u32(buf, bytes.len().to_u32_wrap()).concat(bytes)
}

put_str_list : List(U8), List(Str) -> List(U8)
put_str_list = |buf, items| {
	var $out = put_u32(buf, items.len().to_u32_wrap())
	for item in items {
		$out = put_str($out, item)
	}
	$out
}

put_date : List(U8), GregorianDate -> List(U8)
put_date = |buf, day| {
	{ year, month, day: d } = day.to_fields()
	put_i64(buf, year).append(month).append(d)
}

put_time : List(U8), ClockTime -> List(U8)
put_time = |buf, time| put_i64(buf, time.to_microseconds_since_midnight())

put_region : List(U8), Format.Region -> List(U8)
put_region = |buf, region| {
	c = Format.conventions(region)
	buf
		|> put_str_list(c.digits)
		|> put_str(c.decimal)
		|> put_str(c.grouping)
		|> put_str(c.minus)
		|> put_u64(c.last_group)
		|> put_u64(c.other_groups)
		|> put_u64(c.least_before)
		|> put_str(c.date)
		|> put_str(c.time)
		|> put_str_list(c.months)
		|> put_str(c.morning)
		|> put_str(c.afternoon)
}

put_task : List(U8), Todos.Todo -> List(U8)
put_task = |buf, { title, state, notes, due, reminder }| {
	b1 = buf
		|> put_str(title)
		|> put_u8(if (state == Done) 1 else 0)
		|> put_str(notes)
	b2 = match due {
		NoDueDate => b1.append(0)
		Due(day) => put_date(b1.append(1), day)
	}
	match reminder {
		NoReminder => b2.append(0)
		Reminder(time) => put_time(b2.append(1), time)
	}
}

put_select_cmd : List(U8), TaskListIsland.SelectCmd -> List(U8)
put_select_cmd = |buf, { seq, select, show }| {
	b1 = put_u64(buf, seq)
	b2 = match select {
		Keep => b1.append(0)
		Only(id) => put_u64(b1.append(1), id)
		Clear => b1.append(2)
	}
	match show {
		NoShow => b2.append(0)
		Show(id) => put_u64(b2.append(1), id)
	}
}

put_place : List(U8), Todos.Place -> List(U8)
put_place = |buf, place| match place {
	First => buf.append(0)
	Last => buf.append(1)
	Before(id) => put_u64(buf.append(2), id)
	After(id) => put_u64(buf.append(3), id)
}

filter_byte : Todos.Filter -> U8
filter_byte = |f| match f {
	All => 0
	Open => 1
	Done => 2
}

byte_filter : U8 -> Try(Todos.Filter, Str)
byte_filter = |b| match b {
	0 => Ok(All)
	1 => Ok(Open)
	2 => Ok(Done)
	_ => Err("TaskListIsland: invalid filter byte")
}

note_byte : Reminders.Note -> U8
note_byte = |n| match n {
	Quiet => 0
	NeedsDate => 1
	NotAllowed => 2
	Off => 3
	Passed => 4
}

byte_note : U8 -> Try(Reminders.Note, Str)
byte_note = |b| match b {
	0 => Ok(Quiet)
	1 => Ok(NeedsDate)
	2 => Ok(NotAllowed)
	3 => Ok(Off)
	4 => Ok(Passed)
	_ => Err("TaskListIsland: invalid reminder note byte")
}

take_u8 : List(U8), U64 -> Try((U8, U64), Str)
take_u8 = |bytes, at| match bytes.get(at) {
	Ok(b) => Ok((b, at + 1))
	Err(_) => Err("TaskListIsland: truncated byte")
}

take_u32 : List(U8), U64 -> Try((U32, U64), Str)
take_u32 = |bytes, at| {
	(b0, a1) = take_u8(bytes, at)?
	(b1, a2) = take_u8(bytes, a1)?
	(b2, a3) = take_u8(bytes, a2)?
	(b3, a4) = take_u8(bytes, a3)?
	val = b0.to_u32() + b1.to_u32().shl_wrap(8) + b2.to_u32().shl_wrap(16) + b3.to_u32().shl_wrap(24)
	Ok((val, a4))
}

take_u64 : List(U8), U64 -> Try((U64, U64), Str)
take_u64 = |bytes, at| {
	(lo, a1) = take_u32(bytes, at)?
	(hi, a2) = take_u32(bytes, a1)?
	Ok((lo.to_u64() + hi.to_u64().shl_wrap(32), a2))
}

take_i64 : List(U8), U64 -> Try((I64, U64), Str)
take_i64 = |bytes, at| {
	(v, next) = take_u64(bytes, at)?
	Ok((v.to_i64_wrap(), next))
}

take_str : List(U8), U64 -> Try((Str, U64), Str)
take_str = |bytes, at| {
	(len, start) = take_u32(bytes, at)?
	n = len.to_u64()
	if start > bytes.len() or n > bytes.len() - start {
		return Err("TaskListIsland: truncated string")
	}
	text = Str.from_utf8(bytes.sublist({ start, len: n })) ? |_| "TaskListIsland: invalid utf8"
	Ok((text, start + n))
}

take_str_list : List(U8), U64 -> Try((List(Str), U64), Str)
take_str_list = |bytes, at| {
	(count, start) = take_u32(bytes, at)?
	var $cur = start
	var $items = List.with_capacity(count.to_u64())
	var $i = 0.U32
	while $i < count {
		(s, next) = take_str(bytes, $cur)?
		$items = $items.append(s)
		$cur = next
		$i = $i + 1
	}
	Ok(($items, $cur))
}

take_date : List(U8), U64 -> Try((GregorianDate, U64), Str)
take_date = |bytes, at| {
	(year, a1) = take_i64(bytes, at)?
	(month, a2) = take_u8(bytes, a1)?
	(day, a3) = take_u8(bytes, a2)?
	date = GregorianDate.from_fields({ year, month, day }) ? |_| "TaskListIsland: invalid date"
	Ok((date, a3))
}

take_time : List(U8), U64 -> Try((ClockTime, U64), Str)
take_time = |bytes, at| {
	(us, a1) = take_i64(bytes, at)?
	time = ClockTime.from_microseconds_since_midnight(us) ? |_| "TaskListIsland: invalid time"
	Ok((time, a1))
}

take_region : List(U8), U64 -> Try((Format.Region, U64), Str)
take_region = |bytes, at| {
	(digits, a1) = take_str_list(bytes, at)?
	(decimal, a2) = take_str(bytes, a1)?
	(grouping, a3) = take_str(bytes, a2)?
	(minus, a4) = take_str(bytes, a3)?
	(last_group, a5) = take_u64(bytes, a4)?
	(other_groups, a6) = take_u64(bytes, a5)?
	(least_before, a7) = take_u64(bytes, a6)?
	(date, a8) = take_str(bytes, a7)?
	(time, a9) = take_str(bytes, a8)?
	(months, a10) = take_str_list(bytes, a9)?
	(morning, a11) = take_str(bytes, a10)?
	(afternoon, a12) = take_str(bytes, a11)?
	Ok((Format.region({ digits, decimal, grouping, minus, last_group, other_groups, least_before, date, time, months, morning, afternoon }), a12))
}

take_task : List(U8), U64 -> Try((Todos.Todo, U64), Str)
take_task = |bytes, at| {
	(title, a1) = take_str(bytes, at)?
	(done_byte, a2) = take_u8(bytes, a1)?
	(notes, a3) = take_str(bytes, a2)?
	(due_tag, a4) = take_u8(bytes, a3)?
	(due, a5) =
		if due_tag == 0 {
			(NoDueDate, a4)
		} else {
			(day, d1) = take_date(bytes, a4)?
			(Due(day), d1)
		}
	(rem_tag, a6) = take_u8(bytes, a5)?
	(reminder, a7) =
		if rem_tag == 0 {
			(NoReminder, a6)
		} else {
			(time, t1) = take_time(bytes, a6)?
			(Reminder(time), t1)
		}
	Ok(({ title, state: if (done_byte == 1) Done else Open, notes, due, reminder }, a7))
}

take_select_cmd : List(U8), U64 -> Try((TaskListIsland.SelectCmd, U64), Str)
take_select_cmd = |bytes, at| {
	(seq, a1) = take_u64(bytes, at)?
	(sel_tag, a2) = take_u8(bytes, a1)?
	(select, a3) = match sel_tag {
		0 => (Keep, a2)
		1 => {
			(id, s1) = take_u64(bytes, a2)?
			(Only(id), s1)
		}
		2 => (Clear, a2)
		_ => return Err("TaskListIsland: invalid select tag")
	}
	(show_tag, a4) = take_u8(bytes, a3)?
	(show, a5) =
		if show_tag == 0 {
			(NoShow, a4)
		} else {
			(id, s1) = take_u64(bytes, a4)?
			(Show(id), s1)
		}
	Ok(({ seq, select, show }, a5))
}

take_place : List(U8), U64 -> Try((Todos.Place, U64), Str)
take_place = |bytes, at| {
	(tag, a1) = take_u8(bytes, at)?
	match tag {
		0 => Ok((First, a1))
		1 => Ok((Last, a1))
		2 => {
			(id, a2) = take_u64(bytes, a1)?
			Ok((Before(id), a2))
		}
		3 => {
			(id, a2) = take_u64(bytes, a1)?
			Ok((After(id), a2))
		}
		_ => Err("TaskListIsland: invalid place tag")
	}
}

end_check : List(U8), U64, a -> Try(a, Str)
end_check = |bytes, at, value| if (at == bytes.len()) Ok(value) else Err("TaskListIsland: trailing event bytes")

## Round-trip due text expectation.
expect {
	today = GregorianDate.parse("2028-02-29") ?? crash "Invalid test date"
	noon = ClockTime.parse("12:00:00") ?? crash "Invalid test time"
	text = |due, reminder| TaskListIsland.due_text({ title: "Pack tea", state: Open, notes: "", due, reminder }, { today, region: Format.en_us })
	yesterday = today.add_days(-1) ?? crash "Invalid test date"
	[text(NoDueDate, NoReminder), text(Due(today), NoReminder), text(Due(yesterday), Reminder(noon))]
		== ["", "Due Feb 29, 2028", "Overdue · Feb 28, 2028, 12:00 PM"]
}

## Reconciling ordered rows emits minimal writes and preserves exact order.
expect {
	t = |title| Todos.new_task(title)
	start = OrderedTable.from_list([{ key: 1.U64, row: t("A") }, { key: 2, row: t("B") }, { key: 3, row: t("C") }]) ?? OrderedTable.empty({})
	renamed = [{ key: 1.U64, row: t("A") }, { key: 2, row: t("B2") }, { key: 3, row: t("C") }]
	moved = [{ key: 3.U64, row: t("C") }, { key: 1, row: t("A") }, { key: 2, row: t("B2") }, { key: 4, row: t("D") }]
	c1 = TaskListIsland.reconcile_changes(start, renamed)
	c2 = TaskListIsland.reconcile_changes(start, moved)
	c1 == [Put(2, t("B2"), Last)]
		and start.apply(c2).to_list() == moved
}

## Props and events round-trip cleanly.
expect {
	today = GregorianDate.parse("2028-02-29") ?? crash "bad date"
	noon = ClockTime.parse("12:00:00") ?? crash "bad time"
	props : TaskListIsland.Props
	props = {
		todos_rev: 7,
		todos: [{ key: 1, row: { title: "Tea", state: Done, notes: "Green", due: Due(today), reminder: Reminder(noon) } }],
		filter: Open,
		notes: Dict.empty().insert(1, "Draft"),
		reminder_notes: Dict.empty().insert(1, Passed),
		today,
		next_morning: today,
		region: Format.en_us,
		select_cmd: { seq: 3, select: Only(1), show: Show(1) },
	}
	round_trip_props = TaskListIsland.decode_props(TaskListIsland.encode_props(props)) == Ok(props)
	events : List(TaskListIsland.Event)
	events = [
		SelectionChanged(NotOne),
		SelectionChanged(One(42)),
		Moved({ keys: [1, 2], place: Before(5) }),
		Toggle(3, Bool.True),
		Retitle(4, "New"),
		Remove(5),
		OpenDetails(6),
		CloseDetails(7),
		DiscardDetails(8),
		WriteNotes(9, "Notes"),
		SaveNotes(10),
		SetDue(11, Due(today)),
		SetRemind(12, Morning(today)),
		SetReminderTime(13, noon),
		AllowNotifications,
	]
	events_ok = events.all(|ev| TaskListIsland.decode_event(TaskListIsland.encode_event(ev)) == Ok(ev))
	round_trip_props and events_ok
}
