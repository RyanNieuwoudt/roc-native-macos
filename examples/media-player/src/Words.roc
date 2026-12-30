import pf.Files exposing [File]
import pf.SystemFacts
import pf.TeaUi as Ui
import pf.Worker
import logic.Lyrics
import logic.Prefs
import Store
import Visual

## Choose how to show the lyrics and read a lyric file for its queue
## entry. `Store.overlay` picks the cue from the playback position and
## `main.roc` schedules the next cue timer independently of the frame
## clock. Read all lets the listener scroll the verses or timed lines.
## Change the overlay here, or see `logic/Lyrics.roc` to change the parser.
Words := [].{

	## The overlay, for `Visual.view` to place over the picture.
	overlay : Store.Model -> Ui.View(Store.Msg)
	overlay = |model| {
		shown = Store.overlay(model)
		size = model.lyrics.lyric_size
		facts = model.picture.facts
		Ui.vstack(
			{ spacing: 6, align: Fill },
			match shown {
				Following(_) => [Words.following(shown, size, facts)]
				ReadingAll(_) | Text(_) => [Words.reading_all(shown, size, facts)]
				Clear => [Ui.empty()]
			},
		)
	}

	## Use system colours as a pair. Light artwork text can disappear
	## on a light window background.
	solid : SystemFacts -> Bool
	solid = |facts| facts.contrast == Increased or facts.transparency == Reduced

	backing : SystemFacts -> Ui.BoxProps
	backing = |facts| {
		fill: if (Words.solid(facts)) WindowBackground else Solid(Visual.backing),
		padding: Axes({ horizontal: 14, vertical: 10 }),
		width: Fill,
	}

	## The current line, large, and the next one beneath, on their backing.
	## Before the first line and in an empty cue, nothing shows.
	following : Store.Overlay, Prefs.LyricSize, SystemFacts -> Ui.View(Store.Msg)
	following = |shown, size, facts| {
		current = Words.now(shown)
		if current.is_empty() {
			Ui.hstack({}, [Ui.spacer(), Words.toggle_button("Read all")])
		} else {
			text_color = if (Words.solid(facts)) Label else Visual.light
			next_color = if (Words.solid(facts)) Label else Visual.dim
			Ui.box(
				Words.backing(facts),
				Ui.vstack(
					{ spacing: 4, align: Fill },
					[
						Ui.text(Str.join_with(current, "\n"), { size: Fixed(Prefs.points(size)), weight: Semibold, color: text_color, overflow: Wrap, align: Center, width: Fill }),
						Ui.text(Str.join_with(Words.coming(shown), "\n"), { size: Fixed(Prefs.points(size) * 2 // 3), color: next_color, overflow: WrapUpTo(2), align: Center, width: Fill }),
						Ui.hstack({}, [Ui.spacer(), Words.toggle_button("Read all")]),
					],
				),
			)
		}
	}

	## Every line, to read at the listener's own pace.
	reading_all : Store.Overlay, Prefs.LyricSize, SystemFacts -> Ui.View(Store.Msg)
	reading_all = |shown, size, facts| {
		lines = match shown {
			ReadingAll(all) => Str.join_with(all, "\n")
			Text(all) => Str.join_with(all, "\n")
			_ => ""
		}
		text_color = if (Words.solid(facts)) Label else Visual.light
		Ui.box(
			Words.backing(facts),
			Ui.vstack(
				{ spacing: 6, align: Fill },
				[
					Ui.scroll(
						{ opening_height: 140, height: Between({ min: 80, max: 220 }) },
						Ui.text(lines, { size: Fixed(Prefs.points(size) * 3 // 4), color: text_color, overflow: Wrap, width: Fill }),
					),
					if (Words.is_timed(shown)) Ui.hstack({}, [Ui.spacer(), Words.toggle_button("Follow")]) else Ui.empty(),
				],
			),
		)
	}

	## Read all, or Follow, which returns to the current line.
	toggle_button : Str -> Ui.View(Store.Msg)
	toggle_button = |title|
		Ui.button(title, { on_press: ToggledReadAll, size: Small })

	now : Store.Overlay -> List(Str)
	now = |o|
		match o {
			Following({ now: lines, .. }) => lines
			_ => []
		}

	coming : Store.Overlay -> List(Str)
	coming = |o|
		match o {
			Following({ next: lines, .. }) => lines
			_ => []
		}

	## Whether the words shown in full are timed (and so can be followed).
	is_timed : Store.Overlay -> Bool
	is_timed = |o|
		match o {
			ReadingAll(_) => Bool.True
			_ => Bool.False
		}

	## Read a lyric file and find its lines and times on a worker. The page
	## gets only the words that it shows.
	read : Worker.Task(File, Lyrics.Words, Store.ReadError)
	read = Worker.task({
		name: "app.example/read-lyrics",
		run!: |file| {
			text = file.contents_utf8!({ max_bytes: Store.most_lyric_bytes })?
			Ok(Lyrics.from_file(file.name(), text))
		},
	})
}
