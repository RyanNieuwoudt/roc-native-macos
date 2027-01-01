import pf.App
import pf.Files exposing [File]
import pf.Format
import pf.SystemFacts
import pf.TeaUi as Ui
import pf.Versioned
import pf.Worker
import logic.Eq
import logic.Leave
import logic.Library
import logic.Lyrics
import logic.Pairing
import logic.Prefs
import logic.Preset
import logic.Queue
import logic.SavedQueue
import logic.Scene
import Media
import Visual
import "../assets/polymorphic-defunctionalization.lrc" as default_lrc : Str

## Own the queue, player, EQ, preset library, editor draft and lyrics
## settings in one immutable `Model`. Decisions are pure functions returning
## a `Step` (`{ model, out }`) so `expect` tests can check both the next
## state and the typed commands emitted. `main.roc` turns `out` into
## `Tea.Cmd` values and syncs storage, workers, remembered files and the
## lyric cue timer whenever the model changes.
## https://lukewilliamboswell.github.io/roc-native-macos/get-started.html#work-on-the-starter
Store := [].{

	## The player opens with its controls visible until AppKit reports a change.
	initial_presentation : Ui.WindowState
	initial_presentation = Normal

	## A song in the queue: where it comes from (a file the listener gave,
	## held as long as it is queued, or the app's own asset), its title, and
	## its words.
	Track : { file : Media.Source, title : Str, lyrics : LyricState }

	## A song's words: none, a lyric file of an earlier launch that is opened
	## when the song is current, one being read, the words read from
	## one, or why one could not be read.
	LyricState : [NoLyrics, Remembered(Str), Reading(Str), Loaded({ name : Str, words : Lyrics.Words }), Unreadable({ name : Str, why : Str })]

	## A file of an earlier launch to open: the song's place in the queue, and
	## the name for a sentence about it. `turn` is the queue's generation, so
	## choosing the song again asks again.
	Wanted : [NothingWanted, Wanted({ id : U64, name : Str, turn : U64 })]

	## What the host remembers for the next launch.
	Keeping : [Keep({ key : Str, file : File, title : Str }), Forget(Str)]

	## A lyric file waiting to be read for the queue entry `entry`.
	LyricRead : { entry : U64, file : File }

	## The preset editor: the draft (always a valid preset, the last one
	## that was), its saved baseline, and the raw JSON text and Save As name.
	Editor : {
		draft : Preset.Doc,
		saved : Try(Preset.Doc, [NewPreset]),
		text : Str,
		valid_text : Bool,
		problems : List(Preset.FieldError),
		name : Str,
	}

	## A preset file being read, or nothing to import.
	Importing : [NotImporting, ImportReading(File)]

	## An export a worker is building (`Export`): the preset's name and file
	## text, and a count so that exporting the same preset again asks again.
	Exporting : [NotExporting, Building({ name : Str, text : Str, serial : U64 })]

	## Keep the saved identity and name fixed while asking the delete question.
	Deletion : [Keeping, Removing({ id : Str, name : Str })]

	## The cached scene encoded once whenever the shown preset changes.
	Drawn : { doc : Preset.Doc, name : Str, scene : Scene.Drawing, encoded : Ui.Scene }

	## The immutable state of the whole Music app.
	Model : {
		playback : {
			player : Media.Player,
			queue : Queue(Track),
			queue_rev : U64,
			wanted : Wanted,
			volume : I64,
			measured : { track : U64, db : I64 },
			eq : Eq.Settings,
			output : Media.Output,
			offsets : List(Prefs.Offset),
		},
		lyrics : {
			reads : List(LyricRead),
			wanted : Wanted,
			lyrics_on : Bool,
			lyric_size : Prefs.LyricSize,
			reading_all : Bool,
		},
		region : Format.Region,
		picture : {
			facts : SystemFacts,
			show_motion : Bool,
			shader_status : Ui.ShaderStatus,
		},
		presets : {
			mine : Versioned(List(Preset.Doc)),
			chosen : Str,
			editor : Editor,
			importing : Importing,
			exporting : Exporting,
		},
		window : {
			presented : Ui.WindowState,
			panel : Str,
			leave : Leave.State,
			panel_open : Bool,
			notice : Str,
			clear_queue : Queue.ClearState,
			deleting : Deletion,
			open_sections : Dict(Str, Bool),
		},
		drawn : Drawn,
	}

	## Typed side effects emitted by pure `Store` decisions; `main.roc` runs them.
	Out : [
		Audio(Media.Command),
		Keep(Keeping),
		SaveStorage({ key : Str, value : Str }),
		CancelQuit,
		ContinueQuit,
		SaveFile(File),
		OpenFilesPanel,
		FocusPlay,
	]

	## One pure transition: the updated model and the commands to run.
	Step : { model : Model, out : List(Out) }

	## All messages produced by the UI, subscriptions and worker/file replies.
	Msg : [
		# Playback & queue
		PlayPause,
		Stopped,
		Previous,
		Next,
		Selected(U64),
		Removed(U64),
		Cleared,
		Seeked(U64),
		VolumeSet(I64),
		FilesReceived(Files.Received),
		LyricsAdded(List(File)),
		AudioEvent(Media.Event),
		AudioStatus(Media.Status),
		AudioAnalysis({ track : U64, db : I64 }),
		BoundaryFired({ until : U64, generation : U64 }),
		SongOpened(Wanted, Try(File, Files.RememberedError)),
		LyricsOpened(Wanted, Try(File, Files.RememberedError)),
		RememberedResult(Keeping, Try({}, Files.RememberError)),
		LyricsRead(LyricRead, Try(Lyrics.Words, Worker.Error(ReadError))),
		# Lyrics UI
		ToggledLyrics,
		SmallerLyrics,
		LargerLyrics,
		ToggledReadAll,
		# EQ & picture sync
		EqChanged(Eq.Settings),
		BandSet(U64, I64),
		PreampSet(I64),
		OffsetSet(I64),
		# Presets & editor
		ReplaceAsked(Leave.Next),
		PanelSelected(Str),
		Duplicated,
		Saved,
		NamedAs(Str),
		EditedText(Str),
		LayerAdded(Preset.Kind),
		LayerRemoved(U64),
		LayerKindSet(U64, Str),
		LayerPaletteSet(U64, Str),
		LayerColorSet(U64, U64, U32),
		LayerSizeSet(U64, I64),
		LayerThicknessSet(U64, I64),
		LayerOpacitySet(U64, I64),
		LayerMappingAdded(U64, Str),
		MappingFromSet(U64, U64, I64),
		MappingToSet(U64, U64, I64),
		MappingRemoved(U64, U64),
		FeedbackToggled(Bool),
		FeedbackZoomSet(I64),
		FeedbackHalfLifeSet(I64),
		ParamFollowSet(U64, Str),
		ParamValueSet(U64, I64),
		ShaderSourceEdited([Warp, Composite], Str),
		ImportChosen(List(File)),
		PresetImported(Str, Try(Preset.Doc, Worker.Error(ImportError))),
		ExportAsked,
		ExportBuilt(Try(File, Worker.Error([TooLarge]))),
		ExportSaved(Try(Files.SaveResult, Files.SaveError)),
		ShaderHeard(Ui.ShaderStatus),
		# Alerts & disclosures
		ClearQueueAsk,
		ClearQueueCancel,
		ClearQueueConfirm,
		DeletePromptAsked,
		DeletePromptCancelled,
		DeletePromptConfirmed,
		SectionToggled(Str, Bool),
		# Window, menus & shortcuts
		WindowStateChanged(Ui.WindowState),
		CloseRequested,
		CloseSaved,
		CloseDiscarded,
		CloseCancelled,
		OpenPanelAsked,
		FilesPicked(Try(Files.PickFilesResult, Files.PickFilesError)),
		SystemFactChanged(SystemFacts.Change),
		MotionToggled,
		PlaybackKey(Ui.Key),
		SyncTestKey(Ui.Key),
		Ignored,
	]

	pure : Model -> Step
	pure = |model| { model: refresh_drawn(model), out: [] }

	with_out : Model, List(Out) -> Step
	with_out = |model, out| { model: refresh_drawn(model), out }

	refresh_drawn : Model -> Model
	refresh_drawn = |model| {
		doc = Store.shown(model)
		if doc == model.drawn.doc {
			model
		} else {
			{ ..model, drawn: Store.make_drawn(doc) }
		}
	}

	make_drawn : Preset.Doc -> Drawn
	make_drawn = |doc| {
		scene = Scene.of(doc)
		{ doc, name: doc.name, scene, encoded: Visual.encode(scene) }
	}

	## The local storage keys: the listener's presets, their other choices, the
	## songs of the queue and the current one. Every key the app uses is declared
	## to the program (`src/main.roc`).
	presets_key : Str
	presets_key = "presets"

	prefs_key : Str
	prefs_key = "prefs"

	songs_key : Str
	songs_key = "songs"

	current_key : Str
	current_key = "current-song"

	## The default model before reading boot facts, used by `expect` tests.
	initial : Model
	initial = {
		playback: {
			player: { ..Media.stopped, generation: Queue.generation(Store.first_queue) },
			queue: Store.first_queue,
			queue_rev: 0,
			wanted: NothingWanted,
			volume: Prefs.defaults.volume,
			measured: { track: 0, db: -60 },
			eq: Prefs.defaults.eq,
			output: { name: "", uid: "" },
			offsets: Prefs.defaults.offsets,
		},
		lyrics: {
			reads: [],
			wanted: NothingWanted,
			lyrics_on: Prefs.defaults.lyrics,
			lyric_size: Prefs.defaults.lyric_size,
			reading_all: Bool.False,
		},
		region: Format.en_us,
		picture: {
			facts: SystemFacts.usual,
			show_motion: Bool.False,
			shader_status: NoShader,
		},
		presets: {
			mine: Versioned.new(1, []),
			chosen: Prefs.defaults.preset,
			editor: Store.editing(Library.default),
			importing: NotImporting,
			exporting: NotExporting,
		},
		window: {
			presented: Store.initial_presentation,
			panel: "Hide Panels",
			leave: Leave.initial,
			panel_open: Bool.False,
			notice: Store.greeting(Store.first_queue),
			clear_queue: Idle,
			deleting: Keeping,
			open_sections: Dict.empty(),
		},
		drawn: Store.make_drawn(Library.default),
	}

	## The model a launch starts with: the queue, the presets and the choices
	## saved last time, or none. A chosen preset that is gone falls back to Scope.
	start : App.Boot -> Step
	start = |boot| {
		mine = Library.from_storage(App.boot_storage(boot, Store.presets_key) ?? "")
		saved_prefs = Prefs.decode(App.boot_storage(boot, Store.prefs_key) ?? "")
		chosen = Library.find(mine, saved_prefs.preset) ?? Library.default
		queue = Store.queue_at(boot)
		model : Model
		model = {
			playback: {
				player: { ..Media.stopped, generation: Queue.generation(queue) },
				queue,
				queue_rev: 0,
				wanted: NothingWanted,
				volume: saved_prefs.volume,
				measured: { track: 0, db: -60 },
				eq: saved_prefs.eq,
				output: { name: "", uid: "" },
				offsets: saved_prefs.offsets,
			},
			lyrics: {
				reads: [],
				wanted: NothingWanted,
				lyrics_on: saved_prefs.lyrics,
				lyric_size: saved_prefs.lyric_size,
				reading_all: Bool.False,
			},
			region: boot.region,
			picture: {
				facts: SystemFacts.at_boot(boot) ?? SystemFacts.usual,
				show_motion: Bool.False,
				shader_status: NoShader,
			},
			presets: {
				mine: Versioned.new(1, mine),
				chosen: chosen.id,
				editor: Store.editing(chosen),
				importing: NotImporting,
				exporting: NotExporting,
			},
			window: {
				presented: Store.initial_presentation,
				panel: "Hide Panels",
				leave: Leave.initial,
				panel_open: Bool.False,
				notice: Store.greeting(queue),
				clear_queue: Idle,
				deleting: Keeping,
				open_sections: Dict.empty(),
			},
			drawn: Store.make_drawn(chosen),
		}
		opening_audio = Store.opening(queue).map(|c| Audio(c))
		{ model, out: [FocusPlay].concat(opening_audio) }
	}

	## Handle one message cleanly.
	update : Model, Msg -> Step
	update = |model, msg| match msg {
		PlayPause => Store.play_pause(model)
		Stopped => Store.stopped(model)
		Previous => Store.previous(model)
		Next => Store.next(model)
		Selected(id) => Store.selected(model, id)
		Removed(id) => Store.removed(model, id)
		Cleared => Store.cleared(model)
		Seeked(ms) => Store.seeked(model, ms)
		VolumeSet(value) => Store.volume_set(model, value)
		FilesReceived(given) => Store.received(model, given.files, given.refused)
		LyricsAdded(files) => Store.added_lyrics(model, files)
		AudioEvent(event) => Store.heard(model, event)
		AudioStatus(status) => {
			s1 = Store.followed(model, status)
			s2 = Store.output_heard(s1.model, status)
			with_out(s2.model, s1.out.concat(s2.out))
		}
		AudioAnalysis(reading) => pure({ ..model, playback: { ..model.playback, measured: reading } })
		BoundaryFired({ until, generation }) =>
			if model.playback.player.status == Playing and model.playback.player.generation == generation {
				Store.followed(model, Media.status_at(model.playback.player, until))
			} else {
				pure(model)
			}
		SongOpened(asked, answer) => Store.song_opened(model, asked, answer)
		LyricsOpened(asked, answer) => Store.lyrics_opened(model, asked, answer)
		RememberedResult(order, answer) => Store.remembering(model, order, answer)
		LyricsRead(read, answer) => Store.lyrics_read(model, read, answer)

		ToggledLyrics => pure(Store.toggled_lyrics(model))
		SmallerLyrics => pure({ ..model, lyrics: { ..model.lyrics, lyric_size: Prefs.smaller(model.lyrics.lyric_size) } })
		LargerLyrics => pure({ ..model, lyrics: { ..model.lyrics, lyric_size: Prefs.larger(model.lyrics.lyric_size) } })
		ToggledReadAll => pure({ ..model, lyrics: { ..model.lyrics, reading_all: !model.lyrics.reading_all } })

		EqChanged(settings) => Store.eq_changed(model, settings)
		BandSet(band, gain) => Store.band_set(model, band, gain)
		PreampSet(gain) => Store.preamp_set(model, gain)
		OffsetSet(value) => Store.offset_set(model, value)

		ReplaceAsked(wanted) => Store.replace(model, wanted)
		PanelSelected(name) => pure(Store.set_panel(model, name))
		Duplicated => pure(Store.duplicated(model))
		Saved => pure(Store.saved(model))
		NamedAs(typed) => pure(Store.named_as(model, typed))
		EditedText(typed) => pure(Store.edited_text(model, typed))
		LayerAdded(kind) => pure(Store.layer_added(model, kind))
		LayerRemoved(index) => pure(Store.edited(model, |d| { ..d, layers: d.layers.drop_at(index) }))
		LayerKindSet(index, key) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| { ..l, kind: Preset.kinds.find_first(|k| Preset.kind_key(k) == key) ?? l.kind })))
		LayerPaletteSet(index, name) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| { ..l, colors: (Library.palettes.find_first(|p| p.name == name) ?? { name, colors: l.colors }).colors })))
		LayerColorSet(layer_index, color_index, rgb) =>
			pure(Store.edited(model, |d| Store.with_layer(d, layer_index, |entry| { ..entry, colors: entry.colors.update(color_index, |_| Store.rgb_channels(rgb)) ?? entry.colors })))
		LayerSizeSet(index, value) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| { ..l, size: Store.ranged(value, Size) })))
		LayerThicknessSet(index, value) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| { ..l, thickness: Store.clamped(value, Preset.thickness_range) })))
		LayerOpacitySet(index, value) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| { ..l, opacity: Store.ranged(value, Opacity) })))
		LayerMappingAdded(index, choice) =>
			pure(Store.edited(model, |d| Store.with_layer(d, index, |l| Store.mapping_added(l, choice))))
		MappingFromSet(layer_index, at, value) =>
			pure(Store.edited(model, |d| Store.with_layer(d, layer_index, |l| { ..l, mappings: l.mappings.update(at, |m| { ..m, from: Store.ranged(value, m.property) }) ?? l.mappings })))
		MappingToSet(layer_index, at, value) =>
			pure(Store.edited(model, |d| Store.with_layer(d, layer_index, |l| { ..l, mappings: l.mappings.update(at, |m| { ..m, to: Store.ranged(value, m.property) }) ?? l.mappings })))
		MappingRemoved(layer_index, at) =>
			pure(Store.edited(model, |d| Store.with_layer(d, layer_index, |l| { ..l, mappings: l.mappings.drop_at(at) })))
		FeedbackToggled(on) =>
			pure(Store.edited(model, |d| { ..d, feedback: { ..d.feedback, enabled: on } }))
		FeedbackZoomSet(value) =>
			pure(Store.edited(model, |d| { ..d, feedback: { ..d.feedback, zoom: Store.clamped(value, Preset.zoom_range) } }))
		FeedbackHalfLifeSet(value) =>
			pure(Store.edited(model, |d| { ..d, feedback: { ..d.feedback, half_life_ms: Store.clamped(value, Preset.half_life_range) } }))
		ParamFollowSet(index, chosen) =>
			pure(Store.edited(model, |d| Store.with_stages(d, |s| { ..s, params: s.params.update(index, |p| { ..p, follows: Store.follows_named(chosen) }) ?? s.params })))
		ParamValueSet(index, value) =>
			pure(Store.edited(model, |d| Store.with_stages(d, |s| { ..s, params: s.params.update(index, |p| Store.slid(p, value)) ?? s.params })))
		ShaderSourceEdited(stage, typed) => {
			given = if (typed.trim().is_empty()) NoStage else Stage(typed)
			pure(Store.edited(model, |d| Store.with_stages(d, |s| if (stage == Warp) { ..s, warp: given } else { ..s, composite: given })))
		}
		ImportChosen(files) => pure(Store.import_chosen(model, files))
		PresetImported(name, answer) => Store.imported(model, name, answer)
		ExportAsked => pure(Store.export_asked(model))
		ExportBuilt(answer) => Store.exported(model, answer)
		ExportSaved(answer) => pure(Store.export_saved(model, answer))
		ShaderHeard(status) => pure(Store.shader_heard(model, status))

		ClearQueueAsk => pure({ ..model, window: { ..model.window, clear_queue: Queue.clear_decision(model.window.clear_queue, Ask).next } })
		ClearQueueCancel => pure({ ..model, window: { ..model.window, clear_queue: Queue.clear_decision(model.window.clear_queue, Cancel).next } })
		ClearQueueConfirm => {
			decision = Queue.clear_decision(model.window.clear_queue, Confirm)
			after_dismiss = { ..model, window: { ..model.window, clear_queue: decision.next } }
			if decision.clear {
				Store.cleared(after_dismiss)
			} else {
				pure(after_dismiss)
			}
		}
		DeletePromptAsked => {
			deleting = match Library.find(model.presets.mine.value(), model.presets.chosen) {
				Ok(preset) => Removing({ id: preset.id, name: preset.name })
				Err(_) => Keeping
			}
			pure({ ..model, window: { ..model.window, deleting } })
		}
		DeletePromptCancelled => pure({ ..model, window: { ..model.window, deleting: Keeping } })
		DeletePromptConfirmed => {
			after_dismiss = { ..model, window: { ..model.window, deleting: Keeping } }
			match model.window.deleting {
				Keeping => pure(after_dismiss)
				Removing(preset) => pure(Store.deleted(after_dismiss, preset.id))
			}
		}
		SectionToggled(key, expanded) =>
			pure({ ..model, window: { ..model.window, open_sections: model.window.open_sections.insert(key, expanded) } })

		WindowStateChanged(presented) => pure({ ..model, window: { ..model.window, presented } })
		CloseRequested => pure(Store.request_close(model))
		CloseSaved => Store.save_and_close(model)
		CloseDiscarded => Store.answer_close(model, Discard)
		CloseCancelled => Store.answer_close(model, Cancel)
		OpenPanelAsked =>
			if model.window.panel_open {
				pure(model)
			} else {
				with_out({ ..model, window: { ..model.window, panel_open: Bool.True } }, [OpenFilesPanel])
			}
		FilesPicked(answer) => {
			closed = { ..model, window: { ..model.window, panel_open: Bool.False } }
			match answer {
				Ok(PickedFiles(given)) => Store.received(closed, given.files, given.refused)
				Ok(Canceled) => pure(closed)
				Err(_) => pure(set_notice(closed, "The panel could not open. Drop the songs on the picture instead."))
			}
		}
		SystemFactChanged(change) => pure(Store.changed_setting(model, change))
		MotionToggled => pure({ ..model, picture: { ..model.picture, show_motion: !model.picture.show_motion } })
		PlaybackKey(key) => Store.playback_key(model, key)
		SyncTestKey(key) => if (key.repeat) pure(model) else Store.replace(model, SyncTest)
		Ignored => pure(model)
	}

	set_notice : Model, Str -> Model
	set_notice = |model, notice| { ..model, window: { ..model.window, notice } }

	set_panel : Model, Str -> Model
	set_panel = |model, panel|
		if model.window.panel == panel {
			model
		} else {
			{
				..model,
				window: {
					..model.window,
					panel,
					clear_queue: Idle,
					deleting: Keeping,
					open_sections: Dict.empty(),
				},
			}
		}

	## Whether a collapsible section is expanded (defaults to `True`).
	section_open : Model, Str -> Bool
	section_open = |model, key| model.window.open_sections.get(key) ?? Bool.True

	## An explicit opt-in lasts until the next motion preference change.
	changed_setting : Model, SystemFacts.Change -> Model
	changed_setting = |model, change| {
		facts = model.picture.facts.apply(change)
		show_motion = match change {
			Motion(_) => Bool.False
			_ => model.picture.show_motion
		}
		{ ..model, picture: { ..model.picture, facts, show_motion } }
	}

	## Holding either arrow keeps seeking; Space toggles only on the first press.
	playback_key : Model, Ui.Key -> Step
	playback_key = |model, key|
		if key.heard == Ui.plain_key(" ") {
			if (key.repeat) pure(model) else Store.play_pause(model)
		} else if key.heard == Ui.plain_key("ArrowLeft") {
			Store.nudged(model, -5_000)
		} else {
			Store.nudged(model, 5_000)
		}

	## The song queued at launch plays from `assets/`, with lyrics compiled
	## into the app. Its CC BY 4.0 credit is in `assets/CREDITS.md`.
	##
	## To ship without it, remove this value, `default_asset` and the
	## `default_lrc` import, and their lines in `restored` and `greeting`. Set
	## `first_queue` to an empty queue. Update the expects and specs
	## that assume a bundled song. Remove the `.mp3` and `.lrc` files named
	## `assets/polymorphic-defunctionalization` and their credit.
	default : Track
	default = {
		file: Bundled(Store.default_asset),
		title: "Polymorphic Defunctionalization Through Lambda Set Specialization",
		lyrics: Loaded({ name: "polymorphic-defunctionalization.lrc", words: Lyrics.from_lrc(default_lrc) }),
	}

	## The default song's path in `assets/`.
	default_asset : Str
	default_asset = "polymorphic-defunctionalization.mp3"

	## The queue of the first launch: the default song, current.
	first_queue : Queue(Track)
	first_queue = Queue.added(Queue.empty(), [Store.default]).queue

	## The queue a launch starts with: the one saved last time, also when the
	## listener had emptied it, or else `first_queue`.
	queue_at : App.Boot -> Queue(Track)
	queue_at = |boot|
		match SavedQueue.decode(App.boot_storage(boot, Store.songs_key) ?? "") {
			Ok(last_time) => SavedQueue.queue(last_time, App.boot_storage(boot, Store.current_key) ?? "", Store.restored)
			Err(NothingSaved) => Store.first_queue
		}

	## A saved song as a track. Nothing is opened until the song is wanted. A
	## song that this version of the app no longer ships is gone.
	restored : SavedQueue.Song -> Try(Track, [NotShipped])
	restored = |song| {
		lyrics = match song.lyrics {
			LyricsIn(name) => Remembered(name)
			NoLyrics => NoLyrics
		}
		match song.source {
			Remembered => Ok({ file: Remembered, title: song.title, lyrics })
			Shipped(path) if path == Store.default_asset and song.lyrics == Store.lyrics_saved(Store.default.lyrics) => Ok(Store.default)
			Shipped(path) if path == Store.default_asset => Ok({ ..Store.default, lyrics })
			Shipped(path) if path == Store.sync_asset => Ok({ ..Store.sync_track, lyrics })
			Shipped(_) => Err(NotShipped)
		}
	}

	## The songs as they are saved. A song's file is only remembered by the host.
	saved_songs : Queue(Track) -> SavedQueue.Songs
	saved_songs = |queue| {
		songs: Queue.entries(queue).map(
			|{ id, track }| {
				id,
				title: track.title,
				source: match track.file {
					Bundled(path) => Shipped(path)
					_ => Remembered
				},
				lyrics: Store.lyrics_saved(track.lyrics),
			},
		),
		next: Queue.next_id(queue),
	}

	lyrics_saved : LyricState -> [NoLyrics, LyricsIn(Str)]
	lyrics_saved = |state|
		match state {
			NoLyrics => NoLyrics
			Remembered(name) => LyricsIn(name)
			Reading(name) => LyricsIn(name)
			Loaded({ name, .. }) => LyricsIn(name)
			Unreadable({ name, .. }) => LyricsIn(name)
		}

	saved_current : Queue(Track) -> Str
	saved_current = |queue|
		SavedQueue.encode_current(
			match Queue.current_id(queue) {
				Ok(id) => At(id)
				Err(_) => Nowhere
			},
		)

	## The line that a launch starts with.
	greeting : Queue(Track) -> Str
	greeting = |queue|
		match Queue.current(queue) {
			Ok({ track, .. }) if track.file != Store.default.file => "Press Play to go on with ${track.title}."
			Ok(_) => "Press Play for the default song. Choose File > Open… or drop songs here, with their .lrc or .txt lyrics."
			Err(_) => "Choose File > Open… or drop songs here, with their .lrc or .txt lyrics."
		}

	## What the player is told when the window opens: to load the song the
	## queue starts with. One of the listener's waits until they press Play.
	opening : Queue(Track) -> List(Media.Command)
	opening = |queue|
		match Queue.current(queue) {
			Ok({ track, .. }) => match Media.load(Queue.generation(queue), track.file) {
				Ok(command) => [command]
				Err(NotOpen) => []
			}
			Err(_) => []
		}

	## Open what the current song still needs from an earlier launch: the song,
	## and then its lyrics. This is the one place that asks for such a file, and
	## only when the song is to play. Choosing a song while nothing plays only
	## chooses it.
	opening_of : Model -> Model
	opening_of = |model| {
		queue = model.playback.queue
		player = model.playback.player
		turn = Queue.generation(queue)
		(song, lyrics) = match Queue.current(queue) {
			Ok({ id, track }) if player.status == Playing => match (track.file, track.lyrics) {
				(Remembered, _) => (Wanted({ id, name: track.title, turn }), NothingWanted)
				(_, Remembered(name)) => (NothingWanted, Wanted({ id, name, turn }))
				_ => (NothingWanted, NothingWanted)
			}
			_ => (NothingWanted, NothingWanted)
		}
		{
			..model,
			playback: { ..model.playback, wanted: song },
			lyrics: { ..model.lyrics, wanted: lyrics },
		}
	}

	## A song of an earlier launch opened, or why it did not. The song stays in
	## the queue, because the listener can connect the disk and press Play again.
	song_opened : Model, Wanted, Try(File, Files.RememberedError) -> Step
	song_opened = |model, asked, answer| {
		queue = model.playback.queue
		player = model.playback.player
		match (asked, answer) {
			(Wanted({ id, turn, .. }), Ok(file)) if turn == player.generation => {
				opened = Queue.changed(queue, id, |t| { ..t, file: Picked(file) })
				# The listener can have moved the playhead while the file was opened.
				place = if (player.position_ms > 0) [Seek(player.position_ms)] else []
				playing = if (player.status == Playing) [Play] else []
				next_player = if (player.status == Playing) player else { ..player, status: Stopped }
				updated = Store.opening_of({ ..model, playback: { ..model.playback, queue: opened, player: next_player } })
				with_out(updated, [Load({ track: turn, file })].concat(place).concat(playing).map(|c| Audio(c)))
			}
			(Wanted({ name, turn, .. }), Err(why)) if turn == player.generation =>
				pure(
					set_notice(
						{
							..model,
							playback: { ..model.playback, wanted: NothingWanted, player: { ..player, status: Stopped } },
						},
						"${name} could not be opened: ${Store.not_opened(why)}.",
					),
				)
			_ => pure(model)
		}
	}

	## The same for its lyrics, which are then read like new ones, unless the
	## song has got other lyrics meanwhile.
	lyrics_opened : Model, Wanted, Try(File, Files.RememberedError) -> Step
	lyrics_opened = |model, asked, answer| {
		queue = model.playback.queue
		match asked {
			Wanted({ id, name, .. }) if Queue.entries(queue).any(|e| e.id == id and e.track.lyrics == Remembered(name)) => {
				(state, reads) = match answer {
					Ok(file) => (Reading(name), model.lyrics.reads.append({ entry: id, file }))
					Err(why) => (Unreadable({ name, why: Store.not_opened(why) }), model.lyrics.reads)
				}
				pure({
					..model,
					playback: { ..model.playback, queue: Queue.changed(queue, id, |t| { ..t, lyrics: state }) },
					lyrics: { ..model.lyrics, wanted: NothingWanted, reads },
				})
			}
			_ => pure(model)
		}
	}

	# tag::not-opened[]
	## Why a file of an earlier launch did not open, and what to do.
	not_opened : Files.RememberedError -> Str
	not_opened = |why|
		match why {
			NoDisk(disk) => "the disk ${disk} is not connected"
			FileGone => "macOS can’t find the file. If you still have it, add it again"
			Missing => "Music has no record of where the file is. Add it again"
			NotPermitted => "macOS doesn’t let Music read the file. Add it again"
			TooManyHandles => "Music has too many files open. Quit Music and open it again"
			_ => "the file could not be read. Try again, or add it again"
		}
	# end::not-opened[]

	## A file that the host could not remember plays until Music quits.
	remembering : Model, Keeping, Try({}, Files.RememberError) -> Step
	remembering = |model, order, answer|
		match (order, answer) {
			(Keep({ title, .. }), Err(NotSaved)) => pure(set_notice(model, "${title} came without a file on your Mac. Music can use it only until you quit."))
			(Keep({ title, .. }), Err(_)) => pure(set_notice(model, "Music could not remember where ${title} is. Add it again in the next launch."))
			_ => pure(model)
		}

	## Forget the listener's files of these songs.
	forgotten : List(Queue.Entry(Track)) -> List(Out)
	forgotten = |entries|
		entries.join_map(
			|{ id, track }| {
				song = match track.file {
					Bundled(_) => []
					_ => [Forget(SavedQueue.song_key(id))]
				}
				lyrics = if (track.lyrics == NoLyrics) [] else [Forget(SavedQueue.lyrics_key(id))]
				song.concat(lyrics).map(|order| Keep(order))
			},
		)

	# ------------------------------------------------------------ the queue

	## Files a listener dropped or picked: songs join the queue, each with the
	## lyric file of the same name if there is exactly one, and those lyric
	## files are read. A lyric file given alone goes to the current song, as
	## Add lyrics… does. The notice counts what was added and what was not.
	received : Model, List(File), U64 -> Step
	received = |model, files, refused_by_host| {
		queue = model.playback.queue
		paired = Pairing.pair(files.map(|f| f.name()))
		file_at = |i| files.get(i) ?? crash "Store.received: no file ${i.to_str()}"
		if paired.songs.is_empty() {
			match (paired.unpaired, Queue.current(queue)) {
				([only], Ok(current)) => Store.attached(model, current.id, file_at(only))
				_ => pure(set_notice(model, Store.nothing_added(paired.unpaired.len() + paired.others, refused_by_host)))
			}
		} else {
			arriving = paired.songs.map(
				|s| {
					song = file_at(s.song)
					partner =
						match s.lyrics {
							LyricsAt(i) => Ok(file_at(i))
							NoLyrics => Err(NoLyrics)
						}
					{ track: { file: Picked(song), title: Pairing.title(song.name()), lyrics: Store.reading_state(partner) }, partner }
				},
			)
			{ queue: grown, refused } = Queue.added(queue, arriving.map(|a| a.track))
			fresh = Queue.entries(grown).drop_first(Queue.len(queue))
			reads = List.map2(fresh, arriving, |entry, a| a.partner.map_ok(|file| { entry: entry.id, file })).keep_oks(|r| r)
			keeping = List.map2(
				fresh,
				arriving,
				|{ id, track }, a| {
					song = match track.file {
						Picked(file) => [Keep({ key: SavedQueue.song_key(id), file, title: track.title })]
						_ => []
					}
					song.concat(
						match a.partner {
							Ok(file) => [Keep({ key: SavedQueue.lyrics_key(id), file, title: file.name() })]
							Err(_) => []
						},
					)
				},
			).join_map(|orders| orders)
			updated = {
				..model,
				playback: { ..model.playback, queue: grown },
				lyrics: { ..model.lyrics, reads: model.lyrics.reads.concat(reads) },
				window: { ..model.window, notice: Store.added_text(fresh.len(), reads.len(), refused, refused_by_host + paired.others + paired.unpaired.len()) },
			}
			moved_step = Store.moved(updated, queue, grown)
			with_out(moved_step.model, keeping.map(|order| Keep(order)).concat(moved_step.out))
		}
	}

	## A new song's words: being read from its lyric file, or none.
	reading_state : Try(File, [NoLyrics]) -> LyricState
	reading_state = |partner|
		match partner {
			Ok(file) => Reading(file.name())
			Err(NoLyrics) => NoLyrics
		}

	## A lyric file for the queue entry `entry`, from Add lyrics… or given
	## alone: it replaces the entry's words once it is read.
	attached : Model, U64, File -> Step
	attached = |model, entry, file|
		match Pairing.kind(file.name()) {
			LyricFile => {
				updated = {
					..model,
					playback: {
						..model.playback,
						queue: Queue.changed(model.playback.queue, entry, |t| { ..t, lyrics: Reading(file.name()) }),
						queue_rev: model.playback.queue_rev + 1,
					},
					lyrics: { ..model.lyrics, reads: model.lyrics.reads.drop_if(|r| r.entry == entry).append({ entry, file }) },
					window: { ..model.window, notice: "Reading ${file.name()}…" },
				}
				# If the new file can't be remembered, the old one must not come back for it.
				with_out(updated, [Keep(Forget(SavedQueue.lyrics_key(entry))), Keep(Keep({ key: SavedQueue.lyrics_key(entry), file, title: file.name() }))])
			}
			_ => pure(set_notice(model, "${file.name()} is not a lyric file: choose a .lrc or .txt file."))
		}

	## Add lyrics… for the current song.
	added_lyrics : Model, List(File) -> Step
	added_lyrics = |model, files|
		match (Queue.current(model.playback.queue), files.first()) {
			(Ok(current), Ok(file)) => Store.attached(model, current.id, file)
			(Ok(_), Err(_)) => pure(set_notice(model, "Could not open the lyric file."))
			_ => pure(model)
		}

	## What reading a lyric file came to. The words go to the entry they were
	## read for, which may no longer be current, or may be gone (then they
	## are dropped): words never land on another song.
	lyrics_read : Model, LyricRead, Try(Lyrics.Words, Worker.Error(ReadError)) -> Step
	lyrics_read = |model, read, answer| {
		name = read.file.name()
		state =
			match answer {
				Ok(words) => Loaded({ name, words })
				Err(why) => Unreadable({ name, why: Store.read_problem(why, Store.most_lyric_bytes) })
			}
		notice =
			match state {
				Loaded({ words: NoWords, .. }) => "${name} has no words."
				Loaded({ words: Plain(_), .. }) if name.with_ascii_lowercased().ends_with(".lrc") => "${name} has no usable timing, so its words are shown as text."
				Loaded(_) => "Read the words of ${name}."
				Unreadable({ why, .. }) => "Could not read ${name}: ${why}."
				_ => ""
			}
		pure({
			..model,
			playback: {
				..model.playback,
				queue: Queue.changed(model.playback.queue, read.entry, |t| if (t.lyrics == Reading(name)) { ..t, lyrics: state } else t),
			},
			lyrics: {
				..model.lyrics,
				reads: model.lyrics.reads.drop_if(|r| r.entry == read.entry and r.file == read.file),
			},
			window: { ..model.window, notice },
		})
	}

	## Why a job could not read a file.
	ReadError : [Unreadable, InvalidUtf8, TooLarge]

	## Why a preset file was not imported. The editor shows the text that
	## needs work, so the job sends it back only then.
	ImportError : [CannotRead(ReadError), NeedsWork({ text : Str, problems : List(Preset.FieldError) })]

	## The largest lyric file read: 256 KiB, far more than any song's words.
	most_lyric_bytes : U64
	most_lyric_bytes = 262_144

	## The largest preset file read: 64 KiB, because a preset is small.
	most_preset_bytes : U64
	most_preset_bytes = 65_536

	## The same, for people, about a file that may have `most_bytes`.
	read_problem : Worker.Error(ReadError), U64 -> Str
	read_problem = |why, most_bytes|
		match why {
			Failed(TooLarge) => "it is larger than ${(most_bytes // 1024).to_str()} KiB"
			Failed(InvalidUtf8) => "it is not UTF-8 text"
			_ => "the file could not be read"
		}

	## The current song changed (or the queue emptied): reset the position
	## and tell the player to load the new song, its `track` the queue's new
	## generation, or to stop. A load stops at the start of the song, so a
	## player that was playing is told to play it. A song of an earlier launch
	## is opened first, and `song_opened` loads it.
	moved : Model, Queue(Track), Queue(Track) -> Step
	moved = |model, before, after| {
		tracked =
			if Queue.generation(before) != Queue.generation(after) or Queue.len(before) != Queue.len(after) {
				{ ..model, playback: { ..model.playback, queue_rev: model.playback.queue_rev + 1 } }
			} else {
				model
			}
		if Queue.generation(before) == Queue.generation(after) {
			pure(tracked)
		} else {
			player = tracked.playback.player
			match Queue.current(after) {
				Ok(entry) => {
					chosen = { ..player, position_ms: 0, duration_ms: 0, generation: Queue.generation(after), status: if (player.status == Playing) Playing else Stopped }
					told = match Media.load(chosen.generation, entry.track.file) {
						Ok(load) => [load].concat(if (chosen.status == Playing) [Play] else [])
						Err(NotOpen) => [Stop]
					}
					updated = Store.opening_of({
						..tracked,
						playback: { ..tracked.playback, player: chosen },
						lyrics: { ..tracked.lyrics, reading_all: Bool.False },
					})
					with_out(updated, told.map(|c| Audio(c)))
				}
				Err(_) => with_out(
					{
						..tracked,
						playback: {
							..tracked.playback,
							player: { ..Media.stopped, generation: Queue.generation(after), reset: player.reset },
							wanted: NothingWanted,
						},
						lyrics: { ..tracked.lyrics, wanted: NothingWanted },
					},
					[Audio(Stop)],
				)
			}
		}
	}

	## A queue move: the queue after it, then the load.
	queue_moved : Model, (Queue(Track) -> Queue(Track)) -> Step
	queue_moved = |model, move| {
		before = model.playback.queue
		after = move(before)
		Store.moved({ ..model, playback: { ..model.playback, queue: after } }, before, after)
	}

	next : Model -> Step
	next = |model| Store.queue_moved(model, Queue.next)

	previous : Model -> Step
	previous = |model| Store.queue_moved(model, Queue.previous)

	## Play this song of the queue, whether another plays or none does.
	selected : Model, U64 -> Step
	selected = |model, id|
		Store.queue_moved({ ..model, playback: { ..model.playback, player: { ..model.playback.player, status: Playing } } }, |q| Queue.select(q, id))

	removed : Model, U64 -> Step
	removed = |model, id| {
		lost = Store.forgotten(Queue.entries(model.playback.queue).keep_if(|e| e.id == id))
		updated = { ..model, lyrics: { ..model.lyrics, reads: model.lyrics.reads.drop_if(|r| r.entry == id) } }
		moved_step = Store.queue_moved(updated, |q| Queue.removed(q, id))
		with_out(moved_step.model, lost.concat(moved_step.out))
	}

	cleared : Model -> Step
	cleared = |model| {
		lost = Store.forgotten(Queue.entries(model.playback.queue))
		updated = {
			..model,
			lyrics: { ..model.lyrics, reads: [] },
			window: { ..model.window, notice: "Cleared the queue." },
		}
		moved_step = Store.queue_moved(updated, Queue.cleared)
		with_out(moved_step.model, lost.concat(moved_step.out))
	}

	added_text : U64, U64, U64, U64 -> Str
	added_text = |songs, with_lyrics, refused, others| {
		lyric_part = if (with_lyrics == 0) "" else ", ${with_lyrics.to_str()} with lyrics"
		refused_part = if (refused == 0) "" else "; ${Store.counted(refused, "song")} did not fit (the queue holds ${Queue.most.to_str()})"
		other_part = if (others == 0) "" else "; ${Store.counted(others, "file")} left out"
		"Added ${Store.counted(songs, "song")}${lyric_part}${refused_part}${other_part}."
	}

	nothing_added : U64, U64 -> Str
	nothing_added = |others, refused| if (refused > 0) "No songs were added: ${Store.counted(refused, "item")} could not be opened." else if (others > 0) "No songs were added: ${Store.counted(others, "file")} are not songs, or are lyrics with no song playing." else "No songs were added."

	counted : U64, Str -> Str
	counted = |n, noun| if (n == 1) "1 ${noun}" else "${n.to_str()} ${noun}s"

	# ------------------------------------------------------------ the player

	## Play, or resume after a pause; nothing to play does nothing.
	played : Model -> Step
	played = |model| {
		queue = model.playback.queue
		p = model.playback.player
		match Queue.current(queue) {
			Ok(entry) if p.status != Playing => {
				playing = { ..p, status: Playing }
				updated = { ..model, playback: { ..model.playback, player: playing } }
				# Most songs have nothing to open.
				opened = match (entry.track.file, entry.track.lyrics) {
					(Remembered, _) => Store.opening_of(updated)
					(_, Remembered(_)) => Store.opening_of(updated)
					_ => updated
				}
				told = match entry.track.file {
					Remembered => []
					_ => [Audio(if (p.status == Paused) Resume else Play)]
				}
				with_out(opened, told)
			}
			_ => pure(model)
		}
	}

	paused : Model -> Step
	paused = |model| {
		p = model.playback.player
		if p.status == Playing {
			with_out({ ..model, playback: { ..model.playback, player: { ..p, status: Paused } } }, [Audio(Pause)])
		} else {
			pure(model)
		}
	}

	## Play or pause, as the one button does.
	play_pause : Model -> Step
	play_pause = |model| if (model.playback.player.status == Playing) Store.paused(model) else Store.played(model)

	stopped : Model -> Step
	stopped = |model| {
		p = model.playback.player
		if p.status == Stopped and p.position_ms == 0 {
			pure(model)
		} else {
			with_out({ ..model, playback: { ..model.playback, player: { ..p, status: Stopped, position_ms: 0 } } }, [Audio(Stop)])
		}
	}

	## A seek to `ms`, within the song once its length is known. Pausing
	## holds the position; a seek while paused stays paused.
	seeked : Model, U64 -> Step
	seeked = |model, ms| {
		p = model.playback.player
		target = if (p.duration_ms > 0) ms.min(p.duration_ms) else ms
		if p.generation == 0 {
			pure(model)
		} else {
			with_out({ ..model, playback: { ..model.playback, player: { ..p, position_ms: target } } }, [Audio(Seek(target))])
		}
	}

	## A seek by `delta_ms` from where the player is, as the arrow keys do.
	nudged : Model, I64 -> Step
	nudged = |model, delta_ms| {
		p = model.playback.player
		target = if (delta_ms < 0) p.position_ms - p.position_ms.min((-delta_ms).to_u64_wrap()) else p.position_ms + delta_ms.to_u64_wrap()
		Store.seeked(model, target)
	}

	volume_set : Model, I64 -> Step
	volume_set = |model, value| {
		v = value.max(0).min(100)
		with_out({ ..model, playback: { ..model.playback, volume: v } }, [Audio(Media.volume(v))])
	}

	## What the player reported. Each event names its song by `track`, the
	## queue's generation it was loaded at; an event about another song
	## changes nothing, and the end of the current one moves the queue on.
	heard : Model, Media.Event -> Step
	heard = |model, event| {
		queue = model.playback.queue
		player = model.playback.player
		match event {
			Loaded({ track, duration_ms, .. }) if track == player.generation =>
				pure({ ..model, playback: { ..model.playback, player: { ..player, duration_ms } } })
			Ended({ track }) =>
				match Queue.ended(queue, track) {
					Advanced(after) => Store.moved({ ..model, playback: { ..model.playback, queue: after } }, queue, after)
					Finished => pure(set_notice({ ..model, playback: { ..model.playback, player: { ..player, status: Stopped, position_ms: 0 } } }, "The queue has finished."))
					Stale => pure(model)
				}
			Failed({ track, error }) if track == player.generation =>
				pure(set_notice({ ..model, playback: { ..model.playback, player: { ..player, status: Stopped } } }, "The song could not be played: ${Store.media_problem(error)}."))
			_ => pure(model)
		}
	}

	media_problem : Media.Error -> Str
	media_problem = |error|
		match error {
			Unsupported(why) => "its format is not supported (${why})"
			Corrupt(why) => "the file is damaged (${why})"
			Unreadable(_) => "its file was changed or deleted after you added it. If you still have the file, add it again"
			Output(why) => "the sound output did not start (${why})"
		}

	## Where the player says playback stands. A status about another song
	## changes nothing; one about the current song moves the playhead (and
	## the lyrics with it), learns its length, and keeps the session's
	## generation for the picture's `reset`.
	followed : Model, Media.Status -> Step
	followed = |model, status| {
		player = model.playback.player
		if status.track != player.generation or player.generation == 0 {
			pure(model)
		} else {
			phase =
				match status.state {
					Playing => Playing
					Paused => Paused
					Stopped => Stopped
					Ended => Stopped
					# Opening a song: what the app asked for stands until it plays.
					Idle => player.status
					Loading => player.status
				}
			pure({
				..model,
				playback: {
					..model.playback,
					player: {
						..player,
						status: phase,
						position_ms: status.position_ms,
						duration_ms: if (status.duration_ms > 0) status.duration_ms else player.duration_ms,
						reset: status.generation,
					},
				},
			})
		}
	}

	# ------------------------------------------------------------ picture sync

	## A status names the output playing: it is kept, and when the offset
	## the player applies is not the one kept for that output (a new
	## launch, or another output chosen in Sound settings), the kept one is
	## sent.
	output_heard : Model, Media.Status -> Step
	output_heard = |model, status| {
		want = Prefs.offset_for(model.playback.offsets, status.output.uid).to_f32()
		updated = if (status.output == model.playback.output) model else { ..model, playback: { ..model.playback, output: status.output } }
		off = status.visual_offset_ms - want
		out = if (status.output.uid.is_empty() or (off < 0.5 and off > -0.5)) [] else [Audio(VisualOffset(want))]
		with_out(updated, out)
	}

	## The offset slider moved: kept for the output playing, and applied.
	offset_set : Model, I64 -> Step
	offset_set = |model, value| {
		kept = Prefs.with_offset(model.playback.offsets, model.playback.output.uid, value)
		want = Prefs.offset_for(kept, model.playback.output.uid).to_f32()
		with_out({ ..model, playback: { ..model.playback, offsets: kept } }, [Audio(VisualOffset(want))])
	}

	## The Sync Test: its click track joins the queue and plays, under the
	## Sync Test preset. If the queue is full, keep the song and preset.
	sync_test : Model -> Step
	sync_test = |model| {
		queue = model.playback.queue
		{ queue: grown, refused } = Queue.added(queue, [Store.sync_track])
		if refused > 0 {
			return pure(set_notice(model, "Remove a song from the full queue to start the Sync Test."))
		}
		after = match Queue.entries(grown).last() {
			Ok(entry) => Queue.select(grown, entry.id)
			Err(_) => grown
		}
		chosen = Store.chose(
			{
				..model,
				playback: { ..model.playback, queue: after, player: { ..model.playback.player, status: Playing } },
				window: { ..model.window, notice: "Playing the Sync Test click track." },
			},
			Library.sync_test.id,
		)
		Store.moved(chosen, queue, after)
	}

	## The Sync Test's track: a click every half second (`assets/sync-test.wav`).
	sync_track : Track
	sync_track = { file: Bundled(Store.sync_asset), title: "Sync Test", lyrics: NoLyrics }

	sync_asset : Str
	sync_asset = "sync-test.wav"

	# ------------------------------------------------------------ the EQ

	eq_changed : Model, Eq.Settings -> Step
	eq_changed = |model, settings|
		with_out({ ..model, playback: { ..model.playback, eq: settings } }, Media.equalize(settings).map(|c| Audio(c)))

	## A band's slider.
	band_set : Model, U64, I64 -> Step
	band_set = |model, band, gain| Store.eq_changed(model, Eq.with_band(model.playback.eq, band, gain))

	preamp_set : Model, I64 -> Step
	preamp_set = |model, gain| Store.eq_changed(model, Eq.with_preamp(model.playback.eq, gain))

	# ------------------------------------------------------------ lyrics

	## Lyrics on or off. The choice belongs to the player: it lasts across
	## songs, presets and launches.
	# tag::lyrics-toggle[]
	toggled_lyrics : Model -> Model
	toggled_lyrics = |model| {
		..model,
		lyrics: { ..model.lyrics, lyrics_on: !model.lyrics.lyrics_on, reading_all: Bool.False },
	}
	# end::lyrics-toggle[]

	## What the overlay shows for the current song at the player's position:
	## nothing, the current and next lines, every line of timed words (Read
	## all), or plain words.
	Overlay : [Clear, Following(Lyrics.Shown), ReadingAll(List(Str)), Text(List(Str))]

	overlay : Model -> Overlay
	overlay = |model|
		match (model.lyrics.lyrics_on, Queue.current(model.playback.queue).map_ok(|e| e.track.lyrics)) {
			(Bool.True, Ok(Loaded({ words: Timed(cues), .. }))) =>
				if (model.lyrics.reading_all) ReadingAll(Lyrics.all_lines(Timed(cues))) else Following(Lyrics.shown(cues, model.playback.player.position_ms))
			(Bool.True, Ok(Loaded({ words: Plain(verses), .. }))) => Text(Lyrics.all_lines(Plain(verses)))
			_ => Clear
		}

	## The next time the shown line changes, for the cue timer.
	boundary : Model -> [None, At(U64)]
	boundary = |model|
		match (model.lyrics.lyrics_on, model.lyrics.reading_all, Queue.current(model.playback.queue).map_ok(|e| e.track.lyrics)) {
			(Bool.True, Bool.False, Ok(Loaded({ words: Timed(cues), .. }))) =>
				match Lyrics.next_boundary(cues, model.playback.player.position_ms) {
					Ok(ms) => At(ms)
					Err(NoMore) => None
				}
			_ => None
		}

	## The pending lyric cue wait, when actively following timed lyrics.
	boundary_wait : Model -> [NoWait, Wait({ ms : U64, until : U64, player : Media.Player })]
	boundary_wait = |model| Media.wait(model.playback.player, Store.boundary(model))

	# ------------------------------------------------------------ presets

	## The editor opened on a preset: its draft, its file and its name.
	editing : Preset.Doc -> Editor
	editing = |preset| { draft: preset, saved: Ok(preset), text: Preset.encode(preset), valid_text: Bool.True, problems: [], name: preset.name }

	## JSON that fails validation is still an edit. The visualizer keeps using
	## the last valid draft, and whitespace-only changes do not mark it edited.
	unsaved : Editor -> Bool
	unsaved = |editor| Leave.unsaved(editor.draft, editor.saved, editor.name, editor.valid_text)

	## The preset the visualization shows: the editor's draft while the
	## editor is open, so every edit is seen as it is made; otherwise the
	## chosen one.
	shown : Model -> Preset.Doc
	shown = |model| if (model.window.panel == "Editor") model.presets.editor.draft else Library.find(model.presets.mine.value(), model.presets.chosen) ?? Library.default

	## What the surface said its shaders are doing. A stage that does not
	## compile is named, with its line and message, in the notice; the
	## surface goes on drawing that stage's last good source.
	shader_heard : Model, Ui.ShaderStatus -> Model
	shader_heard = |model, status|
		match status {
			Failed(errors) => set_notice({ ..model, picture: { ..model.picture, shader_status: status } }, Store.shader_problem(errors))
			_ => { ..model, picture: { ..model.picture, shader_status: status } }
		}

	## A shader's compile errors in a line: the first, and how many more.
	shader_problem : List(Ui.ShaderError) -> Str
	shader_problem = |errors|
		match errors {
			[] => "The shader does not compile."
			[first, .. as rest] => {
				more = if (rest.is_empty()) "" else " (and ${Store.counted(rest.len(), "more error")})"
				"The ${Store.shader_place(first)}: ${first.message}${more}. The last good shader goes on drawing."
			}
		}

	## Where a shader error is: `warp, line 3`.
	shader_place : Ui.ShaderError -> Str
	shader_place = |e| {
		stage =
			match e.stage {
				Warp => "warp"
				Composite => "composite"
			}
		if (e.line == 0) stage else "${stage}, line ${e.line.to_str()}"
	}

	## Replace the preset in the editor. The preset list, New, the Sync Test and
	## an import all do it here. Unsaved edits ask first, as a close does.
	replace : Model, Leave.Next -> Step
	replace = |model, wanted|
		match Leave.decide(model.window.leave, Store.unsaved(model.presets.editor), Replace(wanted)) {
			# A full queue refuses the Sync Test, so there is nothing to ask.
			AskFirst(SyncTest) if Queue.len(model.playback.queue) >= Queue.most => Store.sync_test(model)
			AskFirst(asked) => pure({ ..model, window: { ..model.window, leave: Replacing(asked) } })
			Load(chosen) => Store.replaced(model, chosen)
			_ => pure(model)
		}

	replaced : Model, Leave.Next -> Step
	replaced = |model, wanted|
		match wanted {
			Preset(id) => pure(Store.chose(model, id))
			Blank => pure(Store.started_new(model))
			SyncTest => Store.sync_test(model)
			Import({ text, problems }) => {
				editor = model.presets.editor
				next_editor = { ..Store.editing(editor.saved ?? Library.blank), saved: editor.saved, text, valid_text: Bool.False, problems }
				pure(Store.set_panel({ ..model, presets: { ..model.presets, editor: next_editor } }, "Editor"))
			}
		}

	## The chosen preset, and the editor follows, so it always edits what is chosen.
	chose : Model, Str -> Model
	chose = |model, id|
		match Library.find(model.presets.mine.value(), id) {
			Ok(preset) => {
				..model,
				presets: { ..model.presets, chosen: preset.id, editor: Store.editing(preset) },
			}
			Err(_) => model
		}

	## The listener edited the preset's file. Text that is a valid preset
	## becomes the draft at once; otherwise its problems are shown, field by
	## field, and the draft stays the last valid preset.
	edited_text : Model, Str -> Model
	edited_text = |model, typed| {
		editor = model.presets.editor
		next_editor = match Preset.decode(typed) {
			Ok(preset) => { ..editor, draft: preset, text: typed, valid_text: Bool.True, problems: [] }
			Err(found) => { ..editor, text: typed, valid_text: Bool.False, problems: found }
		}
		{ ..model, presets: { ..model.presets, editor: next_editor } }
	}

	## A change made with the editor's controls, which keep every value in
	## range: the draft changes and its file is written afresh.
	edited : Model, (Preset.Doc -> Preset.Doc) -> Model
	edited = |model, change| {
		editor = model.presets.editor
		draft = change(editor.draft)
		next_editor = match Preset.problems(draft) {
			[] => { ..editor, draft, text: Preset.encode(draft), valid_text: Bool.True, problems: [] }
			found => { ..editor, problems: found }
		}
		{ ..model, presets: { ..model.presets, editor: next_editor } }
	}

	layer_added : Model, Preset.Kind -> Model
	layer_added = |model, kind|
		if model.presets.editor.draft.layers.len() < Preset.most_layers {
			Store.edited(model, |d| { ..d, layers: d.layers.append(Preset.layer(kind)) })
		} else {
			set_notice(model, "A preset has at most ${Preset.most_layers.to_str()} layers.")
		}

	with_layer : Preset.Doc, U64, (Preset.Layer -> Preset.Layer) -> Preset.Doc
	with_layer = |d, index, change| { ..d, layers: d.layers.update(index, change) ?? d.layers }

	with_stages : Preset.Doc, (Preset.Stages -> Preset.Stages) -> Preset.Doc
	with_stages = |d, change|
		match d.shaders {
			Shaders(stages) => { ..d, shaders: Shaders(change(stages)) }
			NoShaders => d
		}

	clamped : I64, { min : I64, max : I64 } -> I64
	clamped = |value, range| value.max(range.min).min(range.max)

	ranged : I64, Preset.Property -> I64
	ranged = |value, property| Store.clamped(value, Preset.property_range(property))

	rgb_channels : U32 -> Preset.Color
	rgb_channels = |rgb| {
		r: (rgb // 0x10000).to_u8_wrap(),
		g: (rgb // 0x100).to_u8_wrap(),
		b: rgb.to_u8_wrap(),
	}

	mapping_pairs : List((Preset.Feature, Preset.Property))
	mapping_pairs = [Level, Bass, Mids, Treble].join_map(|f| Preset.properties.map(|p| (f, p)))

	pair_name : Preset.Feature, Preset.Property -> Str
	pair_name = |f, p| "${Preset.feature_name(f)} → ${Preset.property_name(p)}"

	mapping_added : Preset.Layer, Str -> Preset.Layer
	mapping_added = |l, choice|
		match Store.mapping_pairs.find_first(|(f, p)| Store.pair_name(f, p) == choice) {
			Ok((feature, property)) if l.mappings.len() < Preset.most_mappings or l.mappings.any(|m| m.property == property) => {
				range = Preset.property_range(property)
				{ ..l, mappings: l.mappings.drop_if(|m| m.property == property).append({ feature, property, from: range.min, to: range.max }) }
			}
			_ => l
		}

	follows_named : Str -> [Fixed, Feature(Preset.Feature)]
	follows_named = |name|
		match Preset.features.find_first(|f| Preset.feature_name(f) == name) {
			Ok(f) => Feature(f)
			Err(_) => Fixed
		}

	slid : Preset.Param, I64 -> Preset.Param
	slid = |p, value| {
		at = value.max(0).min(1000).to_dec()
		{ ..p, value: p.low + (p.high - p.low) * at / 1000 }
	}

	named_as : Model, Str -> Model
	named_as = |model, typed| { ..model, presets: { ..model.presets, editor: { ..model.presets.editor, name: typed } } }

	## New: a blank preset in the editor, not yet saved.
	started_new : Model -> Model
	started_new = |model|
		Store.set_panel(
			{
				..model,
				presets: { ..model.presets, editor: { ..Store.editing(Library.blank), saved: Err(NewPreset) } },
				window: { ..model.window, notice: "A new preset: add a layer, then Save As." },
			},
			"Editor",
		)

	## Save As: the draft saved under the editor's name, and chosen.
	saved : Model -> Model
	saved = |model| {
		editor = model.presets.editor
		match Store.prepare_save(model.presets.mine.value(), editor, SaveAs) {
			Ok({ mine: kept, saved: preset }) => {
				..model,
				presets: { ..model.presets, mine: model.presets.mine.replace(kept), chosen: preset.id, editor: Store.editing(preset) },
				window: { ..model.window, notice: "Saved ${preset.name}." },
			}
			Err(problems) => { ..model, presets: { ..model.presets, editor: { ..editor, problems } } }
		}
	}

	prepare_save : List(Preset.Doc), Editor, [SaveAs, SaveOnClose] -> Try(Library.Saved, List(Preset.FieldError))
	prepare_save = |mine, editor, intent| {
		if !editor.valid_text {
			return Err(editor.problems)
		}
		# A built-in is read-only. Save on close can give its draft a free copy name.
		match editor.saved {
			Ok(baseline) if intent == SaveOnClose and Library.is_builtin(baseline.id) and editor.name.trim() == baseline.name =>
				return Library.duplicated(mine, { ..editor.draft, name: baseline.name })
			_ => {}
		}
		Library.saved_as(mine, editor.draft, editor.name)
	}

	## The window and the guarded quit route to the same close request.
	## When edited, record the request and let the alert decide how to leave.
	request_close : Model -> Model
	request_close = |model|
		match Leave.decide(model.window.leave, Store.unsaved(model.presets.editor), CloseRequest) {
			Ask => { ..model, window: { ..model.window, leave: Asking } }
			Exit => { ..model, window: { ..model.window, leave: Closed } }
			_ => model
		}

	answer_close : Model, Leave.Action -> Step
	answer_close = |model, action|
		match Leave.decide(model.window.leave, Bool.True, action) {
			Load(wanted) => Store.replaced({ ..model, window: { ..model.window, leave: Open } }, wanted)
			Exit => pure({ ..model, window: { ..model.window, leave: Closed } })
			CancelQuit => Store.cancel_close(model)
			_ => pure(model)
		}

	cancel_close : Model -> Step
	cancel_close = |model| with_out({ ..model, window: { ..model.window, leave: Open } }, [CancelQuit])

	## Persist the library and chosen preset before the window closes, or keep
	## the library and go on to what was asked for.
	## If the draft fails validation, keep its text and release the held quit.
	save_and_close : Model -> Step
	save_and_close = |model| {
		editor = model.presets.editor
		decision = Leave.decide(model.window.leave, Bool.True, SaveAndClose)
		if decision == Keep {
			return pure(model)
		}
		match (Store.prepare_save(model.presets.mine.value(), editor, SaveOnClose), decision) {
			(Ok({ mine: kept, saved: preset }), SaveThenLoad(wanted)) => {
				updated = {
					..model,
					window: {
						..model.window,
						leave: Open,
						notice: match wanted {
							Preset(_) => "Saved ${preset.name}."
							_ => model.window.notice
						},
					},
					presets: {
						..model.presets,
						mine: model.presets.mine.replace(kept),
						chosen: match wanted {
							Blank | Import(_) => preset.id
							_ => model.presets.chosen
						},
						editor: Store.editing(preset),
					},
				}
				Store.replaced(updated, wanted)
			}
			(Ok({ mine: kept, saved: preset }), _) => with_out(
				model,
				[
					SaveStorage({ key: Store.presets_key, value: Library.to_storage(kept) }),
					SaveStorage({ key: Store.prefs_key, value: Prefs.encode({ ..Store.prefs(model), preset: preset.id }) }),
					ContinueQuit,
				],
			)
			(Err(problems), _) => with_out(
				Store.set_panel(
					{
						..model,
						window: { ..model.window, leave: Open, notice: "Correct the preset before saving." },
						presets: { ..model.presets, editor: { ..editor, problems } },
					},
					"Editor",
				),
				[CancelQuit],
			)
		}
	}

	## Duplicate: a copy of the draft, saved and chosen.
	duplicated : Model -> Model
	duplicated = |model| {
		editor = model.presets.editor
		match if (editor.valid_text) Library.duplicated(model.presets.mine.value(), editor.draft) else Err(editor.problems) {
			Ok({ mine: kept, saved: copy }) => {
				..model,
				presets: { ..model.presets, mine: model.presets.mine.replace(kept), chosen: copy.id, editor: Store.editing(copy) },
				window: { ..model.window, notice: "Saved ${copy.name}." },
			}
			Err(problems) => Store.set_panel(
				{
					..model,
					presets: { ..model.presets, editor: { ..editor, problems } },
					window: { ..model.window, notice: "Correct the preset before duplicating." },
				},
				"Editor",
			)
		}
	}

	## Delete: one of the listener's presets goes, and Scope is chosen.
	deleted : Model, Str -> Model
	deleted = |model, id|
		if Library.is_builtin(id) {
			set_notice(model, "Built-in presets cannot be deleted.")
		} else {
			(mine, mine_token) = model.presets.mine.take()
			{
				..model,
				presets: {
					..model.presets,
					mine: Versioned.commit(mine_token, Library.removed(mine, id)),
					chosen: Library.default.id,
					editor: Store.editing(Library.default),
				},
				window: { ..model.window, notice: "Deleted the preset." },
			}
		}

	## A preset file chosen to import: it is read by `Editor.load` in `main.roc`.
	import_chosen : Model, List(File) -> Model
	import_chosen = |model, files|
		match files.first() {
			Ok(file) => {
				..model,
				presets: { ..model.presets, importing: ImportReading(file) },
				window: { ..model.window, notice: "Importing ${file.name()}…" },
			}
			Err(_) => set_notice(model, "Could not open the preset file.")
		}

	## What importing came to: a valid preset is saved under its own name, also
	## when a question then keeps the one in the editor, and chosen; otherwise the
	## editor shows what needs attention and the preset shown stays as it was.
	imported : Model, Str, Try(Preset.Doc, Worker.Error(ImportError)) -> Step
	imported = |model, name, answer| {
		done = { ..model, presets: { ..model.presets, importing: NotImporting } }
		match answer {
			Err(Failed(NeedsWork({ text, problems }))) =>
				Store.replace(set_notice(done, "${name} needs attention before it can be imported."), Import({ text, problems }))
			Err(failure) => {
				why = match failure {
					Failed(CannotRead(problem)) => Store.read_problem(Failed(problem), Store.most_preset_bytes)
					_ => "the file could not be read"
				}
				pure(set_notice(done, "Could not import ${name}: ${why}."))
			}
			Ok(preset) =>
				match Library.saved_as(done.presets.mine.value(), preset, preset.name) {
					Ok({ mine: kept, saved: added }) =>
						Store.replace(
							{
								..done,
								presets: { ..done.presets, mine: done.presets.mine.replace(kept) },
								window: { ..done.window, notice: "Imported ${added.name}." },
							},
							Preset(added.id),
						)
					Err(_) => pure(set_notice(done, "${name} has a built-in preset's name; rename it in the file first."))
				}
		}
	}

	## Export…: a worker builds the draft's file (`Export`).
	export_asked : Model -> Model
	export_asked = |model| {
		editor = model.presets.editor
		serial = match model.presets.exporting {
			Building(job) => job.serial + 1
			NotExporting => 1
		}
		{
			..model,
			presets: { ..model.presets, exporting: Building({ name: editor.draft.name, text: Preset.encode(editor.draft), serial }) },
			window: { ..model.window, notice: "Exporting ${editor.draft.name}…" },
		}
	}

	## What the export worker built: the file, offered to the save panel.
	exported : Model, Try(File, _) -> Step
	exported = |model, answer|
		match answer {
			Ok(file) => with_out(set_notice(model, ""), [SaveFile(file)])
			Err(_) => pure(set_notice(model, "The preset could not be exported."))
		}

	## What came of the save panel. The user can pick another name there.
	export_saved : Model, Try(Files.SaveResult, Files.SaveError) -> Model
	export_saved = |model, answer|
		match answer {
			Ok(Saved(file)) => set_notice(model, "Exported ${file.name()}.")
			Ok(Canceled) => model
			Err(DiskFull) => set_notice(model, "The disk is full, so the preset was not exported. Free some space and try again.")
			Err(AccessDenied) => set_notice(model, "Music may not write there, so the preset was not exported. Choose another folder.")
			Err(_) => set_notice(model, "The preset could not be written there. Try again or choose another folder.")
		}

	## The listener's choices, as `Prefs` saves them.
	prefs : Model -> Prefs.Choices
	prefs = |model| {
		lyrics: model.lyrics.lyrics_on,
		lyric_size: model.lyrics.lyric_size,
		preset: model.presets.chosen,
		volume: model.playback.volume,
		eq: model.playback.eq,
		offsets: model.playback.offsets,
	}
}

## A song and its lyric file dropped together: the pairing notice is checked.
expect {
	Store.added_text(2, 1, 0, 0) == "Added 2 songs, 1 with lyrics." and Store.added_text(1, 0, 3, 1) == "Added 1 song; 3 songs did not fit (the queue holds 60); 1 file left out."
}

## A full queue keeps playing the current song with its original preset.
expect {
	queue = Queue.added(Queue.empty(), List.repeat(Store.default, Queue.most)).queue
	player = { ..Media.stopped, status: Playing, generation: Queue.generation(queue), position_ms: 3_000 }
	before = Store.chose({ ..Store.initial, playback: { ..Store.initial.playback, queue, player } }, Library.scope.id)
	after = Store.sync_test(before)
	kept = after.model.playback.queue
	Queue.len(kept) == Queue.most
		and Queue.current_id(kept) == Queue.current_id(queue)
		and Queue.generation(kept) == Queue.generation(queue)
		and after.model.playback.player == player
		and after.model.presets.chosen == Library.scope.id
		and after.out == []
		and after.model.window.notice == "Remove a song from the full queue to start the Sync Test."
}

## Lyrics start off; the toggle turns them on and back to following.
expect {
	after = Store.toggled_lyrics(Store.initial)
	after.lyrics.lyrics_on and !after.lyrics.reading_all
}

## Before a song is loaded, play and seek do nothing.
expect {
	empty_model = { ..Store.initial, playback: { ..Store.initial.playback, queue: Queue.empty(), player: Media.stopped } }
	Store.played(empty_model).out.is_empty() and Store.seeked(empty_model, 5_000).out.is_empty()
}

## A seek is clamped to a known length, and a nudge stops at the start.
expect {
	p = { ..Media.stopped, status: Paused, generation: 1, position_ms: 3_000, duration_ms: 20_000 }
	base = { ..Store.initial, playback: { ..Store.initial.playback, player: p } }
	Store.seeked(base, 90_000).model.playback.player == { ..p, position_ms: 20_000 }
		and Store.nudged(base, -5_000).model.playback.player == { ..p, position_ms: 0 }
		and Store.nudged(base, 5_000).model.playback.player.status == Paused
}

## A status about an older song is ignored; one about the current song
## moves the playhead, learns the length and keeps the session's
## generation; an end of an older song is stale.
expect {
	p = { ..Media.stopped, status: Playing, generation: 2 }
	base = { ..Store.initial, playback: { ..Store.initial.playback, queue: Queue.empty(), player: p } }
	Store.followed(base, Media.status_at({ ..p, generation: 1 }, 9_000)).model.playback.player == p
		and Store.followed(base, { ..Media.status_at(p, 9_000), duration_ms: 22_000, generation: 7 }).model.playback.player == { ..p, position_ms: 9_000, duration_ms: 22_000, reset: 7 }
		and Store.heard(base, Ended({ track: 1 })).out.is_empty()
		and Store.heard(base, Loaded({ track: 2, duration_ms: 22_000, frames: 88_000, sample_rate: 4_000, channels: 1 })).model.playback.player.duration_ms == 22_000
}

## EQ sliders scale to tenths of a dB and emit every gain, the preamp and bypass.
expect {
	after = Store.band_set(Store.initial, 2, -45)
	after.model.playback.eq.bands.get(2) == Ok(-45) and after.out == Media.equalize(Eq.with_band(Eq.flat, 2, -45)).map(|c| Audio(c))
}

## Ember Tunnel, edited as text from blank and saved: chosen, and kept in
## the listener's presets; choosing Scope then Ember Tunnel restores it.
expect {
	started = Store.started_new(Store.initial)
	text_step = Store.edited_text(started, Preset.encode({ ..Library.ember_tunnel, id: Library.blank.id, name: Library.blank.name }))
	named = Store.named_as(text_step, "Ember Tunnel")
	saved = Store.saved(named)
	mine = saved.presets.mine.value()
	round_trip = Store.chose(Store.chose(saved, Library.scope.id), Library.ember_tunnel.id)
	mine == [Library.ember_tunnel]
		and saved.presets.chosen == "user.ember-tunnel"
		and round_trip.presets.editor.draft == Library.ember_tunnel
		and Store.shown({ ..round_trip, window: { ..round_trip.window, panel: "Hide Panels" } }) == Library.ember_tunnel
}

## A preset file with a field out of range keeps the last valid draft and
## says which field needs attention.
expect {
	base = Store.chose(Store.initial, Library.scope.id)
	broken = Preset.encode({ ..Library.scope, layers: Library.scope.layers.map(|l| { ..l, size: 1200 }) })
	after = Store.edited_text(base, broken).presets.editor
	after.draft == Library.scope and after.text == broken and after.problems == [{ field: "layers[0].size", problem: "must be between 0 and 1000" }]
}

## A quit asks about the preset in the editor.
asking : Store.Editor -> Store.Model
asking = |editor| {
	..Store.initial,
	presets: { ..Store.initial.presets, editor },
	window: { ..Store.initial.window, leave: Asking },
}

## Duplicate keeps the text that isn't a preset yet.
expect {
	typed = "{\"version\": 2}"
	after_text = Store.edited_text(Store.chose(Store.initial, Library.scope.id), typed)
	after = Store.duplicated(after_text)
	after.presets.editor == after_text.presets.editor and after.presets.mine.value() == []
}

## Save on close emits the edited preset and selected ID before requesting exit.
expect {
	preset = { ..Library.ember_tunnel, id: "user.aurora", name: "Aurora" }
	editor = { ..Store.editing(Library.ember_tunnel), name: "Aurora" }
	after = Store.save_and_close(asking(editor))
	after.out == [
		SaveStorage({ key: Store.presets_key, value: Library.to_storage([preset]) }),
		SaveStorage({ key: Store.prefs_key, value: Prefs.encode({ ..Prefs.defaults, preset: preset.id }) }),
		ContinueQuit,
	]
}

## A failed save keeps the bad text and sends only Cancel Quit.
expect {
	broken = "{\"version\": 2}"
	after_text = Store.edited_text(Store.chose(Store.initial, Library.scope.id), broken)
	editor = after_text.presets.editor
	after = Store.save_and_close(asking(editor))
	Store.unsaved(editor)
		and after.model.presets.editor == editor
		and after.model.window.leave == Open
		and after.out == [CancelQuit]
}

## Both Save As and Save on Quit keep a valid draft with an invalid save name.
expect {
	editor = { ..Store.editing(Library.ember_tunnel), name: Str.repeat("é", 21) }
	kept = { ..editor, problems: [{ field: "name", problem: "is longer than 40 UTF-8 bytes" }] }
	save_as = Store.saved({ ..Store.initial, presets: { ..Store.initial.presets, editor } })
	quit = Store.save_and_close(asking(editor))
	save_as.presets.mine.value() == []
		and save_as.presets.editor == kept
		and quit.model.window.leave == Open
		and quit.model.presets.editor == kept
		and quit.out == [CancelQuit]
}

## A built-in cannot be deleted, nor its name taken.
expect {
	Store.deleted(Store.initial, Library.scope.id).window.notice == "Built-in presets cannot be deleted."
		and Store.saved({ ..Store.initial, presets: { ..Store.initial.presets, editor: { ..Store.editing(Library.blank), name: "Scope" } } }).presets.editor.problems.len() == 1
}

## A launch starts with the default song queued and current, its timed
## lyrics read, and the player told to load it from the assets.
expect {
	cues =
		match Store.default.lyrics {
			Loaded({ words: Timed(found), .. }) => found
			_ => []
		}
	Queue.len(Store.first_queue) == 1
		and Queue.current(Store.first_queue).map_ok(|e| e.track.title) == Ok(Store.default.title)
		and cues.len() == 45
		and Lyrics.shown(cues, 6_000).now == ["The Roc on the kick has a crack in its beak."]
		and Store.opening(Store.first_queue) == [LoadAsset({ track: 1, path: "polymorphic-defunctionalization.mp3" })]
}

## A status from another output sends the offset kept for it; one that
## already applies it sends nothing.
expect {
	speakers = { name: "MacBook Air Speakers", uid: "BuiltIn" }
	status = { ..Media.status_at(Media.stopped, 0), output: speakers }
	offsets = [{ output: "BuiltIn", ms: 20 }]
	base = { ..Store.initial, playback: { ..Store.initial.playback, offsets } }
	heard = Store.output_heard(base, status)
	again = Store.output_heard(heard.model, { ..status, visual_offset_ms: 20 })
	heard.model.playback.output == speakers and heard.out == [Audio(VisualOffset(20))] and again.out.is_empty()
}

## A song of an earlier launch is opened when the listener presses Play, and
## not before. The player loads it only then.
expect {
	saved = { songs: [{ id: 4, title: "Mine", source: Remembered, lyrics: LyricsIn("Mine.lrc") }], next: 5 }
	queue = SavedQueue.queue(saved, "4", Store.restored)
	player = { ..Media.stopped, generation: Queue.generation(queue) }
	base = { ..Store.initial, playback: { ..Store.initial.playback, queue, player } }
	pressed = Store.played(base)
	missing = Store.song_opened(pressed.model, pressed.model.playback.wanted, Err(NoDisk("Songs")))
	Store.opening(queue).is_empty()
		and Store.greeting(queue) == "Press Play to go on with Mine."
		and Store.saved_songs(queue) == saved
		and pressed.model.playback.player.status == Playing
		and pressed.model.playback.wanted == Wanted({ id: 4, name: "Mine", turn: 1 })
		and pressed.model.lyrics.wanted == NothingWanted
		and pressed.out.is_empty()
		and missing.model.playback.player.status == Stopped
		and missing.model.playback.wanted == NothingWanted
		and missing.model.window.notice == "Mine could not be opened: the disk Songs is not connected."
}

## A song that leaves the queue is forgotten with its lyrics. A shipped one has no file to forget.
expect {
	queue = SavedQueue.queue({ songs: [{ id: 4, title: "Mine", source: Remembered, lyrics: LyricsIn("Mine.lrc") }], next: 5 }, "4", Store.restored)
	Store.cleared({ ..Store.initial, playback: { ..Store.initial.playback, queue, player: Media.stopped } }).out == [Keep(Forget("song-4")), Keep(Forget("lyrics-4")), Audio(Stop)]
		and Store.cleared({ ..Store.initial, playback: { ..Store.initial.playback, queue: Store.first_queue, player: Media.stopped } }).out == [Keep(Forget("lyrics-0")), Audio(Stop)]
}

## The shipped songs come back as they were, and with the lyrics that the listener gave them.
expect {
	mine = Queue.changed(Store.first_queue, 0, |t| { ..t, lyrics: Reading("Mine.lrc") })
	again = |queue| SavedQueue.queue(Store.saved_songs(queue), Store.saved_current(queue), Store.restored)
	again(Store.first_queue) == Store.first_queue
		and Queue.current(again(mine)).map_ok(|e| e.track.lyrics) == Ok(Remembered("Mine.lrc"))
}

## The shipped song with the listener's own lyrics plays at once and opens only those.
expect {
	song = { id: 0, title: "Shipped", source: Shipped(Store.default_asset), lyrics: LyricsIn("Mine.lrc") }
	queue = SavedQueue.queue({ songs: [song], next: 1 }, "0", Store.restored)
	base = { ..Store.initial, playback: { ..Store.initial.playback, queue, player: { ..Media.stopped, generation: 1 } } }
	pressed = Store.played(base)
	pressed.model.lyrics.wanted == Wanted({ id: 0, name: "Mine.lrc", turn: 1 })
		and pressed.model.playback.wanted == NothingWanted
		and pressed.out == [Audio(Play)]
}

## Choosing a song while nothing plays opens no file, whichever way it is chosen.
expect {
	songs = [4, 5].map(|id| { id, title: id.to_str(), source: Remembered, lyrics: LyricsIn("words.lrc") })
	queue = SavedQueue.queue({ songs, next: 6 }, "4", Store.restored)
	base = { ..Store.initial, playback: { ..Store.initial.playback, queue, player: { ..Media.stopped, generation: 1 } } }
	asked = |step| (step.model.playback.wanted, step.model.lyrics.wanted)
	asked(Store.next(base)) == (NothingWanted, NothingWanted)
		and asked(Store.removed(base, 4)) == (NothingWanted, NothingWanted)
		and asked(Store.next({ ..base, playback: { ..base.playback, player: { ..base.playback.player, status: Playing } } })) == (Wanted({ id: 5, name: "5", turn: 2 }), NothingWanted)
}
