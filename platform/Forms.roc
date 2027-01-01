import FormsChoice
import FormsDateRange
import FormsHistory
import FormsMask
import FormsValidation
import Signals exposing [Elem, Handler, HandlerOf, Signal]
import SignalsUi
import time.ClockTime
import time.GregorianDate

## Pure form logic and native `SignalsUi` form controls: applicative
## validation, input masks, inclusive date ranges, ranked option lookup,
## bounded undo/redo history, token fields, and multi-step wizards.
##
## Dates use `roc-time`'s `GregorianDate` directly. Build whole-form checks
## with Roc's record builder (`{ name: ..., email: ... }.Forms.Check`) so every
## `FieldError` is collected in field order.
Forms := [].{

	## Identifies a form field for validation errors and focus routing.
	FieldRef : FormsValidation.FieldRef

	## Machine-readable category for a field validation failure.
	ValidationCode : FormsValidation.ValidationCode

	## One validation error associated with a field and focus target.
	FieldError : FormsValidation.FieldError

	## When a form reveals field validation errors to the user.
	ValidationMode : FormsValidation.ValidationMode

	## Interaction state used by [visible_feedback].
	FormMeta : FormsValidation.FormMeta

	## Message banner state for a single field.
	Feedback : FormsValidation.Feedback

	## Applicative check collecting all [FieldError]s in field order via `map2`.
	Check(a) : FormsValidation.Check(a)

	## An empty [FormMeta] before any interaction or submission.
	empty_meta : FormMeta
	empty_meta = FormsValidation.empty_meta

	## Require a selection from a choice control.
	required_selection : FieldRef, [NoSelection, Selected(k)] -> Check(k)
	required_selection = FormsValidation.required_selection

	## Apply `check` only when a value is `Present`.
	optional : (a -> Check(b)), [Absent, Present(a)] -> Check([Absent, Present(b)])
	optional = FormsValidation.optional

	## Return the feedback banner for `field` according to `mode` and `meta`.
	visible_feedback : FormMeta, { mode : ValidationMode, check : Check(a), field : Str } -> Feedback
	visible_feedback = FormsValidation.visible_feedback

	## State needed to validate and advance one step of a multi-step wizard.
	WizardStep(a) : FormsValidation.WizardStep(a)

	## Outcome of attempting to leave the active wizard step.
	WizardDecision(a) : FormsValidation.WizardDecision(a)

	## Validation status reported by a [WizardPage].
	StepStatus : FormsValidation.StepStatus

	## Validate the active wizard step and decide whether to block, advance, or finish.
	wizard_next_step : WizardStep(a) -> WizardDecision(a)
	wizard_next_step = FormsValidation.wizard_next_step

	## Clamp a wizard step index to `[0, total - 1]` (or `0` when `total == 0`).
	wizard_clamp_step : U64, U64 -> U64
	wizard_clamp_step = FormsValidation.wizard_clamp_step

	## Return the previous wizard step, never going below `0` or past `total - 1`.
	wizard_prev_step : U64, U64 -> U64
	wizard_prev_step = FormsValidation.wizard_prev_step

	## Format the wizard progress label (for example `"Step 1 of 2"`).
	wizard_step_label : U64, U64 -> Str
	wizard_step_label = FormsValidation.wizard_step_label

	## Return the focus target of the first error (falling back to `field`), if any.
	wizard_first_focus : List(FieldError) -> [NoFocus, FocusField(Str)]
	wizard_first_focus = FormsValidation.wizard_first_focus

	## Decide how to respond to Continue or Finish from a page's [StepStatus].
	wizard_decision_from_step : U64, U64, StepStatus -> WizardDecision({})
	wizard_decision_from_step = FormsValidation.wizard_decision_from_step

	## Compiled representation of a validated input mask pattern.
	MaskPattern : FormsMask.MaskPattern

	## Why [compile_mask] rejected a pattern string.
	MaskError : FormsMask.MaskError

	## Whether a mask edit was triggered by typing or deleting.
	MaskAction : FormsMask.MaskAction

	## Masked output text, clamped scalar caret offset, and completion state.
	MaskResult : FormsMask.MaskResult

	## Input for [apply_mask].
	ApplyInput : FormsMask.ApplyInput

	## Edit context for [reconcile_mask_edit].
	MaskEdit : FormsMask.MaskEdit

	## Compile a mask pattern string into a reusable [MaskPattern].
	compile_mask : Str -> Try(MaskPattern, MaskError)
	compile_mask = FormsMask.compile_mask

	## Format input text against a compiled [MaskPattern].
	apply_mask : MaskPattern, ApplyInput -> MaskResult
	apply_mask = FormsMask.apply_mask

	## Reconcile a user edit against a compiled [MaskPattern], keeping `caret` clamped.
	reconcile_mask_edit : MaskPattern, MaskEdit -> MaskResult
	reconcile_mask_edit = FormsMask.reconcile_mask_edit

	## Infer whether an edit between `previous` and `next` deleted or typed text.
	infer_mask_action : Str, Str -> MaskAction
	infer_mask_action = FormsMask.infer_mask_action

	## Whether applying a mask changed the edited text sent by the editor.
	mask_edit_changed : Str, MaskResult -> Bool
	mask_edit_changed = FormsMask.mask_edit_changed

	## Check whether text matches every literal and slot token of `pattern`.
	matches_mask : MaskPattern, Str -> Bool
	matches_mask = FormsMask.matches_mask

	## Count the Unicode scalar values in `text`.
	scalar_len : Str -> U64
	scalar_len = FormsMask.scalar_len

	## Preset mask for US 10-digit phone numbers: `(###) ###-####`.
	mask_phone_us : MaskPattern
	mask_phone_us = FormsMask.mask_phone_us

	## Preset mask for ISO calendar dates: `####-##-##`.
	mask_date_iso : MaskPattern
	mask_date_iso = FormsMask.mask_date_iso

	## Preset mask for US ZIP+4 postal codes: `#####-####`.
	mask_postal_us : MaskPattern
	mask_postal_us = FormsMask.mask_postal_us

	## Preset mask for 24-hour times: `##:##`.
	mask_time_24h : MaskPattern
	mask_time_24h = FormsMask.mask_time_24h

	## Two dates with `start` on or before `end`, both included.
	DateRange : FormsDateRange.DateRange

	## Named calendar presets resolved against a supplied `today` date.
	DateRangePreset : FormsDateRange.DateRangePreset

	## Why [parse_date_range] rejected an input string.
	DateRangeParseError : FormsDateRange.ParseError

	## Default presets shown by [date_range_field].
	default_presets : List(DateRangePreset)
	default_presets = FormsDateRange.default_presets

	## Stable unique key for a [DateRangePreset], suitable for choice controls.
	preset_key : DateRangePreset -> Str
	preset_key = FormsDateRange.preset_key

	## Human-readable label for a [DateRangePreset].
	preset_label : DateRangePreset -> Str
	preset_label = FormsDateRange.preset_label

	## Construct a [DateRange] ordered so `start <= end`.
	from_bounds : GregorianDate, GregorianDate -> DateRange
	from_bounds = FormsDateRange.from_bounds

	## Replace the start date. If it passes `end`, both ends become `next_start`.
	set_start : DateRange, GregorianDate -> DateRange
	set_start = FormsDateRange.set_start

	## Replace the end date. If it precedes `start`, both ends become `next_end`.
	set_end : DateRange, GregorianDate -> DateRange
	set_end = FormsDateRange.set_end

	## Resolve the preset in `presets` whose [preset_key] equals `key`.
	resolve_preset_by_key : List(DateRangePreset), Str, GregorianDate -> Try(DateRange, [UnknownPreset])
	resolve_preset_by_key = FormsDateRange.resolve_preset_by_key

	## Return the [preset_key] of the first preset matching `range` for `today`,
	## or `""` when `range` does not match any listed preset.
	matching_preset_key : List(DateRangePreset), DateRange, GregorianDate -> Str
	matching_preset_key = FormsDateRange.matching_preset_key

	## Count the inclusive number of calendar days in `range` (always at least 1).
	days : DateRange -> U64
	days = FormsDateRange.days

	## Format a [DateRange] as canonical ISO text (`YYYY-MM-DD..YYYY-MM-DD`).
	to_text : DateRange -> Str
	to_text = FormsDateRange.to_text

	## Resolve a [DateRangePreset] relative to `today`.
	resolve_preset : DateRangePreset, GregorianDate -> DateRange
	resolve_preset = FormsDateRange.resolve_preset

	## Parse a date range written as `start..end` or `start to end`.
	parse_date_range : Str -> Try(DateRange, DateRangeParseError)
	parse_date_range = FormsDateRange.parse_date_range

	## One selectable option with a typed key, visible label, and optional search keywords.
	LookupOption(k) : FormsChoice.LookupOption(k)

	## Query parameters for [filter_options].
	FilterQuery : FormsChoice.FilterQuery

	## Parameters for [resolve_pasted_tags].
	PasteTagsInput : FormsChoice.PasteTagsInput

	## Parameters for [merge_tokens].
	MergeTokensInput : FormsChoice.MergeTokensInput

	## Options folded once for matching, suitable for a worker job to keep as state.
	Ranked(k) : FormsChoice.Ranked(k)

	## Score `candidate` against `query` using case-insensitive (ASCII) subsequence matching.
	fuzzy_score : Str, Str -> [NoMatch, Score(U64)]
	fuzzy_score = FormsChoice.fuzzy_score

	## Fold each option's label and keywords once for repeated queries.
	prepare_options : List(LookupOption(k)) -> Ranked(k)
	prepare_options = FormsChoice.prepare_options

	## Return up to `limit` best matches in descending score order.
	filter_options : Ranked(k), FilterQuery -> List(LookupOption(k))
	filter_options = FormsChoice.filter_options

	## Split, trim, deduplicate, and cap pasted tag text.
	resolve_pasted_tags : PasteTagsInput -> List(Str)
	resolve_pasted_tags = FormsChoice.resolve_pasted_tags

	## Keep existing valid tokens in order, append unique trimmed tokens, and
	## stop as soon as `max_tokens` is reached.
	merge_tokens : MergeTokensInput -> List(Str)
	merge_tokens = FormsChoice.merge_tokens

	## Configuration for creating a new [UndoStack].
	UndoConfig : FormsHistory.UndoConfig

	## Label describing the next undo action, if any.
	UndoLabel : FormsHistory.UndoLabel

	## Label describing the next redo action, if any.
	RedoLabel : FormsHistory.RedoLabel

	## Bounded undo/redo history capped at `max_depth` (default `100`, clamped `>= 1`).
	UndoStack(s) : FormsHistory.UndoStack(s)

	# --- Native SignalsUi form controls ---

	## Props for [masked_text_field].
	MaskedTextFieldProps(ctx) := {
		label : Str,
		pattern : MaskPattern,
		on_change : HandlerOf(ctx, Str),
		placeholder : Str ?? "",
		label_placement : SignalsUi.LabelPlacement ?? Hidden,
		focus_name : SignalsUi.FocusName(ctx) ?? Unnamed,
		enabled : Signal(ctx, Bool) ?? Signals.const(Bool.True),
		bezel : [Square, Rounded] ?? Square,
		border : SignalsUi.FieldBorder ?? Bezel,
		tint : SignalsUi.Tint ?? Standard,
		substitutions : SignalsUi.Substitutions ?? Off,
		size : SignalsUi.ControlSize ?? Regular,
		width : SignalsUi.Length ?? AtLeast(220),
		height : SignalsUi.Length ?? Auto,
		squeeze : SignalsUi.Squeeze ?? Standard,
	}

	## A single-line text field formatted by `props.pattern` using `SignalsUi.caret_field`.
	##
	## Input-method composition (marked text) is left untouched by the host until
	## commit. Local caret state keeps the insertion point aligned after each
	## mask rewrite without changing the caller's `Signal(ctx, Str)`.
	masked_text_field : Signal(ctx, Str), MaskedTextFieldProps(ctx) -> Elem(ctx)
	masked_text_field = |value, props|
		Signals.state(
			SignalsUi.caret_at(0),
			|selection| {
				current_value = value.lift()
				text_state = current_value.map2(selection.signal(), |text, sel| SignalsUi.TextState.{ text, selection: sel })
				update_selection = selection.set_value_by(
					current_value,
					|_, previous, incoming| {
						result = reconcile_text_state(props.pattern, previous, incoming)
						SignalsUi.caret_at(result.caret)
					},
				)
				update_value = props.on_change.lift().from_payload_by(
					current_value,
					|previous, incoming| (reconcile_text_state(props.pattern, previous, incoming)).text,
				)
				SignalsUi.caret_field(
					text_state,
					{
						label: Signals.const(props.label),
						label_placement: props.label_placement,
						on_edit: update_selection.also(update_value),
						on_select: selection.set_value(|_, range| range),
						focus_name: lift_focus_name(props.focus_name),
						placeholder: Signals.const(props.placeholder),
						enabled: props.enabled.lift(),
						bezel: props.bezel,
						border: props.border,
						tint: props.tint,
						substitutions: props.substitutions,
						size: props.size,
						width: props.width,
						height: props.height,
						squeeze: props.squeeze,
					},
				)
			},
		)

	## Props for [date_range_field].
	##
	## Pass `today` explicitly because pure builders have no ambient wall clock.
	DateRangeFieldProps(ctx) := {
		label : Str,
		range : Signal(ctx, DateRange),
		today : Signal(ctx, GregorianDate),
		presets : List(DateRangePreset) ?? default_presets,
		on_change : HandlerOf(ctx, DateRange),
		style : SignalsUi.DatePickerStyle ?? FieldAndStepper,
		enabled : Signal(ctx, Bool) ?? Signals.const(Bool.True),
		border : SignalsUi.FieldBorder ?? Bezel,
		size : SignalsUi.ControlSize ?? Regular,
	}

	## Two `SignalsUi.date_picker` controls with an optional presets pull-down.
	##
	## When either endpoint passes the other, both become the chosen date so
	## `start <= end` always holds. The presets list is built once as a constant
	## signal so range changes never rebuild its menu.
	date_range_field : DateRangeFieldProps(ctx) -> Elem(ctx)
	date_range_field = |props| {
		on_start = props.on_change.from_payload_by(props.range, |current, chosen| set_start(current, chosen))
		on_end = props.on_change.from_payload_by(props.range, |current, chosen| set_end(current, chosen))
		start_picker = SignalsUi.date_picker(
			props.range.map(|r| r.start),
			{
				label: Signals.const("${props.label} start"),
				on_change: on_start,
				style: props.style,
				enabled: props.enabled,
				border: props.border,
				size: props.size,
			},
		)
		end_picker = SignalsUi.date_picker(
			props.range.map(|r| r.end),
			{
				label: Signals.const("${props.label} end"),
				on_change: on_end,
				style: props.style,
				enabled: props.enabled,
				border: props.border,
				size: props.size,
			},
		)
		preset_controls = if props.presets.is_empty() {
			[]
		} else {
			preset_choices = Signals.const(props.presets.map(|p| { key: preset_key(p), label: preset_label(p) }))
			selected_preset = props.range.map2(props.today, |r, today| matching_preset_key(props.presets, r, today))
			on_preset = props.on_change.from_payload_by(
				props.range.map2(props.today, |r, today| (r, today)),
				|(current, today), key| resolve_preset_by_key(props.presets, key, today) ?? current,
			)
			[
				SignalsUi.dropdown(
					selected_preset,
					{
						label: Signals.const("${props.label} presets"),
						choices: preset_choices,
						on_change: on_preset,
						enabled: props.enabled,
						size: props.size,
					},
				),
			]
		}
		SignalsUi.hstack(
			{ spacing: 8, align: Center },
			[
				start_picker,
				SignalsUi.text(Signals.const("to"), { color: SecondaryLabel }),
				end_picker,
			].concat(preset_controls),
		)
	}

	## Props for [date_time_field].
	DateTimeFieldProps(ctx) := {
		label : Str,
		date : Signal(ctx, GregorianDate),
		time : Signal(ctx, ClockTime),
		on_date : HandlerOf(ctx, GregorianDate),
		on_time : HandlerOf(ctx, ClockTime),
		precision : [Minutes, Seconds] ?? Minutes,
		date_style : SignalsUi.DatePickerStyle ?? FieldAndStepper,
		time_style : [FieldAndStepper, Field, Clock] ?? FieldAndStepper,
		enabled : Signal(ctx, Bool) ?? Signals.const(Bool.True),
		border : SignalsUi.FieldBorder ?? Bezel,
		size : SignalsUi.ControlSize ?? Regular,
	}

	## Pairs a `SignalsUi.date_picker` and `SignalsUi.time_picker` side by side.
	## Choosing a date fires only `on_date`, and choosing a time fires only `on_time`.
	date_time_field : DateTimeFieldProps(ctx) -> Elem(ctx)
	date_time_field = |props|
		SignalsUi.hstack(
			{ spacing: 8, align: Center },
			[
				SignalsUi.date_picker(
					props.date,
					{
						label: Signals.const(props.label),
						on_change: props.on_date,
						style: props.date_style,
						enabled: props.enabled,
						border: props.border,
						size: props.size,
					},
				),
				SignalsUi.time_picker(
					props.time,
					{
						label: Signals.const("${props.label} time"),
						on_change: props.on_time,
						precision: props.precision,
						style: props.time_style,
						enabled: props.enabled,
						border: props.border,
						size: props.size,
					},
				),
			],
		)

	## Props for [token_field].
	##
	## `suggestions` are attached when `on_typing` is `Handled(...)`, because
	## `SignalsUi.token_field` requires both together.
	TokenFieldProps(ctx) := {
		label : Str,
		tokens : Signal(ctx, List(Str)),
		suggestions : Signal(ctx, List(Str)) ?? Signals.const([]),
		max_tokens : U64 ?? 20,
		on_change : HandlerOf(ctx, List(Str)),
		on_typing : [Ignored, Handled(HandlerOf(ctx, Str))] ?? Ignored,
		label_placement : SignalsUi.LabelPlacement ?? Hidden,
		focus_name : SignalsUi.FocusName(ctx) ?? Unnamed,
		style : SignalsUi.TokenStyle ?? Standard,
		placeholder : Str ?? "",
		enabled : Signal(ctx, Bool) ?? Signals.const(Bool.True),
		border : SignalsUi.FieldBorder ?? Bezel,
		tint : SignalsUi.Tint ?? Standard,
		substitutions : SignalsUi.Substitutions ?? Automatic,
		size : SignalsUi.ControlSize ?? Regular,
		width : SignalsUi.Length ?? FillAtLeast(220),
		squeeze : SignalsUi.Squeeze ?? Standard,
	}

	## Native `SignalsUi.token_field` that trims tokens, splits pasted delimiters,
	## drops empty entries and ASCII case-insensitive duplicates, and stops at
	## `max_tokens`.
	token_field : TokenFieldProps(ctx) -> Elem(ctx)
	token_field = |props| {
		cleaned_on_change = props.on_change.from_payload_by(
			Signals.const({}),
			|_, requested| merge_tokens({ existing: [], incoming: requested, max_tokens: props.max_tokens }),
		)
		completions = match props.on_typing {
			Ignored => NoCompletions
			Handled(handler) => Completing({ matches: props.suggestions, on_typing: handler })
		}
		SignalsUi.token_field(
			props.tokens,
			{
				label: Signals.const(props.label),
				label_placement: props.label_placement,
				focus_name: props.focus_name,
				on_change: cleaned_on_change,
				completions,
				style: props.style,
				placeholder: Signals.const(props.placeholder),
				enabled: props.enabled,
				border: props.border,
				tint: props.tint,
				substitutions: props.substitutions,
				size: props.size,
				width: props.width,
				squeeze: props.squeeze,
			},
		)
	}

	## One step of a [wizard].
	WizardPage(ctx) := {
		title : Str,
		can_advance : Signal(ctx, StepStatus),
		body : Elem(ctx),
	}

	## Props for [wizard].
	WizardProps(ctx) := {
		step : Signal(ctx, U64),
		pages : List(WizardPage(ctx)),
		on_step : HandlerOf(ctx, U64),
		on_finish : Handler(ctx),
		on_cancel : [NoCancel, Cancel(Handler(ctx))] ?? NoCancel,
		on_blocked : [Ignored, Handled(HandlerOf(ctx, List(FieldError)))] ?? Ignored,
	}

	## Multi-step form wizard backed by `Signals.switch` so inactive pages have
	## no mounted views and their `can_advance` signals are not evaluated.
	##
	## Shows the active page title, `"Step N of M"`, optional error messages
	## when Continue is blocked, and Go Back / Continue or Finish buttons. On a
	## blocked Continue, requests focus on the first error's focus target.
	wizard : WizardProps(ctx) -> Elem(ctx)
	wizard = |props| {
		total = props.pages.len()
		if total == 0 {
			return SignalsUi.empty()
		}
		page_indices = indices_up_to(total)
		clamped_step = props.step.map(|idx| wizard_clamp_step(idx, total))
		Signals.switch(
			clamped_step,
			page_indices,
			|active_idx| {
				page = props.pages.get(active_idx) ?? crash "Forms.wizard: page index invariant"
				is_last = active_idx + 1 >= total
				step_label = wizard_step_label(active_idx, total)
				footer = Signals.state(
					WizardLocalState.({ blocked: NotBlocked, focus: WizardFocusRequest.({ seq: 0, target: "" }) }),
					|local| {
						status_sig = page.can_advance.lift()
						focus_watcher = Signals.watch(
							local.signal().map(|state| state.focus),
							|focus_request| if (focus_request.target.is_empty()) [] else [Signals.command(Focus(focus_request.target))],
							Signals.ignore({}),
						)
						error_text = local.signal().map(
							|state| match state.blocked {
								NotBlocked => ""
								BlockedErrors(errors) => Str.join_with(errors.map(|error| error.message), "\n")
							},
						)
						error_view = Signals.when(
							error_text.map(|t| !t.is_empty()),
							|| SignalsUi.text(error_text, { color: Red, overflow: Wrap }),
							|| SignalsUi.empty(),
						)
						back_button = SignalsUi.button(
							Signals.const("Go Back"),
							{
								enabled: Signals.const(active_idx > 0),
								on_press: props.on_step.lift().from_payload_by(
									Signals.const({}),
									|_, _| wizard_prev_step(active_idx, total),
								),
							},
						)
						cancel_buttons = match props.on_cancel {
							NoCancel => []
							Cancel(on_cancel) => [
								SignalsUi.button(
									Signals.const("Cancel"),
									{
										role: Cancel,
										on_press: on_cancel.lift().from_payload_by(Signals.const({}), |_, _| ""),
									},
								),
							]
						}
						primary_button = if is_last {
							SignalsUi.button(
								Signals.const("Finish"),
								{
									role: Default,
									enabled: status_sig.map(|status| status == ValidStep),
									on_press: props.on_finish.lift().from_payload_by(Signals.const({}), |_, _| ""),
								},
							)
						} else {
							update_local = local.set_value_by(
								status_sig,
								|state, status, _| match wizard_decision_from_step(active_idx, total, status) {
									Advance(_) | Finish(_) => WizardLocalState.({ blocked: NotBlocked, focus: state.focus })
									Blocked({ errors, .. }) => {
										next_focus = match wizard_first_focus(errors) {
											NoFocus => state.focus
											FocusField(target) => WizardFocusRequest.({ seq: state.focus.seq + 1, target })
										}
										WizardLocalState.({ blocked: BlockedErrors(errors), focus: next_focus })
									}
								},
							)
							update_step = props.on_step.lift().from_payload_by(
								status_sig,
								|status, _| match wizard_decision_from_step(active_idx, total, status) {
									Advance({ next_step, .. }) => next_step
									Blocked({ step, .. }) => step
									Finish(_) => active_idx
								},
							)
							continue_handler = match props.on_blocked {
								Ignored => update_local.also(update_step)
								Handled(on_blocked) => {
									report_blocked = on_blocked.lift().from_payload_by(
										status_sig,
										|status, _| match wizard_decision_from_step(active_idx, total, status) {
											Blocked({ errors, .. }) => errors
											Advance(_) | Finish(_) => []
										},
									)
									update_local.also(update_step).also(report_blocked)
								}
							}
							SignalsUi.button(
								Signals.const("Continue"),
								{
									role: Default,
									on_press: continue_handler,
								},
							)
						}
						SignalsUi.vstack(
							{ spacing: 8, align: Fill },
							[
								focus_watcher,
								error_view,
								SignalsUi.hstack(
									{ spacing: 8, align: Center },
									cancel_buttons.concat([SignalsUi.spacer(), back_button, primary_button]),
								),
							],
						)
					},
				)
				SignalsUi.vstack(
					{ spacing: 16, align: Fill },
					[
						SignalsUi.vstack(
							{ spacing: 4, align: Leading },
							[
								SignalsUi.text(Signals.const(step_label), { style: Caption1, color: SecondaryLabel }),
								SignalsUi.text(Signals.const(page.title), { style: Title2 }),
							],
						),
						page.body,
						footer,
					],
				)
			},
		)
	}
}

