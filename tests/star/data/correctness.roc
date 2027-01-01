app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
}

import pf.Evidence
import pf.Geometry
import pf.MarkIds
import pf.Radix
import pf.Reports
import star.Fuzz
import star.Star

target = Star.suite([
	Fuzz.target_with({
		name: "radix-order",
		generator: Fuzz.list(Fuzz.u64, 64),
		test: |keys| if (radix_order_ok(keys)) Fuzz.keep else crash "Radix.order broke permutation, ordering, or stability.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "single", revision: "1", make: || [7] }),
			Fuzz.example({ name: "duplicates", revision: "1", make: || [3, 1, 3, 2, 1, 0, 3] }),
			Fuzz.example({ name: "extremes", revision: "1", make: || [U64.highest, 0, 256, 255, 0x0100000000000000, 0x8000000000000000] }),
		],
	}),
	Fuzz.target_with({
		name: "radix-float",
		generator: Fuzz.map2(Fuzz.u64, Fuzz.u64, |a, b| (a, b)),
		test: |(a_bits, b_bits)| if (radix_float_ok(a_bits, b_bits)) Fuzz.keep else crash "Radix.float violated total order monotonicity.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "signed-zeros", revision: "1", make: || (0x8000000000000000, 0) }),
			Fuzz.example({ name: "infinities", revision: "1", make: || (0xFFF0000000000000, 0x7FF0000000000000) }),
			Fuzz.example({ name: "nans", revision: "1", make: || (0x7FF8000000000001, 0xFFF8000000000002) }),
			Fuzz.example({ name: "finite-pair", revision: "1", make: || (0xBFF0000000000000, 0x3FF0000000000000) }),
		],
	}),
	Fuzz.target_with({
		name: "reports-round-dec",
		generator: Fuzz.map2(Fuzz.u64, Fuzz.u8, |raw, scale| { raw, scale }),
		test: |{ raw, scale }| if (round_dec_ok(raw, scale)) Fuzz.keep else crash "Reports.round_dec disagreed with oracle, overflow, or idempotence rules.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "out-of-range-scale", revision: "1", make: || { raw: 15, scale: 19 } }),
			Fuzz.example({ name: "max-scale", revision: "1", make: || { raw: 123456789, scale: 18 } }),
			Fuzz.example({ name: "half-even-ties", revision: "1", make: || { raw: 25, scale: 0 } }),
			Fuzz.example({ name: "zero", revision: "1", make: || { raw: 0, scale: 2 } }),
		],
	}),
	Fuzz.target_with({
		name: "reports-freeze-table",
		generator: Fuzz.list(Fuzz.str, 24),
		test: |texts| if (reports_ok(texts)) Fuzz.keep else crash "Reports.freeze/table broke determinism, length, iter, or formula-injection invariants.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "formulas", revision: "1", make: || ["=1+1", "  +cmd", "-x", "@sum", "\tfoo", "\rbar", "safe"] }),
			Fuzz.example({ name: "single", revision: "1", make: || ["hello"] }),
		],
	}),
	Fuzz.target_with({
		name: "mark-ids-assign",
		generator: Fuzz.list(Fuzz.map2(Fuzz.u8, Fuzz.u8, |b, v| { bucket: b.to_u32(), value: v % 6 }), 48),
		test: |marks| if (mark_ids_ok(marks)) Fuzz.keep else crash "MarkIds.assign broke equivalence or stability across unrelated marks.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "collisions", revision: "1", make: || [{ bucket: 1, value: 0 }, { bucket: 1, value: 1 }, { bucket: 1, value: 0 }, { bucket: 2, value: 0 }] }),
		],
	}),
	Fuzz.target_with({
		name: "geometry-round-trip",
		generator: Fuzz.list(Fuzz.map2(Fuzz.u8, Fuzz.u8, |x, y| { x: x.to_f64() - 128.0, y: y.to_f64() - 128.0 }), 24),
		test: |pts| if (geometry_ok(pts)) Fuzz.keep else crash "Geometry broke bounds, iter, inspect, or byte round-trip.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "single", revision: "1", make: || [{ x: 0.0, y: 0.0 }] }),
			Fuzz.example({ name: "spread", revision: "1", make: || [{ x: -10.0, y: 5.0 }, { x: 20.0, y: -3.0 }, { x: 4.0, y: 12.0 }] }),
		],
	}),
	Fuzz.target_with({
		name: "geometry-corrupt-bytes",
		generator: Fuzz.list(Fuzz.u8, 64),
		test: |bytes| if (geometry_corrupt_ok(bytes)) Fuzz.keep else crash "Geometry.from_bytes rejected or crashed unexpectedly on arbitrary bytes.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "bad-magic", revision: "1", make: || [82, 71, 69, 79, 1, 1, 0, 0, 0] }),
			Fuzz.example({ name: "huge-counts", revision: "1", make: || [82, 71, 69, 79, 1, 255, 255, 255, 255] }),
		],
	}),
	Fuzz.target_with({
		name: "geometry-viewport",
		generator: Fuzz.map2(Fuzz.u8, Fuzz.u8, |w, h| (w.to_f64(), h.to_f64())),
		test: |(w, h)| if (viewport_ok(w, h)) Fuzz.keep else crash "Geometry.viewport_for_bounds returned non-finite or unclamped zoom.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "zero-bounds", revision: "1", make: || (0.0, 0.0) }),
			Fuzz.example({ name: "wide-bounds", revision: "1", make: || (255.0, 1.0) }),
		],
	}),
	Fuzz.target_with({
		name: "evidence-evaluate",
		generator: Fuzz.list(Fuzz.str, 16),
		test: |keys| if (evidence_ok(keys)) Fuzz.keep else crash "Evidence.evaluate accepted invalid input or altered valid observations.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "duplicates", revision: "1", make: || ["a", "b", "a"] }),
			Fuzz.example({ name: "valid", revision: "1", make: || ["rev", "cost", "margin"] }),
		],
	}),
])

