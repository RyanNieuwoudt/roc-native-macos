## Exact decimal rounding and validated report snapshots for table export.
##
## Exact amounts use Roc's builtin `Dec` (128-bit fixed-point decimal with 18
## fractional places). [table] returns cells ready for `CSV.encode` from
## `roc-parser` and neutralizes spreadsheet formula prefixes in text cells.
## This module imports no package. Run [freeze] in a `Worker.task` for large
## datasets.
Reports := [].{

	## Rounding direction for [round_dec].
	##
	## - `HalfEven`: round ties to an even last digit (banker's rounding).
	## - `HalfUp`: round ties away from zero.
	## - `Down`: round toward negative infinity.
	## - `Up`: round toward positive infinity.
	## - `Truncate`: round toward zero.
	RoundingMode : [HalfEven, HalfUp, Down, Up, Truncate]

	## Why [freeze] could not construct a [Snapshot].
	##
	## - `EmptySnapshot`: no columns or no rows were supplied.
	## - `DuplicateKey`: two columns or two rows share the same `key`.
	## - `MismatchedColumns`: a row's cell count does not match `columns`.
	Error : [EmptySnapshot, DuplicateKey(Str), MismatchedColumns]

	## One value column in a frozen report.
	Column : {
		key : Str,
		heading : Str,
		unit : Str,
	}

	## One value cell inside a frozen report row.
	##
	## `Text` cells are guarded against spreadsheet formula injection by
	## prefixing `'` when they begin with `=`, `+`, `-`, `@`, `\t`, or `\r`
	## (including after leading whitespace). `Amount` cells format exact `Dec`
	## values without a formula prefix so negative numbers remain numeric.
	Cell : [Text(Str), Amount(Dec)]

	## One row in a frozen report.
	Row : {
		key : Str,
		label : Str,
		cells : List(Cell),
	}

	## Input record for [freeze].
	FreezeProps : {
		title : Str,
		columns : List(Column),
		rows : List(Row),
		sources : List(Str),
	}

	## An immutable, validated report snapshot.
	Snapshot :: {
		title : Str,
		header : List(Str),
		rows : List(List(Str)),
		sources : List(Str),
	}.{

		## Lazily iterate the snapshot's formatted rows with an exact size hint.
		iter : Snapshot -> Iter(List(Str))
		iter = |Snapshot.({ rows, .. })| {
			count = rows.len()
			Iter.custom(
				0.U64,
				Ok(count),
				|index|
					if index >= count {
						Err(NoMore)
					} else {
						match rows.get(index) {
							Ok(row) => Ok((row, index + 1))
							Err(_) => Err(NoMore)
						}
					},
			)
		}

		## Concise summary for `inspect` and `dbg`.
		to_inspect : Snapshot -> Str
		to_inspect = |Snapshot.({ title, header, rows, sources })|
			"Reports.Snapshot(${Str.inspect(title)}, ${rows.len().to_str()} rows, ${header.len().to_str()} cols, ${sources.len().to_str()} sources)"

		is_eq : _
	}

	## Round a `Dec` value to `scale` fractional decimal places (`0..=18`).
	##
	## Returns `Err(ScaleOutOfRange)` when `scale > 18`, and `Err(Overflow)`
	## when applying the rounding carry would exceed `Dec`'s `I128` range.
	round_dec : { value : Dec, scale : U8, mode : RoundingMode } -> Try(Dec, [ScaleOutOfRange, Overflow])
	round_dec = |{ value, scale, mode }| {
		if scale > 18 {
			return Err(ScaleOutOfRange)
		}
		if scale == 18 {
			return Ok(value)
		}

		factor = pow10_i128(18 - scale)
		raw = Dec.to_attos(value)
		q = raw // factor
		r = raw % factor

		if r == 0 {
			return Ok(value)
		}

		abs_r = if (r < 0) I128.negate(r) else r
		half = factor // 2
		q_odd = (q % 2) != 0
		sign : I128
		sign = if (r > 0) 1 else -1

		delta : I128
		delta = match mode {
			Truncate => 0
			Down => if (r < 0) -1 else 0
			Up => if (r > 0) 1 else 0
			HalfUp => if (abs_r >= half) sign else 0
			HalfEven =>
				if abs_r > half {
					sign
				} else if abs_r == half and q_odd {
					sign
				} else {
					0
				}
		}

		# `factor >= 10`, so `q + delta` cannot overflow `I128`.
		q_adj = q + delta
		scaled = I128.times_try(q_adj, factor) ? |_| Overflow
		Ok(Dec.from_attos(scaled))
	}

	## Validate and freeze columns, rows, and source notes into a [Snapshot].
	##
	## Header cells start with `["Key", "Label"]`, followed by each column's
	## heading (with ` (${unit})` when `unit` is non-empty).
	freeze : FreezeProps -> Try(Snapshot, Error)
	freeze = |{ title, columns, rows, sources }| {
		if columns.is_empty() or rows.is_empty() {
			return Err(EmptySnapshot)
		}

		var $seen_cols = Dict.with_capacity(columns.len())
		var $header = List.with_capacity(columns.len() + 2)
		$header = $header.append("Key").append("Label")
		for col in columns {
			match $seen_cols.get(col.key) {
				Ok(_) => return Err(DuplicateKey(col.key))
				Err(_) => {
					$seen_cols = $seen_cols.insert(col.key, {})
				}
			}
			heading = if (col.unit.is_empty()) col.heading else "${col.heading} (${col.unit})"
			$header = $header.append(guard_formula(heading))
		}

		col_count = columns.len()
		var $seen_rows = Dict.with_capacity(rows.len())
		var $table_rows = List.with_capacity(rows.len())
		for row in rows {
			if row.cells.len() != col_count {
				return Err(MismatchedColumns)
			}
			match $seen_rows.get(row.key) {
				Ok(_) => return Err(DuplicateKey(row.key))
				Err(_) => {
					$seen_rows = $seen_rows.insert(row.key, {})
				}
			}
			var $cells = List.with_capacity(col_count + 2)
			$cells = $cells.append(guard_formula(row.key)).append(guard_formula(row.label))
			for cell in row.cells {
				$cells = $cells.append(
					match cell {
						Text(text) => guard_formula(text)
						Amount(amount) => amount.to_str()
					},
				)
			}
			$table_rows = $table_rows.append($cells)
		}

		Ok(Snapshot.({ title, header: $header, rows: $table_rows, sources }))
	}

	## Return the snapshot's header and formatted rows for CSV encoding.
	table : Snapshot -> { header : List(Str), rows : List(List(Str)) }
	table = |Snapshot.({ header, rows, .. })| { header, rows }
}

