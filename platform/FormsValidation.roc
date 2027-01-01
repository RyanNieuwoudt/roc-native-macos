import time.GregorianDate

## Pure form validation, feedback visibility, and multi-step wizard decisions.
##
## Build checks for individual fields with `Check.*` and combine them with
## Roc's record builder (`{ name: ..., email: ... }.Forms.Check`) or
## `Check.map2` so every `FieldError` is collected in field order.
FormsValidation := [].{

	## Identifies a form field for validation errors and focus routing.
	##
	## When `focus` is empty, `field` is used. When `message` is empty, the
	## check supplies a short default message.
	FieldRef := { field : Str, focus : Str ?? "", message : Str ?? "" }.{
		is_eq : _
	}

	## Machine-readable category for a field validation failure.
	ValidationCode : [Required, MinLen, MaxLen, InvalidEmail, InvalidFormat, OutOfRange, MissingSelection, Custom(Str)]

	## One validation error associated with a field and focus target.
	FieldError := { field : Str, focus : Str, code : ValidationCode, message : Str }.{
		is_eq : _
	}

	## When a form reveals field validation errors to the user.
	ValidationMode : [OnSubmit, OnBlur, OnChange]

	## Interaction state used by [visible_feedback] to decide whether to show an error.
	FormMeta := { touched : Set(Str), blurred : Set(Str), submitted : [NotSubmitted, Submitted] }.{
		is_eq : _
	}

	## Message banner state for a single field.
	Feedback : [Clear, Info(Str), Warning(Str), Invalid(Str), Success(Str)]

	## An empty [FormMeta] before any field interaction or submission.
	empty_meta : FormMeta
	empty_meta = FormMeta.({ touched: Set.empty(), blurred: Set.empty(), submitted: NotSubmitted })

	## Applicative validation result that collects all [FieldError]s in field order via [Check.map2].
	Check(a) := [Valid(a), Invalid(List(FieldError))].{
		is_eq : _

		## Transform a valid value while preserving any collected errors.
		map : Check(a), (a -> b) -> Check(b)
		map = |check, transform| match check {
			Valid(value) => Valid(transform(value))
			Invalid(errs) => Invalid(errs)
		}

		## Combine two checks, concatenating their [FieldError]s in left-to-right order.
		##
		## Roc's record-builder syntax (`{ a: check_a, b: check_b }.Check`) lowers to `map2`.
		map2 : Check(a), Check(b), (a, b -> c) -> Check(c)
		map2 = |first, second, combine| match (first, second) {
			(Valid(a), Valid(b)) => Valid(combine(a, b))
			(Invalid(errs), Valid(_)) => Invalid(errs)
			(Valid(_), Invalid(errs)) => Invalid(errs)
			(Invalid(left), Invalid(right)) => Invalid(left.concat(right))
		}

		## Run a dependent check only when the first check is `Valid`.
		and_then : Check(a), (a -> Check(b)) -> Check(b)
		and_then = |check, next| match check {
			Valid(value) => next(value)
			Invalid(errs) => Invalid(errs)
		}

		## Return all collected errors in field order, or an empty list when `Valid`.
		errors : Check(a) -> List(FieldError)
		errors = |check| match check {
			Valid(_) => []
			Invalid(errs) => errs
		}

		## Convert a check to a `Try`, succeeding iff there are no errors.
		to_try : Check(a) -> Try(a, List(FieldError))
		to_try = |check| match check {
			Valid(value) => Ok(value)
			Invalid(errs) => Err(errs)
		}

		## Require non-empty text after trimming surrounding whitespace.
		required : FieldRef, Str -> Check(Str)
		required = |ref, value| {
			trimmed = value.trim()
			if trimmed.is_empty() {
				Invalid([make_error(ref, Required, "This field is required")])
			} else {
				Valid(trimmed)
			}
		}

		## Require at least `min` Unicode scalar values.
		min_len : FieldRef, { min : U64, value : Str } -> Check(Str)
		min_len = |ref, { min, value }|
			if scalar_count(value) < min {
				Invalid([make_error(ref, MinLen, "Enter at least ${min.to_str()} characters")])
			} else {
				Valid(value)
			}

		## Require at most `max` Unicode scalar values.
		max_len : FieldRef, { max : U64, value : Str } -> Check(Str)
		max_len = |ref, { max, value }|
			if scalar_count(value) > max {
				Invalid([make_error(ref, MaxLen, "Enter at most ${max.to_str()} characters")])
			} else {
				Valid(value)
			}

		## Require a trimmed, structurally valid email address.
		email : FieldRef, Str -> Check(Str)
		email = |ref, value| {
			trimmed = value.trim()
			if is_valid_email(trimmed) {
				Valid(trimmed)
			} else {
				Invalid([make_error(ref, InvalidEmail, "Enter a valid email address")])
			}
		}

		## Validate text with a caller-supplied format predicate.
		format : FieldRef, { value : Str, accepts : Str -> Bool } -> Check(Str)
		format = |ref, { value, accepts }|
			if accepts(value) {
				Valid(value)
			} else {
				Invalid([make_error(ref, InvalidFormat, "Enter a value in the expected format")])
			}

		## Require a date on or after `minimum`.
		date_on_or_after : FieldRef, { minimum : GregorianDate, value : GregorianDate } -> Check(GregorianDate)
		date_on_or_after = |ref, { minimum, value }|
			if value >= minimum {
				Valid(value)
			} else {
				Invalid([make_error(ref, OutOfRange, "Choose a date on or after ${minimum.to_text()}")])
			}

		## Require a date on or before `maximum`.
		date_on_or_before : FieldRef, { maximum : GregorianDate, value : GregorianDate } -> Check(GregorianDate)
		date_on_or_before = |ref, { maximum, value }|
			if value <= maximum {
				Valid(value)
			} else {
				Invalid([make_error(ref, OutOfRange, "Choose a date on or before ${maximum.to_text()}")])
			}

		## Validate a value with a custom predicate and error code.
		custom : FieldRef, { value : a, code : ValidationCode, accepts : a -> Bool } -> Check(a)
		custom = |ref, { value, code, accepts }|
			if accepts(value) {
				Valid(value)
			} else {
				Invalid([make_error(ref, code, "Enter a valid value")])
			}
	}

	## Require a selection from a choice control.
	required_selection : FieldRef, [NoSelection, Selected(k)] -> Check(k)
	required_selection = |ref, choice| match choice {
		Selected(key) => Valid(key)
		NoSelection => Invalid([make_error(ref, MissingSelection, "Select an option")])
	}

	## Apply `check` only when a value is `Present`.
	optional : (a -> Check(b)), [Absent, Present(a)] -> Check([Absent, Present(b)])
	optional = |check, value| match value {
		Absent => Valid(Absent)
		Present(inner) => check(inner).map(|v| Present(v))
	}

	## Return the feedback banner for `field` according to `mode` and interaction `meta`.
	visible_feedback : FormMeta, { mode : ValidationMode, check : Check(a), field : Str } -> Feedback
	visible_feedback = |meta, { mode, check, field }| {
		should_show = match mode {
			OnSubmit => meta.submitted == Submitted
			OnBlur => meta.submitted == Submitted or meta.blurred.contains(field)
			OnChange => meta.submitted == Submitted or meta.touched.contains(field) or meta.blurred.contains(field)
		}
		if !should_show {
			Clear
		} else {
			match check.errors().find_first(|err| err.field == field) {
				Ok(err) => Invalid(err.message)
				Err(_) => Clear
			}
		}
	}

	## State needed to validate and advance one step of a multi-step wizard.
	WizardStep(a) := { index : U64, total : U64, check : Check(a) }

	## Outcome of attempting to leave the active wizard step.
	WizardDecision(a) : [Advance({ next_step : U64, value : a }), Finish(a), Blocked({ step : U64, errors : List(FieldError) })]

	## Validation status reported by a [Forms.WizardPage].
	StepStatus : [ValidStep, InvalidStep(List(FieldError))]

	## Validate the active wizard step and decide whether to block, advance, or finish.
	wizard_next_step : WizardStep(a) -> WizardDecision(a)
	wizard_next_step = |step| match step.check {
		Invalid(errs) => Blocked({ step: step.index, errors: errs })
		Valid(value) => if step.total > 0 and step.index < step.total - 1 {
			Advance({ next_step: step.index + 1, value })
		} else {
			Finish(value)
		}
	}

	## Clamp a wizard step index to `[0, total - 1]` (or `0` when `total == 0`).
	wizard_clamp_step : U64, U64 -> U64
	wizard_clamp_step = |index, total| if total == 0 {
		0
	} else {
		U64.min(index, total - 1)
	}

	## Return the previous wizard step, never going below `0` or past `total - 1`.
	wizard_prev_step : U64, U64 -> U64
	wizard_prev_step = |index, total| {
		clamped = wizard_clamp_step(index, total)
		if clamped > 0 {
			clamped - 1
		} else {
			0
		}
	}

	## Format the wizard progress label (for example `"Step 1 of 2"`).
	wizard_step_label : U64, U64 -> Str
	wizard_step_label = |index, total| if total == 0 {
		"Step 0 of 0"
	} else {
		clamped = wizard_clamp_step(index, total)
		"Step ${(clamped + 1).to_str()} of ${total.to_str()}"
	}

	## Return the focus target of the first error (falling back to `field`), if any.
	wizard_first_focus : List(FieldError) -> [NoFocus, FocusField(Str)]
	wizard_first_focus = |errors| match errors.first() {
		Err(_) => NoFocus
		Ok(err) => if err.focus.is_empty() {
			FocusField(err.field)
		} else {
			FocusField(err.focus)
		}
	}

	## Decide how to respond to Continue or Finish from a page's [StepStatus].
	wizard_decision_from_step : U64, U64, StepStatus -> WizardDecision({})
	wizard_decision_from_step = |index, total, status| {
		clamped = wizard_clamp_step(index, total)
		check = match status {
			ValidStep => Valid({})
			InvalidStep(errs) => Invalid(errs)
		}
		wizard_next_step({ index: clamped, total, check })
	}
}