radix_order_ok : List(U64) -> Bool
radix_order_ok = |keys| {
	tagged = keys.map_with_index(|key, index| { key, index })
	sorted = Radix.order(tagged, |item| item.key)
	same_len = sorted.len() == tagged.len()
	var $ordered_and_stable = Bool.True
	var $i = 1.U64
	while $i < sorted.len() {
		prev = sorted.get($i - 1) ?? crash "data/correctness.radix_order_ok: prev index out of bounds"
		cur = sorted.get($i) ?? crash "data/correctness.radix_order_ok: cur index out of bounds"
		if prev.key > cur.key or (prev.key == cur.key and prev.index >= cur.index) {
			$ordered_and_stable = Bool.False
		}
		$i = $i + 1
	}
	# Verify permutation by sorting back by original index.
	restored = Radix.order(sorted, |item| item.index)
	same_len and $ordered_and_stable and restored == tagged
}

radix_float_ok : U64, U64 -> Bool
radix_float_ok = |a_bits, b_bits| {
	a = F64.from_bits(a_bits)
	b = F64.from_bits(b_bits)
	ka = Radix.float(a)
	kb = Radix.float(b)
	neg_inf_k = Radix.float(F64.from_bits(0xFFF0000000000000))
	pos_inf_k = Radix.float(F64.from_bits(0x7FF0000000000000))
	neg_zero_k = Radix.float(F64.from_bits(0x8000000000000000))
	pos_zero_k = Radix.float(0.0)
	nan_k = Radix.float(F64.from_bits(0x7FF8000000000000))

	zero_eq = neg_zero_k == pos_zero_k and pos_zero_k == 0x8000000000000000
	specials = neg_inf_k < pos_zero_k and pos_zero_k < pos_inf_k and pos_inf_k < nan_k
	order_ok =
		if a.is_finite() and b.is_finite() {
			if a < b {
				ka < kb
			} else if a > b {
				ka > kb
			} else {
				ka == kb
			}
		} else {
			Bool.True
		}
	nan_ok = (!is_nan(a) or ka > pos_inf_k) and (!is_nan(b) or kb > pos_inf_k)
	zero_eq and specials and order_ok and nan_ok
}

is_nan : F64 -> Bool
is_nan = |v| {
	bits = v.to_bits()
	bits.bitwise_and(0x7FF0000000000000) == 0x7FF0000000000000 and bits.bitwise_and(0x000FFFFFFFFFFFFF) != 0
}

