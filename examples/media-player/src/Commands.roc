import pf.TeaUi as Ui
import logic.Queue
import Store

## The player's menu commands follow the same queue and player as the controls.
Commands := [].{
	# tag::music-menu[]
	## Put playback commands in their own menu, Open… in File and Show Lyrics in View.
	menu_bar : Store.Model -> Ui.View(Store.Msg)
	menu_bar = |model| {
		queue = model.playback.queue
		playing = model.playback.player.status == Playing
		Ui.menu_bar(
			{
				file: [
					Ui.menu_action({
						title: "Open…",
						on_run: OpenPanelAsked,
						key: Key(Ui.command_key("o")),
						# A second press asks for no second panel.
						enabled: !model.window.panel_open,
					}),
				],
				view: [
					Ui.menu_toggle(
						"Show Lyrics",
						{
							checked: model.lyrics.lyrics_on,
							enabled: Bool.True,
							on_toggle: |_| ToggledLyrics,
							key: Key(Ui.command_key("l")),
						},
					),
				],
			},
			[
				Ui.menu(
					"Playback",
					[
						Ui.menu_action({
							title: if (playing) "Pause" else "Play",
							on_run: PlayPause,
							enabled: Queue.len(queue) > 0,
							icon: Symbol("playpause.fill"),
						}),
						Ui.menu_action({
							title: "Stop",
							enabled: Bool.True,
							on_run: Stopped,
							icon: Symbol("stop.fill"),
						}),
						Ui.menu_separator(),
						Ui.menu_action({
							title: "Previous",
							on_run: Previous,
							enabled: Queue.can_previous(queue),
							icon: Symbol("backward.fill"),
						}),
						Ui.menu_action({
							title: "Next",
							on_run: Next,
							enabled: Queue.can_next(queue),
							icon: Symbol("forward.fill"),
						}),
						Ui.menu_separator(),
						Ui.menu_action({
							title: "Sync Test",
							on_run: ReplaceAsked(SyncTest),
							key: Key(Ui.command_key("t").with_option().with_shift()),
						}),
					],
				),
			],
		)
	}
	# end::music-menu[]
}
