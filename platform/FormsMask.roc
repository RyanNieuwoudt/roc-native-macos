## Pure input-mask compilation, formatting, caret reconciliation, and matching.
##
## Mask patterns support `#` (ASCII digit), `A` (ASCII letter), `*` (ASCII
## alphanumeric), `\` to escape the next scalar as a literal, and any other
## Unicode scalar as a literal character. All operations work on Unicode
## scalars, clamp carets to `[0, scalar_len]`, and never delete or overwrite
## pattern literals.
FormsMask := [].{

	## Compiled representation of a validated input mask pattern.
	MaskPattern :: { tokens : List(Token), slot_count : U64 }.{
		is_eq : _
	}

	## Why [compile_mask] rejected a pattern string.
	MaskError : [EmptyPattern, UnmatchedEscape, TooLong]

	## Whether a mask edit was triggered by typing or deleting.
	MaskAction : [Typing, Deleting]

	## Masked output text, clamped scalar caret offset, and completion state.
	MaskResult := { text : Str, caret : U64, complete : [Incomplete, Complete] }.{
		is_eq : _
	}

	## Input for [apply_mask].
	ApplyInput := { text : Str, action : MaskAction }

	## Edit context for [reconcile_mask_edit].
	MaskEdit := { pattern : MaskPattern, previous : Str, next : Str, caret : U64, action : MaskAction }

	## Maximum number of compiled tokens accepted by [compile_mask].
	max_pattern_len : U64
	max_pattern_len = 128

	## Compile a mask pattern string into a reusable [MaskPattern].
	compile_mask : Str -> Try(MaskPattern, MaskError)
	compile_mask = |raw| {
		scalars = decode_scalars(raw)
		if scalars.is_empty() {
			return Err(EmptyPattern)
		}
		var $tokens = List.with_capacity(scalars.len())
		var $slots = 0.U64
		var $i = 0.U64
		while $i < scalars.len() {
			scalar = scalars.get($i) ?? crash "FormsMask.compile_mask: scalar index out of bounds"
			if scalar == 92 {
				if $i + 1 >= scalars.len() {
					return Err(UnmatchedEscape)
				}
				escaped = scalars.get($i + 1) ?? crash "FormsMask.compile_mask: escaped scalar index out of bounds"
				$tokens = $tokens.append(Literal(escaped))
				$i = $i + 2
			} else if scalar == '#' {
				$tokens = $tokens.append(Slot(Digit))
				$slots = $slots + 1
				$i = $i + 1
			} else if scalar == 'A' {
				$tokens = $tokens.append(Slot(Letter))
				$slots = $slots + 1
				$i = $i + 1
			} else if scalar == '*' {
				$tokens = $tokens.append(Slot(Alnum))
				$slots = $slots + 1
				$i = $i + 1
			} else {
				$tokens = $tokens.append(Literal(scalar))
				$i = $i + 1
			}
			if $tokens.len() > max_pattern_len {
				return Err(TooLong)
			}
		}
		Ok(MaskPattern.({ tokens: $tokens, slot_count: $slots }))
	}

	## Format `input.text` against `pattern`, returning masked text, end caret, and completion state.
	##
	## Leading and intervening literals are emitted whenever a later slot is filled,
	## and trailing literals are emitted once every slot is filled. This makes
	## `apply_mask` idempotent on its own output and preserves literal positions.
	apply_mask : MaskPattern, ApplyInput -> MaskResult
	apply_mask = |pattern, { text, action: _ }| {
		input = decode_scalars(text)
		format_scalars(pattern, input, input.len())
	}

	## Reconcile a user edit against `pattern`, preserving literals and clamping `caret` to `[0, scalar_len]`.
	reconcile_mask_edit : MaskPattern, MaskEdit -> MaskResult
	reconcile_mask_edit = |pattern, edit| {
		input = decode_scalars(edit.next)
		clamped = U64.min(edit.caret, input.len())
		format_scalars(pattern, input, clamped)
	}

	## Infer whether an edit between `previous` and `next` deleted or typed text.
	infer_mask_action : Str, Str -> MaskAction
	infer_mask_action = |previous, next| if scalar_len(next) < scalar_len(previous) {
		Deleting
	} else {
		Typing
	}

	## Whether applying a mask changed the edited text sent by the editor.
	mask_edit_changed : Str, MaskResult -> Bool
	mask_edit_changed = |edited_text, result| edited_text != result.text

	## Check whether `text` matches every literal and slot token of `pattern` exactly.
	matches_mask : MaskPattern, Str -> Bool
	matches_mask = |MaskPattern.({ tokens, .. }), text| {
		scalars = decode_scalars(text)
		if scalars.len() != tokens.len() {
			return Bool.False
		}
		var $i = 0.U64
		while $i < tokens.len() {
			token = tokens.get($i) ?? crash "FormsMask.matches_mask: token index out of bounds"
			scalar = scalars.get($i) ?? crash "FormsMask.matches_mask: scalar index out of bounds"
			if !token_matches(token, scalar) {
				return Bool.False
			}
			$i = $i + 1
		}
		Bool.True
	}

	## Count the Unicode scalar values in `text`.
	scalar_len : Str -> U64
	scalar_len = |text| {
		var $count = 0.U64
		for byte in text.to_utf8() {
			if byte.bitwise_and(0xC0) != 0x80 {
				$count = $count + 1
			}
		}
		$count
	}

	## Preset mask for US 10-digit phone numbers: `(###) ###-####`.
	mask_phone_us : MaskPattern
	mask_phone_us = compile_mask("(###) ###-####") ?? crash "FormsMask.mask_phone_us: failed to compile preset mask"

	## Preset mask for ISO calendar dates: `####-##-##`.
	mask_date_iso : MaskPattern
	mask_date_iso = compile_mask("####-##-##") ?? crash "FormsMask.mask_date_iso: failed to compile preset mask"

	## Preset mask for US ZIP+4 postal codes: `#####-####`.
	mask_postal_us : MaskPattern
	mask_postal_us = compile_mask("#####-####") ?? crash "FormsMask.mask_postal_us: failed to compile preset mask"

	## Preset mask for 24-hour times: `##:##`.
	mask_time_24h : MaskPattern
	mask_time_24h = compile_mask("##:##") ?? crash "FormsMask.mask_time_24h: failed to compile preset mask"
}