make_error : FormsValidation.FieldRef, FormsValidation.ValidationCode, Str -> FormsValidation.FieldError
make_error = |ref, code, fallback| FormsValidation.FieldError.(
	{
		field: ref.field,
		focus: if (ref.focus.is_empty()) ref.field else ref.focus,
		code,
		message: if (ref.message.is_empty()) fallback else ref.message,
	},
)

# Count Unicode scalar values by counting non-continuation UTF-8 bytes.
scalar_count : Str -> U64
scalar_count = |text| {
	var $count = 0.U64
	for byte in text.to_utf8() {
		if byte.bitwise_and(0xC0) != 0x80 {
			$count = $count + 1
		}
	}
	$count
}

is_valid_email : Str -> Bool
is_valid_email = |text| {
	bytes = text.to_utf8()
	if bytes.is_empty() {
		return Bool.False
	}
	var $at_index = bytes.len()
	var $at_count = 0.U64
	var $i = 0.U64
	for byte in bytes {
		if byte <= 32 or byte == 127 {
			return Bool.False
		}
		if byte == '@' {
			$at_count = $at_count + 1
			$at_index = $i
		}
		$i = $i + 1
	}
	if $at_count != 1 or $at_index == 0 or $at_index + 1 >= bytes.len() {
		return Bool.False
	}
	local = bytes.sublist({ start: 0, len: $at_index })
	domain = bytes.sublist({ start: $at_index + 1, len: bytes.len() - $at_index - 1 })
	if !is_valid_local(local) or !is_valid_domain(domain) {
		return Bool.False
	}
	Bool.True
}