round_dec_ok : U64, U8 -> Bool
round_dec_ok = |raw, raw_scale| {
	# Test both out-of-range scales and valid 0..=18 scales.
	if raw_scale > 18 {
		return Reports.round_dec({ value: 1.5, scale: raw_scale, mode: HalfEven }) == Err(ScaleOutOfRange)
	}
	scale = raw_scale
	# Construct signed Dec with fractional digits across all scales.
	signed_raw : I128
	signed_raw = if (raw % 2 == 0) raw.to_i128() else I128.negate(raw.to_i128())
	value = Dec.from_attos(signed_raw * 500_000_000_000_000)

	modes : List(Reports.RoundingMode)
	modes = [HalfEven, HalfUp, Down, Up, Truncate]
	modes_ok = modes.all(
		|mode| match (Reports.round_dec({ value, scale, mode }), oracle_round(value, scale, mode)) {
			(Ok(actual), Ok(expected)) =>
				actual == expected
					and Reports.round_dec({ value: actual, scale, mode }) == Ok(actual)
			(Err(Overflow), Err(Overflow)) => Bool.True
			_ => Bool.False
		},
	)
	bracket_ok = match (Reports.round_dec({ value, scale, mode: Down }), Reports.round_dec({ value, scale, mode: Up })) {
		(Ok(lo), Ok(hi)) => lo <= value and value <= hi
		_ => Bool.False
	}
	extremes_ok =
		Reports.round_dec({ value: Dec.highest, scale: 0, mode: Up }) == Err(Overflow)
			and Reports.round_dec({ value: Dec.lowest, scale: 0, mode: Down }) == Err(Overflow)
	modes_ok and bracket_ok and extremes_ok
}