SlotKind : [Digit, Letter, Alnum]

Token : [Literal(U32), Slot(SlotKind)]

slot_matches : SlotKind, U32 -> Bool
slot_matches = |kind, scalar| match kind {
	Digit => scalar >= '0' and scalar <= '9'
	Letter => (scalar >= 'A' and scalar <= 'Z') or (scalar >= 'a' and scalar <= 'z')
	Alnum => (scalar >= '0' and scalar <= '9') or (scalar >= 'A' and scalar <= 'Z') or (scalar >= 'a' and scalar <= 'z')
}

token_matches : Token, U32 -> Bool
token_matches = |token, scalar| match token {
	Literal(expected) => scalar == expected
	Slot(kind) => slot_matches(kind, scalar)
}

format_scalars : FormsMask.MaskPattern, List(U32), U64 -> FormsMask.MaskResult
format_scalars = |FormsMask.MaskPattern.({ tokens, slot_count }), input, target_caret| {
	var $out = List.with_capacity(tokens.len())
	var $pending = List.with_capacity(tokens.len())
	var $ti = 0.U64
	var $ii = 0.U64
	var $filled = 0.U64
	var $caret_out = 0.U64
	var $caret_recorded = Bool.False

	while $ti < tokens.len() and $ii < input.len() {
		if !$caret_recorded and $ii >= target_caret {
			$caret_out = $out.len()
			$caret_recorded = Bool.True
		}
		token = tokens.get($ti) ?? crash "FormsMask.format_scalars: token index out of bounds"
		scalar = input.get($ii) ?? crash "FormsMask.format_scalars: input index out of bounds"
		match token {
			Literal(lit) => {
				$pending = $pending.append(lit)
				$ti = $ti + 1
				if scalar == lit {
					$ii = $ii + 1
				}
			}
			Slot(kind) => {
				if slot_matches(kind, scalar) {
					for lit in $pending {
						$out = $out.append(lit)
					}
					$pending = []
					$out = $out.append(scalar)
					$filled = $filled + 1
					$ti = $ti + 1
					$ii = $ii + 1
				} else {
					$ii = $ii + 1
				}
			}
		}
	}

	# Emit any remaining trailing literals when every slot is filled.
	if $filled == slot_count {
		for lit in $pending {
			$out = $out.append(lit)
		}
		while $ti < tokens.len() {
			match tokens.get($ti) ?? crash "FormsMask.format_scalars: trailing token index out of bounds" {
				Literal(lit) => {
					$out = $out.append(lit)
				}
				Slot(_) => {}
			}
			$ti = $ti + 1
		}
	}

	final_caret = if $caret_recorded {
		U64.min($caret_out, $out.len())
	} else {
		$out.len()
	}
	complete = if ($filled == slot_count) Complete else Incomplete
	FormsMask.MaskResult.({ text: encode_scalars($out), caret: final_caret, complete })
}

