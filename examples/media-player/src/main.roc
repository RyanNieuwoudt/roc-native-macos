# tag::app-header[]
app [grants, main] {
	logic: "../logic/main.roc",
	pf: platform "../../../platform/main.roc",
}
# end::app-header[]

import pf.App
import pf.Audio
import pf.Clock
import pf.Files
import pf.Grants
import pf.Storage
import pf.SystemFacts
import pf.Tea
import logic.Library
import logic.Prefs
import logic.SavedQueue
import Editor
import Export
import Media
import Player
import Store
import Words

## Music needs playback, workers to read lyrics and to read and export presets,
## and the songs, lyrics and presets that the listener gives it.
grants = Grants.use([Grants.audio, Grants.workers, Grants.files])

expect Grants.check(grants) == Ok({})

## Music is a starter app with playback, lyrics and reactive visuals.
## Press Play to hear the bundled song, or drop in a song and its lyric
## file. Command-L shows the lyrics over the visualizer.
##
## Start here when adapting the starter:
##
## - Compose the window in `Player.roc` and put shared state and decisions
##   in `Store.roc`. Use `Panels.roc` for the queue and EQ, `Editor.roc`
##   for preset controls and `Widgets.roc` for reusable controls.
## - Send playback commands through `Media.roc`, draw through `Visual.roc`
##   and read and display lyric files in `Words.roc`. See `Export.roc`
##   for a worker that builds a file, `Words.read` for one that reads a
##   file, and `Build.roc` for build settings.
## - Keep pure logic in `logic/`, whose modules `main.roc` exposes.
##   `Queue.roc` orders tracks, `SavedQueue.roc` keeps them for the next
##   launch, `Pairing.roc` matches files, and `Lyrics.roc` parses and selects lyric lines. `Eq.roc` models the
##   equalizer and `Prefs.roc` saves listener choices. `Preset.roc`
##   defines documents written by `JsonValue.roc` and drawn by `Scene.roc`.
##   `Library.roc` collects the built-ins, with shaded presets in `Gallery.roc`.
## - Update the affected behaviours in `tests/specs/`. Add fixtures in
##   `tests/fixtures/` and put new properties in `tests/star/correctness.roc`.
## - Set build-time defaults in `config/release/`. The app icon lives in `assets/`.
##
## From the app created by `init`, use `roc run macos dev` to iterate,
## `roc run macos test` to run expects and specs, and `roc run macos run`
## to try the assembled app. Run `roc run macos star` for the logic suites.
## https://lukewilliamboswell.github.io/roc-native-macos/get-started.html#work-on-the-starter
main : Tea.Program(Store.Model, Store.Msg)
main =
	Tea.program_boot(
		{ storage_keys: [Store.presets_key, Store.prefs_key, Store.songs_key, Store.current_key], media: SystemFacts.queries },
		{
			init,
			update,
			view: Player.view,
			subscriptions,
		},
	)
		.with_workers([Export.task.registration(), Words.read.registration(), Editor.load.registration()])

init : App.Boot -> (Store.Model, Tea.Cmd(Store.Msg))
init = |boot| {
	step = Store.start(boot)
	(step.model, Tea.batch(step.out.map(run_out)))
}

update : Store.Model, Store.Msg -> (Store.Model, Tea.Cmd(Store.Msg))
update = |model, msg| {
	before = snapshot_effects(model)
	step = Store.update(model, msg)
	cmds = step.out.map(run_out).concat(sync_effects(before, step.model))
	(step.model, Tea.batch(cmds))
}

subscriptions : Store.Model -> Tea.Sub(Store.Msg)
subscriptions = |model| {
	analysis = if model.playback.player.status == Playing {
		Tea.sub(
			"audio-analysis",
			Audio.analysis({ every_ms: 100 }),
			|result| match result {
				Ok(sample) => AudioAnalysis({ track: sample.track, db: (sample.rms_db - 0.5).to_i64_wrap() })
				Err(_) => Ignored
			},
		)
	} else {
		Tea.no_sub()
	}
	facts = SystemFacts.changes().map_with_index(
		|ask, index| Tea.sub(
			"system-fact-${index.to_str()}",
			ask,
			|result| match result {
				Ok(change) => SystemFactChanged(change)
				Err(Refused) => Ignored
			},
		),
	)
	Tea.sub_many(
		[
			Tea.sub(
				"audio-events",
				Audio.events(),
				|result| match result {
					Ok(event) => AudioEvent(event)
					Err(_) => Ignored
				},
			),
			Tea.sub(
				"audio-status",
				Audio.status({ every_ms: Media.status_ms }),
				|result| match result {
					Ok(status) => AudioStatus(status)
					Err(_) => Ignored
				},
			),
			analysis,
			Tea.guard_leave(Store.unsaved(model.presets.editor)),
		].concat(facts),
	)
}

