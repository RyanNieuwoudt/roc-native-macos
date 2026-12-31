import pf.Audio
import pf.Files exposing [File]
import logic.Eq

## Translate between the queue and the platform's `Audio` session.
## `Store` emits `Media.Command` values, which `main.roc` sends with
## `Tea.exec(Audio.send(command))`. Subscriptions in `main.roc` deliver
## playback events to `Store.heard`, status updates to `Store.followed`
## and `Store.output_heard`, and measurements to the level meter. The
## `track` on a load is the queue generation, so those decisions can
## ignore replies for a song the listener left.
##
## `main.roc` requests the audio grant. The surface reads the host's audio
## measurements directly.
## https://lukewilliamboswell.github.io/roc-native-macos/services.html#audio
Media := [].{

	## What the player is doing, as the app shows it.
	Phase : [Stopped, Playing, Paused]

	## The player as the app knows it: what it is doing, where it is in the
	## song (milliseconds), how long the song is (0 until it is known), the
	## song it holds (its `track`, the queue's generation when it was
	## chosen), and the session's own generation, which changes with every
	## load, seek, stop and restart. The drawing surface uses it as `reset`
	## to clear the trail.
	Player : { status : Phase, position_ms : U64, duration_ms : U64, generation : U64, reset : U64 }

	stopped : Player
	stopped = { status: Stopped, position_ms: 0, duration_ms: 0, generation: 0, reset: 0 }

	## What the app tells the player, in order (`Audio.Command`): `Load` a
	## file the listener gave, or `LoadAsset` one the app ships in
	## `assets/` (the default song), each stopping at the song's start;
	## `Play`, `Resume` after `Pause`, `Stop`; `Seek` in milliseconds;
	## `Volume` from 0 to 1; `Gain` of a band in dB (`Eq.centres`), `Preamp`
	## and `Bypass`.
	Command : Audio.Command

	## Why a song does not play.
	Error : Audio.Error

	## What happened: a song loaded, failed, or played to its end (once a
	## start).
	Event : Audio.Event

	## Where playback stands.
	Status : Audio.Status

	## The audio output playing: its name and its UID.
	Output : Audio.Output

	## Where a song comes from: a file the listener gave the app, one that they
	## gave it in an earlier launch and that has yet to be opened, or a path in
	## the app's `assets/`.
	Source : [Picked(File), Remembered, Bundled(Str)]

	## The command that loads a song from its source, or `NotOpen` for one that
	## `Store.opening_of` has to open first.
	load : U64, Source -> Try(Command, [NotOpen])
	load = |track, source|
		match source {
			Picked(file) => Ok(Load({ track, file }))
			Bundled(path) => Ok(LoadAsset({ track, path }))
			Remembered => Err(NotOpen)
		}

	## The commands that apply EQ settings: every band's gain, the preamp
	## and bypass.
	equalize : Eq.Settings -> List(Command)
	equalize = |settings|
		settings.bands
			.map_with_index(|tenths, band| Gain({ band: band.to_u8_wrap(), db: Eq.decibels(tenths) }))
			.concat([Preamp(Eq.decibels(settings.preamp)), Process(if (settings.bypass) Bypassed else Equalized)])

	## A volume slider's percent as the session's 0 to 1.
	volume : I64 -> Command
	volume = |percent| Volume(percent.max(0).min(100).to_f32() / 100)

	## How often the session reports where playback stands while playing.
	status_ms : U32
	status_ms = 200

	## A status for the player at `position_ms`: what the boundary timer
	## supposes until the session's next status confirms it.
	status_at : Player, U64 -> Status
	status_at = |p, position_ms| {
		track: p.generation,
		generation: p.reset,
		state: if (p.status == Playing) Playing else Paused,
		position_ms,
		duration_ms: p.duration_ms,
		volume: 1,
		latency_ms: 0,
		visual_offset_ms: 0,
		output: { name: "", uid: "" },
		eq: { processing: Equalized, preamp_db: 0, gains_db: [] },
	}

	## How long to wait for the position to reach `at`, while playing.
	wait : Player, [None, At(U64)] -> [NoWait, Wait({ ms : U64, until : U64, player : Player })]
	wait = |p, at|
		match at {
			At(until) if p.status == Playing and until > p.position_ms => Wait({ ms: until - p.position_ms, until, player: p })
			_ => NoWait
		}
}

## Schedule the next lyric cue relative to the current playback position.
expect {
	p = { ..Media.stopped, status: Playing, position_ms: 7_000, generation: 2 }
	Media.wait(p, At(12_000)) == Wait({ ms: 5_000, until: 12_000, player: p })
}

## The lyric timer waits for playback to resume when paused.
expect Media.wait({ ..Media.stopped, status: Paused, position_ms: 7_000 }, At(12_000)) == NoWait

## With no later cue, the lyric timer has nothing to schedule.
expect Media.wait({ ..Media.stopped, status: Playing }, None) == NoWait

## EQ settings become every band's gain in dB, the preamp and bypass.
expect {
	commands = Media.equalize(Eq.with_band(Eq.flat, 2, -45))
	commands.len() == 12 and commands.get(2) == Ok(Gain({ band: 2, db: -4.5 })) and commands.last() == Ok(Process(Equalized))
}

## Map volume percent to the unit interval and clamp the upper bound.
expect Media.volume(40) == Volume(0.4) and Media.volume(250) == Volume(1)
