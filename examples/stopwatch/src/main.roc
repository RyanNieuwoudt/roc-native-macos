app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
}

import logic.Clock exposing [LastSample]
import logic.Countdown
import logic.Laps
import pf.App
import pf.Charts
import pf.Clock as HostClock
import pf.Grants
import pf.Layout
import pf.Notifications
import pf.SystemFacts
import pf.Tea
import pf.TeaUi as Ui
import Backdrop

## The timer posts a notification when its time is up. The clocks themselves need no grant.
grants = Grants.use([Grants.notifications])

## Both clocks use a 47 ms interval only while running. The display has
## hundredths of a second, and ticks need only sample the elapsed wall time.
## Countdown owns its closed set of transitions in logic/Countdown.roc, so
## the view can show a phase without constructing invalid state.
##
## Add a third clock mode to ActiveTab and the tab choices and page.
## Keep state and subscriptions in the root model and subscriptions function
## so clocks keep running when switching tabs or closing the window.
main : Tea.Program(Model, Msg)
main = Tea.program_boot(
	{ media: SystemFacts.queries },
	{ init, update, view, subscriptions },
)

WatchState : [Stopped, Running]

ActiveTab : [Stopwatch, Timer]

Watch : { elapsed_ms : U64, last : LastSample }

Duration : { minutes : Str, seconds : Str }

TimerReading : { clock : Countdown, last : LastSample, duration : Duration }

Model : {
	elapsed : Watch,
	watch_state : WatchState,
	tab : ActiveTab,
	laps : List(U64),
	laps_rev : U64,
	timer : TimerReading,
	flow : F64,
	visibility : Ui.WindowVisibility,
	facts : SystemFacts,
	last_refusal : Str,
	announce_seq : U64,
	chart_size : Layout.Size,
	chart_hover : Ui.SurfaceHover,
}

Msg : [
	SelectTab(ActiveTab),
	ToggleWatch,
	ResetWatch,
	RecordLap,
	WatchTick(Try(I64, [Refused, Unavailable])),
	WatchKey(Ui.Key),
	SetMinutes(Str),
	SetSeconds(Str),
	SelectPreset(Str),
	ToggleTimer,
	ResetTimer,
	TimerTick(Try(I64, [Refused, Unavailable])),
	TimerKey(Ui.Key),
	CloseWindow,
	ShowWindow,
	QuitApp,
	AppEvent(Try(App.Event, [Refused])),
	SystemFactChanged(SystemFacts.Change),
	ChartResized(Layout.Size),
	ChartHovered(Ui.SurfaceHover),
	Ignored,
]

zero : Watch
zero = { elapsed_ms: 0, last: Waiting }

initial_timer : TimerReading
initial_timer = { clock: Countdown.idle(60_000), last: Waiting, duration: { minutes: "1", seconds: "00" } }

initial_model : Model
initial_model = {
	elapsed: zero,
	watch_state: Stopped,
	tab: Stopwatch,
	laps: [],
	laps_rev: 0,
	timer: initial_timer,
	flow: 0,
	visibility: Visible,
	facts: SystemFacts.usual,
	last_refusal: "",
	announce_seq: 0,
	chart_size: { width: 0, height: 0 },
	chart_hover: Outside,
}

init : App.Boot -> (Model, Tea.Cmd(Msg))
init = |boot| (
	{ ..initial_model, facts: SystemFacts.at_boot(boot) ?? SystemFacts.usual },
	Tea.focus("start-stop"),
)

static_subs : Tea.Sub(Msg)
static_subs = {
	facts_subs = SystemFacts.changes().map_with_index(
		|ask, index| Tea.sub(
			"system-fact-${index.to_str()}",
			ask,
			|result| match result {
				Ok(change) => SystemFactChanged(change)
				Err(Refused) => Ignored
			},
		),
	)
	Tea.sub_many([Tea.sub("app-events", App.events(), |r| AppEvent(r))].concat(facts_subs))
}

