## To-Do keeps a checklist in the order that the user gives it. The outer app is
## written in TEA (`Model`, `Msg`, `init`, `update`, `view`, `subscriptions`);
## the drag-reorderable list is embedded as a Signals island (`TaskListIsland.roc`).
## Task decisions are in `logic/Todos.roc`, the SQLite worker jobs in `Shelf.roc`,
## and the look of the window in `Look.roc`.
app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
	time: "https://github.com/lukewilliamboswell/roc-time/releases/download/0.6.1/roc-time-BXJSgpnY5WHHL3ww6LnqE4M8K3uYU8p9G5bvvn2pdQAb.tar.zst",
}

import logic.Link
import logic.Reminders
import logic.Todos
import pf.App
import pf.Clipboard
import pf.Clock
import pf.Effect
import pf.Format
import pf.Grants
import pf.Notifications
import pf.Signals exposing [OrderedTable]
import pf.Sqlite
import pf.Tea exposing [Cmd, Sub, View]
import pf.TeaUi as Ui
import pf.Versioned
import pf.Worker
import time.GregorianDate
import Look
import Shelf
import TaskListIsland

## The tasks are in a database, and worker jobs read and write it. Edit > Copy and
## Cut put a task on the clipboard, and notifications remind the user of tasks.
grants = Grants.use([Grants.workers, Grants.sqlite, Grants.clipboard, Grants.notifications])

main : Tea.Program(Model, Msg)
main = Tea.program_boot(
	{},
	{
		init,
		update,
		view,
		subscriptions,
	},
).with_workers([Shelf.load.registration(), Shelf.save.registration(), Shelf.plan.registration(), Shelf.keep.registration()])

# tag::store-table[]
## Whether the tasks are here.
Loading : [Reading, Here, Failed(Str)]

## What leads to a task from outside the app.
Target : [Link(Str), Notification(Str), Pressed({ tag : Str, button : Str })]

## A task that Cut or Copy of the Edit menu puts on the clipboard.
Copy : { title : Str, cut : [Keeps, Removes(U64)] }

## Why what the user did in a notification is not saved.
Unheard : [Saved, NotSaved({ title : Str, why : Str, presses : U64 })]

CalendarClock : { today : GregorianDate, next_morning : GregorianDate, region : Format.Region, next : [Wait(U32), Sample] }

CalendarAnswer : [Wake, Sampled(CalendarClock)]

ReminderAnswer : [Woke, Permitted(Reminders.Permission), Looked(Reminders.Held), Planned(Reminders.Plan), Told(List(Notifications.Missing)), Kept, Refused(Reminders.Permission), Stopped]

TodosPatch : [Same, Reset, Apply({ base_rev : U64, changes : List(Todos.Change) })]

Model : {
	todos : OrderedTable(U64, Todos.Todo),
	todos_rev : U64,
	todos_patch : TodosPatch,
	sync_seq : U64,
	open : U64,
	next_number : U64,
	draft : Str,
	early : List(Str),
	links : List(Target),
	notes : Versioned(Dict(U64, Str)),
	filter : Todos.Filter,
	loading : Loading,
	unsaved : Todos.Unsaved,
	history : Todos.History,
	leaving : Ui.AlertPresentation,
	not_postponed : U64,
	reminders : Reminders.Round,
	reminders_rev : U64,
	message : Str,
	calendar_clock : CalendarClock,
	selected_only : [One(U64), NotOne],
	select_cmd : TaskListIsland.SelectCmd,
	last_unheard : Unheard,
}

Msg : [
	Loaded(Try(Sqlite.Rows, Worker.Error(Str))),
	Saved(Try({}, Worker.Error(Str))),
	RetryLoad,
	RetrySave,
	DraftChanged(Str),
	SubmitDraft,
	FilterChanged(Str),
	MarkAll(Bool),
	ClearCompleted,
	MoveSelected([Up, Down]),
	CopySelected([Cut, Copy]),
	Copied(Copy, Try({}, Clipboard.CopyError)),
	Pasted(Try(Str, [TooLarge, Unavailable])),
	DeleteSelected,
	HistoryStep([Undo, Redo]),
	AppEvent(Try(App.Event, [Refused])),
	Postponed(U64, Try(App.Boot, App.EnvironmentError)),
	ReminderStep(Try(ReminderAnswer, [SampleFailed])),
	PermissionAsked(Try(Notifications.Permission, Notifications.Error)),
	AllowNotifications,
	CalendarTick(Try(CalendarAnswer, [SampleFailed])),
	WindowActivated,
	CloseRequested,
	CancelQuit,
	ContinueQuit,
	IslandEvent(TaskListIsland.Event),
	NoOp,
]

# end::store-table[]

initial_model : App.Boot -> Model
initial_model = |boot| {
	todos: OrderedTable.empty({}),
	todos_rev: 0,
	todos_patch: Same,
	sync_seq: 0,
	open: 0,
	next_number: 0,
	draft: "",
	early: [],
	links: [],
	notes: Versioned.new(1, Dict.empty()),
	filter: All,
	loading: Reading,
	unsaved: Todos.Unsaved.none,
	history: Todos.History.none,
	leaving: Dismissed,
	not_postponed: 0,
	reminders: Reminders.Round.none,
	reminders_rev: 0,
	message: "",
	calendar_clock: calendar_reading(boot),
	selected_only: NotOne,
	select_cmd: { seq: 0, select: Keep, show: NoShow },
	last_unheard: Saved,
}

init : App.Boot -> (Model, Cmd(Msg))
init = |boot| {
	model = initial_model(boot)
	(
		model,
		Tea.batch([
			Tea.send(Shelf.load.ask({}), |answer| Loaded(answer)),
			calendar_cmd(model.calendar_clock),
		]),
	)
}

subscriptions : Model -> Sub(Msg)
subscriptions = |model| Tea.subs([
	Tea.sub("app-events", App.events(), |event| AppEvent(event)),
	Tea.guard_leave(at_risk(model) != ""),
])

EffectSnapshot : {
	unsaved_job : U64,
	reminder_round : U64,
	reminder_step : Reminders.Step,
	was_shown : Bool,
}

