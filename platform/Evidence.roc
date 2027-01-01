## Validate raw measurements before freezing them into report snapshots or
## summaries.
##
## Run [evaluate] in a `Worker.task` when validating user-supplied datasets.
Evidence := [].{

	## Why a batch of measurements could not be turned into observations.
	##
	## - `EmptyEvidence`: no measurements were supplied.
	## - `DuplicateKey`: two measurements share the same `key`.
	## - `InvalidMeasurement`: a key or label is blank, or a value is `NaN` or infinite.
	Error : [EmptyEvidence, DuplicateKey(Str), InvalidMeasurement(Str)]

	## One unvalidated measurement from a dataset or source.
	Measure : {
		key : Str,
		label : Str,
		value : F64,
		unit : Str,
		source : Str,
	}

	## A validated measurement with a non-empty unique key, non-empty label,
	## and finite value (with `-0.0` normalized to `0.0`).
	Observation : {
		key : Str,
		label : Str,
		value : F64,
		unit : Str,
		source : Str,
	}

	## Validate `measures` in input order. Rejects empty inputs, blank keys or
	## labels, non-finite values (`NaN`, `+Inf`, `-Inf`), and duplicate keys.
	evaluate : List(Measure) -> Try(List(Observation), Error)
	evaluate = |measures| {
		if measures.is_empty() {
			return Err(EmptyEvidence)
		}

		var $seen = Dict.with_capacity(measures.len())
		var $out = List.with_capacity(measures.len())

		for measure in measures {
			if measure.key.trim().is_empty() {
				return Err(InvalidMeasurement("Measurement key must not be empty."))
			}
			if measure.label.trim().is_empty() {
				return Err(InvalidMeasurement("Measurement \"${measure.key}\" must have a label."))
			}
			if !measure.value.is_finite() {
				return Err(InvalidMeasurement("Measurement \"${measure.key}\" must be finite."))
			}
			match $seen.get(measure.key) {
				Ok(_) => return Err(DuplicateKey(measure.key))
				Err(_) => {
					$seen = $seen.insert(measure.key, {})
				}
			}
			normalized = if (measure.value == 0.0) 0.0 else measure.value
			$out = $out.append({
				key: measure.key,
				label: measure.label,
				value: normalized,
				unit: measure.unit,
				source: measure.source,
			})
		}

		Ok($out)
	}
}

## Empty measurement list fails with EmptyEvidence.
expect Evidence.evaluate([]) == Err(EmptyEvidence)

## Valid measurements preserve order and normalize negative zero.
expect {
	neg_zero = F64.from_bits(0x8000000000000000)
	Evidence.evaluate([
		{ key: "rev", label: "Revenue", value: 1250.5, unit: "USD", source: "ledger" },
		{ key: "delta", label: "Delta", value: neg_zero, unit: "USD", source: "calc" },
	])
		== Ok([
			{ key: "rev", label: "Revenue", value: 1250.5, unit: "USD", source: "ledger" },
			{ key: "delta", label: "Delta", value: 0.0, unit: "USD", source: "calc" },
		])
}

## Duplicate keys are rejected with DuplicateKey naming the colliding key.
expect {
	Evidence.evaluate([
		{ key: "a", label: "First", value: 1.0, unit: "", source: "" },
		{ key: "b", label: "Second", value: 2.0, unit: "", source: "" },
		{ key: "a", label: "Again", value: 3.0, unit: "", source: "" },
	]) == Err(DuplicateKey("a"))
}

## Non-finite values and blank keys or labels return InvalidMeasurement.
expect {
	nan = F64.from_bits(0x7FF8000000000000)
	pos_inf = F64.from_bits(0x7FF0000000000000)
	neg_inf = F64.from_bits(0xFFF0000000000000)
	bad_inputs = [
		[{ key: "", label: "Missing key", value: 1.0, unit: "", source: "" }],
		[{ key: "k", label: "   ", value: 1.0, unit: "", source: "" }],
		[{ key: "n", label: "NaN", value: nan, unit: "", source: "" }],
		[{ key: "p", label: "Inf", value: pos_inf, unit: "", source: "" }],
		[{ key: "m", label: "-Inf", value: neg_inf, unit: "", source: "" }],
	]
	bad_inputs.all(
		|input| match Evidence.evaluate(input) {
			Err(InvalidMeasurement(_)) => Bool.True
			_ => Bool.False
		},
	)
}
