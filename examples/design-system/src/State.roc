import logic.Catalog
import logic.Palette
import logic.Tokens as TokenRows
import pf.Clipboard
import pf.Look
import pf.SystemFacts
import time.ClockTime
import time.GregorianDate
import Theme

## What the gallery remembers while it runs. The project of Inputs is here too,
## because a person who comes back from another category wants to go on with it.
## The samples of the others start afresh when their category is shown again.
State := [].{

	## What a row of the table of tokens draws.
	LookKind : [Fill(Look.Color), Style(Look.TextStyle)]

	Token : TokenRows.Row(LookKind)

	## The size limits of the window to try, by name.
	Limits : [Compact, Standard, AnySize]

	## The look of the window to try.
	Preview : { background : Look.WindowBackground, title_bar : Look.WindowTitleBar, limits : Limits }

	usual_preview : Preview
	usual_preview = { background: Opaque, title_bar: Standard, limits: AnySize }

	## The details of a project, which Inputs asks for.
	Project : {
		name : Str,
		client : Str,
		password : Str,
		font : Str,
		tags : List(Str),
		typing : Str,
		notes : Str,
		day : GregorianDate,
		time : ClockTime,
	}

	## The first day that a project can start.
	launch : GregorianDate
	launch = GregorianDate.parse("2027-05-03") ?? crash "A day in the calendar."

	new_project : Project
	new_project = { name: "Harbour", client: "", password: "", font: "SF Pro", tags: ["Poster"], typing: "", notes: "", day: State.launch, time: ClockTime.parse("09:30:00") ?? crash "A time of day." }

	ButtonsSample : { did : Str, is_help_open : Bool, span : Str, volume : I64 }

	initial_buttons : ButtonsSample
	initial_buttons = { did: "Nothing yet", is_help_open: Bool.False, span: "Week", volume: 60 }

	SelectionSample : {
		grid : Bool,
		guides : Bool,
		rulers : Bool,
		snaps : Bool,
		align : Str,
		view : Str,
		unit : Str,
		opacity : I64,
		zoom : I64,
		copies : I64,
		stars : I64,
		proof : Bool,
		paper : Str,
		tray : Str,
	}

	initial_selection : SelectionSample
	initial_selection = { grid: Bool.True, guides: Bool.False, rulers: Bool.False, snaps: Bool.True, align: "Leading", view: "Canvas", unit: "Points", opacity: 80, zoom: 100, copies: 2, stars: 4, proof: Bool.True, paper: "A4", tray: "Upper tray" }

	LayoutSample : { is_open : Bool, page : Str, is_landscape : Bool, has_bleed : Bool, part : Str, remark : Str }

	initial_layout : LayoutSample
	initial_layout = { is_open: Bool.False, page: "Page", is_landscape: Bool.False, has_bleed: Bool.True, part: "Contents", remark: "Move the harbour map to the middle, where the staples are." }

	ExportState : [Ready, Running(U64), Done]

	FeedbackAsk : [Nothing, Details, NewPage, Delete]

	FeedbackSample : { export : ExportState, asks : FeedbackAsk, typed : Str, pages : List(Str), said : Str }

	initial_feedback : FeedbackSample
	initial_feedback = { export: Ready, asks: Nothing, typed: "", pages: ["Cover", "Contents", "Harbour map"], said: "" }

	ControlsTree : { closed : List(Catalog.Category), chosen : Str }

	initial_tree : ControlsTree
	initial_tree = { closed: [], chosen: "" }

	TokenSizeSample : { name : Str, unit : Str, is_shared : Bool, done : U64 }

	initial_token_sizes : TokenSizeSample
	initial_token_sizes = { name: "Harbour", unit: "Points", is_shared: Bool.True, done: 3 }

	Chosen : [One(U64), NotOne]

	PaletteLayout : [AsList, AsTiles]

	MoveWay : [Up, Down]

	HistoryWay : [Undo, Redo]

	Model : {
		category : Catalog.Category,
		search : Str,
		are_samples_on : Bool,
		scheme : Look.WindowScheme,
		theme : Theme.Name,
		facts : SystemFacts,
		token_rows : List({ key : U64, row : Token }),
		token_search : Str,
		token_sort : Look.ColumnSort,
		selected_token : Chosen,
		token_sizes : TokenSizeSample,
		colors : Palette.Colors,
		other_lines : List(Str),
		history : Palette.History,
		selected_color : Chosen,
		palette_layout : PaletteLayout,
		palette_order : U64,
		palette_answer : Str,
		palette_lifted : [None, Lifted(U64)],
		palette_menu_asked : U64,
		palette_menu_target : Chosen,
		controls_tree : ControlsTree,
		said : Str,
		project : Project,
		preview : Preview,
		saved_preview : Preview,
		is_preview_open : Bool,
		preview_state : Look.WindowState,
		buttons : ButtonsSample,
		selection : SelectionSample,
		layout_sample : LayoutSample,
		feedback : FeedbackSample,
		export_seq : U64,
		settle_seq : U64,
	}

	Msg : [
		Quit,
		ShowCategory(Catalog.Category),
		SearchChanged(Str),
		SearchSubmitted,
		SamplesToggled(Bool),
		ThemeChanged(Theme.Name),
		SchemeChanged(Look.WindowScheme),
		FactsChanged(Try(SystemFacts.Change, [Refused])),
		Copied(Str, Try({}, Clipboard.CopyError)),
		# Appearance
		PreviewChanged(Preview),
		PreviewSave,
		PreviewRevert,
		PreviewReset,
		PreviewOpen(Bool),
		PreviewStateChanged(Look.WindowState),
		# Buttons
		ButtonsChanged(ButtonsSample),
		# Selection
		SelectionChanged(SelectionSample),
		# Inputs
		ProjectChanged(Project),
		# Collections / Palette
		PaletteLayoutChanged(PaletteLayout),
		PaletteAdd(Chosen),
		PaletteRename(Chosen, Str),
		PaletteRecolour(Chosen, U32),
		PaletteDelete(Chosen),
		PaletteCopy(Chosen),
		PaletteMoveBy(Chosen, MoveWay),
		PaletteSelect(Chosen),
		PaletteGesture(Look.AskedGesture),
		PaletteHistory(HistoryWay),
		ColorSettled(U64),
		ControlsTreeChanged(ControlsTree),
		ControlsActivate(Catalog.Category),
		# Layout
		LayoutChanged(LayoutSample),
		# Feedback
		FeedbackChanged(FeedbackSample),
		FeedbackStartExport,
		FeedbackStopExport,
		FeedbackExportTick(U64),
		FeedbackOpenNewPage,
		FeedbackAddPage,
		# Tokens
		TokenSearchChanged(Str),
		TokenSortChanged(Look.ColumnSort),
		TokenSelected(Chosen),
		TokenCopy(Chosen),
		TokenSizesChanged(TokenSizeSample),
	]

	## Show another category. What was said about the last one is over, and
	## category-local samples start afresh.
	show : Model, Catalog.Category -> Model
	show = |model, category|
		if model.category == category {
			{ ..model, said: "" }
		} else {
			{
				..model,
				category,
				said: "",
				buttons: State.initial_buttons,
				selection: State.initial_selection,
				layout_sample: State.initial_layout,
				feedback: State.initial_feedback,
				controls_tree: State.initial_tree,
				token_sizes: State.initial_token_sizes,
				selected_color: model.selected_color,
				palette_menu_asked: 0,
				palette_menu_target: NotOne,
				palette_lifted: None,
			}
		}

	limits_word : Limits -> Str
	limits_word = |limits| match limits {
		Compact => "compact"
		Standard => "standard"
		AnySize => "any"
	}

	limits_from : Str -> Try(Limits, [UnknownLimits(Str)])
	limits_from = |word| match word {
		"compact" => Ok(Compact)
		"standard" => Ok(Standard)
		"any" => Ok(AnySize)
		_ => Err(UnknownLimits(word))
	}

	## The look in three words, for the storage of the app.
	preview_to_text : Preview -> Str
	preview_to_text = |{ background, title_bar, limits }| Str.join_with([Look.encode_window_background(background), Look.encode_window_title_bar(title_bar), State.limits_word(limits)], " ")

	## A word that this version doesn't know gives the usual choice.
	preview_from_text : Str -> Preview
	preview_from_text = |text| match text.split_on(" ") {
		[background, title_bar, limits] => {
			background: Look.decode_window_background(background) ?? State.usual_preview.background,
			title_bar: Look.decode_window_title_bar(title_bar) ?? State.usual_preview.title_bar,
			limits: State.limits_from(limits) ?? State.usual_preview.limits,
		}
		_ => State.usual_preview
	}
}

## A look comes back as it was saved, and a word from another version gives the
## usual choice for its part alone.
expect {
	look = { background: Material(Sidebar), title_bar: OverContent, limits: Compact }
	State.preview_from_text(State.preview_to_text(look)) == look
		and State.preview_from_text("glass over-content compact") == { ..look, background: Opaque }
		and State.preview_from_text("") == State.usual_preview
}
