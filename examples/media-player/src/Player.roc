import pf.Files
import pf.Tea
import pf.TeaUi as Ui
import logic.Library
import logic.Presentation
import logic.Preset
import logic.Queue
import logic.SavedQueue
import Build
import Commands
import Editor
import Media
import Panels
import Store
import Visual
import Words

## Compose the window from the model, controls, panels and shortcuts.
## The visualizer stays visible while the listener opens the Queue, EQ or
## Editor panel. See `Panels.roc` when adding one.
## https://lukewilliamboswell.github.io/roc-native-macos/get-started.html#work-on-the-starter
Player := [].{

	## AppKit reports the presentation. A large window can still be a normal one.
	## The whole window, which `src/main.roc` mounts.
	# tag::preset-close-window[]
	view : Store.Model -> Ui.View(Store.Msg)
	view = |model| {
		state = model.window.leave
		unsaved = Store.unsaved(model.presets.editor)
		if state == Closed {
			Ui.empty()
		} else {
			Ui.window(
				{
					edited: unsaved,
					on_state_change: Handle(|state_now| WindowStateChanged(state_now)),
					close: Handle(|_| CloseRequested),
				},
				Player.page(model),
			)
		}
	}
	# end::preset-close-window[]

	page : Store.Model -> Ui.View(Store.Msg)
	page = |model| {
		# tag::full-screen-controls[]
		controls = Presentation.show_controls(model.window.presented)
		Ui.vstack(
			if controls {
				Ui.VStackProps.{ spacing: 12, align: Fill, width: AtLeast(720), height: Fill, padding: Axes({ horizontal: 4, vertical: 4 }) }
			} else {
				Ui.VStackProps.{ spacing: 0, align: Fill, width: Fill, height: Fill }
			},
			[
				Ui.lazy(Player.menu_bar_key(model), || Commands.menu_bar(model)),
				if (controls) Ui.lazy(Player.title_bar_key(model), || Player.title_bar(model)) else Ui.empty(),
				if (controls) Player.visualizer(model) else Player.picture(model, Bool.True),
				if (controls) Ui.lazy(Player.transport_key(model), || Player.transport(model)) else Ui.empty(),
				# end::full-screen-controls[]
				if controls {
					Ui.segmented(model.window.panel, { label: "Player panel", choices: Ui.choices(Panels.names), on_change: |name| PanelSelected(name) })
				} else {
					Ui.empty()
				},
				if (controls) Player.panel(model) else Ui.empty(),
				if controls {
					Ui.status_text(model.window.notice, { text: { style: Callout, color: SecondaryLabel, overflow: Wrap, width: Fill } })
				} else {
					Ui.empty()
				},
				Ui.lazy(Player.leave_alert_key(model), || Editor.leave_alert(model)),
			]
				.concat(Player.timing_readout(Build.frame_timing))
				.concat(Player.shortcuts()),
		)
	}

	## Keep the visual mounted while the system settings or open panel change.
	visualizer : Store.Model -> Ui.View(Store.Msg)
	visualizer = |model|
		Ui.hstack(
			# With no panel below it, the visual takes the rest of the window.
			{ spacing: 12, align: Top, height: if (model.window.panel == "Hide Panels") Fill else Auto },
			[Player.picture(model, Bool.False), Ui.lazy(Player.presets_key(model), || Player.presets(model))],
		)

	menu_bar_key : Store.Model -> Str
	menu_bar_key = |model| {
		q = model.playback.queue
		open = if (model.window.panel_open) "1" else "0"
		lyr = if (model.lyrics.lyrics_on) "1" else "0"
		playing = if (model.playback.player.status == Playing) "1" else "0"
		has_songs = if (Queue.len(q) > 0) "1" else "0"
		prev = if (Queue.can_previous(q)) "1" else "0"
		next = if (Queue.can_next(q)) "1" else "0"
		"${open}${lyr}${playing}${has_songs}${prev}${next}"
	}

	title_bar_key : Store.Model -> Str
	title_bar_key = |model| {
		q = model.playback.queue
		cur = match Queue.current(q) {
			Ok(e) => "${e.id.to_str()}:${e.track.title}:${Player.lyrics_problem(q)}"
			Err(_) => ""
		}
		lyr = if (model.lyrics.lyrics_on) "1" else "0"
		"${lyr}|${cur}"
	}

	presets_key : Store.Model -> Str
	presets_key = |model| {
		saved = match model.presets.editor.saved {
			Err(NewPreset) => "n"
			Ok(_) => "s"
		}
		shader = if (model.picture.shader_status == Fallback) "f" else "o"
		motion = if (model.picture.facts.motion == Reduced) "r" else "m"
		show_m = if (model.picture.show_motion) "1" else "0"
		mine_str = if (model.presets.mine.is_empty()) "" else Str.join_with(model.presets.mine.map(|p| "${p.id}=${p.name}"), ",")
		"${model.presets.chosen}|${saved}${shader}${motion}${show_m}|${mine_str}"
	}

	transport_key : Store.Model -> Str
	transport_key = |model| {
		p = model.playback.player
		st = match p.status {
			Stopped => "s"
			Playing => "p"
			Paused => "u"
		}
		has_songs = if (Queue.len(model.playback.queue) > 0) "1" else "0"
		m = model.playback.measured
		"${st}|${p.position_ms.to_str()}|${p.duration_ms.to_str()}|${p.generation.to_str()}|${has_songs}|${model.playback.volume.to_str()}|${m.track.to_str()}|${m.db.to_str()}"
	}

	leave_alert_key : Store.Model -> Str
	leave_alert_key = |model| {
		st = match model.window.leave {
			Open => "o"
			Closed => "c"
			Asking => "a"
			Replacing(_) => "r"
		}
		"${st}|${model.presets.editor.name}"
	}

	## Playback, shortcuts and the listener's choices stay active in both layouts.
	picture : Store.Model, Bool -> Ui.View(Store.Msg)
	picture = |model, full| {
		pacing = if (model.picture.facts.motion == Reduced and !model.picture.show_motion) OnDemand else Display
		Ui.drop_zone(
			{
				on_drop: |received| FilesReceived(received),
				padding: if (full) Zero else All(2),
				height: Fill,
			},
			Visual.view(
				Visual.picture({
					name: model.drawn.name,
					scene: model.drawn.scene,
					encoded: model.drawn.encoded,
					details: Player.playing_details(model),
					reset: model.playback.player.reset,
					pacing,
					on_shader: |status| ShaderHeard(status),
				}),
				Words.overlay(model),
				FillAtLeast(Visual.height),
			),
		)
	}

	## The build can include a readout of the visualizer's frame pacing.
	timing_readout : [Off, On] -> List(Ui.View(Store.Msg))
	timing_readout = |timing|
		match timing {
			On => [Ui.text("Visualizer frame timing: display refresh", { style: Caption1 })]
			Off => []
		}

	## The panel the switcher names, built only while it is open.
	panel : Store.Model -> Ui.View(Store.Msg)
	panel = |model|
		match model.window.panel {
			"Queue" => Player.scrolled(Panels.queue(model))
			"EQ" => Player.scrolled(Panels.eq(model))
			"Editor" => Player.scrolled(Editor.panel(model))
			_ => Ui.empty()
		}

	## A panel in a scroll area of its own, so a tall one (the editor, with
	## its sources and params) scrolls within the window on a small screen
	## rather than make the window taller than the screen.
	scrolled : Ui.View(Store.Msg) -> Ui.View(Store.Msg)
	scrolled = |content| Ui.scroll({ opening_height: 360, height: AtLeast(160), spacing: 0 }, Ui.vstack({ align: Fill, width: Fill }, [content]))

	## Describe playback without changing the picture or its trail.
	playing_details : Store.Model -> [NoDetails, Details(Str)]
	playing_details = |model|
		match (model.playback.player.status, Queue.current(model.playback.queue)) {
			(Playing, Ok(entry)) => Details("Playing ${entry.track.title}")
			_ => NoDetails
		}

	## The title, the current song, the Lyrics toggle and its size, and Add
	## lyrics… for the current song, with why its lyrics could not be read.
	title_bar : Store.Model -> Ui.View(Store.Msg)
	title_bar = |model| {
		queue = model.playback.queue
		current = Queue.current(queue).map_ok(|e| e.track)
		on = model.lyrics.lyrics_on
		Ui.hstack(
			{ spacing: 10 },
			[
				## `assets/icon.png` is also the app's icon.
				Ui.asset_image("icon.png", { description: Decorative, width: Fixed(30) }),
				Ui.text("Music", { style: Title2, weight: Bold }),
				Ui.text(current.map_ok(|track| track.title) ?? "Nothing playing", { style: Title3, color: SecondaryLabel, squeeze: Yield, overflow: TruncateTail }),
				Ui.spacer(),
				if current.is_ok() {
					Ui.hstack(
						{ spacing: 6 },
						[
							Ui.text(Player.lyrics_problem(queue), { style: Caption1, color: Red, squeeze: Yield, overflow: TruncateTail }),
							# tag::lyrics-button[]
							# "txt" takes other text files too, so the job still says what is wrong with one.
							Ui.file_button("Add lyrics…", { on_files: |received| LyricsAdded(received.files), filters: ["lrc", "txt"], size: Small }),
							# end::lyrics-button[]
						],
					)
				} else {
					Ui.empty()
				},
				if on {
					Ui.hstack(
						{ spacing: 2 },
						[
							Ui.tooltip(
								"Make lyrics smaller",
								Ui.button("Smaller Lyrics", { on_press: SmallerLyrics, icon: Symbol("textformat.size.smaller"), title_display: Hidden, bezel: Borderless }),
							),
							Ui.tooltip(
								"Make lyrics larger",
								Ui.button("Larger Lyrics", { on_press: LargerLyrics, icon: Symbol("textformat.size.larger"), title_display: Hidden, bezel: Borderless }),
							),
						],
					)
				} else {
					Ui.empty()
				},
				Ui.checkbox("Lyrics", { checked: on, on_change: |_| ToggledLyrics }),
			],
		)
	}

	## Why the current song's lyric file could not be read, or nothing.
	lyrics_problem : Queue(Store.Track) -> Str
	lyrics_problem = |q|
		match Queue.current(q).map_ok(|e| e.track.lyrics) {
			Ok(Unreadable({ name, why })) => "${name}: ${why}"
			_ => ""
		}

	## Keep the first preset if imported library data repeats an id.
	distinct_presets : List(Preset.Doc) -> List(Preset.Doc)
	distinct_presets = |entries| {
		var $seen = Set.empty()
		var $out = []
		for entry in entries {
			if !$seen.contains(entry.id) {
				$seen = $seen.insert(entry.id)
				$out = $out.append(entry)
			}
		}
		$out
	}

	## The preset list beside the picture: every preset by name, the chosen
	## one selected, then New, Duplicate and Edit (Save As is in the editor).
	presets : Store.Model -> Ui.View(Store.Msg)
	presets = |model| {
		chosen = model.presets.chosen
		mine = model.presets.mine
		# A new preset has no row yet, so none is selected.
		selected = match model.presets.editor.saved {
			Err(NewPreset) => ""
			Ok(_) => chosen
		}
		items = Player.distinct_presets(Library.all(mine))
		Ui.vstack(
			{ spacing: 8, align: Fill, width: Fixed(190) },
			[
				Ui.hstack(
					{},
					[
						Ui.text("Presets", { style: Headline }),
						Ui.spacer(),

						## Shaders need the Metal renderer; elsewhere a preset draws its
						## layers alone, and says so.
						if model.picture.shader_status == Fallback {
							Ui.text("Simple visuals", { style: Caption1, color: SecondaryLabel })
						} else {
							Ui.empty()
						},
					],
				),
				Ui.text(
					Library.find(mine, chosen).map_ok(|p| "Using ${p.name}") ?? "",
					{ style: Caption1, color: SecondaryLabel, overflow: TruncateTail, width: Fill },
				),
				Ui.list(
					{ label: "Presets", style: Plain, opening_height: 190, height: Fixed(190), width: Fill },
					items.map(
						|p| Ui.row(
							{ selected: if (p.id == selected) Selected else Unselected, on_select: Handled(ReplaceAsked(Preset(p.id))), key: Key(p.id) },
							[Ui.text(p.name, { overflow: TruncateTail, squeeze: Yield, width: Fill })],
						),
					),
				),
				Ui.hstack(
					{ spacing: 4 },
					[
						Ui.button("New", { on_press: ReplaceAsked(Blank), size: Small }),
						Ui.button("Duplicate", { on_press: Duplicated, size: Small }),
						Ui.button("Edit", { on_press: PanelSelected("Editor"), size: Small }),
					],
				),
				if model.picture.facts.motion == Reduced {
					Ui.button(
						if (model.picture.show_motion) "Hide motion" else "Show motion",
						{ on_press: MotionToggled, size: Small },
					)
				} else {
					Ui.empty()
				},
			],
		)
	}

	## The transport: the time, the seek slider, Previous, Play or Pause,
	## Stop and Next, and the volume.
	transport : Store.Model -> Ui.View(Store.Msg)
	transport = |model| {
		player = model.playback.player
		queue = model.playback.queue
		Ui.box(
			{ fill: ControlBackground, radius: 12, padding: Axes({ horizontal: 12, vertical: 10 }), border: Line({ color: Separator, width: 1 }) },
			Ui.hstack(
				{ spacing: 8 },
				[
					Ui.text(Player.times(player), { label: "Playback time", weight: Medium, digits: Monospaced, width: Fixed(110) }),
					# tag::position-slider[]
					# The range is the length of the song. A drag that began in one song
					# must not seek in the next, so the slider says which one it is about.
					Ui.slider(
						player.position_ms.to_i64_wrap(),
						{
							label: "Position",
							range: { min: 0, max: player.duration_ms.to_i64_wrap() },
							value_of: player.generation.to_str(),
							spoken: Player.spoken_time(player.position_ms),
							on_input: |ms| Seeked(ms.to_u64_wrap()),
							enabled: player.duration_ms > 0,
							width: Fill,
						},
					),
					# end::position-slider[]
					Ui.tooltip(
						"Play previous track",
						Ui.button("Previous", { on_press: Previous, icon: Symbol("backward.fill"), title_display: Hidden, bezel: Borderless }),
					),
					Ui.button(if (player.status == Playing) "Pause" else "Play", { on_press: PlayPause, icon: Symbol("playpause.fill"), enabled: Queue.len(queue) > 0, focus_name: Named("play") }),
					Ui.tooltip(
						"Stop playback",
						Ui.button("Stop", { on_press: Stopped, icon: Symbol("stop.fill"), title_display: Hidden, bezel: Borderless }),
					),
					Ui.tooltip(
						"Play next track",
						Ui.button("Next", { on_press: Next, icon: Symbol("forward.fill"), title_display: Hidden, bezel: Borderless }),
					),
					Ui.image("speaker.wave.2.fill", { color: SecondaryLabel }),
					Ui.slider(model.playback.volume, { label: "Volume", range: { min: 0, max: 100 }, on_input: |v| VolumeSet(v), width: Fixed(90) }),
					Player.meter(model),
				],
			),
		)
	}

	## The signal's level beside the output volume control.
	meter : Store.Model -> Ui.View(Store.Msg)
	meter = |model| {
		player = model.playback.player
		sample = model.playback.measured
		reading = if (player.status == Playing and sample.track == player.generation) sample.db else -60

		# tag::audio-level[]
		Ui.level_indicator(
			reading,
			{
				label: "Signal level in decibels",
				range: { min: -60, max: 0 },
				# RMS decibels relative to full scale. Warn near full scale
				# and mark the last 3 dB as critical.
				warning: From(-12),
				critical: From(-3),
				width: Fixed(58),
			},
		)
		# end::audio-level[]
	}

	## Elapsed time and length, `0:07 / 3:12`; a length not known yet is
	## `–:––`.
	times : Media.Player -> Str
	times = |p| "${Player.clock(p.position_ms)} / ${if (p.duration_ms == 0) "–:––" else Player.clock(p.duration_ms)}"

	## The time as VoiceOver says it.
	spoken_time : U64 -> Str
	spoken_time = |ms| {
		seconds = ms // 1000
		part = |n, noun| if (n == 0) [] else [Store.counted(n, noun)]
		parts = part(seconds // 60, "minute").concat(part(seconds % 60, "second"))
		if (parts.is_empty()) "0 seconds" else Str.join_with(parts, " ")
	}

	clock : U64 -> Str
	clock = |ms| {
		seconds = ms // 1000
		s = seconds % 60
		"${(seconds // 60).to_str()}:${if (s < 10) "0" else ""}${s.to_str()}"
	}

	## Command-T starts the picture sync test.
	## Space plays or pauses when the focused control leaves it available.
	## Left and Right skip five seconds or move a focused slider or caret.
	## These keys have no menu item, so the player uses shortcuts.
	## Put a menu command's key equivalent on the menu item itself.
	shortcuts : () -> List(Ui.View(Store.Msg))
	shortcuts = || [
		Ui.lazy("shortcut-sync", || Ui.shortcut_key([Ui.command_key("t")], { on_key: |key| SyncTestKey(key) })),
		Ui.lazy("shortcut-play", || Ui.shortcut_key([Ui.plain_key(" "), Ui.plain_key("ArrowLeft"), Ui.plain_key("ArrowRight")], { on_key: |key| PlaybackKey(key) })),
	]

	# tag::remembered-song[]
	## The song that is wanted, if it is one of an earlier launch. macOS can
	## ask the listener about its folder, so a launch opens none by itself.
	remembered_song_cmd : Store.Wanted -> Tea.Cmd(Store.Msg)
	remembered_song_cmd = |wanted| match wanted {
		Wanted({ id, .. }) => Tea.latest("remembered-song", Files.remembered(SavedQueue.song_key(id)), |res| SongOpened(wanted, res))
		NothingWanted => Tea.cancel("remembered-song")
	}
	# end::remembered-song[]

	# tag::remember-files[]
	## Remember the listener's files for the next launch, and forget those that
	## leave the queue, in the order in which they came and went.
	keep_cmd : Store.Keeping -> Tea.Cmd(Store.Msg)
	keep_cmd = |order| match order {
		Keep({ key, file, .. }) => Tea.send(Files.remember(key, file), |res| RememberedResult(order, res))
		Forget(key) => Tea.send(Files.forget(key), |_| Ignored)
	}
	# end::remember-files[]
}

## Format elapsed time and show a placeholder for unknown duration.
expect Player.clock(0) == "0:00" and Player.clock(72_400) == "1:12" and Player.times({ ..Media.stopped, position_ms: 7_000 }) == "0:07 / –:––"

## VoiceOver hears no part that is zero, and one of a part is not a plural.
expect [400, 1_000, 60_000, 83_000].map(Player.spoken_time) == ["0 seconds", "1 second", "1 minute", "1 minute 23 seconds"]

## Held toggles and Sync Test do nothing. Held arrows still seek.
expect {
	player = { ..Media.stopped, status: Playing, generation: 1, position_ms: 6_000, duration_ms: 22_000 }
	base = { ..Store.initial, playback: { ..Store.initial.playback, player } }
	space : Ui.Key
	space = { key: " ", code: "Space", ctrl: Bool.False, alt: Bool.False, shift: Bool.False, meta: Bool.False, repeat: Bool.False, composing: Bool.False, heard: Ui.plain_key(" ") }
	sync = { ..space, key: "t", code: "KeyT", meta: Bool.True, repeat: Bool.True, heard: Ui.command_key("t") }
	left = { ..space, key: "ArrowLeft", code: "ArrowLeft", repeat: Bool.True, heard: Ui.plain_key("ArrowLeft") }
	right = { ..left, key: "ArrowRight", code: "ArrowRight", heard: Ui.plain_key("ArrowRight") }
	Store.update(base, PlaybackKey(space)).model.playback.player.status == Paused
		and Store.update(base, PlaybackKey({ ..space, repeat: Bool.True })).out.is_empty()
		and Store.update(base, SyncTestKey(sync)).out.is_empty()
		and Store.update(base, PlaybackKey(left)).model.playback.player.position_ms == 1_000
		and Store.update(base, PlaybackKey(right)).model.playback.player.position_ms == 11_000
}