is_valid_local : List(U8) -> Bool
is_valid_local = |local| {
	if local.first() == Ok('.') or local.last() == Ok('.') {
		return Bool.False
	}
	var $prev_dot = Bool.False
	for byte in local {
		if byte == '.' {
			if $prev_dot {
				return Bool.False
			}
			$prev_dot = Bool.True
		} else {
			$prev_dot = Bool.False
		}
	}
	Bool.True
}

is_valid_domain : List(U8) -> Bool
is_valid_domain = |domain| {
	if domain.len() < 3 or domain.first() == Ok('.') or domain.last() == Ok('.') {
		return Bool.False
	}
	var $has_dot = Bool.False
	var $label_len = 0.U64
	var $prev_byte = 0.U8
	for byte in domain {
		if byte == '.' {
			if $label_len == 0 or $prev_byte == '-' {
				return Bool.False
			}
			$has_dot = Bool.True
			$label_len = 0
		} else if byte == '-' {
			if $label_len == 0 {
				return Bool.False
			}
			$label_len = $label_len + 1
		} else {
			$label_len = $label_len + 1
		}
		$prev_byte = byte
	}
	$has_dot and $label_len > 0 and $prev_byte != '-'
}

## Valid checks combine via record builder and trim surrounding whitespace.
expect {
	checked = {
		name: FormsValidation.Check.required({ field: "name", message: "Enter a name" }, "  Ada  "),
		email: FormsValidation.Check.email({ field: "email", message: "Enter an email" }, "ada@example.com"),
	}.FormsValidation.Check
	checked.to_try() == Ok({ name: "Ada", email: "ada@example.com" })
}

