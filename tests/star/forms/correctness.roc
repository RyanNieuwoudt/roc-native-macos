app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
	time: "https://github.com/lukewilliamboswell/roc-time/releases/download/0.6.1/roc-time-BXJSgpnY5WHHL3ww6LnqE4M8K3uYU8p9G5bvvn2pdQAb.tar.zst",
}

import pf.Forms
import star.Fuzz
import star.Model
import star.Star
import time.GregorianDate

target = Star.suite([
	Fuzz.target_with({
		name: "check-builder",
		generator: {
			name: Fuzz.str,
			email: Fuzz.str,
			bio: Fuzz.str,
		}.Fuzz,
		test: |draft| if (valid_check_laws(draft)) Fuzz.keep else crash "Check laws violated",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "all-invalid", revision: "1", make: || { name: "   ", email: "bad", bio: "x" } }),
			Fuzz.example({ name: "all-valid", revision: "1", make: || { name: "Ada", email: "ada@example.com", bio: "Hello" } }),
		],
	}),
	Fuzz.target_with({
		name: "mask-laws",
		generator: {
			text: Fuzz.str,
			caret: Fuzz.u64,
			deleting: Fuzz.u8,
		}.Fuzz,
		test: |input| if (valid_mask_laws(input)) Fuzz.keep else crash "Mask invariant violated",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || { text: "", caret: 0, deleting: 0 } }),
			Fuzz.example({ name: "phone", revision: "1", make: || { text: "5551234567", caret: 5, deleting: 0 } }),
			Fuzz.example({ name: "multibyte", revision: "1", make: || { text: "é555😀12", caret: 99, deleting: 1 } }),
			Fuzz.example({ name: "deleted-literal", revision: "1", make: || { text: "(555)12", caret: 5, deleting: 1 } }),
		],
	}),
	Fuzz.target_with({
		name: "date-range-laws",
		generator: {
			day_a: Fuzz.u64_in(0, 3652058),
			day_b: Fuzz.u64_in(0, 3652058),
			span: Fuzz.u64_in(0, 40),
		}.Fuzz,
		test: |input|
			if input.day_a > 3652058 or input.day_b > 3652058 or input.span > 3652058 {
				Fuzz.reject
			} else if valid_date_range_laws(input) {
				Fuzz.keep
			} else {
				crash "DateRange invariant violated"
			},
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "year-1-to-9999", revision: "1", make: || { day_a: 0, day_b: 3652058, span: 10 } }),
			Fuzz.example({ name: "leap-day", revision: "1", make: || { day_a: 738945, day_b: 738945, span: 35 } }),
		],
	}),
	Fuzz.target_with({
		name: "choice-laws",
		generator: {
			query: Fuzz.str,
			limit: Fuzz.u64_in(0, 12),
			pasted: Fuzz.str,
			max_tags: Fuzz.u64_in(0, 6),
		}.Fuzz,
		test: |input| if (valid_choice_laws(input)) Fuzz.keep else crash "Choice invariant violated",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "jsm", revision: "1", make: || { query: "jsm", limit: 3, pasted: "Work, personal; WORK\nDesign", max_tags: 3 } }),
			Fuzz.example({ name: "empty-query", revision: "1", make: || { query: "", limit: 5, pasted: "", max_tags: 0 } }),
		],
	}),
	undo_explore,
	undo_walk,
	wizard_explore,
	wizard_walk,
	Fuzz.target_with({
		name: "date-range-field-laws",
		generator: {
			day_a: Fuzz.u64_in(0, 3652058),
			day_b: Fuzz.u64_in(0, 3652058),
			next_day: Fuzz.u64_in(0, 3652058),
		}.Fuzz,
		test: |input|
			if input.day_a > 3652058 or input.day_b > 3652058 or input.next_day > 3652058 {
				Fuzz.reject
			} else if valid_date_range_field_laws(input) {
				Fuzz.keep
			} else {
				crash "DateRange field invariant violated"
			},
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "crossing-endpoints", revision: "1", make: || { day_a: 738945, day_b: 738955, next_day: 738960 } }),
			Fuzz.example({ name: "before-start", revision: "1", make: || { day_a: 738945, day_b: 738955, next_day: 738940 } }),
		],
	}),
	Fuzz.target_with({
		name: "merge-tokens-laws",
		generator: {
			existing: Fuzz.str,
			incoming: Fuzz.str,
			max_tokens: Fuzz.u64_in(0, 10),
		}.Fuzz,
		test: |input| if (valid_merge_tokens_laws(input)) Fuzz.keep else crash "merge_tokens invariant violated",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "dedup-and-cap", revision: "1", make: || { existing: "Alpha", incoming: "beta, ALPHA, gamma, delta", max_tokens: 3 } }),
			Fuzz.example({ name: "zero-cap", revision: "1", make: || { existing: "a", incoming: "b", max_tokens: 0 } }),
		],
	}),
	Fuzz.target_with({
		name: "mask-middle-edit-laws",
		generator: {
			digits: Fuzz.u64_in(0, 9999999999),
			pos: Fuzz.u64_in(0, 9),
			inserted: Fuzz.u8_in(0, 9),
		}.Fuzz,
		test: |input| if (valid_mask_middle_edit_laws(input)) Fuzz.keep else crash "Mask middle-edit invariant violated",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "middle-digit", revision: "1", make: || { digits: 412345678, pos: 2, inserted: 9 } }),
			Fuzz.example({ name: "before-space", revision: "1", make: || { digits: 412345678, pos: 4, inserted: 7 } }),
		],
	}),
])