update : Model, Msg -> (Model, Cmd(Msg))
update = |before, msg| {
	was_effects = {
		unsaved_job: before.unsaved.job,
		reminder_round: before.reminders.round,
		reminder_step: before.reminders.step,
		was_shown: Todos.has_any(before.filter, { open: before.open, total: before.todos.len() }),
	}
	started = { ..before, todos_patch: Same }
	(after, direct_cmd) = match msg {
		Loaded(answer) => apply_loaded_cmd(started, answer)
		Saved(answer) => (apply_saved(started, answer), Tea.none())
		RetryLoad => ({ ..started, loading: Reading }, Tea.send(Shelf.load.ask({}), |answer| Loaded(answer)))
		RetrySave => ({ ..started, unsaved: started.unsaved.next() }, Tea.none())
		DraftChanged(typed) => ({ ..started, draft: typed }, Tea.none())
		SubmitDraft => apply_added(started)
		FilterChanged(key) => ({ ..started, filter: Todos.filter_from_name(key) ?? started.filter }, Tea.none())
		MarkAll(done) => (apply_all_marked(started, done), Tea.none())
		ClearCompleted => (apply_cleared(started), Tea.none())
		MoveSelected(direction) => (apply_move_selected(started, direction), Tea.none())
		CopySelected(way) => apply_copy_selected(started, way)
		Copied(copy, answer) => (apply_copied(started, copy, answer), Tea.none())
		Pasted(answer) => (apply_pasted(started, answer), Tea.none())
		DeleteSelected => (apply_delete_selected(started), Tea.none())
		HistoryStep(way) => (apply_gone_through(started, way), Tea.none())
		AppEvent(asked) => apply_app_event(started, asked)
		Postponed(id, answer) => (apply_postponed(started, id, answer), Tea.none())
		ReminderStep(answer) => (apply_reminder_answer(started, answer), Tea.none())
		# tag::ask-permission[]
		PermissionAsked(_) => ({ ..started, reminders: started.reminders.start() }, Tea.none())
		AllowNotifications => (started, Tea.send(Notifications.ask_permission(), |answer| PermissionAsked(answer)))
		# end::ask-permission[]
		CalendarTick(answer) => {
			next_model = apply_calendar_answer(started, answer)
			(next_model, calendar_cmd(next_model.calendar_clock))
		}
		WindowActivated => {
			next_model = { ..started, calendar_clock: { ..started.calendar_clock, next: Sample } }
			(next_model, calendar_cmd(next_model.calendar_clock))
		}
		CloseRequested =>
			if at_risk(started) == "" {
				({ ..started, leaving: Dismissed }, Tea.exec(App.quit()))
			} else {
				({ ..started, leaving: Presented }, Tea.none())
			}
		CancelQuit => ({ ..started, leaving: Dismissed }, Tea.exec(App.cancel_quit()))
		ContinueQuit => ({ ..started, leaving: Dismissed }, Tea.exec(App.continue_quit()))
		IslandEvent(event) => apply_island_event(started, event)
		NoOp => (started, Tea.none())
	}
	settle_effects(was_effects, after, direct_cmd)
}

## Reconcile derived side effects (save worker, reminders round, press-news notifications)
## whenever `update` transitions from `before` to `after`.
settle_effects : EffectSnapshot, Model, Cmd(Msg) -> (Model, Cmd(Msg))
settle_effects = |before, after, direct_cmd| {
	save_cmd =
		if after.unsaved.job != before.unsaved_job and !after.unsaved.sent.is_empty() {
			Tea.send(Shelf.save.ask(after.unsaved.sent), |answer| Saved(answer))
		} else {
			Tea.none()
		}
	reminder_cmd =
		if after.reminders.round != before.reminder_round or after.reminders.step != before.reminder_step {
			reminder_step_cmd(after.reminders.step)
		} else {
			Tea.none()
		}
	now_shown = Todos.has_any(after.filter, { open: after.open, total: after.todos.len() })
	synced_after =
		if !before.was_shown and now_shown {
			{ ..after, todos_patch: Reset }
		} else {
			after
		}
	news = unheard(synced_after)
	(final_model, news_cmd) =
		if news == synced_after.last_unheard {
			(synced_after, Tea.none())
		} else {
			cmd = match news {
				NotSaved({ title, why, .. }) => Tea.send(Notifications.post({ tag: Reminders.unsaved_name, title, body: why }), |_| NoOp)
				Saved => Tea.none()
			}
			({ ..synced_after, last_unheard: news }, cmd)
		}
	(final_model, Tea.batch([direct_cmd, save_cmd, reminder_cmd, news_cmd]))
}

# tag::load-todos[]
## The tasks that the user added meanwhile go after those of the database, and the
## links that came meanwhile are followed now, one after another. With a task that
## can't be read nothing is shown, because a change could write over it.
apply_loaded_cmd : Model, Try(Sqlite.Rows, Worker.Error(Str)) -> (Model, Cmd(Msg))
apply_loaded_cmd = |model, answer| match answer.map_ok(|found| Todos.all_from_cells(found.to_list())) {
	Ok(Ok(rows)) => {
		todos = OrderedTable.from_list(rows) ?? crash "To-Do: two tasks have the same number"
		first = todos.fold(0.U64, |largest, id, _| largest.max(id)) + 1
		base = {
			..model,
			todos,
			todos_rev: model.todos_rev + 1,
			todos_patch: Reset,
			open: todos.fold(0.U64, |count, _, task| count + Todos.open_count(task)),
			next_number: first,
			early: [],
			links: [],
			loading: Here,
			reminders: model.reminders.start(),
		}
		with_early = model.early.fold(base, |cur, title| apply_inserted(cur, title))
		var $cur = { ..with_early, todos_patch: Reset }
		var $cmds = []
		for target in model.links {
			(next, cmd) = apply_followed_cmd($cur, target)
			$cur = next
			$cmds = $cmds.append(cmd)
		}
		($cur, Tea.batch($cmds))
	}
	Ok(Err(NotATask)) => ({ ..model, loading: Failed("This version of To-Do can’t read one of the tasks, so it changes none. Open them with the version that saved them.") }, Tea.none())
	Err(problem) => ({ ..model, loading: Failed(explain(problem)) }, Tea.none())
}

apply_loaded : Model, Try(Sqlite.Rows, Worker.Error(Str)) -> Model
apply_loaded = |model, answer| apply_loaded_cmd(model, answer).0

# end::load-todos[]

# tag::follow-link[]
apply_app_event : Model, Try(App.Event, [Refused]) -> (Model, Cmd(Msg))
apply_app_event = |model, asked| match asked {
	Ok(UrlOpened(link)) => apply_arrived(model, Link(link))
	Ok(NotificationClicked({ tag, button: Body })) => apply_arrived(model, Notification(tag))
	Ok(NotificationClicked({ tag, button: Button(button) })) => apply_arrived(model, Pressed({ tag, button }))
	_ => (model, Tea.none())
}

apply_arrived : Model, Target -> (Model, Cmd(Msg))
apply_arrived = |model, target|
	if model.loading == Here {
		apply_followed_cmd(model, target)
	} else {
		({ ..model, links: model.links.append(target) }, Tea.none())
	}