oracle_round : Dec, U8, Reports.RoundingMode -> Try(Dec, [Overflow])
oracle_round = |value, scale, mode| {
	if scale == 18 {
		return Ok(value)
	}
	var $factor = 1.I128
	var $k = 0.U8
	while $k < 18 - scale {
		$factor = $factor * 10
		$k = $k + 1
	}
	raw = Dec.to_attos(value)
	is_neg = raw < 0
	q_abs = if (is_neg) I128.negate(raw // $factor) else raw // $factor
	r_abs = if (is_neg) I128.negate(raw % $factor) else raw % $factor
	if r_abs == 0 {
		return Ok(value)
	}
	twice_r = r_abs * 2
	round_mag_up = match mode {
		Truncate => Bool.False
		Down => is_neg
		Up => !is_neg
		HalfUp => twice_r >= $factor
		HalfEven => twice_r > $factor or (twice_r == $factor and (q_abs % 2) == 1)
	}
	final_mag = if (round_mag_up) q_abs + 1 else q_abs
	final_q = if (is_neg) I128.negate(final_mag) else final_mag
	scaled = I128.times_try(final_q, $factor) ? |_| Overflow
	Ok(Dec.from_attos(scaled))
}

has_formula_prefix : Str -> Bool
has_formula_prefix = |text| {
	raw = text.to_utf8()
	var $i = 0.U64
	while raw.get($i) == Ok(' ') {
		$i = $i + 1
	}
	check = |b| b == '=' or b == '+' or b == '-' or b == '@' or b == '\t' or b == '\r'
	match raw.get($i) {
		Ok(b) => check(b)
		Err(_) => Bool.False
	}
}

reports_ok : List(Str) -> Bool
reports_ok = |texts| {
	if texts.is_empty() {
		return Reports.freeze({
			title: "Empty",
			columns: [{ key: "t", heading: "Text", unit: "" }],
			rows: [],
			sources: [],
		}) == Err(EmptySnapshot)
	}
	props = {
		title: "Check",
		columns: [
			{ key: "text", heading: "Text", unit: "" },
			{ key: "amt", heading: "Amount", unit: "USD" },
		],
		rows: texts.map_with_index(
			|text, index| {
				key: "r${index.to_str()}",
				label: text,
				cells: [Text(text), Amount(index.to_dec() * -1.25)],
			},
		),
		sources: ["spec"],
	}
	match (Reports.freeze(props), Reports.freeze(props)) {
		(Ok(s1), Ok(s2)) => {
			sheet = Reports.table(s1)
			header_len = sheet.header.len()
			rows_match_iter = s1.iter().collect() == sheet.rows
			all_lengths_ok = sheet.rows.all(|row| row.len() == header_len)
			all_safe = sheet.rows.all(
				|row| match row {
					[key_cell, label_cell, text_cell, ..] =>
						!has_formula_prefix(key_cell) and !has_formula_prefix(label_cell) and !has_formula_prefix(text_cell)
					_ => Bool.False
				},
			)
			s1 == s2
				and sheet.rows.len() == texts.len()
				and rows_match_iter
				and all_lengths_ok
				and all_safe
				and !s1.to_inspect().is_empty()
		}
		_ => Bool.False
	}
}

mark_ids_ok : List({ bucket : U32, value : U8 }) -> Bool
mark_ids_ok = |marks| {
	spec = {
		bucket: |m| m.bucket,
		is_same: |a, b| a.value == b.value,
		identity: |m| m.value.to_str(),
	}
	ids = MarkIds.assign(marks, spec)
	if ids.len() != marks.len() {
		return Bool.False
	}
	var $i = 0.U64
	while $i < marks.len() {
		mi = marks.get($i) ?? crash "data/correctness.mark_ids_ok: mark i out of bounds"
		idi = ids.get($i) ?? crash "data/correctness.mark_ids_ok: id i out of bounds"
		var $j = 0.U64
		while $j < marks.len() {
			mj = marks.get($j) ?? crash "data/correctness.mark_ids_ok: mark j out of bounds"
			idj = ids.get($j) ?? crash "data/correctness.mark_ids_ok: id j out of bounds"
			should_match = mi.bucket == mj.bucket and mi.value == mj.value
			if (idi == idj) != should_match {
				return Bool.False
			}
			$j = $j + 1
		}
		$i = $i + 1
	}
	unrelated = { bucket: 999999.U32, value: 250.U8 }
	with_extra = MarkIds.assign(marks.append(unrelated), spec)
	with_extra.take_first(marks.len()) == ids
}

geometry_ok : List(Geometry.Point) -> Bool
geometry_ok = |pts| {
	if pts.is_empty() {
		return Geometry.build([]) == Err(EmptyFeatures)
	}
	feature = { id: "f1", shape: Polyline(pts) }
	if !pts.all(|p| p.x.is_finite() and p.y.is_finite()) {
		return Geometry.build([feature]) == Err(NonFiniteCoordinate)
	}
	nan_check = Geometry.build([{ id: "bad", shape: Points([{ x: F64.from_bits(0x7FF8000000000000), y: 0.0 }]) }]) == Err(NonFiniteCoordinate)
	match Geometry.build([feature]) {
		Ok(g) => {
			b = g.bounds()
			in_bounds = pts.all(|p| p.x >= b.min_x and p.x <= b.max_x and p.y >= b.min_y and p.y <= b.max_y)
			nan_check
				and in_bounds
				and Geometry.from_bytes(g.to_bytes()) == Ok(g)
				and g.iter().collect() == g.features()
				and !g.to_inspect().is_empty()
		}
		Err(_) => Bool.False
	}
}

geometry_corrupt_ok : List(U8) -> Bool
geometry_corrupt_ok = |bytes| match Geometry.from_bytes(bytes) {
	Ok(_) | Err(CorruptBytes) | Err(NonFiniteCoordinate) | Err(TooManyVertices(_)) => Bool.True
	_ => Bool.False
}

viewport_ok : F64, F64 -> Bool
viewport_ok = |span_w, span_h| {
	vp = Geometry.viewport_for_bounds({
		bounds: { min_x: 0.0, min_y: 0.0, max_x: span_w, max_y: span_h },
		width: 400.0,
		height: 300.0,
		padding: 16.0,
		min_zoom: 0.25,
		max_zoom: 16.0,
	})
	vp.zoom.is_finite() and vp.zoom >= 0.25 and vp.zoom <= 16.0
}

evidence_ok : List(Str) -> Bool
evidence_ok = |keys| {
	if keys.is_empty() {
		return Evidence.evaluate([]) == Err(EmptyEvidence)
	}
	measures = keys.map_with_index(|key, i| { key, label: "Metric ${i.to_str()}", value: i.to_f64(), unit: "u", source: "s" })
	match Evidence.evaluate(measures) {
		Ok(obs) => obs.len() == keys.len() and obs.all(|o| o.value.is_finite())
		Err(DuplicateKey(_)) | Err(InvalidMeasurement(_)) => Bool.True
		Err(EmptyEvidence) => Bool.False
	}
}