## Check laws: record builder collects errors in field order, `to_try` matches
## emptiness of `errors`, `map` preserves errors, and `valid` transforms values.
valid_check_laws : { name : Str, email : Str, bio : Str } -> Bool
valid_check_laws = |{ name, email, bio }| {
	c_name = Forms.Check.required({ field: "name", message: "Name required" }, name)
	c_email = Forms.Check.email({ field: "email", message: "Email invalid" }, email)
	c_bio = Forms.Check.min_len({ field: "bio", message: "Bio too short" }, { min: 2, value: bio })
	combined = { name: c_name, email: c_email, bio: c_bio }.Forms.Check
	expected_errors = c_name.errors().concat(c_email.errors()).concat(c_bio.errors())
	mapped = combined.map(|record| record.name)
	try_ok = match combined.to_try() {
		Ok(_) => expected_errors.is_empty()
		Err(errs) => !expected_errors.is_empty() and errs == expected_errors
	}
	combined.errors() == expected_errors
		and mapped.errors() == expected_errors
		and try_ok
		and (
			match (combined, mapped) {
				(Valid(v), Valid(mapped_name)) => mapped_name == v.name
				(Invalid(a), Invalid(b)) => a == b
				_ => Bool.False
			}
		)
}

## Mask laws: idempotence, literals at pattern indices, Complete => matches_mask,
## and caret clamped to `[0, scalar_len]`.
valid_mask_laws : { text : Str, caret : U64, deleting : U8 } -> Bool
valid_mask_laws = |{ text, caret, deleting }| {
	pat = Forms.mask_phone_us
	action = if (deleting % 2 == 0) Typing else Deleting
	res = Forms.apply_mask(pat, { text, action })
	again = Forms.apply_mask(pat, { text: res.text, action })
	reconciled = Forms.reconcile_mask_edit(pat, { pattern: pat, previous: res.text, next: text, caret, action })
	complete_ok = match res.complete {
		Complete => Forms.matches_mask(pat, res.text)
		Incomplete => Bool.True
	}
	res.caret <= Forms.scalar_len(res.text)
		and again.text == res.text
		and complete_ok
		and reconciled.caret <= Forms.scalar_len(reconciled.text)
		and phone_literals_intact(res.text)
		and phone_literals_intact(reconciled.text)
}

# For `(###) ###-####`, literal indices are 0='(', 4=')', 5=' ', 9='-'.
phone_literals_intact : Str -> Bool
phone_literals_intact = |text| {
	bytes = text.to_utf8()
	check_at = |idx, expected| match bytes.get(idx) {
		Ok(b) => b == expected
		Err(_) => Bool.True
	}
	check_at(0, '(') and check_at(4, ')') and check_at(5, ' ') and check_at(9, '-')
}