apply_followed_cmd : Model, Target -> (Model, Cmd(Msg))
apply_followed_cmd = |model, target| match target {
	Link(url) => (apply_task_shown(model, Link.task(url), "The link leads to no task here."), Tea.none())
	Notification(tag) if tag == Reminders.missed_name or tag == Reminders.unsaved_name => ({ ..model, message: "", not_postponed: 0 }, Tea.none())
	Notification(tag) => (apply_task_shown(model, Reminders.task(tag), task_is_gone), Tea.none())
	Pressed(press) => apply_pressed(model, press)
}

task_is_gone : Str
task_is_gone = "The task of this notification is no longer in the list."

apply_task_shown : Model, Try(U64, [NotATask]), Str -> Model
apply_task_shown = |model, task_id, nowhere| match task_id.map_ok(|id| (id, model.todos.get(id))) {
	Ok((id, Ok(task))) =>
		{
			..model,
			filter: if (Todos.matches(task, model.filter)) model.filter else All,
			selected_only: One(id),
			select_cmd: { seq: model.select_cmd.seq + 1, select: Only(id), show: Show(id) },
			message: "",
		}
	_ => { ..model, message: nowhere }
}

# end::follow-link[]

# tag::notification-buttons[]
reminder_buttons : List(Notifications.Button)
reminder_buttons = [{ id: "done", label: "Done" }, { id: "later", label: "In an Hour" }]

apply_pressed : Model, { tag : Str, button : Str } -> (Model, Cmd(Msg))
apply_pressed = |model, { tag, button }| match Reminders.task(tag).map_ok(|id| (id, model.todos.get(id))) {
	Ok((id, Ok(task))) if task.state == Open =>
		if button == "later" {
			(model, Tea.send(App.environment({}), |ans| Postponed(id, ans)))
		} else {
			(apply_changed_by_press(model, id, task, after_press(task, button)), Tea.none())
		}
	Ok((_, Ok(_))) => ({ ..model, reminders: model.reminders.start() }, Tea.none())
	_ => ({ ..model, reminders: model.reminders.start(), message: task_is_gone }, Tea.none())
}

after_press : Todos.Todo, Str -> Todos.Todo
after_press = |task, button| if (button == "done") { ..task, state: Done } else task

apply_postponed : Model, U64, Try(App.Boot, App.EnvironmentError) -> Model
apply_postponed = |model, id, answer| match (answer, model.todos.get(id)) {
	(Ok(boot), Ok(task)) if task.state == Open => {
		now_offset = boot.zone.offset_at(boot.now_ms) ?? 0
		{ day, time } = Todos.in_an_hour(boot.now_ms, |at| boot.zone.offset_at(at) ?? now_offset)
		prep = {
			..model,
			reminders: model.reminders.postpone(Reminders.name(id)),
			not_postponed: 0,
		}
		apply_changed_by_press(prep, id, task, { ..task, due: Due(day), reminder: Reminder(time) })
	}
	(Err(_), Ok(_)) => { ..model, not_postponed: model.not_postponed + 1 }
	_ => model
}

apply_changed_by_press : Model, U64, Todos.Todo, Todos.Todo -> Model
apply_changed_by_press = |model, id, was, now|
	if now == was {
		{ ..model, reminders: model.reminders.start() }
	} else {
		edited = apply_edited(model, id, was, now)
		{ ..edited, unsaved: edited.unsaved.pressed() }
	}

# end::notification-buttons[]

# tag::press-news[]
unheard : Model -> Unheard
unheard = |model| match (model.unsaved.trouble, model.loading) {
	(Trouble(why), _) if model.unsaved.failed_presses > 0 => NotSaved({ title: "To-Do can’t save your change", why, presses: model.unsaved.failed_presses })
	(_, Failed(why)) if presses_in(model.links) > 0 => NotSaved({ title: "To-Do can’t read your tasks", why, presses: presses_in(model.links) })
	_ if model.not_postponed > 0 => NotSaved({ title: "To-Do can’t move your reminder", why: "Open To-Do and set the time there.", presses: model.not_postponed })
	_ => Saved
}

presses_in : List(Target) -> U64
presses_in = |links| links.count_if(
	|target| match target {
		Pressed(_) => Bool.True
		_ => Bool.False
	},
)

# end::press-news[]

explain : Worker.Error(Str) -> Str
explain = |problem| match problem {
	Failed(why) => why
	_ => "The tasks can’t be read or written."
}

calendar_reading : App.Boot -> CalendarClock
calendar_reading = |boot| {
	offset = boot.zone.offset_at(boot.now_ms) ?? 0
	{
		today: Todos.calendar_today(boot.now_ms, offset),
		next_morning: Todos.next_morning(boot.now_ms, offset),
		region: boot.region,
		next: Wait(Todos.calendar_delay(boot.now_ms, |at| boot.zone.offset_at(at) ?? offset)),
	}
}

calendar_cmd : CalendarClock -> Cmd(Msg)
calendar_cmd = |clock| match clock.next {
	Wait(delay) => Tea.latest("calendar", Clock.timer(delay).map_ok(|_| Wake).map_err(|_| SampleFailed), |answer| CalendarTick(answer))
	Sample => Tea.latest("calendar", App.environment({}).map_ok(|boot| Sampled(calendar_reading(boot))).map_err(|_| SampleFailed), |answer| CalendarTick(answer))
}

apply_calendar_answer : Model, Try(CalendarAnswer, [SampleFailed]) -> Model
apply_calendar_answer = |model, answer| {
	clock = model.calendar_clock
	next = match answer {
		Ok(Wake) => { ..clock, next: Sample }
		Ok(Sampled(reading)) => reading
		Err(SampleFailed) => match clock.next {
			Wait(_) => { ..clock, next: Sample }
			Sample => { ..clock, next: Wait(60_000) }
		}
	}
	{ ..model, calendar_clock: next, reminders: model.reminders.start() }
}

# --- Island event dispatch ---

