app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
}

import pf.Look
import pf.Signals
import pf.Program
import pf.ProgramCore
import pf.ServiceWire
import pf.SignalsUi as Ui
import star.Fuzz
import star.Star

target = Star.suite([
	Fuzz.target_with({
		name: "surface-mark-wire",
		generator: Fuzz.list(Fuzz.u8, 24),
		test: |sample| if (surface_marks_ok(sample)) Fuzz.keep else crash "A surface mark failed to encode defaults cleanly or round-trip its wire words.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "plain-defaults", revision: "1", make: || [0, 1, 2] }),
			Fuzz.example({ name: "all-variants", revision: "1", make: || [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15] }),
		],
	}),
	Fuzz.target_with({
		name: "surface-scene-bounds",
		generator: Fuzz.list(Fuzz.u8, 32),
		test: |sample| if (surface_bounds_ok(sample)) Fuzz.keep else crash "Surface dash or scene validation disagreed with the bounds.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "rotate-clip", revision: "1", make: || [4, 5, 6] }),
			Fuzz.example({ name: "deep-save", revision: "1", make: || List.repeat(0, 32) }),
		],
	}),
	Fuzz.target_with({
		name: "region-text",
		generator: Fuzz.list(
			Fuzz.map2(
				Fuzz.map2(Fuzz.str, Fuzz.str, |key, label| { key, label }),
				Fuzz.map2(Fuzz.u8, Fuzz.str, |n, text| { n, text }),
				|names, sample| (names.key, names.label, sample.text, sample.n),
			),
			64,
		),
		test: |samples| if (regions_ok(samples.map(|(key, label, text, n)| region(key, label, text, n)))) Fuzz.keep else crash "A drawing region failed to round-trip or shared its encoding with another region.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || [] }),
			Fuzz.example({ name: "absent-and-empty", revision: "1", make: || [("a", "A", "", 0), ("b", "B", "", 1)] }),
			Fuzz.example({ name: "escaped", revision: "1", make: || [("北\t南", "é\\t\\\n", "\r\n🎵\\", 1), ("a\r", "\n", "=", 3)] }),
			Fuzz.example({ name: "full", revision: "1", make: || List.repeat({}, 64).map_with_index(|_, i| (i.to_str(), "\r", "\n", 7)) }),
		],
	}),
	Fuzz.target_with({
		name: "shortcut-wire",
		generator: Fuzz.list(Fuzz.u8, 24),
		test: |sample| if (shortcut_ok(sample)) Fuzz.keep else crash "A shortcut lost a chord, changed its order or mounted duplicate attributes.",
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "plain", revision: "1", make: || [0] }),
			Fuzz.example({ name: "all-modifiers", revision: "1", make: || [15, 16, 9, 3, 4, 8, 1, 2, 4] }),
			Fuzz.example({ name: "multibyte", revision: "1", make: || [63, 32, 47, 32] }),
		],
	}),
	Fuzz.target_with({
		name: "accessible-label",
		generator: Fuzz.map2(
			Fuzz.u8,
			Fuzz.str,
			|kind, text| match kind % 6 {
				0 => ""
				1 => Str.repeat(" \t\n\r", kind.to_u64())
				2 => " ${text} \t"
				3 => Str.repeat("\u(200E)\u(200F)", kind.to_u64())
				4 => " \u(200B) "
				_ => text
			},
		),
		test: |raw| {
			if raw.trim().is_empty() {
				if Ui.accessible_label(raw) != Unnamed or Ui.label_attr_word(raw) != "" {
					crash "A blank label was named."
				}
			} else if Ui.accessible_label(raw) != Named(raw) or Ui.label_attr_word(raw).to_utf8() != raw.to_utf8() {
				crash "A nonblank label changed."
			}
			Fuzz.keep
		},
		show: Str.inspect,
		examples: [
			Fuzz.example({ name: "empty", revision: "1", make: || "" }),
			Fuzz.example({ name: "whitespace", revision: "1", make: || " \t\r\n" }),
			Fuzz.example({ name: "direction-marks", revision: "1", make: || "\u(200E)\u(200F)" }),
			Fuzz.example({ name: "zero-width-space", revision: "1", make: || "\u(200B)" }),
			Fuzz.example({ name: "verbatim", revision: "1", make: || "  音量 🎵  " }),
		],
	}),
])

shortcut_ok : List(U8) -> Bool
shortcut_ok = |sample| {
	chords = sample.map(chord)
	program = ProgramCore.program(|| Ui.shortcut(chords, { on_key: Signals.handle(|_| []) }))
	(_, commands, _) = (Program.driver(program).init)([])
	word = Str.join_with(sample.map(chord_word), "")
	name = ServiceWire.put_str([0, 8, 1, 0, 0, 0].concat(List.repeat(0, 13)), "ui-shortcut").append(0)
	keymap = ServiceWire.put_str([21, 1, 0, 0, 0, 4], word)
	listener = ServiceWire.put_str([11, 1, 0, 0, 0, 0, 0, 0, 0], "keydown").concat([4, 0, 0, 0, 0])
	commands == name.concat(keymap).concat(listener)
}

