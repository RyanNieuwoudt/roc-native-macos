app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Signals
import pf.App
import pf.Grants
import pf.SignalsUi as Ui

grants = Grants.none

main : App.Program(_)
main = Signals.program(
	|| Signals.state(
		system_text,
		|props| Ui.vstack(
			{},
			[
				Ui.button("Load missing file", { on_press: props.set_value(|_, _| text({ asset: "fonts/missing.ttf", family: "IBM Plex Mono" })) }),
				Ui.button("Load corrupt file", { on_press: props.set_value(|_, _| text({ asset: "fonts/corrupt.ttf", family: "IBM Plex Mono" })) }),
				Ui.button("Load unknown family", { on_press: props.set_value(|_, _| text({ asset: "fonts/IBMPlexMono-Regular.otf", family: "Imaginary Font" })) }),
				Ui.button("Load unknown face", { on_press: props.set_value(|_, _| text({ asset: "fonts/IBMPlexMono-Regular.otf", family: "IBM Plex Mono", face: Bold })) }),
				Ui.text_s("Font probe", props.signal()),
			],
		),
	),
)

text : Ui.PackagedFontProps -> Ui.TextProps
text = |font| { font: PackagedFont(font) }

system_text : Ui.TextProps
system_text = {}