apply_island_event : Model, TaskListIsland.Event -> (Model, Cmd(Msg))
apply_island_event = |model, event| match event {
	NeedSync => ({ ..model, todos_patch: Reset, sync_seq: model.sync_seq + 1 }, Tea.none())
	SelectionChanged(only) => ({ ..model, selected_only: only }, Tea.none())
	Moved({ keys, place }) => (apply_did(model, "Move Task", keys.map(|key| Move(key, place))), Tea.none())
	Toggle(id, checked) => (edit_by_id(model, id, |was| { ..was, state: if (checked) Done else Open }), Tea.none())
	Retitle(id, typed) => (edit_by_id(model, id, |was| Todos.retitle(was, typed)), Tea.none())
	Remove(id) => (apply_removed(model, id), Tea.none())
	OpenDetails(id) => match model.todos.get(id) {
		Ok(task) =>
			if model.notes.value().contains(id) {
				(model, Tea.none())
			} else {
				(notes, notes_token) = model.notes.take()
				({ ..model, notes: Versioned.commit(notes_token, notes.insert(id, task.notes)) }, Tea.none())
			}
		Err(_) => (model, Tea.none())
	}
	CloseDetails(id) => {
		(notes, notes_token) = model.notes.take()
		({ ..model, notes: Versioned.commit(notes_token, notes.remove(id)) }, Tea.none())
	}
	DiscardDetails(id) => {
		(notes, notes_token) = model.notes.take()
		({ ..model, notes: Versioned.commit(notes_token, notes.remove(id)) }, Tea.none())
	}
	WriteNotes(id, text) => {
		(notes, notes_token) = model.notes.take()
		({ ..model, notes: Versioned.commit(notes_token, notes.insert(id, text)) }, Tea.none())
	}
	SaveNotes(id) => match model.notes.value().get(id) {
		Ok(notes) => (edit_by_id(model, id, |was| { ..was, notes }), Tea.none())
		Err(_) => (model, Tea.none())
	}
	SetDue(id, due) => (edit_by_id(model, id, |was| dated(was, due)), Tea.none())
	SetRemind(id, day) => {
		next_model = edit_by_id(
			model,
			id,
			|was| match day {
				Morning(date) => { ..was, reminder: Reminder(Todos.morning), due: if (was.due == NoDueDate) Due(date) else was.due }
				Never => { ..was, reminder: NoReminder }
			},
		)
		cmd = if (day == Never) Tea.none() else Tea.send(Notifications.ask_permission(), |answer| PermissionAsked(answer))
		(next_model, cmd)
	}
	SetReminderTime(id, value) => (edit_by_id(model, id, |was| { ..was, reminder: Reminder(value) }), Tea.none())
	AllowNotifications => (model, Tea.send(Notifications.ask_permission(), |answer| PermissionAsked(answer)))
}

edit_by_id : Model, U64, (Todos.Todo -> Todos.Todo) -> Model
edit_by_id = |model, id, change| match model.todos.get(id) {
	Ok(was) => apply_edited(model, id, was, change(was))
	Err(_) => model
}

# --- Task mutations, undo/redo, clipboard, save ---

# tag::leave-with-changes[]
at_risk : Model -> Str
at_risk = |model| match (model.unsaved.trouble, model.loading) {
	(Trouble(why), _) => why
	(_, Failed(why)) if !model.early.is_empty() or presses_in(model.links) > 0 => why
	_ => if (model.notes.value().to_list().any(|(id, typed)| model.todos.get(id).map_ok(|task| task.notes != typed) == Ok(Bool.True))) "The notes of a task are not saved." else ""
}

quit_detail : Str -> Str
quit_detail = |why| if (why == "") "Your changes are saved now." else "Some of your changes are not saved. ${why} If you quit now, they are lost."

# end::leave-with-changes[]

# tag::edit-task[]
apply_edited : Model, U64, Todos.Todo, Todos.Todo -> Model
apply_edited = |model, id, was, now|
	if now == was {
		model
	} else {
		apply_did(model, Todos.edit_name(was, now), [Put(id, now, Last)])
	}

# end::edit-task[]

# tag::remove-task[]
apply_removed : Model, U64 -> Model
apply_removed = |model, id| apply_did(model, "Remove Task", [Remove(id)])

# end::remove-task[]

# tag::add-task[]
apply_added : Model -> (Model, Cmd(Msg))
apply_added = |model| {
	title = model.draft
	if title.trim().is_empty() {
		(model, Tea.none())
	} else {
		match model.loading {
			Here => (apply_inserted({ ..model, draft: "" }, title), Tea.focus("draft"))
			Reading => ({ ..model, draft: "", early: model.early.append(title) }, Tea.focus("draft"))
			Failed(_) => (model, Tea.none())
		}
	}
}

apply_inserted : Model, Str -> Model
apply_inserted = |model, title| {
	id = model.next_number
	task = Todos.new_task(title)
	with_task = apply_did(model, "Add Task", [Put(id, task, Last)])
	{
		..with_task,
		next_number: id + 1,
		select_cmd: { seq: with_task.select_cmd.seq + 1, select: Keep, show: Show(id) },
	}
}

# end::add-task[]

# tag::mark-all[]
apply_all_marked : Model, Bool -> Model
apply_all_marked = |model, done| {
	state = if (done) Done else Open
	changes = model.todos.fold([], |out, id, task| if (task.state == state) out else out.append(Put(id, { ..task, state }, Last)))
	apply_did_all(model, if (done) "Mark All as Done" else "Mark All as Not Done", changes, MarkAll(state))
}

# end::mark-all[]

# tag::clear-completed[]
apply_cleared : Model -> Model
apply_cleared = |model| {
	changes = model.todos.fold([], |out, id, task| if (Todos.matches(task, Done)) out.append(Remove(id)) else out)
	apply_did_all(model, "Clear Completed", changes, ClearDone)
}

# end::clear-completed[]

# tag::move-commands[]
next_place : OrderedTable(U64, Todos.Todo), Todos.Filter, U64, [Up, Down] -> Try(Todos.Place, [Nowhere])
next_place = |todos, filter, id, direction| {
	var $at = id
	while Bool.True {
		{ before, after } = todos.neighbours($at) ? |_| Nowhere
		$at = (if (direction == Up) before.map_err(|_| Nowhere) else after.map_err(|_| Nowhere))?
		if todos.get($at).map_ok(|task| Todos.matches(task, filter)) == Ok(Bool.True) {
			return Ok(if (direction == Up) Before($at) else After($at))
		}
	}
}

apply_move_selected : Model, [Up, Down] -> Model
apply_move_selected = |model, direction| match model.selected_only {
	One(id) => match next_place(model.todos, model.filter, id, direction) {
		Ok(place) => {
			moved = apply_did(model, "Move Task", [Move(id, place)])
			{ ..moved, select_cmd: { seq: moved.select_cmd.seq + 1, select: Keep, show: Show(id) } }
		}
		Err(Nowhere) => model
	}
	NotOne => model
}

# end::move-commands[]

# tag::edit-commands[]
apply_delete_selected : Model -> Model
apply_delete_selected = |model| match model.selected_only {
	One(id) => apply_removed(model, id)
	NotOne => model
}

# tag::cut-task[]
# tag::copy-task[]
apply_copy_selected : Model, [Cut, Copy] -> (Model, Cmd(Msg))
apply_copy_selected = |model, way| match model.selected_only {
	One(id) => match model.todos.get(id) {
		Ok({ title, .. }) => {
			copy = { title, cut: if (way == Cut) Removes(id) else Keeps }
			(model, Tea.send(Clipboard.copy_text(title), |answer| Copied(copy, answer)))
		}
		Err(_) => (model, Tea.none())
	}
	NotOne => (model, Tea.none())
}