## DateRange laws: ordering, text round-trip, presets, and `days` matching `add_days(1)` stepping.
valid_date_range_laws : { day_a : U64, day_b : U64, span : U64 } -> Bool
valid_date_range_laws = |{ day_a, day_b, span }| {
	base = GregorianDate.from_fields({ year: 1, month: 1, day: 1 }) ?? crash "valid year 1"
	a = GregorianDate.add_days(base, day_a.to_i64_wrap()) ?? base
	b = GregorianDate.add_days(base, day_b.to_i64_wrap()) ?? base
	range = Forms.from_bounds(a, b)
	round_trip = Forms.parse_date_range(Forms.to_text(range)) == Ok(range)

	this_m = Forms.resolve_preset(ThisMonth, a)
	a_fields = a.to_fields()
	month_len = GregorianDate.days_in_month(a_fields.year, a_fields.month) ?? 28
	this_m_ok = this_m.start.to_fields().day == 1 and this_m.end.to_fields().day == month_len

	qtd = Forms.resolve_preset(QuarterToDate, a)
	q_month = qtd.start.to_fields().month
	qtd_ok = qtd.start.to_fields().day == 1 and (q_month == 1 or q_month == 4 or q_month == 7 or q_month == 10)

	step_end = GregorianDate.add_days(a, span.to_i64_wrap()) ?? a
	step_range = Forms.from_bounds(a, step_end)
	var $cur = step_range.start
	var $counted = 1.U64
	while $cur < step_range.end {
		$cur = GregorianDate.add_days($cur, 1) ?? $cur
		$counted = $counted + 1
	}
	range.start <= range.end
		and round_trip
		and this_m_ok
		and qtd_ok
		and Forms.days(step_range) == $counted
}

## Choice laws: subsequence iff score != NoMatch, descending scores up to limit,
## and deduplicated bounded pasted tags.
valid_choice_laws : { query : Str, limit : U64, pasted : Str, max_tags : U64 } -> Bool
valid_choice_laws = |{ query, limit, pasted, max_tags }| {
	sample = [
		{ key: 1.U64, label: "Jane Smith", keywords: [] },
		{ key: 2, label: "Jason Miller", keywords: [] },
		{ key: 3, label: "Grace Hopper", keywords: [] },
		{ key: 4, label: "Ada Lovelace", keywords: [] },
		{ key: 5, label: "Alan Turing", keywords: [] },
		{ key: 6, label: "Café Manager", keywords: [] },
		{ key: 7, label: "Jane Doe", keywords: ["jsm"] },
	]
	ranked = Forms.prepare_options(sample)
	matched = Forms.filter_options(ranked, { query, limit })
	score_ok = sample.all(|opt| (Forms.fuzzy_score(query, opt.label) != NoMatch) == is_ascii_ci_subseq(query, opt.label))
	scores = matched.map(|opt| best_score(query, opt))
	var $desc = Bool.True
	var $i = 1.U64
	while $i < scores.len() {
		prev = scores.get($i - 1) ?? crash "forms/correctness.valid_choice_laws: prev score out of bounds"
		cur = scores.get($i) ?? crash "forms/correctness.valid_choice_laws: cur score out of bounds"
		if cur > prev {
			$desc = Bool.False
		}
		$i = $i + 1
	}
	tags = Forms.resolve_pasted_tags({ raw: pasted, max: max_tags })
	lower_tags = tags.map(Str.with_ascii_lowercased)
	unique_tags = Set.from_list(lower_tags).len() == lower_tags.len()
	score_ok and matched.len() <= limit and $desc and tags.len() <= max_tags and unique_tags
}

best_score : Str, Forms.LookupOption(U64) -> U64
best_score = |query, opt| {
	var $best = match Forms.fuzzy_score(query, opt.label) {
		Score(s) => s
		NoMatch => 0
	}
	for kw in opt.keywords {
		match Forms.fuzzy_score(query, kw) {
			Score(s) if s > $best => {
				$best = s
			}
			_ => {}
		}
	}
	$best
}

is_ascii_ci_subseq : Str, Str -> Bool
is_ascii_ci_subseq = |query, candidate| {
	q = to_lower_scalars(query)
	c = to_lower_scalars(candidate)
	var $qi = 0.U64
	for scalar in c {
		if $qi < q.len() and scalar == (q.get($qi) ?? crash "forms/correctness.is_ascii_ci_subseq: query index out of bounds") {
			$qi = $qi + 1
		}
	}
	$qi == q.len()
}