WizardFocusRequest := { seq : U64, target : Str }.{
	is_eq : _
}

WizardLocalState := {
	blocked : [NotBlocked, BlockedErrors(List(FormsValidation.FieldError))],
	focus : WizardFocusRequest,
}

reconcile_text_state : FormsMask.MaskPattern, Str, SignalsUi.TextState -> FormsMask.MaskResult
reconcile_text_state = |pattern, previous, incoming| {
	caret = U64.max(incoming.selection.start, incoming.selection.end)
	FormsMask.reconcile_mask_edit(
		pattern,
		{
			pattern,
			previous,
			next: incoming.text,
			caret,
			action: FormsMask.infer_mask_action(previous, incoming.text),
		},
	)
}

lift_focus_name : SignalsUi.FocusName(ctx) -> SignalsUi.FocusName(Signals.In(ctx, s))
lift_focus_name = |focus_name| match focus_name {
	Unnamed => Unnamed
	Named(name) => Named(name.lift())
}

indices_up_to : U64 -> List(U64)
indices_up_to = |count| {
	var $out = List.with_capacity(count)
	var $i = 0.U64
	while $i < count {
		$out = $out.append($i)
		$i = $i + 1
	}
	$out
}

## Record-builder validation re-exported by Forms succeeds when every field is valid.
expect {
	checked = {
		name: Forms.Check.required({ field: "name", message: "Enter a name" }, "Ada"),
		email: Forms.Check.email({ field: "email", message: "Enter an email" }, "ada@example.com"),
	}.Forms.Check
	checked.to_try() == Ok({ name: "Ada", email: "ada@example.com" })
}