# end::copy-task[]

apply_copied : Model, Copy, Try({}, Clipboard.CopyError) -> Model
apply_copied = |model, { cut, .. }, answer| match (answer, cut) {
	(Ok({}), Removes(id)) if model.todos.contains(id) => apply_did(model, "Cut Task", [Remove(id)])
	(Ok({}), _) => { ..model, message: "" }
	(Err(Replaced), _) => { ..model, message: "Something else was copied before the task. Try again." }
	(Err(TooLarge), _) => { ..model, message: "The task is too long for the clipboard." }
	(Err(_), _) => { ..model, message: "The task could not be copied. Try again." }
}

# end::cut-task[]

# tag::paste-task[]
apply_pasted : Model, Try(Str, [TooLarge, Unavailable]) -> Model
apply_pasted = |model, answer| match answer.map_ok(Todos.pasted_titles) {
	Ok(Ok([])) => { ..model, message: "The clipboard has only blank lines." }
	Ok(Ok(titles)) => {
		place = match model.selected_only {
			One(chosen) => match model.todos.neighbours(chosen) {
				Ok({ after: Ok(next), .. }) => Before(next)
				_ => Last
			}
			NotOne => Last
		}
		id = model.next_number
		count = titles.len()
		last_id = id + count - 1
		with_tasks = apply_did(
			model,
			if (count == 1) "Paste Task" else "Paste Tasks",
			titles.map_with_index(|title, at| Put(id + at, Todos.new_task(title), place)),
		)
		{
			..with_tasks,
			next_number: id + count,
			filter: if (with_tasks.filter == Done) All else with_tasks.filter,
			selected_only: One(last_id),
			select_cmd: { seq: with_tasks.select_cmd.seq + 1, select: Only(last_id), show: Show(last_id) },
		}
	}
	Ok(Err(TooMany)) | Err(TooLarge) => { ..model, message: "That is too much to paste at once. Paste at most 1,000 lines and 64 KB." }
	Err(Unavailable) => { ..model, message: "The copied text could not be read. Copy it again." }
}

# end::paste-task[]

next_step : [Undo, Redo], Todos.History -> Try(Todos.Step, [Nothing])
next_step = |way, { undo, redo, .. }| (if (way == Undo) undo else redo).last().map_err(|_| Nothing)

# end::edit-commands[]

# tag::undo[]
apply_did : Model, Str, List(Todos.Change) -> Model
apply_did = |model, what, changes| apply_did_all(model, what, changes, Changes(changes))

apply_did_all : Model, Str, List(Todos.Change), Todos.Save -> Model
apply_did_all = |model, what, changes, saved|
	if changes.is_empty() {
		model
	} else {
		step = { what, back: taking_back(model.todos, changes), again: changes }
		next_model = apply_made(model, changes, saved)
		{ ..next_model, history: next_model.history.add(step), message: "" }
	}

apply_made : Model, List(Todos.Change), Todos.Save -> Model
apply_made = |model, changes, saved| {
	{ more, fewer } = changes.fold(
		{ more: 0, fewer: 0 },
		|sum, change| {
			held = |id| model.todos.get(id).map_ok(Todos.open_count) ?? 0
			match change {
				Put(id, task, _) => { more: sum.more + Todos.open_count(task), fewer: sum.fewer + held(id) }
				Remove(id) => { ..sum, fewer: sum.fewer + held(id) }
				Move(_, _) => sum
			}
		},
	)
	next_todos = model.todos.apply(changes)
	next_selected = match model.selected_only {
		One(id) if !next_todos.contains(id) => NotOne
		other => other
	}
	{
		..model,
		todos: next_todos,
		todos_rev: model.todos_rev + 1,
		todos_patch: Apply({ base_rev: model.todos_rev, changes }),
		open: model.open + more - fewer,
		unsaved: model.unsaved.add(saved),
		selected_only: next_selected,
	}
}

taking_back : OrderedTable(U64, Todos.Todo), List(Todos.Change) -> List(Todos.Change)
taking_back = |todos, changes| {
	after = |id| match todos.neighbours(id) {
		Ok({ after: Ok(next), .. }) => Before(next)
		_ => Last
	}
	var $back = []
	var $gone = []
	for change in changes {
		match change {
			Move(id, _) => {
				$back = $back.append(Move(id, after(id)))
			}
			Put(id, _, _) => {
				$back = $back.append(todos.get(id).map_ok(|was| Put(id, was, Last)) ?? Remove(id))
			}
			Remove(id) => match (todos.index_of(id), todos.get(id)) {
				(Ok(at), Ok(was)) => {
					$gone = $gone.append({ at, id, was })
				}
				_ => {}
			}
		}
	}
	var $restored = []
	var $next = Last
	var $below = Last
	for { id, was, .. } in $gone.sort_with(|one, other| if (one.at > other.at) Before else if (one.at < other.at) After else Same) {
		here = after(id)
		$next = if (here == $below) $next else here
		$below = Before(id)
		$restored = $restored.append(Put(id, was, $next))
	}
	$restored.rev().concat($back.rev())
}

apply_gone_through : Model, [Undo, Redo] -> Model
apply_gone_through = |model, way| match next_step(way, model.history) {
	Err(Nothing) => model
	Ok({ back, again, .. }) => {
		changes = if (way == Undo) back else again
		next_model = apply_made(model, changes, Changes(changes))
		with_select = match changes {
			[Put(id, _, _)] | [Move(id, _)] => {
				..next_model,
				selected_only: One(id),
				select_cmd: { seq: next_model.select_cmd.seq + 1, select: Only(id), show: Show(id) },
			}
			_ => next_model
		}
		{ ..with_select, history: if (way == Undo) with_select.history.undone() else with_select.history.redone() }
	}
}

# end::undo[]

# tag::save-todos[]
apply_saved : Model, Try({}, Worker.Error(Str)) -> Model
apply_saved = |model, answer| match answer {
	Ok({}) => { ..model, unsaved: model.unsaved.saved(), reminders: model.reminders.start() }
	Err(problem) => { ..model, unsaved: model.unsaved.failed(explain(problem)) }
}

# end::save-todos[]

