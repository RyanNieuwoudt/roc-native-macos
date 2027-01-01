app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
}

import pf.Forms
import star.Bench
import star.Star

target = Star.suite([
	Bench.workload({
		name: "filter options",
		cases: [64, 256, 1024, 4096, 16384],
		setup: make_ranked,
		run: |ranked| Forms.filter_options(ranked, { query: "jsm", limit: 20 }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "apply mask",
		cases: [64, 256, 1024, 4096],
		setup: |len| Str.repeat("5", len),
		run: |text| Forms.apply_mask(Forms.mask_phone_us, { text, action: Typing }),
		measure: Bench.input(|text| { len: text.count_utf8_bytes() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "reconcile mask keystroke",
		cases: [64, 256, 1024, 4096],
		setup: |len| Str.repeat("5", len),
		run: |text| Forms.reconcile_mask_edit(Forms.mask_phone_us, { pattern: Forms.mask_phone_us, previous: text, next: text, caret: text.count_utf8_bytes() // 2, action: Typing }),
		measure: Bench.input(|text| { len: text.count_utf8_bytes() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "merge pasted tokens",
		cases: [100, 1000, 10000],
		setup: make_pasted_tokens,
		run: |input| Forms.merge_tokens(input),
		measure: Bench.input(|input| { len: input.incoming.len() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "combine checks",
		cases: [16, 64, 256, 1024],
		setup: |count| List.repeat("ok", count),
		run: combine_all_checks,
		measure: Bench.input(|items| { fields: items.len() }),
		max_growth: Linear,
	}),
	Bench.in_place({
		name: "undo stack push at cap",
		cases: [16, 64, 256, 1024],
		setup: filled_stack,
		update: |stack| stack.push({ value: 99999, label: "edit" }),
		measure: Bench.input(|stack| { history: stack.max_depth() }),
		max_growth: Constant,
	}),
])

make_ranked : U64 -> Forms.Ranked(U64)
make_ranked = |count| {
	var $options = List.with_capacity(count)
	var $i = 0.U64
	while $i < count {
		label = if $i % 17 == 0 {
			"Jane Smith ${$i.to_str()}"
		} else {
			"Contact Person ${$i.to_str()}"
		}
		$options = $options.append({ key: $i, label, keywords: [] })
		$i = $i + 1
	}
	Forms.prepare_options($options)
}

combine_all_checks : List(Str) -> Forms.Check(U64)
combine_all_checks = |items| {
	var $acc = Forms.Check.required({ field: "seed" }, "ok").map(|_| 0.U64)
	var $i = 0.U64
	for value in items {
		next = Forms.Check.required({ field: "f${$i.to_str()}" }, value)
		$acc = $acc.map2(next, |count, _| count + 1)
		$i = $i + 1
	}
	$acc
}

filled_stack : U64 -> Forms.UndoStack(U64)
filled_stack = |depth| {
	var $stack = Forms.UndoStack.new(0.U64, { max_depth: depth })
	var $i = 1.U64
	while $i <= depth {
		$stack = $stack.push({ value: $i, label: "seed" })
		$i = $i + 1
	}
	$stack
}

## Option filtering never returns more items than the requested limit.
expect Forms.filter_options(make_ranked(64), { query: "jsm", limit: 20 }).len() <= 20

## Seeding an UndoStack to depth 16 retains all 16 undo steps.
expect filled_stack(16).undo_count() == 16

## Merging 100 unique pasted tags preserves every tag up to max_tokens.
expect Forms.merge_tokens(make_pasted_tokens(100)).len() == 100

make_pasted_tokens : U64 -> Forms.MergeTokensInput
make_pasted_tokens = |count| {
	var $incoming = List.with_capacity(count)
	var $i = 0.U64
	while $i < count {
		$incoming = $incoming.append("tag-${$i.to_str()}")
		$i = $i + 1
	}
	{ existing: [], incoming: $incoming, max_tokens: count }
}