# tag::clock-effects[]
## Keep both clock intervals in the root subscriptions so changing tabs leaves
## both clocks running. Each interval stops as soon as its clock stops.
subscriptions : Model -> Tea.Sub(Msg)
subscriptions = |model| {
	watch_sub = if model.watch_state == Running {
		Tea.sub("watch-interval", HostClock.interval(47), |r| WatchTick(r))
	} else {
		Tea.no_sub()
	}
	timer_sub = if model.timer.clock.phase() == Running {
		Tea.sub("timer-interval", HostClock.interval(47), |r| TimerTick(r))
	} else {
		Tea.no_sub()
	}
	Tea.sub_many([static_subs, watch_sub, timer_sub])
}

# end::clock-effects[]

# tag::time-is-up[]
## Tell the person that the time is up, because the window can be closed by then. *Repeat*,
## *Reset* and a new duration take the notification back. Without the permission, the window
## and the menu bar still say it.
update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| {
	was_ended = ended(model.timer)
	(next, cmd) = step(model, msg)
	(next, sync_notification(was_ended, ended(next.timer), cmd))
}

EndedState : [Ended(Str), NotEnded]

ended : TimerReading -> EndedState
ended = |{ clock, .. }| if (clock.phase() == Finished) Ended(Clock.short(clock.target_ms())) else NotEnded

sync_notification : EndedState, EndedState, Tea.Cmd(Msg) -> Tea.Cmd(Msg)
sync_notification = |before, after, cmd|
	if before == after {
		cmd
	} else {
		changes = match after {
			Ended(length) => [Put(Notifications.Post.{ tag: "timer", title: "Time’s up", body: "The timer of ${length} has ended." })]
			NotEnded => [Remove("timer")]
		}
		Tea.batch([cmd, Tea.send(Notifications.change(changes), |_| Ignored)])
	}

# end::time-is-up[]

step : Model, Msg -> (Model, Tea.Cmd(Msg))
step = |model, msg| match msg {
	SelectTab(tab) => ({ ..model, tab }, Tea.none())
	ToggleWatch => toggle_watch(model)
	ResetWatch => (
		{ ..model, watch_state: Stopped, elapsed: zero, laps: [], laps_rev: model.laps_rev + 1 },
		Tea.cancel("watch-start"),
	)
	RecordLap =>
		if model.watch_state == Running {
			({ ..model, laps: model.laps.append(model.elapsed.elapsed_ms), laps_rev: model.laps_rev + 1 }, Tea.none())
		} else {
			(model, Tea.none())
		}
	WatchTick(result) => (watch_tick(model, result), Tea.none())
	WatchKey(key) =>
		if key.heard == Ui.plain_key(" ") {
			toggle_watch(model)
		} else if key.heard == Ui.plain_key("l") and model.watch_state == Running {
			({ ..model, laps: model.laps.append(model.elapsed.elapsed_ms), laps_rev: model.laps_rev + 1 }, Tea.none())
		} else if key.heard == Ui.plain_key("Escape") and model.watch_state != Running {
			({ ..model, watch_state: Stopped, elapsed: zero, laps: [], laps_rev: model.laps_rev + 1 }, Tea.cancel("watch-start"))
		} else {
			(model, Tea.none())
		}
	SetMinutes(value) => (set_duration(model, { ..model.timer.duration, minutes: value }), Tea.cancel("timer-start"))
	SetSeconds(value) => (set_duration(model, { ..model.timer.duration, seconds: value }), Tea.cancel("timer-start"))
	SelectPreset(minutes) => (set_duration(model, { minutes, seconds: "00" }), Tea.cancel("timer-start"))
	ToggleTimer => toggle_timer(model)
	ResetTimer => (reset_timer(model), Tea.cancel("timer-start"))
	TimerTick(result) => (timer_tick(model, result), Tea.none())
	TimerKey(key) =>
		if key.heard == Ui.plain_key(" ") {
			toggle_timer(model)
		} else if key.heard == Ui.plain_key("Escape") and (model.timer.clock.phase() == Idle or model.timer.clock.phase() == Finished) {
			(reset_timer(model), Tea.cancel("timer-start"))
		} else {
			(model, Tea.none())
		}
	CloseWindow => ({ ..model, visibility: Hidden }, Tea.none())
	ShowWindow => show_window(model)
	QuitApp => (model, Tea.exec(App.quit()))
	AppEvent(event) => match event {
		Ok(Reopened) => show_window(model)
		Ok(NotificationClicked(_)) => show_window({ ..model, tab: Timer })
		_ => (model, Tea.none())
	}
	SystemFactChanged(change) => ({ ..model, facts: model.facts.apply(change) }, Tea.none())
	ChartResized(chart_size) => ({ ..model, chart_size }, Tea.none())
	ChartHovered(chart_hover) => ({ ..model, chart_hover }, Tea.none())
	Ignored => (model, Tea.none())
}