# tag::keep-reminders[]
reminder_step_cmd : Reminders.Step -> Cmd(Msg)
reminder_step_cmd = |step| match step {
	Rest => Tea.cancel("reminders")
	Wake(ms) => Tea.latest("reminders", Clock.timer(ms).map(|_| Ok(Woke)), |answer| ReminderStep(answer))
	AskPermission => Tea.latest("reminders", Notifications.permission().map(|answer| Ok(permitted(answer))), |answer| ReminderStep(answer))
	Look => Tea.latest("reminders", Notifications.posted().map(|answer| Ok(answer.map_ok(|held| Looked(held)) ?? Stopped)), |answer| ReminderStep(answer))
	Compare(held) => Tea.latest("reminders", Shelf.plan.ask(held).map(|answer| Ok(answer.map_ok(|plan| Planned(plan)) ?? Stopped)), |answer| ReminderStep(answer))
	Tell({ changes, .. }) => Tea.latest("reminders", tell(changes, |at| At(at)), |answer| ReminderStep(answer))
	TellNow({ late, .. }) => Tea.latest("reminders", tell(late, |_| Now), |answer| ReminderStep(answer))
	Keep(told) => Tea.latest("reminders", Shelf.keep.ask(told).map(|_| Ok(Kept)), |answer| ReminderStep(answer))
}

apply_reminder_answer : Model, Try(ReminderAnswer, [SampleFailed]) -> Model
apply_reminder_answer = |model, answer| {
	news = unheard(model)
	next_round = match answer {
		Ok(Woke) => model.reminders.start()
		Ok(Permitted(permission)) => model.reminders.permitted(permission)
		Ok(Looked(held)) => model.reminders.looked(if (news == Saved) held else Reminders.without_unsaved(held))
		Ok(Planned(plan)) => model.reminders.planned(plan)
		Ok(Told(missing)) => model.reminders.answered(missing)
		Ok(Kept) => model.reminders.kept()
		Ok(Refused(permission)) => model.reminders.refused(permission)
		Ok(Stopped) => model.reminders.stopped()
		Err(SampleFailed) => model.reminders.stopped()
	}
	reminders_rev = match answer {
		Ok(Permitted(_)) | Ok(Looked(_)) | Ok(Refused(_)) => model.reminders_rev + 1
		_ => model.reminders_rev
	}
	{ ..model, reminders: next_round, reminders_rev }
}

permitted : Try(Notifications.Permission, Notifications.Error) -> ReminderAnswer
permitted = |answer| match answer {
	Ok(NotAsked) => Permitted(NotAsked)
	Ok(Allowed) => Permitted(Allowed)
	Ok(Denied) => Permitted(Denied)
	Err(NoBundle) => Permitted(Unknown)
	Err(_) => Stopped
}

tell : List(Reminders.Change), (Reminders.Moment -> [Now, At(Notifications.Moment)]) -> Effect.Ask(ReminderAnswer, [SampleFailed])
tell = |changes, when| Notifications.change(
	changes.map(
		|change| match change {
			Withdraw(tag) => Remove(tag)
			Remind({ tag, title, at, .. }) => Put({ tag, title, when: when(at), buttons: reminder_buttons })
			Missed(missed) => {
				{ title, body } = Reminders.missed_text(missed)
				Put({ tag: Reminders.missed_name, title, body })
			}
		},
	),
).map(
	|answer| match answer {
		Ok(missing) => Ok(Told(missing))
		Err(NotAsked) => Ok(Refused(NotAsked))
		Err(Denied) => Ok(Refused(Denied))
		Err(_) => Ok(Stopped)
	},
)

# end::keep-reminders[]

dated : Todos.Todo, Todos.DueDate -> Todos.Todo
dated = |item, due| { ..item, due, reminder: if (due == NoDueDate) NoReminder else item.reminder }

# --- View ---

view : Model -> View(Msg)
view = |model| {
	counts = { open: model.open, total: model.todos.len() }
	subtitle =
		if model.loading != Here {
			""
		} else if model.open == 1 {
			"1 item left"
		} else {
			"${model.open.to_str()} items left"
		}
	risk = at_risk(model)
	Ui.window(
		# tag::todo-window[]
		{
			title: AppTitle,
			subtitle,
			startup: { size: Size({ width: 520, height: 640 }) },
			frame: Remember("main"),
			min_size: Constrained({ width: Points(480), height: Points(500) }),
			appearance: Look.window,
			edited: risk != "",
			on_activate: Handle(WindowActivated),
			close: Handle(|_| CloseRequested),
		},
		# end::todo-window[]
		Ui.vstack(
			Look.page,
			[
				Ui.box(Look.heading, Ui.text("To-Do", Look.title)),
				unsaved_alert(model, risk),
				# tag::dock-badge[]
				Ui.dock_tile({ badge: Todos.remaining_badge(model.open) }),
				# end::dock-badge[]
				checklist(model, counts),
			],
		),
	)
}

unsaved_alert : Model, Str -> View(Msg)
unsaved_alert = |model, risk| Ui.alert(
	"Do you want to quit To-Do?",
	{
		presentation: model.leaving,
		detail: quit_detail(risk),
		style: Warning,
		buttons: [
			{ title: "Don’t Quit", role: Cancel, on_press: CancelQuit },
			{ title: "Quit Anyway", role: Destructive, on_press: ContinueQuit },
		],
	},
)

checklist : Model, { open : U64, total : U64 } -> View(Msg)
checklist = |model, counts| Ui.vstack(
	{ spacing: 0, align: Fill, height: Fill },
	[
		# tag::add-form[]
		Ui.form(
			{ on_submit: Handled(SubmitDraft), align: Fill },
			[
				Ui.box(
					Look.first_line,
					Ui.hstack(
						{ spacing: 8 },
						[
							Ui.text_field(model.draft, { label: "New to-do", focus_name: Named("draft"), placeholder: "What needs doing?", on_input: |typed| DraftChanged(typed), border: Look.field, tint: Look.stamp, size: Large, width: Fill }),
							Ui.submit_button("Add", { icon: Symbol("plus"), tint: Look.stamp }),
						],
					),
				),
			],
		),
		# end::add-form[]
		task_list(model, counts),
		problem_bar(model.unsaved.trouble, RetrySave),
		footer(model, counts),
		reminder_news(model),
		history_command(Undo, model.history),
		history_command(Redo, model.history),
	],
)