decode_scalars : Str -> List(U32)
decode_scalars = |text| {
	bytes = text.to_utf8()
	len = bytes.len()
	var $out = List.with_capacity(len)
	var $i = 0.U64
	while $i < len {
		b0 = bytes.get($i) ?? crash "FormsMask.decode_scalars: lead byte index out of bounds"
		if b0 < 0x80 {
			$out = $out.append(b0.to_u32())
			$i = $i + 1
		} else if b0 >= 0xC2 and b0 <= 0xDF and $i + 1 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsMask.decode_scalars: 2-byte continuation out of bounds"
			scalar = b0.bitwise_and(0x1F).to_u32().shl_wrap(6).bitwise_or(b1.bitwise_and(0x3F).to_u32())
			$out = $out.append(scalar)
			$i = $i + 2
		} else if b0 >= 0xE0 and b0 <= 0xEF and $i + 2 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsMask.decode_scalars: 3-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "FormsMask.decode_scalars: 3-byte continuation 2 out of bounds"
			scalar = b0.bitwise_and(0x0F).to_u32().shl_wrap(12).bitwise_or(b1.bitwise_and(0x3F).to_u32().shl_wrap(6)).bitwise_or(b2.bitwise_and(0x3F).to_u32())
			$out = $out.append(scalar)
			$i = $i + 3
		} else if b0 >= 0xF0 and b0 <= 0xF4 and $i + 3 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsMask.decode_scalars: 4-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "FormsMask.decode_scalars: 4-byte continuation 2 out of bounds"
			b3 = bytes.get($i + 3) ?? crash "FormsMask.decode_scalars: 4-byte continuation 3 out of bounds"
			scalar = b0.bitwise_and(0x07).to_u32().shl_wrap(18).bitwise_or(b1.bitwise_and(0x3F).to_u32().shl_wrap(12)).bitwise_or(b2.bitwise_and(0x3F).to_u32().shl_wrap(6)).bitwise_or(b3.bitwise_and(0x3F).to_u32())
			$out = $out.append(scalar)
			$i = $i + 4
		} else {
			$out = $out.append(0xFFFD)
			$i = $i + 1
		}
	}
	$out
}