pow10_i128 : U8 -> I128
pow10_i128 = |exponent| {
	var $result = 1.I128
	var $i = 0.U8
	while $i < exponent {
		$result = $result * 10
		$i = $i + 1
	}
	$result
}

is_formula_prefix : U8 -> Bool
is_formula_prefix = |byte|
	byte == '=' or byte == '+' or byte == '-' or byte == '@' or byte == '\t' or byte == '\r'

guard_formula : Str -> Str
guard_formula = |text| {
	raw = text.to_utf8()
	var $i = 0.U64
	while raw.get($i) == Ok(' ') {
		$i = $i + 1
	}
	space_trimmed_danger = match raw.get($i) {
		Ok(byte) => is_formula_prefix(byte)
		Err(_) => Bool.False
	}
	ws_trimmed_danger = match text.trim_start().to_utf8().first() {
		Ok(byte) => is_formula_prefix(byte)
		Err(_) => Bool.False
	}
	if (space_trimmed_danger or ws_trimmed_danger) "'${text}" else text
}

## Scale above 18 returns ScaleOutOfRange.
expect Reports.round_dec({ value: 1.5, scale: 19, mode: HalfEven }) == Err(ScaleOutOfRange)

## Scale 18 preserves full precision.
expect Reports.round_dec({ value: 1.123456789012345678, scale: 18, mode: HalfEven }) == Ok(1.123456789012345678)

## Midpoint ties for HalfEven and HalfUp on positive and negative values.
expect {
	cases = [
		(0.5.Dec, 0.Dec, 1.Dec),
		(1.5.Dec, 2.Dec, 2.Dec),
		(2.5.Dec, 2.Dec, 3.Dec),
		(3.5.Dec, 4.Dec, 4.Dec),
		(-0.5.Dec, 0.Dec, -1.Dec),
		(-1.5.Dec, -2.Dec, -2.Dec),
		(-2.5.Dec, -2.Dec, -3.Dec),
		(-3.5.Dec, -4.Dec, -4.Dec),
	]
	cases.all(
		|(value, expected_even, expected_up)|
			Reports.round_dec({ value, scale: 0, mode: HalfEven }) == Ok(expected_even)
				and Reports.round_dec({ value, scale: 0, mode: HalfUp }) == Ok(expected_up),
	)
}