task_list : Model, { open : U64, total : U64 } -> View(Msg)
task_list = |model, counts| Ui.vstack(
	{ spacing: 0, align: Fill, height: Fill },
	[
		Ui.box(
			Look.above_list,
			Ui.vstack(
				{ spacing: 12, align: Fill, width: Fill },
				[
					# tag::filter-control[]
					Ui.segmented(
						Todos.filter_name(model.filter),
						{
							label: "To-do filter",
							choices: [{ key: "all", label: "All" }, { key: "active", label: "Active" }, { key: "done", label: "Done" }],
							on_change: |key| FilterChanged(key),
							tint: Look.stamp,
							width: Fill,
						},
					),
					# end::filter-control[]
					# tag::aggregate-checkbox[]
					Ui.aggregate_checkbox(
						"Mark all as done",
						{
							state: Todos.all_done(counts),
							enabled: counts.total > 0,
							on_change: |done| MarkAll(done),
							tint: Look.stamp,
						},
					),
					# end::aggregate-checkbox[]
				],
			),
		),
		if Todos.has_any(model.filter, counts) {
			# tag::todos-island[]
			Tea.lazy(
				island_lazy_key(model),
				|| Tea.island({
					key: "todos-list",
					props: island_props(model, reminder_notes_for(model)),
					mount: TaskListIsland.mount,
					on_emit: |event| IslandEvent(event),
				}),
			)
			# end::todos-island[]
		} else if model.loading == Here {
			empty_view(model.filter)
		} else {
			not_here(model.loading)
		},
	],
)

reminder_notes_for : Model -> Dict(U64, Reminders.Note)
reminder_notes_for = |model| {
	notes = model.notes.value()
	if notes.is_empty() {
		Dict.empty()
	} else {
		notes.to_list().fold(
			Dict.empty(),
			|acc, (id, _)| match model.todos.get(id) {
				Ok(task) => acc.insert(id, Reminders.note(task, model.reminders))
				Err(_) => acc
			},
		)
	}
}

island_lazy_key : Model -> Str
island_lazy_key = |model|
	"${model.todos_rev.to_str()}|${model.sync_seq.to_str()}|${Todos.filter_name(model.filter)}|${model.select_cmd.seq.to_str()}|${GregorianDate.to_text(model.calendar_clock.today)}|${GregorianDate.to_text(model.calendar_clock.next_morning)}|${Str.inspect(model.calendar_clock.region)}|${model.notes.rev().to_str()}|${model.reminders_rev.to_str()}"

island_props : Model, Dict(U64, Reminders.Note) -> TaskListIsland.Props
island_props = |model, rnotes| {
	todos_sync : TaskListIsland.TodosSync
	todos_sync = match model.todos_patch {
		Same => Same
		Reset => Reset(TaskListIsland.pack_rows(model.todos.to_list()))
		Apply(delta) =>
			if delta.changes.len() > 32 {
				Reset(TaskListIsland.pack_rows(model.todos.to_list()))
			} else {
				Apply(delta)
			}
	}
	{
		todos_rev: model.todos_rev,
		todos_sync,
		filter: model.filter,
		notes: model.notes.value(),
		reminder_notes: rnotes,
		today: model.calendar_clock.today,
		next_morning: model.calendar_clock.next_morning,
		region: model.calendar_clock.region,
		select_cmd: model.select_cmd,
	}
}

not_here : Loading -> View(Msg)
not_here = |loading| Ui.vstack(
	{ spacing: 0, align: Fill, width: Fill, height: FillAtLeast(220) },
	[
		problem_bar(
			match loading {
				Failed(why) => Trouble(why)
				_ => NoTrouble
			},
			RetryLoad,
		),
		Ui.spacer(),
	],
)

problem_bar : [NoTrouble, Trouble(Str)], Msg -> View(Msg)
problem_bar = |trouble, again| match trouble {
	NoTrouble => Ui.empty()
	Trouble(why) => Ui.hstack(
		{ padding: Look.notice },
		[
			Ui.text(why, Look.trouble),
			Ui.spacer(),
			Ui.button("Try Again", { on_press: again }),
		],
	)
}

empty_view : Todos.Filter -> View(Msg)
empty_view = |filter| Ui.vstack(
	{ spacing: 8, align: Center, width: Fill, height: FillAtLeast(220), padding: All(24) },
	[
		Ui.spacer(),
		Ui.image("checkmark.circle", Look.empty_symbol),
		Ui.text(
			match filter {
				All => "Nothing to do"
				Open => "Nothing left to do"
				Done => "Nothing done yet"
			},
			Look.empty_title,
		),
		Ui.text(
			match filter {
				All => "Add a task above to start your list."
				Open => "Add a task or switch to All to see completed tasks."
				Done => "Check off a task and it will appear here."
			},
			Look.quiet,
		),
		Ui.spacer(),
	],
)

footer : Model, { open : U64, total : U64 } -> View(Msg)
footer = |model, counts| Ui.box(
	Look.footer,
	Ui.hstack(
		{},
		[
			Ui.text(if (model.loading == Here) "${counts.open.to_str()} of ${counts.total.to_str()} left" else "", Look.quiet),
			Ui.status_text(model.message, { text: Look.trouble }),
			Ui.spacer(),
			Ui.button(
				"Clear Completed",
				{
					enabled: counts.open < counts.total,
					bezel: Borderless,
					tint: Look.pen,
					on_press: ClearCompleted,
				},
			),
			menus(model),
			Ui.edit_command(Cut, { enabled: model.selected_only != NotOne, on_run: CopySelected(Cut) }),
			Ui.edit_command(Copy, { enabled: model.selected_only != NotOne, on_run: CopySelected(Copy) }),
			if (model.loading == Here) Ui.paste_text({ on_text: |answer| Pasted(answer) }) else Ui.empty(),
			Ui.edit_command(Delete, { enabled: model.selected_only != NotOne, on_run: DeleteSelected }),
		],
	),
)

menus : Model -> View(Msg)
menus = |model| {
	move = |title, arrow, direction| {
		can_move = match model.selected_only {
			One(id) => next_place(model.todos, model.filter, id, direction).is_ok()
			NotOne => Bool.False
		}
		Ui.menu_action({
			title,
			key: Key(Ui.command_key(arrow).with_ctrl()),
			enabled: can_move,
			on_run: MoveSelected(direction),
		})
	}
	Ui.menu_bar(
		{
			file: [
				Ui.menu_action({
					title: "New To-Do",
					enabled: Bool.True,
					on_run: SubmitDraft,
					key: Key(Ui.command_key("n")),
				}),
			],
		},
		[Ui.menu("Task", [move("Move Up", "ArrowUp", Up), move("Move Down", "ArrowDown", Down)])],
	)
}

history_command : [Undo, Redo], Todos.History -> View(Msg)
history_command = |way, history| {
	found = next_step(way, history).map_ok(|step| step.what)
	(command, word) = match way {
		Undo => (Undo, "Undo")
		Redo => (Redo, "Redo")
	}
	Ui.edit_command(
		command,
		{
			enabled: found.is_ok(),
			title: Titled(found.map_ok(|name| "${word} ${name}") ?? word),
			on_run: HistoryStep(way),
		},
	)
}