encode_scalars : List(U32) -> Str
encode_scalars = |scalars| {
	var $bytes = List.with_capacity(scalars.len())
	for scalar in scalars {
		if scalar <= 0x7F {
			$bytes = $bytes.append(scalar.to_u8_wrap())
		} else if scalar <= 0x7FF {
			$bytes = $bytes
				.append(scalar.shr_zf_wrap(6).to_u8_wrap().bitwise_or(0xC0))
				.append(scalar.to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
		} else if scalar <= 0xFFFF {
			$bytes = $bytes
				.append(scalar.shr_zf_wrap(12).to_u8_wrap().bitwise_or(0xE0))
				.append(scalar.shr_zf_wrap(6).to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
				.append(scalar.to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
		} else {
			$bytes = $bytes
				.append(scalar.shr_zf_wrap(18).to_u8_wrap().bitwise_or(0xF0))
				.append(scalar.shr_zf_wrap(12).to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
				.append(scalar.shr_zf_wrap(6).to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
				.append(scalar.to_u8_wrap().bitwise_and(0x3F).bitwise_or(0x80))
		}
	}
	Str.from_utf8_lossy($bytes)
}

## Empty mask patterns are rejected with EmptyPattern.
expect FormsMask.compile_mask("") == Err(EmptyPattern)

## A trailing unescaped backslash is rejected with UnmatchedEscape.
expect FormsMask.compile_mask("##\\") == Err(UnmatchedEscape)

## Patterns exceeding max_pattern_len are rejected with TooLong.
expect FormsMask.compile_mask(Str.repeat("#", 129)) == Err(TooLong)

## Applying the US phone mask formats full input, is idempotent, and satisfies matches_mask.
expect {
	res = FormsMask.apply_mask(FormsMask.mask_phone_us, { text: "5551234567", action: Typing })
	again = FormsMask.apply_mask(FormsMask.mask_phone_us, { text: res.text, action: Typing })
	res == { text: "(555) 123-4567", caret: 14, complete: Complete }
		and again.text == res.text
		and FormsMask.matches_mask(FormsMask.mask_phone_us, res.text)
}

## Invalid characters are skipped while preserving literals and reporting Incomplete.
expect {
	res = FormsMask.apply_mask(FormsMask.mask_phone_us, { text: "555x1", action: Typing })
	res.text == "(555) 1" and res.complete == Incomplete and !FormsMask.matches_mask(FormsMask.mask_phone_us, res.text)
}

## Empty input yields an empty masked string with caret 0 and Incomplete status.
expect {
	res = FormsMask.apply_mask(FormsMask.mask_phone_us, { text: "", action: Deleting })
	res == { text: "", caret: 0, complete: Incomplete }
}

## Unicode literals and escaped slot characters count by scalar offset.
expect {
	pat = FormsMask.compile_mask("é-\\#-##") ?? crash "FormsMask expect: valid unicode mask"
	res = FormsMask.apply_mask(pat, { text: "42", action: Typing })
	res.text == "é-#-42" and res.caret == 6 and res.complete == Complete and FormsMask.matches_mask(pat, res.text)
}

## Deleting a required literal restores it and keeps the caret within scalar bounds.
expect {
	pat = FormsMask.mask_phone_us
	edited = FormsMask.reconcile_mask_edit(pat, { pattern: pat, previous: "(555) 1", next: "(555)1", caret: 5, action: Deleting })
	edited.text == "(555) 1" and edited.caret <= FormsMask.scalar_len(edited.text)
}

## Trailing literals are emitted only once every slot is filled.
expect {
	pat = FormsMask.compile_mask("(###)") ?? crash "FormsMask expect: valid mask"
	done = FormsMask.apply_mask(pat, { text: "123", action: Typing })
	partial = FormsMask.apply_mask(pat, { text: "12", action: Typing })
	done.text == "(123)" and done.complete == Complete and FormsMask.matches_mask(pat, done.text)
		and partial.text == "(12" and partial.complete == Incomplete
}

## Grouped phone edits keep literals, clamp carets, infer action direction, and report changes.
expect {
	pat = FormsMask.compile_mask("#### ### ###") ?? crash "FormsMask expect: valid grouped phone mask"
	filled = FormsMask.apply_mask(pat, { text: "0412345678", action: Typing })
	mid = FormsMask.reconcile_mask_edit(pat, { pattern: pat, previous: filled.text, next: "04912 345 678", caret: 3, action: Typing })
	before_space = FormsMask.reconcile_mask_edit(pat, { pattern: pat, previous: "0412 345", next: "04129 345", caret: 5, action: Typing })
	bad_char = FormsMask.reconcile_mask_edit(pat, { pattern: pat, previous: "0412 345", next: "04x12 345", caret: 3, action: Typing })
	deleted = FormsMask.reconcile_mask_edit(pat, { pattern: pat, previous: "0412 3", next: "0412 ", caret: 5, action: Deleting })
	filled.text == "0412 345 678"
		and filled.complete == Complete
		and mid.text == "0491 234 567"
		and mid.caret == 3
		and before_space.text == "0412 934 5"
		and before_space.caret == 6
		and bad_char.text == "0412 345"
		and bad_char.caret == 2
		and deleted.text == "0412"
		and deleted.caret == 4
		and FormsMask.infer_mask_action("0412 3", "0412 ") == Deleting
		and FormsMask.infer_mask_action("0412", "0412 3") == Typing
		and FormsMask.mask_edit_changed("0412345678", filled)
		and !FormsMask.mask_edit_changed("0412 345 678", filled)
}
