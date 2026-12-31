import pf.TeaUi as Ui

## Reusable widgets: views that any screen can place, as often as it
## likes. A widget is handed everything it shows (values, handlers or a
## view to wrap) and never imports `Store`, so it knows nothing of this
## app and can move to another one unchanged.
##
## To add a widget, write a function here that returns `Ui.View(msg)` for
## any `msg`, taking its subject first and what it needs after, as
## `TeaUi`'s own builders do.
Widgets := [].{

	## A panel section whose expansion state is held by the parent model.
	## The body is built only while expanded.
	# tag::section-disclosure[]
	section : { title : Str, expanded : Bool, on_toggle : Bool -> msg }, (() -> Ui.View(msg)) -> Ui.View(msg)
	section = |props, body|
		Ui.disclosure(Ui.DisclosureProps.{ title: props.title, expanded: props.expanded, on_toggle: props.on_toggle }, body)
	# end::section-disclosure[]

	## A leading title gives the slider its visible name and VoiceOver
	## title. VoiceOver says the readout beside it, such as “3.0 dB”, not the slider's own number.
	labelled_slider : Str, I64, { min : I64, max : I64 }, (I64 -> msg), Str -> Ui.View(msg)
	labelled_slider = |label, value, range, on_input, readout|
		Ui.hstack(
			{ spacing: 8 },
			[
				# tag::band-title[]
				Ui.slider(value, { label, label_placement: Leading, range, spoken: readout, on_input, width: Fill }),
				# end::band-title[]
				Ui.text(readout, { style: Caption1, digits: Monospaced, width: Fixed(64) }),
			],
		)
}