reminder_news : Model -> View(Msg)
reminder_news = |model| match Reminders.news(model.reminders) {
	Nothing => Ui.empty()
	what => Ui.hstack(
		{ spacing: 8, padding: Look.notice },
		[
			Ui.text(
				match what {
					NoneYet => "To-Do can remind you once you allow notifications."
					AllOff => "Notifications are off for To-Do, so no reminder will come. Turn them on in System Settings."
					SomeWrong => "Some reminders could not be changed. To-Do tries again after the next change."
					SetUntil(day) => "Reminders are set until ${Format.date(day, model.calendar_clock.region)}. Open To-Do before then for the later ones."
					Nothing => ""
				},
				{ ..Look.quiet, overflow: Wrap },
			),
			if (what == NoneYet) Ui.button("Allow Notifications…", { on_press: AllowNotifications }) else Ui.empty(),
		],
	)
}

# --- Pure tests ---

expect Grants.check(grants) == Ok({})

some_todos : OrderedTable(U64, Todos.Todo)
some_todos = {
	task = |title| Todos.new_task(title)
	OrderedTable.from_list([{ key: 1, row: task("Milk") }, { key: 2, row: { ..task("Bread"), state: Done } }, { key: 3, row: task("Tea") }]) ?? OrderedTable.empty({})
}

test_model : Model
test_model = {
	..initial_model({}),
	todos: some_todos,
	open: 2,
	next_number: 4,
	loading: Here,
}

expect next_place(some_todos, Open, 1, Down) == Ok(After(3))
	and next_place(some_todos, Open, 3, Up) == Ok(Before(1))
	and next_place(some_todos, All, 1, Down) == Ok(After(2))
	and next_place(some_todos, All, 1, Up) == Err(Nowhere)
	and next_place(some_todos, Open, 3, Down) == Err(Nowhere)
	and next_place(some_todos, All, 9, Up) == Err(Nowhere)

expect {
	milk = some_todos.get(1)?
	bread = some_todos.get(2)?
	apply_inserted(test_model, "Jam").open == 3
		and apply_edited(test_model, 1, milk, { ..milk, state: Done }).open == 1
		and apply_edited(test_model, 2, bread, { ..bread, state: Open }).open == 3
		and apply_edited(test_model, 2, bread, { ..bread, notes: "Rye" }).open == 2
		and apply_removed(test_model, 1).open == 1
		and apply_removed(test_model, 2).open == 2
		and apply_all_marked(test_model, Bool.True).open == 0
		and apply_all_marked(test_model, Bool.False).open == 3
}

expect {
	milk = some_todos.get(1)?
	(blank_after, _) = apply_added({ ..test_model, draft: " \t" })
	blank_after.todos.to_list() == some_todos.to_list()
		and apply_edited(test_model, 1, milk, Todos.retitle(milk, " ")).todos.to_list() == some_todos.to_list()
}

expect apply_cleared(test_model).todos.to_list().map(|{ key, .. }| key) == [1, 3]

expect {
	task = |title| Todos.new_task(title)
	six = OrderedTable.from_list([1, 2, 3, 4, 5, 6].map(|id| { key: id, row: task(id.to_str()) })) ?? OrderedTable.empty({})
	[[2, 3], [3, 2], [6, 5, 4], [1, 2], [2, 6, 1, 5, 3], [1, 2, 3, 4, 5, 6]].all(
		|ids| {
			removal = ids.map(|id| Remove(id))
			six.apply(removal).len() == 6 - ids.len() and six.apply(removal).apply(taking_back(six, removal)).to_list() == six.to_list()
		},
	)
}

expect {
	six = OrderedTable.from_list([1, 2, 3, 4, 5, 6].map(|id| { key: id, row: Todos.new_task(id.to_str()) })) ?? OrderedTable.empty({})
	[{ ids: [2, 3], place: Before(6) }, { ids: [1, 3, 4], place: Last }, { ids: [2, 5, 6], place: Before(1) }, { ids: [4], place: Before(2) }].all(
		|{ ids, place }| {
			moves = ids.map(|id| Move(id, place))
			six.apply(moves).to_list() != six.to_list() and six.apply(moves).apply(taking_back(six, moves)).to_list() == six.to_list()
		},
	)
}

expect {
	some_change = |model, dice| {
		{ key: id, row: task } = model.todos.at((dice // 8) % model.todos.len().max(1)) ?? { key: 0, row: Todos.new_task("") }
		step = |direction| apply_move_selected({ ..model, selected_only: One(id) }, direction)
		match dice % 8 {
			0 | 1 => apply_inserted(model, "Task ${model.next_number.to_str()}")
			2 => apply_removed(model, id)
			3 => apply_edited(model, id, task, { ..task, state: if (task.state == Done) Open else Done })
			4 => step(Up)
			5 => step(Down)
			6 => if (dice % 3 == 0) apply_cleared(model) else model
			_ => if (dice % 5 == 0) apply_all_marked(model, dice % 2 == 0) else model
		}
	}
	var $at = test_model
	var $dice = 7.U64
	for _ in (0.U64).until(120) {
		$dice = ($dice * 1_103_515_245 + 12_345) % 2_147_483_648
		$at = some_change($at, $dice // 256)
	}
	end = $at
	steps = end.history.undo.len()
	for _ in (0.U64).until(steps) {
		$at = apply_gone_through($at, Undo)
	}
	first = $at
	for _ in (0.U64).until(steps) {
		$at = apply_gone_through($at, Redo)
	}
	steps > 60
		and first.todos.to_list() == some_todos.to_list()
		and first.open == 2
		and $at.todos.to_list() == end.todos.to_list()
		and $at.open == end.open
}

expect {
	cells_of = |id, title| Todos.to_cells(id, Todos.new_task(title))
	answer = Ok(Sqlite.Rows.from_list([cells_of(7, "Milk"), cells_of(3, "Tea")]))
	after = apply_loaded({ ..initial_model({}), early: ["Jam", "Bread"] }, answer)
	after.todos.to_list().map(|{ key, .. }| key) == [7, 3, 8, 9] and after.open == 4 and after.early == []
}

expect {
	after = apply_loaded(initial_model({}), Ok(Sqlite.Rows.from_list([[Int(1), Text("Milk"), Int(0), Text(""), Text("some day"), Text("")]])))
	after.loading != Here and after.todos.len() == 0
}

expect {
	tasks = OrderedTable.from_list([{ key: 7, row: Todos.new_task("Milk") }]) ?? OrderedTable.empty({})
	after = apply_postponed({ ..initial_model({}), todos: tasks }, 7, Err(TimedOut))
	after.not_postponed == 1 and after.unsaved == Todos.Unsaved.none and after.reminders.postponed == []
}

expect quit_detail("") == "Your changes are saved now."

expect Reminders.most == Notifications.most_waiting