toggle_watch : Model -> (Model, Tea.Cmd(Msg))
toggle_watch = |model| match model.watch_state {
	Stopped => (
		{ ..model, watch_state: Running, elapsed: { ..model.elapsed, last: Waiting } },
		Tea.latest("watch-start", HostClock.timer(0), |r| WatchTick(r)),
	)
	Running => (
		{ ..model, watch_state: Stopped, elapsed: { ..model.elapsed, last: Waiting } },
		Tea.cancel("watch-start"),
	)
}

## Take a starting timestamp immediately when a clock starts, then sample on the interval.
## The first interval sample also works as a baseline if the snapshot fails.
toggle_timer : Model -> (Model, Tea.Cmd(Msg))
toggle_timer = |model| match model.timer.clock.phase() {
	Idle => match Clock.parse_duration(model.timer.duration) {
		Ok(target) => (
			{ ..model, timer: { ..model.timer, clock: model.timer.clock.set_target(target).start(), last: Waiting } },
			Tea.batch([
				Tea.latest("timer-start", HostClock.timer(0), |r| TimerTick(r)),
				Tea.send(Notifications.ask_permission(), |_| Ignored),
			]),
		)
		Err(_) => (model, Tea.none())
	}
	Running => (
		{ ..model, timer: { ..model.timer, clock: model.timer.clock.pause() } },
		Tea.cancel("timer-start"),
	)
	Paused => (
		{ ..model, timer: { ..model.timer, clock: model.timer.clock.resume(), last: Waiting } },
		Tea.latest("timer-start", HostClock.timer(0), |r| TimerTick(r)),
	)
	Finished => (
		{ ..model, timer: { ..model.timer, clock: model.timer.clock.repeat(), last: Waiting } },
		Tea.latest("timer-start", HostClock.timer(0), |r| TimerTick(r)),
	)
}

set_duration : Model, Duration -> Model
set_duration = |model, duration| {
	refusal = match Clock.parse_duration(duration) {
		Ok(_) => ""
		Err(problem) => Clock.explain(problem)
	}
	# VoiceOver says each new sentence once, and not again while the person types on.
	announce_seq = if (!refusal.is_empty() and refusal != model.last_refusal) model.announce_seq + 1 else model.announce_seq
	{
		..model,
		timer: { ..model.timer, duration, clock: model.timer.clock.reset() },
		last_refusal: refusal,
		announce_seq,
	}
}

reset_timer : Model -> Model
reset_timer = |model| { ..model, timer: { ..model.timer, clock: model.timer.clock.reset(), last: Waiting } }

## The backdrop flows while a clock runs, and no reset takes it back.
flow_on : Model, U64 -> F64
flow_on = |model, delta| model.flow + delta.to_f64() / 1000

