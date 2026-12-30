import pf.Tea
import pf.TeaUi as Ui
import logic.Eq
import logic.Prefs
import logic.Queue
import Store
import Widgets

## Queue and EQ panels. The EQ panel also calibrates picture sync for
## the current audio output. For a new panel, return a `Ui.View(Store.Msg)`,
## add the name to `Panels.names`, and build it in `Player.panel`.
Panels := [].{

	## The panels the switcher offers, the first showing none.
	names : List(Str)
	names = ["Hide Panels", "Queue", "EQ", "Editor"]

	## Keep Cancel first so Return and Escape both keep the queue.
	clear_buttons : Store.Msg, Store.Msg -> List(Ui.AlertButton(Store.Msg))
	clear_buttons = |cancel, confirm| [
		{ title: "Cancel", role: Cancel, on_press: cancel },
		{ title: "Clear", role: Destructive, on_press: confirm },
	]

	# tag::clear-alert[]
	## The queue: every song, the current one marked, each with its lyrics'
	## state, a button to play it and one to remove it.
	queue : Store.Model -> Ui.View(Store.Msg)
	queue = |model| {
		held = model.playback.queue
		question = model.window.clear_queue
		ask = Ui.button("Clear Queue", { enabled: Queue.len(held) > 0, size: Small, on_press: ClearQueueAsk })
		alert = Ui.alert(
			"Clear the queue?",
			{
				presentation: if (question == Asking) Presented else Dismissed,
				detail: "You can't undo this.",
				style: Warning,
				buttons: Panels.clear_buttons(ClearQueueCancel, ClearQueueConfirm),
			},
		)
		# end::clear-alert[]
		Ui.vstack(
			{ spacing: 8, align: Fill },
			[
				Ui.hstack(
					{},
					[
						Ui.text("Queue · ${Store.counted(Queue.len(held), "song")} of ${Queue.most.to_str()}", { style: Headline }),
						Ui.spacer(),
						Ui.file_button("Add Songs…", { on_files: |given| FilesReceived(given), selection: MultipleFiles, size: Small }),
						ask,
						alert,
					],
				),
				if Queue.len(held) == 0 {
					Ui.text("The queue is empty. Choose Add Songs… or drop songs on the picture, with their lyric files.", { style: Callout, color: TertiaryLabel })
				} else {
					Ui.scroll(
						{ opening_height: 160, spacing: 2 },
						Tea.fragment(Panels.rows(held).map(|row| Tea.keyed(row.id.to_str(), Panels.entry_row(row)))),
					)
				},
			],
		)
	}

	## What a queue row shows.
	Row : { id : U64, n : U64, title : Str, about : Str, current : Bool }

	rows : Queue(Store.Track) -> List(Row)
	rows = |q| {
		current = Queue.current_id(q) ?? U64.highest
		Queue.entries(q).map_with_index(|e, i| { id: e.id, n: i + 1, title: e.track.title, about: Panels.about(e.track.lyrics, e.id == current), current: e.id == current })
	}

	## The state of a song's lyrics, and in words that it is the current one.
	about : Store.LyricState, Bool -> Str
	about = |lyrics, is_current| if (is_current) "current song · ${Panels.lyrics_badge(lyrics)}" else Panels.lyrics_badge(lyrics)

	lyrics_badge : Store.LyricState -> Str
	lyrics_badge = |state|
		match state {
			NoLyrics => "no lyrics"
			Reading(_) => "reading lyrics…"
			Remembered(_) => "lyrics"
			Loaded({ words: Timed(_), .. }) => "timed lyrics"
			Loaded({ words: Plain(_), .. }) => "lyrics as text"
			Loaded({ words: NoWords, .. }) => "no words"
			Unreadable(_) => "lyrics unreadable"
		}

	# tag::queue-context-menu[]
	## The menu and the buttons run the same messages, because nothing shows
	## that a row has a menu.
	entry_row : Row -> Ui.View(Store.Msg)
	entry_row = |item| {
		play = Selected(item.id)
		remove = Removed(item.id)
		Ui.context_menu(
			[
				Ui.menu_action({ title: "Play", icon: Symbol("play.fill"), on_run: play }),
				Ui.menu_action({ title: "Remove from Queue", icon: Symbol("minus.circle"), on_run: remove }),
			],
			Ui.hstack(
				{ padding: Axes({ horizontal: 6, vertical: 2 }) },
				[
					Ui.text(if (item.current) "▶" else "${item.n.to_str()}.", { digits: Monospaced, color: SecondaryLabel, width: Fixed(24), align: Trailing }),
					Ui.text(item.title, { squeeze: Yield, overflow: TruncateTail }),
					Ui.spacer(),
					Ui.text(item.about, { style: Caption1, color: SecondaryLabel }),
					Panels.queue_button("Play ${item.title}", Symbol("play.fill"), play),
					Panels.queue_button("Remove ${item.title}", Symbol("minus.circle"), remove),
				],
			),
		)
	}

	## Keep the track name in the button's accessible title and tooltip.
	queue_button : Str, Ui.Icon, Store.Msg -> Ui.View(Store.Msg)
	queue_button = |title, icon, on_press|
		Ui.tooltip(title, Ui.button(title, { on_press, icon, title_display: Hidden, bezel: Borderless }))
	# end::queue-context-menu[]

	## Picture sync: how much later than the sound the picture moves, for
	## the output playing, kept for that output (`Store.offset_set`), and
	## the Sync Test, a click track under a flashing preset to set it by.
	## A flash before its click wants a positive offset; one after, negative.
	sync : Store.Model -> Ui.View(Store.Msg)
	sync = |model| {
		output = model.playback.output
		ms = Prefs.offset_for(model.playback.offsets, output.uid)
		Ui.vstack(
			{ spacing: 4, align: Fill },
			[
				Ui.hstack(
					{},
					[
						Ui.text(if (output.name.is_empty()) "Picture sync" else "Picture sync · ${output.name}", { style: Headline, overflow: TruncateTail, squeeze: Yield }),
						Ui.spacer(),
						Ui.button("Sync Test", { on_press: ReplaceAsked(SyncTest), size: Small }),
					],
				),
				Widgets.labelled_slider("Offset", ms, Prefs.offset_range, |v| OffsetSet(v), if (ms > 0) "+${ms.to_str()} ms" else "${ms.to_str()} ms"),
			],
		)
	}

	## The EQ: bypass, Flat, the preamp, and the ten bands. The player
	## applies each change as the slider moves (`Store.eq_changed`).
	eq : Store.Model -> Ui.View(Store.Msg)
	eq = |model| {
		settings = model.playback.eq
		# tag::eq-group[]
		Ui.group_box(
			{ title: "Equalizer" },
			Ui.vstack(
				{ spacing: 8, align: Fill },
				[
					Ui.hstack(
						{},
						[
							Ui.spacer(),
							Ui.checkbox("Bypass", { checked: settings.bypass, on_change: |on| EqChanged({ ..settings, bypass: on }) }),
							Ui.button("Flat", { on_press: EqChanged(Eq.flattened(settings)), enabled: !Eq.is_flat(settings), size: Small }),
						],
					),
					Widgets.labelled_slider("Preamp", settings.preamp, Eq.preamp_range, |v| PreampSet(v), Eq.label(settings.preamp)),
					Widgets.section(
						{ title: "Bands", expanded: Store.section_open(model, "eq-bands"), on_toggle: |open| SectionToggled("eq-bands", open) },
						|| Ui.vstack(
							{ spacing: 4, align: Fill, width: Fill },
							Eq.centres.map_with_index(
								|hz, band| {
									gain = settings.bands.get(band) ?? 0
									Widgets.labelled_slider(Eq.centre_label(hz), gain, Eq.band_range, |value| BandSet(band, value), Eq.label(gain))
								},
							),
						),
					),
					Panels.sync(model),
				],
			),
		)
		# end::eq-group[]
	}
}

## Check the alert's answer list before opening the queue panel.
expect Ui.validate_alert_buttons(Panels.clear_buttons(ClearQueueCancel, ClearQueueConfirm)).is_ok()