## Down, Up, and Truncate match their mathematical definitions on negative values.
expect {
	Reports.round_dec({ value: 1.9, scale: 0, mode: Down }) == Ok(1.0)
		and Reports.round_dec({ value: 1.1, scale: 0, mode: Up }) == Ok(2.0)
		and Reports.round_dec({ value: 1.9, scale: 0, mode: Truncate }) == Ok(1.0)
		and Reports.round_dec({ value: -1.1, scale: 0, mode: Down }) == Ok(-2.0)
		and Reports.round_dec({ value: -1.9, scale: 0, mode: Up }) == Ok(-1.0)
		and Reports.round_dec({ value: -1.9, scale: 0, mode: Truncate }) == Ok(-1.0)
		and Reports.round_dec({ value: -1.0, scale: 0, mode: Down }) == Ok(-1.0)
		and Reports.round_dec({ value: -1.0, scale: 0, mode: Up }) == Ok(-1.0)
}

## Decimal scale rounding at 2 places.
expect {
	Reports.round_dec({ value: 1.005, scale: 2, mode: HalfEven }) == Ok(1.00)
		and Reports.round_dec({ value: 1.015, scale: 2, mode: HalfEven }) == Ok(1.02)
		and Reports.round_dec({ value: -1.005, scale: 2, mode: HalfUp }) == Ok(-1.01)
		and Reports.round_dec({ value: -1.005, scale: 2, mode: HalfEven }) == Ok(-1.00)
}

## Overflow near Dec extremes returns Err(Overflow) while in-range rounding returns exact integers.
expect {
	Reports.round_dec({ value: Dec.highest, scale: 0, mode: Up }) == Err(Overflow)
		and Reports.round_dec({ value: Dec.highest, scale: 0, mode: HalfUp }) == Err(Overflow)
		and Reports.round_dec({ value: Dec.lowest, scale: 0, mode: Down }) == Err(Overflow)
		and Reports.round_dec({ value: Dec.lowest, scale: 0, mode: HalfUp }) == Err(Overflow)
		and Reports.round_dec({ value: Dec.highest, scale: 0, mode: Down }) == Ok(Dec.from_attos((Dec.to_attos(Dec.highest) // 1_000_000_000_000_000_000) * 1_000_000_000_000_000_000))
		and Reports.round_dec({ value: Dec.lowest, scale: 0, mode: Up }) == Ok(Dec.from_attos((Dec.to_attos(Dec.lowest) // 1_000_000_000_000_000_000) * 1_000_000_000_000_000_000))
}

## Freezing validates empty inputs, duplicate keys, and mismatched columns.
expect {
	col = { key: "net", heading: "Net", unit: "USD" }
	row = { key: "r1", label: "Q1", cells: [Amount(10.50)] }
	Reports.freeze({ title: "Empty rows", columns: [col], rows: [], sources: [] }) == Err(EmptySnapshot)
		and Reports.freeze({ title: "Empty cols", columns: [], rows: [row], sources: [] }) == Err(EmptySnapshot)
		and Reports.freeze({ title: "Dup row", columns: [col], rows: [row, row], sources: [] }) == Err(DuplicateKey("r1"))
		and Reports.freeze({ title: "Dup col", columns: [col, col], rows: [{ key: "r1", label: "Q1", cells: [Amount(1), Amount(2)] }], sources: [] }) == Err(DuplicateKey("net"))
		and Reports.freeze({ title: "Mismatch", columns: [col], rows: [{ key: "r1", label: "Q1", cells: [] }], sources: [] }) == Err(MismatchedColumns)
}

## Table cells neutralize formula prefixes while preserving negative Dec amounts,
## and Snapshot.iter yields the exact same rows as Reports.table.
expect {
	snapshot = Reports.freeze({
		title: "Q1",
		columns: [
			{ key: "note", heading: "Note", unit: "" },
			{ key: "net", heading: "Net", unit: "USD" },
		],
		rows: [
			{ key: "r1", label: "Alpha", cells: [Text("=1+1"), Amount(-12.50)] },
			{ key: "r2", label: "  @cmd", cells: [Text("+2"), Amount(3.25)] },
			{ key: "r3", label: "-neg", cells: [Text("\tfoo"), Amount(0)] },
			{ key: "r4", label: "Safe", cells: [Text("\rbar"), Amount(42.0)] },
		],
		sources: ["ledger.csv"],
	})
	match snapshot {
		Ok(s) => {
			sheet = Reports.table(s)
			sheet.header == ["Key", "Label", "Note", "Net (USD)"]
				and sheet.rows
					== [
						["r1", "Alpha", "'=1+1", "-12.5"],
						["r2", "'  @cmd", "'+2", "3.25"],
						["r3", "'-neg", "'\tfoo", "0.0"],
						["r4", "Safe", "'\rbar", "42.0"],
					]
				and s.iter().collect() == sheet.rows
				and !s.to_inspect().is_empty()
		}
		Err(_) => Bool.False
	}
}