## Re-exported UndoStack records a push, marks dirty, and exposes its undo label.
expect {
	stack = Forms.UndoStack.new(0.U64, { max_depth: 2 }).push({ value: 1, label: "inc" })
	stack.current() == 1 and stack.is_dirty() and stack.undo_label() == Label("inc")
}

## All native form controls typecheck and compose inside a single Signals.state tree.
expect {
	phone_mask = Forms.compile_mask("#### ### ###") ?? crash "Forms expect: valid phone mask"
	today = GregorianDate.from_fields({ year: 2026, month: 5, day: 15 }) ?? crash "Forms expect: valid date"
	start_time = ClockTime.from_fields({ hour: 9, minute: 30, second: 0, microsecond: 0 }) ?? crash "Forms expect: valid time"
	initial_range = Forms.from_bounds(today, today)
	_elem = Signals.state(
		{ phone: "", range: initial_range, date: today, time: start_time, tags: ["roc"], step: 0.U64 },
		|st| {
			s = st.signal()
			SignalsUi.vstack(
				{},
				[
					Forms.masked_text_field(
						s.map(|m| m.phone),
						{
							label: "Phone",
							pattern: phone_mask,
							on_change: st.set_value(|m, phone| { ..m, phone }),
						},
					),
					Forms.date_range_field({
						label: "Period",
						range: s.map(|m| m.range),
						today: Signals.const(today),
						on_change: st.set_value(|m, range| { ..m, range }),
					}),
					Forms.date_time_field({
						label: "When",
						date: s.map(|m| m.date),
						time: s.map(|m| m.time),
						on_date: st.set_value(|m, date| { ..m, date }),
						on_time: st.set_value(|m, time| { ..m, time }),
					}),
					Forms.token_field({
						label: "Tags",
						tokens: s.map(|m| m.tags),
						on_change: st.set_value(|m, tags| { ..m, tags }),
					}),
					Forms.wizard({
						step: s.map(|m| m.step),
						pages: [
							{
								title: "Account",
								can_advance: s.map(|m| if (m.phone.is_empty()) InvalidStep([FormsValidation.FieldError.({ field: "phone", focus: "phone", code: Required, message: "Enter phone" })]) else ValidStep),
								body: SignalsUi.empty(),
							},
							{
								title: "Confirm",
								can_advance: Signals.const(ValidStep),
								body: SignalsUi.empty(),
							},
						],
						on_step: st.set_value(|m, step| { ..m, step }),
						on_finish: st.update(|m| m),
					}),
				],
			)
		},
	)
	initial_range.start == today and initial_range.end == today
}
