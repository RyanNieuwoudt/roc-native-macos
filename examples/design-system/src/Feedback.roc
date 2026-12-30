import pf.TeaUi as Ui
import Samples
import State
import Theme

## An export that takes a while, and the ways to tell a person something or to ask.
Feedback := [].{

	steps : U64
	steps = 12

	view : State.Model -> Ui.View(State.Msg)
	view = |model| {
		sample = model.feedback
		enabled = model.are_samples_on
		Samples.page(
			model,
			[
				|theme| Samples.group(theme, 0, "Work that takes a while", |own| [progress(own, sample, enabled)]),
				|theme| Samples.group(theme, 1, "Ask, warn and answer", |own| [questions(own, sample, enabled)]),
			],
		)
	}

	progress : Theme, State.FeedbackSample, Bool -> Ui.View(State.Msg)
	progress = |theme, sample, enabled| {
		is_running = is_under_way(sample.export)
		Ui.vstack(
			{ align: Fill, width: Fill, spacing: theme.space.parts },
			[
				Ui.hstack(
					{},
					[
						Ui.button("Export Pages", { bezel: theme.control.button, size: theme.control.size, on_press: FeedbackStartExport, enabled: enabled and !is_running }),
						# What runs can always be stopped, also with the samples off.
						Ui.button("Stop", { bezel: theme.control.button, size: theme.control.size, on_press: FeedbackStopExport, enabled: is_running }),
						Ui.progress_spinner(if (is_running) Indeterminate else Idle, { label: "Exporting", size: Small }),
						Ui.status_text(
							match sample.export {
								Ready => "Ready to export"
								Running(_) => "Exporting ${Feedback.steps.to_str()} pages"
								Done => "Exported ${Feedback.steps.to_str()} pages"
							},
							{ text: theme.type.quiet },
						),
					],
				),
				Ui.progress_bar(
					match sample.export {
						Ready => Idle
						Running(done) => Determinate({ completed: done, total: Feedback.steps })
						Done => Determinate({ completed: Feedback.steps, total: Feedback.steps })
					},
					{ label: "Exported pages", size: theme.control.size, tint: theme.control.tint, width: Fill },
				),
			],
		)
	}

	## A popover explains, a sheet asks for something, and an alert warns.
	questions : Theme, State.FeedbackSample, Bool -> Ui.View(State.Msg)
	questions = |theme, sample, enabled| {
		asks = |question| FeedbackChanged({ ..sample, asks: question, typed: "" })
		no_page = sample.pages.is_empty()
		Ui.vstack(
			{ align: Leading, spacing: theme.space.parts },
			[
				Ui.hstack(
					{},
					[
						Ui.popover(
							{
								label: "Pages of the document",
								background: theme.popover(),
								presentation: if (sample.asks == Details) Presented else Dismissed,
								on_dismiss: Handled(if (sample.asks == Details) FeedbackChanged({ ..sample, asks: Nothing }) else FeedbackChanged(sample)),
								content: || Ui.vstack({ padding: All(16), align: Leading }, [Ui.text(if (sample.pages.is_empty()) "No pages" else Str.join_with(sample.pages, "\n"), { ..theme.type.body, overflow: Wrap })]),
							},
							Ui.button("Show Pages", { bezel: theme.control.button, size: theme.control.size, on_press: FeedbackChanged({ ..sample, asks: if (sample.asks == Details) Nothing else Details }), enabled }),
						),
						Ui.button("New Page…", { bezel: theme.control.button, size: theme.control.size, on_press: FeedbackOpenNewPage, enabled }),
						Ui.button("Delete All Pages…", { bezel: theme.control.button, role: Destructive, size: theme.control.size, on_press: asks(Delete), enabled: enabled and !no_page }),
						Ui.status_text(sample.said, { text: theme.type.quiet }),
					],
				),
				new_page(theme, sample),
				Ui.alert(
					"Delete all pages?",
					{
						presentation: if (sample.asks == Delete) Presented else Dismissed,
						detail: "You can’t undo this.",
						style: Warning,
						buttons: [
							{ title: "Delete", role: Destructive, on_press: FeedbackChanged({ ..sample, asks: Nothing, pages: [], said: "Deleted all pages" }) },
							{ title: "Cancel", role: Cancel, on_press: asks(Nothing) },
						],
					},
				),
			],
		)
	}

	## Return in the field adds the page, as the button does. The field has the focus
	## when the sheet opens.
	new_page : Theme, State.FeedbackSample -> Ui.View(State.Msg)
	new_page = |theme, sample| {
		close = FeedbackChanged({ ..sample, asks: Nothing })
		Ui.sheet(
			{ label: "New Page", presentation: if (sample.asks == NewPage) Presented else Dismissed, on_cancel: Handled(close) },
			Ui.form(
				{ on_submit: Handled(FeedbackAddPage), padding: All(20), spacing: 16, align: Fill, width: Fixed(340) },
				[
					Ui.vstack(
						{ spacing: 6, align: Fill, width: Fill },
						[
							Samples.label(theme, "Page title"),
							Samples.field_on_ground(theme, |border| Ui.text_field(sample.typed, { label: "Page title", size: theme.control.size, border, tint: theme.control.tint, focus_name: Named("page-title"), on_input: |typed| FeedbackChanged({ ..sample, typed }), width: Fill })),
						],
					),
					Ui.hstack(
						{ width: Fill },
						[
							Ui.spacer(),
							Ui.button("Cancel", { role: Cancel, bezel: theme.control.button, size: theme.control.size, on_press: close }),
							Ui.submit_button("Add Page", { bezel: theme.control.main, tint: theme.control.bezel, size: theme.control.size, enabled: !sample.typed.trim().is_empty() }),
						],
					),
				],
			),
		)
	}

	## The page that the sheet names, after the others. A blank title adds none.
	with_page : State.FeedbackSample -> State.FeedbackSample
	with_page = |held| {
		title = held.typed.trim()
		if (title.is_empty()) held else { ..held, asks: Nothing, pages: held.pages.append(title), said: "Added “${title}”" }
	}

	is_under_way : State.ExportState -> Bool
	is_under_way = |export| match export {
		Running(_) => Bool.True
		_ => Bool.False
	}

	## One page more, unless the export was stopped.
	further : State.ExportState -> State.ExportState
	further = |export| match export {
		Running(done) => if (done + 1 >= Feedback.steps) Done else Running(done + 1)
		other => other
	}
}