chord : U8 -> Signals.Chord
chord = |bits| {
	key = chord_key(bits)
	base = if (bits % 2 == 1) Ui.control(key) else Ui.plain_key(key)
	alt = if (bits // 2 % 2 == 1) Ui.with_alt(base) else base
	shift = if (bits // 4 % 2 == 1) Ui.with_shift(alt) else alt
	if (bits // 8 % 2 == 1) shift.primary() else shift
}

chord_word : U8 -> Str
chord_word = |bits| {
	key = chord_key(bits)
	ctrl = if (bits % 2 == 1) "C" else "-"
	alt = if (bits // 2 % 2 == 1) "A" else "-"
	shift = if (bits // 4 % 2 == 1) "S" else "-"
	primary = if (bits // 8 % 2 == 1) "P" else "-"
	"pa${ctrl}${alt}${shift}-${primary}${key.count_utf8_bytes().to_str()}:${key}"
}

chord_key : U8 -> Str
chord_key = |bits| match bits // 16 % 5 {
	0 => "a"
	1 => "ArrowRight"
	2 => " "
	3 => "é"
	_ => "⇥"
}

region : Str, Str, Str, U8 -> Ui.Region
region = |key, label, text, n| {
	x = n.to_f64()
	{
		key,
		label,
		value: if (n % 2 == 0) NoValue else Value(text),
		area: { x: x - 128, y: x / 4, width: x / 2, height: 255 - x },
	}
}

regions_ok : List(Ui.Region) -> Bool
regions_ok = |regions| {
	wire = Ui.regions_text(regions)
	if regions.is_empty() {
		return wire.is_empty()
	}
	lines = wire.split_on("\n")
	if lines.len() != regions.len() or wire.contains("\r") {
		return Bool.False
	}
	for (line, i) in lines.map_with_index(|line, i| (line, i)) {
		match (decode_region(line), regions.get(i)) {
			(Ok(decoded), Ok(original)) if decoded == original => {}
			_ => return Bool.False
		}
	}
	# Changing even one label, without changing the row count, needs a different wire value.
	other = regions.map_with_index(|r, i| if (i == 0) { ..r, label: "${r.label}\n" } else r)
	Ui.regions_text(other) != wire
}

decode_region : Str -> Try(Ui.Region, [InvalidRegion])
decode_region = |line| match line.split_on("\t") {
	[key, label, value, bounds] => {
		area = match bounds.split_on(" ") {
			[x, y, w, h] => {
				x: F64.from_str(x) ? |_| InvalidRegion,
				y: F64.from_str(y) ? |_| InvalidRegion,
				width: F64.from_str(w) ? |_| InvalidRegion,
				height: F64.from_str(h) ? |_| InvalidRegion,
			}
			_ => return Err(InvalidRegion)
		}
		reading = if value.is_empty() {
			NoValue
		} else if value.starts_with("=") {
			Value(decode_field(value.drop_prefix("="))?)
		} else {
			return Err(InvalidRegion)
		}
		Ok({ key: decode_field(key)?, label: decode_field(label)?, value: reading, area })
	}
	_ => Err(InvalidRegion)
}

## Read one escaped field without using the encoder's substitutions.
decode_field : Str -> Try(Str, [InvalidRegion])
decode_field = |encoded| {
	var $bytes = []
	var $escaping = Bool.False
	for byte in encoded.to_utf8() {
		if $escaping {
			$bytes = $bytes.append(
				match byte {
					'n' => '\n'
					'r' => '\r'
					't' => '\t'
					'\\' => '\\'
					_ => return Err(InvalidRegion)
				},
			)
			$escaping = Bool.False
		} else if byte == '\\' {
			$escaping = Bool.True
		} else {
			$bytes = $bytes.append(byte)
		}
	}
	if $escaping {
		Err(InvalidRegion)
	} else {
		Str.from_utf8($bytes).map_err(|_| InvalidRegion)
	}
}

surface_marks_ok : List(U8) -> Bool
surface_marks_ok = |sample| {
	marks = sample.map(gen_mark)
	lines = Look.scene_text(marks).split_on("\n")
	if marks.is_empty() {
		return Look.scene_text(marks).is_empty()
	}
	if lines.len() != marks.len() {
		return Bool.False
	}
	for (mark, i) in marks.map_with_index(|m, i| (m, i)) {
		line = lines.get(i) ?? ""
		ok = match mark {
			Stroke(_, pen) => {
				has_join = line.contains("join=")
				has_cap = line.contains("cap=")
				has_dash = line.contains("dash=")
				has_scaling = line.contains("scaling=")
				line.starts_with("stroke ")
					and has_join == (pen.join != RoundJoin)
					and has_cap == (pen.cap != RoundCap)
					and has_dash == (pen.dash != Solid)
					and has_scaling == (pen.scaling != WithScene)
			}
			FillEvenOdd(_, _) => line.starts_with("fill-evenodd ")
			Clip(_) => line.starts_with("clip ")
			Symbol(props) => {
				has_scaling = line.contains("scaling=with-scene")
				line.starts_with("symbol ") and has_scaling == (props.scaling == WithScene)
			}
			_ => Bool.True
		}
		if !ok {
			return Bool.False
		}
	}
	Bool.True
}

gen_mark : U8 -> Look.Mark
gen_mark = |b| {
	join = match b % 3 {
		0 => RoundJoin
		1 => MiterJoin
		_ => BevelJoin
	}
	cap = match (b // 3) % 3 {
		0 => RoundCap
		1 => ButtCap
		_ => SquareCap
	}
	scaling = if (b % 2 == 0) WithScene else Constant
	dash = if (b // 6 % 2 == 0) Solid else Dashed({ lengths: [5.0, 3.0], phase: 0.5 })
	kind = match b % 7 {
		0 => Circle
		1 => Square
		2 => Diamond
		3 => TriangleUp
		4 => TriangleDown
		5 => Cross
		_ => Plus
	}
	match b % 5 {
		0 => Stroke(Polyline([{ x: 0, y: 0 }, { x: 10, y: 0 }]), { color: Blue, width: Value(1.5), join, cap, dash, scaling })
		1 => FillEvenOdd(Rect({ x: 0, y: 0, width: 10, height: 10 }), Green)
		2 => Clip({ x: 0, y: 0, width: 20, height: 20 })
		3 => Symbol({ at: { x: 4, y: 8 }, size: 6, kind, fill: Fill(Red), stroke: if (b % 2 == 0) NoStroke else Stroke({ color: Blue, width: Value(1), join, cap }), scaling })
		_ => Stroke(Rect({ x: 1, y: 2, width: 3, height: 4 }), { color: Red, width: Value(2) })
	}
}

## Empty dash list is rejected.
expect Look.validate_dash(Dashed({ lengths: [], phase: 0 })) == Err(EmptyDash)

## Dash lists longer than 16 segments are rejected.
expect Look.validate_dash(Dashed({ lengths: List.repeat(1.0, 17), phase: 0 })) == Err(TooManyDashLengths)

## Negative dash segment lengths are rejected.
expect Look.validate_dash(Dashed({ lengths: [1.0, -0.5], phase: 0 })) == Err(NegativeDashLength)

## Dash lists whose segment lengths sum to zero are rejected.
expect Look.validate_dash(Dashed({ lengths: [0.0, 0.0], phase: 0 })) == Err(ZeroDashSum)

## Clip after a balanced Save/Rotate/Restore is valid.
expect Look.validate_scene([Save, Rotate(Value(0.5)), Restore, Clip({ x: 0, y: 0, width: 10, height: 10 })]) == Ok({})

## Clip after an un-restored Rotate is rejected.
expect Look.validate_scene([Rotate(Value(0.5)), Clip({ x: 0, y: 0, width: 10, height: 10 })]) == Err(ClipAfterNonAxisAlignedTransform)

## Clip inside an unclosed Save is rejected.
expect Look.validate_scene([Save, Clip({ x: 0, y: 0, width: 10, height: 10 })]) == Err(UnclosedSaveWithClip)

## Save nesting of 64 is accepted while 65 is rejected.
expect Look.validate_scene(List.repeat(Save, 64).concat(List.repeat(Restore, 64))) == Ok({})
	and Look.validate_scene(List.repeat(Save, 65).concat(List.repeat(Restore, 65))) == Err(SaveDepthExceeded)

surface_bounds_ok : List(U8) -> Bool
surface_bounds_ok = |sample| {
	valid_len = (sample.len() % 16) + 1
	step = ((sample.first() ?? 1).to_f64() + 1.0) / 16.0
	valid_dash = Dashed({ lengths: List.repeat(step, valid_len), phase: step })
	if Look.validate_dash(valid_dash) != Ok({}) {
		return Bool.False
	}
	depth = sample.len() % 65
	balanced = List.repeat(Save, depth).concat(List.repeat(Restore, depth))
	over = List.repeat(Save, 65 + (sample.len() % 8)).concat(List.repeat(Restore, 65 + (sample.len() % 8)))
	Look.validate_scene(balanced) == Ok({}) and Look.validate_scene(over) == Err(SaveDepthExceeded)
}