run_out : Store.Out -> Tea.Cmd(Store.Msg)
run_out = |out| match out {
	Audio(command) => Tea.exec(Audio.send(command))
	Keep(order) => Player.keep_cmd(order)
	SaveStorage(pair) => Tea.exec(Storage.local_set(pair))
	CancelQuit => Tea.exec(App.cancel_quit())
	ContinueQuit => Tea.exec(App.continue_quit())
	SaveFile(file) => Tea.send(Files.save_file(file, { suggested_name: file.name() }), |res| ExportSaved(res))
	OpenFilesPanel => Tea.send(Files.pick_files({ selection: MultipleFiles }), |res| FilesPicked(res))
	FocusPlay => Tea.focus("play")
}

EffectsSnapshot : {
	mine_rev : U64,
	prefs : Prefs.Choices,
	queue_rev : U64,
	playback_wanted : Store.Wanted,
	lyrics_wanted : Store.Wanted,
	first_read : [NoRead, NextRead(Store.LyricRead)],
	importing : Store.Importing,
	exporting : Store.Exporting,
	lyrics_on : Bool,
	boundary_wait : [NoWait, Wait({ ms : U64, until : U64, player : Media.Player })],
}

snapshot_effects : Store.Model -> EffectsSnapshot
snapshot_effects = |model| {
	mine_rev: model.presets.mine.rev(),
	prefs: Store.prefs(model),
	queue_rev: model.playback.queue_rev,
	playback_wanted: model.playback.wanted,
	lyrics_wanted: model.lyrics.wanted,
	first_read: match model.lyrics.reads.first() {
		Ok(read) => NextRead(read)
		Err(_) => NoRead
	},
	importing: model.presets.importing,
	exporting: model.presets.exporting,
	lyrics_on: model.lyrics.lyrics_on,
	boundary_wait: if (model.lyrics.lyrics_on) Store.boundary_wait(model) else NoWait,
}

## Persist changed local storage keys and keep keyed workers, remembered files
## and the lyric cue timer synchronized with the model.
sync_effects : EffectsSnapshot, Store.Model -> List(Tea.Cmd(Store.Msg))
sync_effects = |before, after| {
	var $cmds = []
	if before.mine_rev != after.presets.mine.rev() {
		$cmds = $cmds.append(Tea.exec(Storage.local_set({ key: Store.presets_key, value: Library.to_storage(after.presets.mine.value()) })))
	}
	after_prefs = Store.prefs(after)
	if before.prefs != after_prefs {
		$cmds = $cmds.append(Tea.exec(Storage.local_set({ key: Store.prefs_key, value: Prefs.encode(after_prefs) })))
	}
	if before.queue_rev != after.playback.queue_rev {
		$cmds = $cmds
			.append(Tea.exec(Storage.local_set({ key: Store.songs_key, value: SavedQueue.encode(Store.saved_songs(after.playback.queue)) })))
			.append(Tea.exec(Storage.local_set({ key: Store.current_key, value: Store.saved_current(after.playback.queue) })))
	}
	if before.playback_wanted != after.playback.wanted {
		$cmds = $cmds.append(Player.remembered_song_cmd(after.playback.wanted))
	}
	if before.lyrics_wanted != after.lyrics.wanted {
		$cmds = $cmds.append(
			match after.lyrics.wanted {
				Wanted({ id, .. }) => Tea.latest("remembered-lyrics", Files.remembered(SavedQueue.lyrics_key(id)), |res| LyricsOpened(after.lyrics.wanted, res))
				NothingWanted => Tea.cancel("remembered-lyrics")
			},
		)
	}
	after_read = match after.lyrics.reads.first() {
		Ok(read) => NextRead(read)
		Err(_) => NoRead
	}
	if before.first_read != after_read {
		$cmds = $cmds.append(
			match after_read {
				NextRead(next) => Tea.latest("read-lyrics", Words.read.ask(next.file), |res| LyricsRead(next, res))
				NoRead => Tea.cancel("read-lyrics")
			},
		)
	}
	if before.importing != after.presets.importing {
		$cmds = $cmds.append(
			match after.presets.importing {
				ImportReading(file) => Tea.latest("import-preset", Editor.load.ask(file), |res| PresetImported(file.name(), res))
				NotImporting => Tea.cancel("import-preset")
			},
		)
	}
	if before.exporting != after.presets.exporting {
		$cmds = $cmds.append(
			match after.presets.exporting {
				Building({ name, text, serial: _ }) => Tea.latest("export-preset", Export.task.ask({ name, text }), |res| ExportBuilt(res))
				NotExporting => Tea.cancel("export-preset")
			},
		)
	}
	if before.lyrics_on or after.lyrics.lyrics_on {
		after_wait = Store.boundary_wait(after)
		if before.boundary_wait != after_wait {
			$cmds = $cmds.append(
				match after_wait {
					Wait({ ms, until, player }) => Tea.latest("lyric-boundary", Clock.timer(ms.to_u32_wrap()), |_| BoundaryFired({ until, generation: player.generation }))
					NoWait => Tea.cancel("lyric-boundary")
				},
			)
		}
	}
	$cmds
}