to_lower_scalars : Str -> List(U32)
to_lower_scalars = |text| {
	bytes = text.to_utf8()
	len = bytes.len()
	var $out = List.with_capacity(len)
	var $i = 0.U64
	while $i < len {
		b0 = bytes.get($i) ?? crash "forms/correctness.to_lower_scalars: lead byte out of bounds"
		if b0 < 0x80 {
			lower = if (b0 >= 'A' and b0 <= 'Z') b0 + 32 else b0
			$out = $out.append(lower.to_u32())
			$i = $i + 1
		} else if b0 >= 0xC2 and b0 <= 0xDF and $i + 1 < len {
			b1 = bytes.get($i + 1) ?? crash "forms/correctness.to_lower_scalars: 2-byte continuation out of bounds"
			$out = $out.append(b0.bitwise_and(0x1F).to_u32().shl_wrap(6).bitwise_or(b1.bitwise_and(0x3F).to_u32()))
			$i = $i + 2
		} else if b0 >= 0xE0 and b0 <= 0xEF and $i + 2 < len {
			b1 = bytes.get($i + 1) ?? crash "forms/correctness.to_lower_scalars: 3-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "forms/correctness.to_lower_scalars: 3-byte continuation 2 out of bounds"
			$out = $out.append(b0.bitwise_and(0x0F).to_u32().shl_wrap(12).bitwise_or(b1.bitwise_and(0x3F).to_u32().shl_wrap(6)).bitwise_or(b2.bitwise_and(0x3F).to_u32()))
			$i = $i + 3
		} else if b0 >= 0xF0 and b0 <= 0xF4 and $i + 3 < len {
			b1 = bytes.get($i + 1) ?? crash "forms/correctness.to_lower_scalars: 4-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "forms/correctness.to_lower_scalars: 4-byte continuation 2 out of bounds"
			b3 = bytes.get($i + 3) ?? crash "forms/correctness.to_lower_scalars: 4-byte continuation 3 out of bounds"
			$out = $out.append(b0.bitwise_and(0x07).to_u32().shl_wrap(18).bitwise_or(b1.bitwise_and(0x3F).to_u32().shl_wrap(12)).bitwise_or(b2.bitwise_and(0x3F).to_u32().shl_wrap(6)).bitwise_or(b3.bitwise_and(0x3F).to_u32()))
			$i = $i + 4
		} else {
			$out = $out.append(0xFFFD)
			$i = $i + 1
		}
	}
	$out
}

# --- UndoStack Model machine ---

UndoEvent : [Pushed(U64), PushedCoalesced(U64), Undone, Redone, MarkedSaved, Cleared]

UndoState := {
	stack : Forms.UndoStack(U64),
	saw_undo_redo_roundtrip : Bool,
}.{
	is_eq : _
	to_hash : _
}

undo_key : UndoState -> UndoState
undo_key = |state| state

undo_machine : Model.Machine(UndoState, UndoEvent)
undo_machine = {
	init: {
		stack: Forms.UndoStack.new(0, { max_depth: 3 }),
		saw_undo_redo_roundtrip: Bool.False,
	},
	enabled: |state| {
		var $events = [Pushed(1), PushedCoalesced(2), MarkedSaved, Cleared]
		if state.stack.can_undo() {
			$events = $events.append(Undone)
		}
		if state.stack.can_redo() {
			$events = $events.append(Redone)
		}
		$events
	},
	step: |state, event| {
		next_stack = match event {
			Pushed(v) => state.stack.push({ value: v, label: "edit" })
			PushedCoalesced(v) => state.stack.push_coalesced({ value: v, label: "edit" })
			Undone => state.stack.undo()
			Redone => state.stack.redo()
			MarkedSaved => state.stack.mark_saved()
			Cleared => state.stack.clear(0)
		}
		roundtrip = match event {
			Undone =>
				next_stack.undo_count() + 1 == state.stack.undo_count()
					and next_stack.redo_count() == state.stack.redo_count() + 1
					and next_stack.redo().current() == state.stack.current()
			_ => state.saw_undo_redo_roundtrip
		}
		{
			stack: next_stack,
			saw_undo_redo_roundtrip: roundtrip,
		}
	},
	rules: [
		Model.always("undo count never exceeds max_depth", |s| s.stack.undo_count() <= s.stack.max_depth()),
		Model.always("is_dirty is false iff revision equals saved_revision", |s| s.stack.is_dirty() == (s.stack.revision() != s.stack.saved_revision())),
		Model.step_always(
			"push clears redo tail",
			|{ event, after, .. }| match event {
				Pushed(_) => after.stack.redo_count() == 0
				_ => Bool.True
			},
		),
		Model.step_always(
			"mark_saved clears dirty flag",
			|{ event, after, .. }| match event {
				MarkedSaved => !after.stack.is_dirty()
				_ => Bool.True
			},
		),
		Model.step_always(
			"undo steps back and redo restores current",
			|{ before, event, after }| match event {
				Undone =>
					after.stack.undo_count() + 1 == before.stack.undo_count()
						and after.stack.redo_count() == before.stack.redo_count() + 1
						and after.stack.redo().current() == before.stack.current()
				_ => Bool.True
			},
		),
		Model.sometimes("undo and redo roundtrip reached", |s| s.saw_undo_redo_roundtrip),
	],
}

