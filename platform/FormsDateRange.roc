import time.GregorianDate

## Inclusive Gregorian date ranges, named relative presets, and range parsing.
##
## Dates use `roc-time`'s `GregorianDate` directly; this module defines only
## ranges and preset resolution that `roc-time` does not provide.
FormsDateRange := [].{

	## Two dates with `start` on or before `end`, both included.
	DateRange := { start : GregorianDate, end : GregorianDate }.{
		is_eq : _
	}

	## Named calendar presets resolved against a supplied `today` date.
	DateRangePreset : [
		Today,
		Yesterday,
		Last7Days,
		Last30Days,
		ThisMonth,
		LastMonth,
		MonthToDate,
		PreviousMonth,
		QuarterToDate,
		YearToDate,
		CustomDays({ key : Str, label : Str, days : U32 }),
		CustomRange({ key : Str, label : Str, range : DateRange }),
	]

	## Why [parse_date_range] rejected an input string.
	ParseError : [Empty, BadFormat, InvalidDate]

	## Default presets shown by [Forms.date_range_field].
	default_presets : List(DateRangePreset)
	default_presets = [Today, Last7Days, Last30Days, ThisMonth, QuarterToDate]

	## Stable unique key for a [DateRangePreset], suitable for choice controls.
	preset_key : DateRangePreset -> Str
	preset_key = |preset| match preset {
		Today => "today"
		Yesterday => "yesterday"
		Last7Days => "last_7_days"
		Last30Days => "last_30_days"
		ThisMonth => "this_month"
		LastMonth => "last_month"
		MonthToDate => "month_to_date"
		PreviousMonth => "previous_month"
		QuarterToDate => "quarter_to_date"
		YearToDate => "year_to_date"
		CustomDays({ key, .. }) => "custom_days:${key}"
		CustomRange({ key, .. }) => "custom_range:${key}"
	}

	## Human-readable label for a [DateRangePreset].
	preset_label : DateRangePreset -> Str
	preset_label = |preset| match preset {
		Today => "Today"
		Yesterday => "Yesterday"
		Last7Days => "Last 7 Days"
		Last30Days => "Last 30 Days"
		ThisMonth => "This Month"
		LastMonth => "Last Month"
		MonthToDate => "Month to Date"
		PreviousMonth => "Previous Month"
		QuarterToDate => "Quarter to Date"
		YearToDate => "Year to Date"
		CustomDays({ label, .. }) => label
		CustomRange({ label, .. }) => label
	}

	## Construct a [DateRange] ordered so `start <= end`.
	from_bounds : GregorianDate, GregorianDate -> DateRange
	from_bounds = |a, b| if a <= b {
		DateRange.({ start: a, end: b })
	} else {
		DateRange.({ start: b, end: a })
	}

	## Replace the start date. If it passes `end`, both ends become `next_start`.
	set_start : DateRange, GregorianDate -> DateRange
	set_start = |DateRange.({ end, .. }), next_start| if next_start > end {
		DateRange.({ start: next_start, end: next_start })
	} else {
		DateRange.({ start: next_start, end })
	}

	## Replace the end date. If it precedes `start`, both ends become `next_end`.
	set_end : DateRange, GregorianDate -> DateRange
	set_end = |DateRange.({ start, .. }), next_end| if next_end < start {
		DateRange.({ start: next_end, end: next_end })
	} else {
		DateRange.({ start, end: next_end })
	}

	## Resolve the preset in `presets` whose [preset_key] equals `key`.
	resolve_preset_by_key : List(DateRangePreset), Str, GregorianDate -> Try(DateRange, [UnknownPreset])
	resolve_preset_by_key = |presets, key, today| match presets.find_first(|p| preset_key(p) == key) {
		Ok(preset) => Ok(resolve_preset(preset, today))
		Err(_) => Err(UnknownPreset)
	}

	## Return the [preset_key] of the first preset matching `range` for `today`,
	## or `""` when `range` does not match any listed preset.
	matching_preset_key : List(DateRangePreset), DateRange, GregorianDate -> Str
	matching_preset_key = |presets, range, today| match presets.find_first(|p| resolve_preset(p, today) == range) {
		Ok(preset) => preset_key(preset)
		Err(_) => ""
	}

	## Count the inclusive number of calendar days in `range` (always at least 1).
	days : DateRange -> U64
	days = |DateRange.({ start, end })| {
		diff = day_number_of(end) - day_number_of(start)
		match I64.to_u64_try(diff + 1) {
			Ok(count) => count
			Err(_) => crash "FormsDateRange.days: start must precede or equal end"
		}
	}

	## Format a range as canonical ISO text (`YYYY-MM-DD..YYYY-MM-DD`).
	to_text : DateRange -> Str
	to_text = |DateRange.({ start, end })| "${start.to_text()}..${end.to_text()}"

	## Resolve a [DateRangePreset] relative to `today`.
	resolve_preset : DateRangePreset, GregorianDate -> DateRange
	resolve_preset = |preset, today| {
		fields = today.to_fields()
		match preset {
			Today => DateRange.({ start: today, end: today })
			Yesterday => {
				d = shift_clamped(today, -1)
				DateRange.({ start: d, end: d })
			}
			Last7Days => DateRange.({ start: shift_clamped(today, -6), end: today })
			Last30Days => DateRange.({ start: shift_clamped(today, -29), end: today })
			ThisMonth => month_range(fields.year, fields.month, today)
			LastMonth | PreviousMonth => {
				(py, pm) = if fields.month == 1 {
					(fields.year - 1, 12.U8)
				} else {
					(fields.year, fields.month - 1)
				}
				month_range(py, pm, today)
			}
			MonthToDate => {
				start = GregorianDate.from_fields({ year: fields.year, month: fields.month, day: 1 }) ?? crash "FormsDateRange.resolve_preset: day 1 of current month must be valid"
				from_bounds(start, today)
			}
			QuarterToDate => {
				quarter_month = ((fields.month - 1) // 3) * 3 + 1
				start = GregorianDate.from_fields({ year: fields.year, month: quarter_month, day: 1 }) ?? crash "FormsDateRange.resolve_preset: day 1 of quarter start month must be valid"
				from_bounds(start, today)
			}
			YearToDate => {
				start = GregorianDate.from_fields({ year: fields.year, month: 1, day: 1 }) ?? crash "FormsDateRange.resolve_preset: January 1 of current year must be valid"
				from_bounds(start, today)
			}
			CustomDays({ days: count, .. }) => {
				span = if (count == 0) 0.I64 else count.to_i64() - 1
				DateRange.({ start: shift_clamped(today, -span), end: today })
			}
			CustomRange({ range, .. }) => from_bounds(range.start, range.end)
		}
	}

	## Parse a date range written as `start..end` or `start to end`.
	##
	## Returns `Err(Empty)` for blank input, `Err(BadFormat)` when there is not
	## exactly one separator, and `Err(InvalidDate)` when either endpoint is
	## invalid or `start > end`.
	parse_date_range : Str -> Try(DateRange, ParseError)
	parse_date_range = |raw| {
		trimmed = raw.trim()
		if trimmed.is_empty() {
			return Err(Empty)
		}
		parts = match trimmed.split_on("..") {
			[left, right] => [left, right]
			[_] => trimmed.split_on(" to ")
			_ => return Err(BadFormat)
		}
		match parts {
			[left_raw, right_raw] => {
				start = GregorianDate.parse(left_raw.trim()) ? |_| InvalidDate
				end = GregorianDate.parse(right_raw.trim()) ? |_| InvalidDate
				if start > end {
					Err(InvalidDate)
				} else {
					Ok(DateRange.({ start, end }))
				}
			}
			_ => Err(BadFormat)
		}
	}
}

day_number_of : GregorianDate -> I64
day_number_of = |date| date.to_civil_day().to_day_number()

shift_clamped : GregorianDate, I64 -> GregorianDate
shift_clamped = |date, delta| GregorianDate.add_days(date, delta) ?? date

month_range : I64, U8, GregorianDate -> FormsDateRange.DateRange
month_range = |year, month, fallback| {
	length = match GregorianDate.days_in_month(year, month) {
		Ok(value) => value
		Err(_) => return FormsDateRange.DateRange.({ start: fallback, end: fallback })
	}
	start = match GregorianDate.from_fields({ year, month, day: 1 }) {
		Ok(value) => value
		Err(_) => return FormsDateRange.DateRange.({ start: fallback, end: fallback })
	}
	end = match GregorianDate.from_fields({ year, month, day: length }) {
		Ok(value) => value
		Err(_) => return FormsDateRange.DateRange.({ start: fallback, end: fallback })
	}
	FormsDateRange.DateRange.({ start, end })
}

## from_bounds orders reversed endpoints, counts inclusive days, and round-trips through to_text/parse_date_range.
expect {
	a = GregorianDate.from_fields({ year: 2026, month: 5, day: 10 }) ?? crash "FormsDateRange expect: valid date"
	b = GregorianDate.from_fields({ year: 2026, month: 5, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	r = FormsDateRange.from_bounds(a, b)
	r.start == b and r.end == a and FormsDateRange.days(r) == 10
		and FormsDateRange.parse_date_range(FormsDateRange.to_text(r)) == Ok(r)
}

## parse_date_range distinguishes empty, malformed, invalid calendar date, and reversed bounds.
expect {
	FormsDateRange.parse_date_range("") == Err(Empty)
		and FormsDateRange.parse_date_range("   ") == Err(Empty)
		and FormsDateRange.parse_date_range("2026-01-01") == Err(BadFormat)
		and FormsDateRange.parse_date_range("2026-01-01..2026-01-02..2026-01-03") == Err(BadFormat)
		and FormsDateRange.parse_date_range("2026-02-30..2026-03-01") == Err(InvalidDate)
		and FormsDateRange.parse_date_range("2026-03-02..2026-03-01") == Err(InvalidDate)
}

## Relative calendar presets resolve accurately across leap-year February boundaries.
expect {
	today = GregorianDate.from_fields({ year: 2024, month: 3, day: 15 }) ?? crash "FormsDateRange expect: valid date"
	mar1 = GregorianDate.from_fields({ year: 2024, month: 3, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	mar31 = GregorianDate.from_fields({ year: 2024, month: 3, day: 31 }) ?? crash "FormsDateRange expect: valid date"
	feb1 = GregorianDate.from_fields({ year: 2024, month: 2, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	feb29 = GregorianDate.from_fields({ year: 2024, month: 2, day: 29 }) ?? crash "FormsDateRange expect: valid date"
	jan1 = GregorianDate.from_fields({ year: 2024, month: 1, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	this_m = FormsDateRange.resolve_preset(ThisMonth, today)
	last_m = FormsDateRange.resolve_preset(LastMonth, today)
	prev_m = FormsDateRange.resolve_preset(PreviousMonth, today)
	qtd = FormsDateRange.resolve_preset(QuarterToDate, today)
	ytd = FormsDateRange.resolve_preset(YearToDate, today)
	last7 = FormsDateRange.resolve_preset(Last7Days, today)
	last30 = FormsDateRange.resolve_preset(Last30Days, today)
	this_m.start == mar1
		and this_m.end == mar31
		and last_m == prev_m
		and last_m.start == feb1
		and last_m.end == feb29
		and FormsDateRange.days(last_m) == 29
		and qtd.start == jan1
		and ytd.start == jan1
		and FormsDateRange.days(last7) == 7
		and FormsDateRange.days(last30) == 30
}

## LastMonth wraps across the year boundary from January to December of the prior year.
expect {
	jan1 = GregorianDate.from_fields({ year: 2026, month: 1, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	dec1 = GregorianDate.from_fields({ year: 2025, month: 12, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	dec31 = GregorianDate.from_fields({ year: 2025, month: 12, day: 31 }) ?? crash "FormsDateRange expect: valid date"
	last_m = FormsDateRange.resolve_preset(LastMonth, jan1)
	last_m.start == dec1 and last_m.end == dec31
}

## Full GregorianDate span (year 1 through 9999) counts days and round-trips through text.
expect {
	y1 = GregorianDate.from_fields({ year: 1, month: 1, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	y9999 = GregorianDate.from_fields({ year: 9999, month: 12, day: 31 }) ?? crash "FormsDateRange expect: valid date"
	FormsDateRange.days(FormsDateRange.from_bounds(y1, y9999)) == 3652059
		and FormsDateRange.parse_date_range(FormsDateRange.to_text(FormsDateRange.from_bounds(y1, y9999))) == Ok(FormsDateRange.from_bounds(y1, y9999))
}

## days agrees with add_days(1) stepping across the 2020 leap day.
expect {
	var $cur = GregorianDate.from_fields({ year: 2020, month: 2, day: 25 }) ?? crash "FormsDateRange expect: valid date"
	start = $cur
	var $steps = 0.U64
	var $ok = Bool.True
	while $steps < 12 {
		$ok = $ok and FormsDateRange.days(FormsDateRange.from_bounds(start, $cur)) == $steps + 1
		$cur = GregorianDate.add_days($cur, 1) ?? crash "FormsDateRange expect: add_days failed inside 2020"
		$steps = $steps + 1
	}
	$ok
}

## set_start and set_end collapse crossed endpoints, and preset lookup matches keys and labels.
expect {
	d1 = GregorianDate.from_fields({ year: 2026, month: 5, day: 1 }) ?? crash "FormsDateRange expect: valid date"
	d2 = GregorianDate.from_fields({ year: 2026, month: 5, day: 10 }) ?? crash "FormsDateRange expect: valid date"
	d3 = GregorianDate.from_fields({ year: 2026, month: 5, day: 20 }) ?? crash "FormsDateRange expect: valid date"
	d0 = GregorianDate.from_fields({ year: 2026, month: 4, day: 25 }) ?? crash "FormsDateRange expect: valid date"
	r = FormsDateRange.from_bounds(d1, d2)
	presets = FormsDateRange.default_presets
	FormsDateRange.set_start(r, d3) == FormsDateRange.DateRange.({ start: d3, end: d3 })
		and FormsDateRange.set_start(r, d0) == FormsDateRange.DateRange.({ start: d0, end: d2 })
		and FormsDateRange.set_end(r, d0) == FormsDateRange.DateRange.({ start: d0, end: d0 })
		and FormsDateRange.set_end(r, d3) == FormsDateRange.DateRange.({ start: d1, end: d3 })
		and FormsDateRange.resolve_preset_by_key(presets, "last_7_days", d2) == Ok(FormsDateRange.resolve_preset(Last7Days, d2))
		and FormsDateRange.resolve_preset_by_key(presets, "missing", d2) == Err(UnknownPreset)
		and FormsDateRange.matching_preset_key(presets, FormsDateRange.resolve_preset(ThisMonth, d2), d2) == "this_month"
		and FormsDateRange.matching_preset_key(presets, r, d2) == ""
		and FormsDateRange.preset_label(LastMonth) == "Last Month"
}