watch_tick : Model, Try(I64, [Refused, Unavailable]) -> Model
watch_tick = |model, result|
	if model.watch_state != Running {
		model
	} else {
		match result {
			Ok(at) => match Clock.advance(model.elapsed.last, at) {
				Ignored => model
				Sampled(delta) => {
					..model,
					elapsed: { elapsed_ms: model.elapsed.elapsed_ms.plus_saturated(delta), last: At(at) },
					flow: flow_on(model, delta),
				}
			}
			Err(_) => model
		}
	}

timer_tick : Model, Try(I64, [Refused, Unavailable]) -> Model
timer_tick = |model, result|
	if model.timer.clock.phase() != Running {
		model
	} else {
		match result {
			Ok(at) => match Clock.advance(model.timer.last, at) {
				Ignored => model
				Sampled(delta) => {
					..model,
					timer: { ..model.timer, last: At(at), clock: model.timer.clock.tick({ delta_ms: delta }) },
					flow: flow_on(model, delta),
				}
			}
			Err(_) => model
		}
	}

tab_choices : List(Ui.Choice)
tab_choices = Ui.choices(["Stopwatch", "Timer"])

view : Model -> Ui.View(Msg)
view = |model| {
	selected = match model.tab {
		Stopwatch => "Stopwatch"
		Timer => "Timer"
	}
	clocks_window(
		model,
		Ui.vstack(
			{ align: Fill, width: AtLeast(430) },
			[
				menu_bar(model),
				Ui.tabs(
					selected,
					{
						label: "Clock mode",
						choices: tab_choices,
						on_change: |key| SelectTab(if (key == "Timer") Timer else Stopwatch),
						page: |key| if (key == "Timer") timer_page(model) else watch_page(model),
					},
				),
				Ui.vstack({}, []),
				clock_item(model),
			],
		),
	)
}

# tag::hide-window[]
## The app stays in the menu bar when its window closes. A hidden window keeps its views and
## subscriptions, so the clocks go on.
clocks_window : Model, Ui.View(Msg) -> Ui.View(Msg)
clocks_window = |model, page| Ui.window(
	{
		frame: Remember("main"),
		min_size: Constrained({ width: Points(430), height: Points(292) }),
		visibility: model.visibility,
		focus_name: Named("clocks"),
		close: Handle(|_| CloseWindow),
		backdrop: Backdrop(Backdrop.view(model.flow)),
	},
	page,
)

menu_bar : Model -> Ui.View(Msg)
menu_bar = |model| {
	running = model.watch_state == Running
	timer_phase = model.timer.clock.phase()
	timer_enabled = timer_phase != Idle or model.last_refusal.is_empty()
	phase_code = match timer_phase {
		Idle => 0.U64
		Running => 1
		Paused => 2
		Finished => 3
	}
	rev = (if (running) 1.U64 else 0) + phase_code * 2 + (if (timer_enabled) 8 else 0)
	Tea.memo(
		1,
		rev,
		|| {
			timer_title = match timer_phase {
				Idle => "Start Timer"
				Running => "Pause Timer"
				Paused => "Resume Timer"
				Finished => "Repeat Timer"
			}
			Ui.menu_bar(
				{
					view: [
						Ui.menu_action({ title: "Stopwatch", on_run: SelectTab(Stopwatch), key: Key(Ui.command_key("1")) }),
						Ui.menu_action({ title: "Timer", on_run: SelectTab(Timer), key: Key(Ui.command_key("2")) }),
					],
				},
				[
					Ui.menu(
						"Controls",
						[
							Ui.menu_action({ title: "${start_or_stop(running)} Stopwatch", on_run: ToggleWatch }),
							Ui.menu_action({ title: "Lap", on_run: RecordLap, enabled: running }),
							Ui.menu_action({ title: "Reset Stopwatch", on_run: ResetWatch }),
							Ui.menu_separator(),
							Ui.menu_action({ title: timer_title, on_run: ToggleTimer, enabled: timer_enabled }),
							Ui.menu_action({ title: "Reset Timer", on_run: ResetTimer }),
						],
					),
				],
			)
		},
	)
}