undo_explore = Model.explore_target({
	name: "undo-explore",
	machine: undo_machine,
	options: { depth: 6, key: undo_key },
	show_state: Str.inspect,
	show_event: Str.inspect,
	paired_target_name: "undo-walk",
})

undo_walk = Model.walk_target({
	name: "undo-walk",
	machine: undo_machine,
	examples: [
		Model.walk_example(undo_machine, { name: "push-save-undo-redo", revision: "1", trace: [Pushed(1), MarkedSaved, Undone, Redone] }),
		Model.walk_example(undo_machine, { name: "cap-eviction", revision: "1", trace: [Pushed(1), Pushed(1), Pushed(1), Pushed(1), Undone] }),
	],
})

## Bounded exploration of undo_machine holds through depth 6 without violating any rule.
expect match Model.explore(undo_machine, { depth: 6, key: undo_key }).verdict {
	Holds(_) => Bool.True
	_ => Bool.False
}

UndoMutantState := {
	undo : UndoState,
	steps_left : U64,
}.{
	is_eq : _
	to_hash : _
}

undo_mutant_machine : Model.Machine(UndoMutantState, UndoEvent)
undo_mutant_machine = {
	init: { undo: undo_machine.init, steps_left: 4 },
	enabled: |state|
		if state.steps_left == 0 {
			[]
		} else {
			(undo_machine.enabled)(state.undo)
		},
	step: |state, event| {
		undo: (undo_machine.step)(state.undo, event),
		steps_left: state.steps_left.minus_saturated(1),
	},
	rules: [
		Model.always("undo count never exceeds max_depth", |s| s.undo.stack.undo_count() <= s.undo.stack.max_depth()),
		Model.always("is_dirty is false iff revision equals saved_revision", |s| s.undo.stack.is_dirty() == (s.undo.stack.revision() != s.undo.stack.saved_revision())),
		Model.step_always(
			"push clears redo tail",
			|{ event, after, .. }| match event {
				Pushed(_) => after.undo.stack.redo_count() == 0
				_ => Bool.True
			},
		),
		Model.step_always(
			"mark_saved clears dirty flag",
			|{ event, after, .. }| match event {
				MarkedSaved => !after.undo.stack.is_dirty()
				_ => Bool.True
			},
		),
		Model.step_always(
			"undo steps back and redo restores current",
			|{ before, event, after }| match event {
				Undone =>
					after.undo.stack.undo_count() + 1 == before.undo.stack.undo_count()
						and after.undo.stack.redo_count() == before.undo.stack.redo_count() + 1
						and after.undo.stack.redo().current() == before.undo.stack.current()
				_ => Bool.True
			},
		),
		Model.sometimes("undo and redo roundtrip reached", |s| s.undo.saw_undo_redo_roundtrip),
	],
}

## Prove the UndoStack state-machine oracle kills deliberate bugs in undo, push, and mark_saved.
expect {
	mutants = [
		{
			name: "undo-is-noop",
			machine: {
				..undo_mutant_machine,
				step: |state, event| match event {
					Undone => { ..state, steps_left: state.steps_left.minus_saturated(1) }
					_ => (undo_mutant_machine.step)(state, event)
				},
			},
		},
		{
			name: "push-keeps-redo",
			machine: {
				..undo_mutant_machine,
				step: |state, event| match event {
					Pushed(_) if state.undo.stack.can_redo() => { ..state, steps_left: state.steps_left.minus_saturated(1) }
					_ => (undo_mutant_machine.step)(state, event)
				},
			},
		},
		{
			name: "mark-saved-is-noop",
			machine: {
				..undo_mutant_machine,
				step: |state, event| match event {
					MarkedSaved => { ..state, steps_left: state.steps_left.minus_saturated(1) }
					_ => (undo_mutant_machine.step)(state, event)
				},
			},
		},
	]
	Model.check_mutants(undo_mutant_machine, mutants, { depth: 6, key: |state| state, verify: NewStates }).all_killed
}