## Failing checks accumulate every FieldError in field order with defaulted focus targets.
expect {
	checked = {
		name: FormsValidation.Check.required({ field: "name", message: "Enter a name" }, "   "),
		email: FormsValidation.Check.email({ field: "email", message: "Enter an email" }, "bad"),
	}.FormsValidation.Check
	errs = checked.errors()
	errs.len() == 2 and errs.map(|e| e.field) == ["name", "email"] and errs.map(|e| e.focus) == ["name", "email"]
}

## min_len counts Unicode scalar values rather than UTF-8 bytes.
expect {
	c = FormsValidation.Check.min_len({ field: "bio" }, { min: 2, value: "é" })
	c.errors().map(|e| e.code) == [MinLen]
		and FormsValidation.Check.min_len({ field: "bio" }, { min: 2, value: "éà" }).to_try() == Ok("éà")
}

## max_len accepts inputs at the scalar limit and rejects inputs above it.
expect {
	c = FormsValidation.Check.max_len({ field: "tag" }, { max: 3, value: "éàï" })
	c.to_try() == Ok("éàï")
		and FormsValidation.Check.max_len({ field: "tag" }, { max: 2, value: "éàï" }).errors().map(|e| e.code) == [MaxLen]
}

## Date bound checks accept boundary equality and reject out-of-range dates with OutOfRange.
expect {
	min_d = GregorianDate.from_fields({ year: 2026, month: 3, day: 1 }) ?? crash "FormsValidation expect: valid min date"
	before_d = GregorianDate.from_fields({ year: 2026, month: 2, day: 28 }) ?? crash "FormsValidation expect: valid before date"
	after_d = GregorianDate.from_fields({ year: 2026, month: 3, day: 2 }) ?? crash "FormsValidation expect: valid after date"
	FormsValidation.Check.date_on_or_after({ field: "start" }, { minimum: min_d, value: min_d }).to_try() == Ok(min_d)
		and FormsValidation.Check.date_on_or_after({ field: "start" }, { minimum: min_d, value: before_d }).errors().map(|e| e.code) == [OutOfRange]
		and FormsValidation.Check.date_on_or_before({ field: "end" }, { maximum: min_d, value: after_d }).errors().map(|e| e.code) == [OutOfRange]
}