## The app has no Dock icon, because `macos.json` has `"dock_icon": false`. When the person
## opens it again from Finder while the window is hidden, that arrives as `Reopened`. A click
## on the notification of the timer shows the timer.
## `Focus` also brings back a window that is in the Dock or behind another.
show_window : Model -> (Model, Tea.Cmd(Msg))
show_window = |model| ({ ..model, visibility: Visible }, Tea.focus("clocks"))

# end::hide-window[]

# tag::watch-item[]
## The clocks in the menu bar, whichever tab the window shows and also while it is hidden.
## The clock that runs shows, and "Time's up" before a stopwatch that is stopped. Leave out
## `title` for an icon alone.
##
## The menu has the commands of the stopwatch's buttons, with the same handlers and
## dimmed by the same state. Without a Dock icon, only this menu shows how to quit. A full
## menu bar can hide the item, so opening the app again shows the window too.
clock_item : Model -> Ui.View(Msg)
clock_item = |model| {
	running = model.watch_state == Running
	(kind, secs) = match model.timer.clock.phase() {
		_ if running => (1.U64, model.elapsed.elapsed_ms // 1000)
		Running => (2, model.timer.clock.remaining_ms() // 1000)
		Finished => (3, 0)
		_ if model.elapsed.elapsed_ms > 0 => (4, model.elapsed.elapsed_ms // 1000)
		Paused => (5, model.timer.clock.remaining_ms() // 1000)
		Idle => (6, 0)
	}
	memo_id = 10 + kind * 2 + (if (running) 1 else 0)
	Tea.memo(
		memo_id,
		secs,
		|| Ui.status_item(
			"Stopwatch",
			{
				icon: Symbol("stopwatch"),
				title: clock_title({ elapsed_ms: model.elapsed.elapsed_ms, on: running }, model.timer.clock),
			},
			Menu([
				Ui.menu_action({ title: start_or_stop(running), on_run: ToggleWatch }),
				Ui.menu_action({ title: "Lap", on_run: RecordLap, enabled: running }),
				Ui.menu_separator(),
				Ui.menu_action({ title: "Reset", on_run: ResetWatch }),
				Ui.menu_separator(),
				Ui.menu_action({ title: "Show Stopwatch", on_run: ShowWindow }),
				Ui.menu_action({ title: "Quit Stopwatch", on_run: QuitApp }),
			]),
		),
	)
}

clock_title : { elapsed_ms : U64, on : Bool }, Countdown -> Str
clock_title = |stopwatch, countdown| match countdown.phase() {
	_ if stopwatch.on => Clock.short(stopwatch.elapsed_ms)
	Running => Clock.short(countdown.remaining_ms())
	Finished => "Time’s up"
	_ if stopwatch.elapsed_ms > 0 => Clock.short(stopwatch.elapsed_ms)
	Paused => Clock.short(countdown.remaining_ms())
	Idle => ""
}

start_or_stop = |running| if (running) "Stop" else "Start"

# end::watch-item[]

# tag::clock-font[]
# Fixed-pitch digits keep the readout and laps steady as time changes.
# To change the face, ship its file in assets/ and use its declared family here.
clock_font : Ui.TextFont
clock_font = PackagedFont({ asset: "fonts/IBMPlexMono-Medium.ttf", family: "IBM Plex Mono" })

readout = |value| Ui.text(value, { size: Fixed(64), font: clock_font, color: Backdrop.label, align: Center, width: Fill })

# end::clock-font[]

watch_page : Model -> Ui.View(Msg)
watch_page = |model| {
	running = model.watch_state == Running
	solid_bit = if (Backdrop.solid(model.facts)) 1.U64 else 0
	laps_card = Tea.memo(
		2,
		model.laps_rev * 2 + solid_bit,
		|| {
			card_secondary = Backdrop.secondary_for(model.facts)
			laps_content = if model.laps.is_empty() {
				[Ui.text("Press Lap while the watch runs.", { color: card_secondary })]
			} else {
				[
					Ui.hstack(
						{},
						[
							Ui.text("Lap", { style: Caption1, color: card_secondary, width: Fixed(64) }),
							Ui.text("Split", { style: Caption1, color: card_secondary }),
							Ui.spacer(),
							Ui.text("Total", { style: Caption1, color: card_secondary }),
						],
					),
				].concat(Laps.splits(model.laps).map(|item| lap_row(model.facts, item)))
			}
			Backdrop.card(model.facts, Ui.vstack({ spacing: 6, align: Fill }, laps_content))
		},
	)
	header = [
		readout(Clock.format(model.elapsed.elapsed_ms)),
		Ui.hstack(
			{ spacing: 12, distribution: FillEqually, width: Fill },
			[
				Ui.button("Reset", { on_press: ResetWatch, size: Large }),
				Ui.button("Lap", { on_press: RecordLap, enabled: running, size: Large }),
				Ui.button(start_or_stop(running), { on_press: ToggleWatch, focus_name: Named("start-stop"), role: Default, size: Large }),
			],
		),
		Ui.hstack(
			{ align: FirstBaseline },
			[
				Ui.text("Laps", { style: Headline, color: Backdrop.label }),
				Ui.spacer(),
				Ui.text(if (model.laps.is_empty()) "" else "${model.laps.len().to_str()} recorded", { style: Caption1, color: Backdrop.secondary }),
			],
		),
	]
	chart = if (model.laps.len() > 1) [splits_chart(model)] else []
	footer = [
		laps_card,
		Ui.shortcut_key([Ui.plain_key(" "), Ui.plain_key("l"), Ui.plain_key("Escape")], { on_key: |k| WatchKey(k) }),
	]
	Ui.vstack({ spacing: 14, align: Fill }, header.concat(chart).concat(footer))
}

# tag::laps-chart[]
## Above the list, where it stays in sight while the list grows.
splits_chart : Model -> Ui.View(Msg)
splits_chart = |model| Charts.tea_view(
	latest_laps(model.laps),
	{
		size: model.chart_size,
		hover: model.chart_hover,
		on_size: |s| ChartResized(s),
		on_hover: |h| ChartHovered(h),
		numbers: Written(|seconds| Clock.format((seconds * 1000).round_to_u64_try() ?? 0)),
		height: Fixed(150),
		text_color: Backdrop.secondary,
	},
)

## As many bars as a person can tell apart at the window's width.
readable_laps : U64
readable_laps = 20

## The latest laps from left to right. The list says in words which lap is the fastest and
## which the slowest, so nobody depends on the colours.
latest_laps : List(U64) -> Charts.Chart
latest_laps = |times| {
	laps = Laps.splits(times).take_first(readable_laps).rev()
	Charts.bars({
		label: "Splits of the latest laps",
		categories: laps.map(|lap| "Lap ${lap.number.to_str()}"),
		series: [
			{
				name: "Split",
				values: laps.map(|lap| lap.split_ms.to_f64() / 1000),
				colors: Each(
					laps.map(
						|lap| match lap.mark {
							Fastest => Green
							Slowest => Orange
							Ordinary => Blue
						},
					),
				),
			},
		],
	}) ?? crash "Each lap has a split."
}

# end::laps-chart[]

## A lap keeps its capture number even when the newest row moves ahead of it.
lap_row : SystemFacts, Laps.Lap -> Ui.View(Msg)
lap_row = |facts, item|
	Tea.keyed(
		item.number.to_str(),
		Ui.hstack(
			{},
			[
				Ui.text("Lap ${item.number.to_str()}", { color: Backdrop.secondary_for(facts), width: Fixed(64) }),
				Ui.text(Clock.format(item.split_ms), { font: clock_font, color: Backdrop.label_for(facts) }),
				Ui.text(
					match item.mark {
						Fastest => "Fastest"
						Slowest => "Slowest"
						Ordinary => ""
					},
					{ style: Caption1, color: Backdrop.secondary_for(facts) },
				),
				Ui.spacer(),
				Ui.text(Clock.format(item.at_ms), { font: clock_font, color: Backdrop.secondary_for(facts) }),
			],
		),
	)

timer_page : Model -> Ui.View(Msg)
timer_page = |model| {
	clock = model.timer.clock
	phase = clock.phase()
	duration = model.timer.duration
	parsed = Clock.parse_duration(duration)
	editable = phase == Idle or phase == Finished
	completed = if (phase == Idle) 0 else (clock.target_ms() - clock.remaining_ms()) * 100 // clock.target_ms()
	display = match phase {
		Finished => "Time’s up"
		Idle => Clock.format(parsed ?? 0)
		_ => Clock.format(clock.remaining_ms())
	}
	action_title = match phase {
		Idle => "Start"
		Running => "Pause"
		Paused => "Resume"
		Finished => "Repeat"
	}
	fields = [
		readout(display),
		Ui.progress_bar(Determinate({ completed, total: 100 }), { label: "Elapsed timer progress" }),
		Ui.hstack(
			{ spacing: 8, distribution: FillEqually, width: Fill },
			[preset("1", editable), preset("5", editable), preset("10", editable), preset("25", editable)],
		),
		Ui.hstack(
			{ spacing: 12, distribution: FillEqually, width: Fill },
			[
				Ui.vstack(
					{ spacing: 4, align: Fill },
					[
						Ui.text("Minutes", { style: Caption1, color: Backdrop.secondary }),
						Ui.hstack(
							{ spacing: 4, width: Fill },
							[
								Ui.text_field(
									duration.minutes,
									{
										label: "Minutes",
										placeholder: "Minutes",
										width: FillAtLeast(86),
										enabled: editable,
										on_input: |v| SetMinutes(v),
									},
								),
								Ui.stepper(
									I64.from_str(duration.minutes.trim()) ?? 0,
									{
										label: "Adjust minutes",
										range: { min: 0, max: 999 },
										enabled: editable,
										on_change: |value| SetMinutes(value.to_str()),
									},
								),
							],
						),
					],
				),
				Ui.vstack(
					{ spacing: 4, align: Fill },
					[
						Ui.text("Seconds", { style: Caption1, color: Backdrop.secondary }),
						Ui.text_field(
							duration.seconds,
							{
								label: "Seconds",
								placeholder: "Seconds",
								width: FillAtLeast(86),
								enabled: editable,
								on_input: |v| SetSeconds(v),
							},
						),
					],
				),
			],
		),
	]
	refusal_view = match parsed {
		Err(problem) => {
			refusal = Clock.explain(problem)
			[
				Ui.vstack(
					{ align: Fill },
					[
						Ui.text(refusal, { color: Red }),
						Ui.announce({ seq: model.announce_seq, text: refusal }),
					],
				),
			]
		}
		Ok(_) => []
	}
	actions = [
		Ui.hstack(
			{ spacing: 12, distribution: FillEqually, width: Fill },
			[
				Ui.button("Reset", { on_press: ResetTimer, size: Large }),
				Ui.button(
					action_title,
					{
						on_press: ToggleTimer,
						enabled: phase != Idle or parsed.is_ok(),
						role: Default,
						size: Large,
					},
				),
			],
		),
		Ui.shortcut_key([Ui.plain_key(" "), Ui.plain_key("Escape")], { on_key: |k| TimerKey(k) }),
	]
	Ui.vstack({ spacing: 14, align: Fill }, fields.concat(refusal_view).concat(actions))
}

preset : Str, Bool -> Ui.View(Msg)
preset = |minutes, enabled|
	Ui.button("${minutes} min", { enabled, on_press: SelectPreset(minutes) })

## The grants name each service once.
expect Grants.check(grants) == Ok({})