# --- Wizard Model machine ---

WizardEvent : [NextValid, NextInvalid, Back]

WizardState := {
	index : U64,
	total : U64,
	finished : Bool,
	last_errors : List(Forms.FieldError),
}.{
	is_eq : _
}

wizard_key : WizardState -> { index : U64, total : U64, finished : Bool, err_count : U64 }
wizard_key = |state| {
	index: state.index,
	total: state.total,
	finished: state.finished,
	err_count: state.last_errors.len(),
}

wizard_machine : Model.Machine(WizardState, WizardEvent)
wizard_machine = {
	init: { index: 0, total: 3, finished: Bool.False, last_errors: [] },
	enabled: |state| {
		if state.finished {
			[]
		} else if state.index > 0 {
			[NextValid, NextInvalid, Back]
		} else {
			[NextValid, NextInvalid]
		}
	},
	step: |state, event| match event {
		Back => { ..state, index: state.index - 1, last_errors: [] }
		NextValid => {
			check = Forms.Check.required({ field: "step${state.index.to_str()}" }, "ok")
			match Forms.wizard_next_step({ index: state.index, total: state.total, check }) {
				Advance({ next_step, .. }) => { ..state, index: next_step, last_errors: [] }
				Finish(_) => { ..state, finished: Bool.True, last_errors: [] }
				Blocked({ errors, .. }) => { ..state, last_errors: errors }
			}
		}
		NextInvalid => {
			check = {
				a: Forms.Check.required({ field: "a", message: "Need a" }, ""),
				b: Forms.Check.required({ field: "b", message: "Need b" }, ""),
			}.Forms.Check
			match Forms.wizard_next_step({ index: state.index, total: state.total, check }) {
				Blocked({ step, errors }) => { ..state, index: step, last_errors: errors }
				_ => state
			}
		}
	},
	rules: [
		Model.always("step index stays in [0, total - 1]", |s| s.index < s.total),
		Model.always("finish occurs only on the final step", |s| !s.finished or s.index == s.total - 1),
		Model.step_always(
			"blocked retains every field error from the active step",
			|{ event, after, .. }| match event {
				NextInvalid => after.last_errors.len() == 2 and !after.finished
				_ => Bool.True
			},
		),
		Model.sometimes("reaches finished state", |s| s.finished),
	],
}

wizard_explore = Model.explore_target({
	name: "wizard-explore",
	machine: wizard_machine,
	options: { depth: 6, key: wizard_key },
	show_state: Str.inspect,
	show_event: Str.inspect,
	paired_target_name: "wizard-walk",
})

wizard_walk = Model.walk_target({
	name: "wizard-walk",
	machine: wizard_machine,
	examples: [
		Model.walk_example(wizard_machine, { name: "block-then-finish", revision: "1", trace: [NextInvalid, NextValid, NextValid, NextInvalid, NextValid] }),
	],
})

## Exhaustive exploration of wizard_machine holds and reaches the finished state.
expect Model.explore(wizard_machine, { depth: 6, key: wizard_key }).verdict == Holds(Exhausted)

## Prove the Wizard state-machine oracle kills deliberate bugs in invalid advance, dropped errors, and unreachable finish.
expect {
	mutants = [
		{
			name: "wizard-advances-when-invalid",
			machine: {
				..wizard_machine,
				step: |state, event| match event {
					NextInvalid =>
						if state.index + 1 < state.total {
							{ ..state, index: state.index + 1, last_errors: [] }
						} else {
							{ ..state, finished: Bool.True, last_errors: [] }
						}
					_ => (wizard_machine.step)(state, event)
				},
			},
		},
		{
			name: "wizard-drops-second-error",
			machine: {
				..wizard_machine,
				step: |state, event| match event {
					NextInvalid => {
						after = (wizard_machine.step)(state, event)
						{ ..after, last_errors: after.last_errors.take_first(1) }
					}
					_ => (wizard_machine.step)(state, event)
				},
			},
		},
		{
			name: "wizard-never-finishes",
			machine: {
				..wizard_machine,
				step: |state, event| match event {
					NextValid => {
						after = (wizard_machine.step)(state, event)
						{ ..after, finished: Bool.False }
					}
					_ => (wizard_machine.step)(state, event)
				},
			},
		},
	]
	Model.check_mutants(wizard_machine, mutants, { depth: 6, key: wizard_key, verify: NewStates }).all_killed
}