## required_selection and optional handle both present and absent variants.
expect {
	FormsValidation.required_selection({ field: "role" }, NoSelection).errors().map(|e| e.code) == [MissingSelection]
		and FormsValidation.required_selection({ field: "role" }, Selected("admin")).to_try() == Ok("admin")
		and FormsValidation.optional(|v| FormsValidation.Check.email({ field: "email" }, v), Absent).to_try() == Ok(Absent)
		and FormsValidation.optional(|v| FormsValidation.Check.email({ field: "email" }, v), Present("not-an-email")).errors().len() == 1
}

## visible_feedback reveals errors according to OnSubmit, OnBlur, and OnChange rules.
expect {
	check = FormsValidation.Check.required({ field: "name", message: "Required" }, "")
	fresh = FormsValidation.empty_meta
	touched = { ..fresh, touched: Set.from_list(["name"]) }
	blurred = { ..fresh, blurred: Set.from_list(["name"]) }
	submitted = { ..fresh, submitted: Submitted }
	FormsValidation.visible_feedback(fresh, { mode: OnSubmit, check, field: "name" }) == Clear
		and FormsValidation.visible_feedback(touched, { mode: OnBlur, check, field: "name" }) == Clear
		and FormsValidation.visible_feedback(touched, { mode: OnChange, check, field: "name" }) == Invalid("Required")
		and FormsValidation.visible_feedback(blurred, { mode: OnBlur, check, field: "name" }) == Invalid("Required")
		and FormsValidation.visible_feedback(submitted, { mode: OnSubmit, check, field: "name" }) == Invalid("Required")
}

## wizard_next_step blocks invalid steps, advances intermediate valid steps, and finishes the last step.
expect {
	step0_bad = FormsValidation.wizard_next_step({ index: 0, total: 2, check: FormsValidation.Check.required({ field: "name", message: "Need name" }, "") })
	step0_ok = FormsValidation.wizard_next_step({ index: 0, total: 2, check: FormsValidation.Check.required({ field: "name" }, "Ada") })
	step1_ok = FormsValidation.wizard_next_step({ index: 1, total: 2, check: FormsValidation.Check.required({ field: "city" }, "London") })
	match (step0_bad, step0_ok, step1_ok) {
		(Blocked({ step: 0, errors }), Advance({ next_step: 1, value: "Ada" }), Finish("London")) => errors.len() == 1
		_ => Bool.False
	}
}

## Wizard clamping, previous step, labels, focus fallback, and StepStatus decisions handle boundaries.
expect {
	err = FormsValidation.FieldError.({ field: "email", focus: "", code: InvalidEmail, message: "Bad email" })
	err_focused = FormsValidation.FieldError.({ field: "email", focus: "email-input", code: InvalidEmail, message: "Bad email" })
	FormsValidation.wizard_clamp_step(5, 2) == 1
		and FormsValidation.wizard_clamp_step(3, 0) == 0
		and FormsValidation.wizard_prev_step(0, 2) == 0
		and FormsValidation.wizard_prev_step(5, 2) == 0
		and FormsValidation.wizard_prev_step(2, 3) == 1
		and FormsValidation.wizard_step_label(0, 2) == "Step 1 of 2"
		and FormsValidation.wizard_step_label(9, 2) == "Step 2 of 2"
		and FormsValidation.wizard_step_label(0, 0) == "Step 0 of 0"
		and FormsValidation.wizard_first_focus([]) == NoFocus
		and FormsValidation.wizard_first_focus([err]) == FocusField("email")
		and FormsValidation.wizard_first_focus([err_focused]) == FocusField("email-input")
		and (
			match FormsValidation.wizard_decision_from_step(0, 2, InvalidStep([err, err_focused])) {
				Blocked({ step: 0, errors }) => errors.len() == 2
				_ => Bool.False
			}
		)
		and FormsValidation.wizard_decision_from_step(1, 2, ValidStep) == Finish({})
}