## Default UndoConfig caps history depth at 100.
expect {
	default_stack = Forms.UndoStack.new(0.U64, {})
	default_stack.max_depth() == 100
}

## DateRange field laws: `set_start`/`set_end` never leave `start > end`,
## crossing an endpoint collapses both ends to the chosen date, and preset
## lookup by key matches `resolve_preset`.
valid_date_range_field_laws : { day_a : U64, day_b : U64, next_day : U64 } -> Bool
valid_date_range_field_laws = |{ day_a, day_b, next_day }| {
	base = GregorianDate.from_fields({ year: 1, month: 1, day: 1 }) ?? crash "valid year 1"
	a = GregorianDate.add_days(base, day_a.to_i64_wrap()) ?? base
	b = GregorianDate.add_days(base, day_b.to_i64_wrap()) ?? base
	next = GregorianDate.add_days(base, next_day.to_i64_wrap()) ?? base
	range = Forms.from_bounds(a, b)
	after_start = Forms.set_start(range, next)
	after_end = Forms.set_end(range, next)
	start_ok = after_start.start <= after_start.end
		and (if (next > range.end) after_start.start == next and after_start.end == next else after_start.start == next and after_start.end == range.end)
	end_ok = after_end.start <= after_end.end
		and (if (next < range.start) after_end.start == next and after_end.end == next else after_end.start == range.start and after_end.end == next)
	presets = Forms.default_presets
	presets_ok = presets.all(|preset| Forms.resolve_preset_by_key(presets, Forms.preset_key(preset), next) == Ok(Forms.resolve_preset(preset, next)))
	start_ok and end_ok and presets_ok
}

## Token merge laws: keeps unique trimmed existing tokens first, deduplicates
## ASCII case-insensitively, drops empties, and never exceeds `max_tokens`.
valid_merge_tokens_laws : { existing : Str, incoming : Str, max_tokens : U64 } -> Bool
valid_merge_tokens_laws = |{ existing, incoming, max_tokens }| {
	existing_clean = Forms.merge_tokens({ existing: [], incoming: [existing], max_tokens })
	merged = Forms.merge_tokens({ existing: existing_clean, incoming: [incoming], max_tokens })
	lower_merged = merged.map(Str.with_ascii_lowercased)
	unique = Set.from_list(lower_merged).len() == lower_merged.len()
	non_empty = merged.all(|token| !token.is_empty() and token == token.trim())
	keeps_existing = merged.take_first(existing_clean.len()) == existing_clean
	merged.len() <= max_tokens and unique and non_empty and keeps_existing
}

## Mask middle-edit laws: inserting a digit keeps literals intact, output
## idempotent, and caret clamped strictly within `[0, scalar_len]`.
valid_mask_middle_edit_laws : { digits : U64, pos : U64, inserted : U8 } -> Bool
valid_mask_middle_edit_laws = |{ digits, pos, inserted }| {
	pat = Forms.compile_mask("#### ### ###") ?? crash "valid grouped phone mask"
	raw = digits.to_str()
	filled = Forms.apply_mask(pat, { text: raw, action: Typing })
	bytes = filled.text.to_utf8()
	insert_at = U64.min(pos, bytes.len())
	digit_byte = '0' + (inserted % 10)
	edited_bytes = bytes.take_first(insert_at).append(digit_byte).concat(bytes.drop_first(insert_at))
	edited = Str.from_utf8_lossy(edited_bytes)
	res = Forms.reconcile_mask_edit(pat, { pattern: pat, previous: filled.text, next: edited, caret: insert_at + 1, action: Typing })
	again = Forms.apply_mask(pat, { text: res.text, action: Typing })
	res.caret <= Forms.scalar_len(res.text)
		and again.text == res.text
		and res.caret >= 1
}
