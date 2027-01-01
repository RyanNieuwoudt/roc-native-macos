## Pure option ranking, fuzzy subsequence scoring, and pasted-tag parsing.
##
## Call [prepare_options] once to ASCII-lowercase option labels and keywords,
## then call [filter_options] per query. Ranking keeps only the best `limit`
## matches in a bounded min-heap so it never sorts every match when `limit`
## is small.
FormsChoice := [].{

	## One selectable option with a typed key, visible label, and optional search keywords.
	LookupOption(k) := { key : k, label : Str, keywords : List(Str) ?? [] }.{
		is_eq : _
	}

	## Query parameters for [filter_options].
	FilterQuery := { query : Str, limit : U64 ?? 50 }

	## Parameters for [resolve_pasted_tags].
	PasteTagsInput := { raw : Str, max : U64 }

	## Parameters for [merge_tokens].
	MergeTokensInput := { existing : List(Str), incoming : List(Str), max_tokens : U64 }

	## Options folded once for matching, suitable for a worker job to keep as state.
	Ranked(k) :: { items : List(PreparedOption(k)) }

	## Score `candidate` against `query` using case-insensitive (ASCII) subsequence matching.
	##
	## Returns `Score(0)` for an empty query, `NoMatch` when the query scalars
	## do not appear in order inside `candidate`, and a positive `Score` biased
	## toward prefixes, word boundaries, consecutive runs, and shorter candidates.
	fuzzy_score : Str, Str -> [NoMatch, Score(U64)]
	fuzzy_score = |query, candidate| {
		q = fold_scalars(query)
		if q.is_empty() {
			return Score(0)
		}
		score_folded(q, fold_scalars(candidate))
	}

	## Fold each option's label and keywords once for repeated queries.
	prepare_options : List(LookupOption(k)) -> Ranked(k)
	prepare_options = |options| {
		var $items = List.with_capacity(options.len())
		for opt in options {
			$items = $items.append({
				option: opt,
				label: fold_scalars(opt.label),
				keywords: opt.keywords.map(fold_scalars),
			})
		}
		Ranked.({ items: $items })
	}

	## Return up to `limit` best matches in descending score order (ties preserve input order).
	filter_options : Ranked(k), FilterQuery -> List(LookupOption(k))
	filter_options = |Ranked.({ items }), { query, limit }| {
		if limit == 0 or items.is_empty() {
			return []
		}
		q = fold_scalars(query)
		if q.is_empty() {
			return items.take_first(limit).map(|item| item.option)
		}
		cap = U64.min(limit, items.len())
		var $heap = List.with_capacity(cap)
		var $i = 0.U64
		while $i < items.len() {
			item = items.get($i) ?? crash "FormsChoice.filter_options: index invariant"
			match best_option_score(q, item) {
				NoMatch => {}
				Score(score) => {
					candidate = { score, index: $i }
					if $heap.len() < cap {
						$heap = heap_push($heap, candidate)
					} else {
						worst = $heap.get(0) ?? crash "FormsChoice.filter_options: non-empty heap invariant"
						if is_better(candidate, worst) {
							updated = $heap.set(0, candidate) ?? crash "FormsChoice.filter_options: heap root set invariant"
							$heap = sift_down(updated, 0)
						}
					}
				}
			}
			$i = $i + 1
		}
		sorted = $heap.sort_with(compare_best_first)
		sorted.map(|scored| (items.get(scored.index) ?? crash "FormsChoice.filter_options: result index invariant").option)
	}

	## Split pasted tag text on commas, semicolons, tabs, and newlines, trimming,
	## deduplicating case-insensitively (ASCII), and keeping at most `max` tags.
	resolve_pasted_tags : PasteTagsInput -> List(Str)
	resolve_pasted_tags = |{ raw, max }| merge_tokens({ existing: [], incoming: [raw], max_tokens: max })

	## Keep `existing` valid tokens in order, then append unique trimmed tokens
	## split from `incoming` (on commas, semicolons, tabs, and newlines),
	## deduplicating case-insensitively (ASCII) and stopping as soon as
	## `max_tokens` is reached.
	merge_tokens : MergeTokensInput -> List(Str)
	merge_tokens = |{ existing, incoming, max_tokens }| {
		if max_tokens == 0 {
			return []
		}
		var $seen = Set.empty()
		var $out = List.with_capacity(U64.min(max_tokens, 32))
		for raw in existing {
			if $out.len() >= max_tokens {
				return $out
			}
			($seen, $out) = append_unique_token($seen, $out, raw)
		}
		for raw in incoming {
			if $out.len() >= max_tokens {
				return $out
			}
			($seen, $out) = append_split_tokens($seen, $out, raw, max_tokens)
		}
		$out
	}
}

PreparedOption(k) : { option : FormsChoice.LookupOption(k), label : List(U32), keywords : List(List(U32)) }

ScoredIndex : { score : U64, index : U64 }

best_option_score : List(U32), PreparedOption(k) -> [NoMatch, Score(U64)]
best_option_score = |query, item| {
	var $best = score_folded(query, item.label)
	for kw in item.keywords {
		match (score_folded(query, kw), $best) {
			(Score(s), NoMatch) => {
				$best = Score(s)
			}
			(Score(s), Score(prev)) if s > prev => {
				$best = Score(s)
			}
			_ => {}
		}
	}
	$best
}

score_folded : List(U32), List(U32) -> [NoMatch, Score(U64)]
score_folded = |query, candidate| {
	q_len = query.len()
	c_len = candidate.len()
	if q_len == 0 {
		return Score(0)
	}
	if q_len > c_len {
		return NoMatch
	}
	var $qi = 0.U64
	var $ci = 0.U64
	var $score = 0.U64
	var $prev_match = 0.U64
	var $has_match = Bool.False
	var $run = 0.U64
	var $prev_scalar = 0.U32

	while $ci < c_len and $qi < q_len {
		cs = candidate.get($ci) ?? crash "FormsChoice.score_folded: candidate index out of bounds"
		qs = query.get($qi) ?? crash "FormsChoice.score_folded: query index out of bounds"
		if cs == qs {
			$score = $score + 10
			if $ci == 0 {
				$score = $score + 20
			} else if is_boundary($prev_scalar) {
				$score = $score + 15
			}
			if $has_match and $ci == $prev_match + 1 {
				$run = $run + 1
				$score = $score + 12 + U64.min($run * 2, 10)
			} else {
				$run = 0
			}
			$prev_match = $ci
			$has_match = Bool.True
			$qi = $qi + 1
		}
		$prev_scalar = cs
		$ci = $ci + 1
	}

	if $qi < q_len {
		return NoMatch
	}
	# Prefer shorter candidates when match quality is otherwise equal.
	penalty = U64.min(c_len.minus_saturated(q_len), $score.minus_saturated(1))
	Score(U64.max(1, $score - penalty))
}

is_boundary : U32 -> Bool
is_boundary = |scalar| scalar == ' ' or scalar == '-' or scalar == '_' or scalar == '/' or scalar == '.' or scalar == '('

# True when `a` ranks ahead of `b` (higher score, or earlier index on ties).
is_better : ScoredIndex, ScoredIndex -> Bool
is_better = |a, b| a.score > b.score or (a.score == b.score and a.index < b.index)

compare_best_first : ScoredIndex, ScoredIndex -> [Before, Same, After]
compare_best_first = |a, b| if is_better(a, b) {
	Before
} else if is_better(b, a) {
	After
} else {
	Same
}

# Min-heap root is the worst retained item, so replacement is O(log limit).
heap_push : List(ScoredIndex), ScoredIndex -> List(ScoredIndex)
heap_push = |heap, item| {
	var $h = heap.append(item)
	var $idx = $h.len() - 1
	while $idx > 0 {
		parent = ($idx - 1) // 2
		cur = $h.get($idx) ?? crash "FormsChoice.heap_push: current index out of bounds"
		par = $h.get(parent) ?? crash "FormsChoice.heap_push: parent index out of bounds"
		if is_better(par, cur) {
			$h = $h.set($idx, par) ?? crash "FormsChoice.heap_push: set current out of bounds"
			$h = $h.set(parent, cur) ?? crash "FormsChoice.heap_push: set parent out of bounds"
			$idx = parent
		} else {
			return $h
		}
	}
	$h
}

sift_down : List(ScoredIndex), U64 -> List(ScoredIndex)
sift_down = |heap, start| {
	len = heap.len()
	var $h = heap
	var $idx = start
	var $done = Bool.False
	while !$done {
		left = $idx * 2 + 1
		if left >= len {
			$done = Bool.True
		} else {
			right = left + 1
			var $worst = left
			if right < len {
				lv = $h.get(left) ?? crash "FormsChoice.sift_down: left child out of bounds"
				rv = $h.get(right) ?? crash "FormsChoice.sift_down: right child out of bounds"
				if is_better(lv, rv) {
					$worst = right
				}
			}
			cur = $h.get($idx) ?? crash "FormsChoice.sift_down: current index out of bounds"
			child = $h.get($worst) ?? crash "FormsChoice.sift_down: worst child out of bounds"
			if is_better(cur, child) {
				$h = $h.set($idx, child) ?? crash "FormsChoice.sift_down: set current out of bounds"
				$h = $h.set($worst, cur) ?? crash "FormsChoice.sift_down: set child out of bounds"
				$idx = $worst
			} else {
				$done = Bool.True
			}
		}
	}
	$h
}

fold_scalars : Str -> List(U32)
fold_scalars = |text| {
	bytes = text.to_utf8()
	len = bytes.len()
	var $out = List.with_capacity(len)
	var $i = 0.U64
	while $i < len {
		b0 = bytes.get($i) ?? crash "FormsChoice.fold_scalars: lead byte index out of bounds"
		if b0 < 0x80 {
			lower = if (b0 >= 'A' and b0 <= 'Z') b0 + 32 else b0
			$out = $out.append(lower.to_u32())
			$i = $i + 1
		} else if b0 >= 0xC2 and b0 <= 0xDF and $i + 1 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsChoice.fold_scalars: 2-byte continuation out of bounds"
			scalar = b0.bitwise_and(0x1F).to_u32().shl_wrap(6).bitwise_or(b1.bitwise_and(0x3F).to_u32())
			$out = $out.append(scalar)
			$i = $i + 2
		} else if b0 >= 0xE0 and b0 <= 0xEF and $i + 2 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsChoice.fold_scalars: 3-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "FormsChoice.fold_scalars: 3-byte continuation 2 out of bounds"
			scalar = b0.bitwise_and(0x0F).to_u32().shl_wrap(12).bitwise_or(b1.bitwise_and(0x3F).to_u32().shl_wrap(6)).bitwise_or(b2.bitwise_and(0x3F).to_u32())
			$out = $out.append(scalar)
			$i = $i + 3
		} else if b0 >= 0xF0 and b0 <= 0xF4 and $i + 3 < len {
			b1 = bytes.get($i + 1) ?? crash "FormsChoice.fold_scalars: 4-byte continuation 1 out of bounds"
			b2 = bytes.get($i + 2) ?? crash "FormsChoice.fold_scalars: 4-byte continuation 2 out of bounds"
			b3 = bytes.get($i + 3) ?? crash "FormsChoice.fold_scalars: 4-byte continuation 3 out of bounds"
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

append_unique_token : Set(Str), List(Str), Str -> (Set(Str), List(Str))
append_unique_token = |seen, out, raw| {
	trimmed = raw.trim()
	if trimmed.is_empty() {
		return (seen, out)
	}
	key = trimmed.with_ascii_lowercased()
	if seen.contains(key) {
		(seen, out)
	} else {
		(seen.insert(key), out.append(trimmed))
	}
}

# Scan `raw` directly and return as soon as `out` hits `max_tokens`, avoiding
# allocating a temporary list of all split tokens on large pastes.
append_split_tokens : Set(Str), List(Str), Str, U64 -> (Set(Str), List(Str))
append_split_tokens = |seen, out, raw, max_tokens| {
	bytes = raw.to_utf8()
	var $seen = seen
	var $out = out
	var $start = 0.U64
	var $i = 0.U64
	while $i < bytes.len() {
		b = bytes.get($i) ?? crash "FormsChoice.append_split_tokens: byte index out of bounds"
		if b == ',' or b == ';' or b == '\n' or b == '\r' or b == '\t' {
			if $i > $start {
				part = Str.from_utf8_lossy(bytes.sublist({ start: $start, len: $i - $start }))
				($seen, $out) = append_unique_token($seen, $out, part)
				if $out.len() >= max_tokens {
					return ($seen, $out)
				}
			}
			$start = $i + 1
		}
		$i = $i + 1
	}
	if bytes.len() > $start {
		part = Str.from_utf8_lossy(bytes.sublist({ start: $start, len: bytes.len() - $start }))
		($seen, $out) = append_unique_token($seen, $out, part)
	}
	($seen, $out)
}

## Empty query matches every candidate with Score(0).
expect FormsChoice.fuzzy_score("", "Jane Smith") == Score(0)

## ASCII case-insensitive subsequence matches across word boundaries.
expect FormsChoice.fuzzy_score("jsm", "Jane Smith") != NoMatch

## Non-subsequence queries return NoMatch.
expect FormsChoice.fuzzy_score("zxy", "Jane Smith") == NoMatch

## Non-ASCII scalars match exactly inside Unicode candidates.
expect FormsChoice.fuzzy_score("é", "Café") != NoMatch

## filter_options respects limit and omits non-matching options while searching keywords.
expect {
	ranked = FormsChoice.prepare_options([
		{ key: 1, label: "Jane Smith" },
		{ key: 2, label: "Jason Miller" },
		{ key: 3, label: "Zoe Patel" },
		{ key: 4, label: "Anna", keywords: ["jsm-alias"] },
	])
	top2 = FormsChoice.filter_options(ranked, { query: "jsm", limit: 2 })
	top2.len() == 2 and !top2.any(|o| o.key == 3)
}

## Empty query returns options in input order up to limit; zero limit returns empty.
expect {
	ranked = FormsChoice.prepare_options([
		{ key: 1, label: "Alpha" },
		{ key: 2, label: "Beta" },
		{ key: 3, label: "Gamma" },
	])
	FormsChoice.filter_options(ranked, { query: "", limit: 2 }).map(|o| o.key) == [1, 2]
		and FormsChoice.filter_options(ranked, { query: "a", limit: 0 }) == []
}

## resolve_pasted_tags splits delimiters, trims, deduplicates ASCII case-insensitively, and enforces max.
expect {
	tags = FormsChoice.resolve_pasted_tags({ raw: " Work, personal; WORK\nDesign\t  , extra ", max: 3 })
	tags == ["Work", "personal", "Design"]
		and FormsChoice.resolve_pasted_tags({ raw: "a,b,c", max: 0 }) == []
}

## merge_tokens keeps cleaned existing tokens first, deduplicates incoming tags, and enforces max_tokens.
expect {
	merged = FormsChoice.merge_tokens({ existing: [" Alpha ", "alpha", ""], incoming: ["beta, ALPHA; gamma", "delta"], max_tokens: 3 })
	deleted = FormsChoice.merge_tokens({ existing: [], incoming: ["beta"], max_tokens: 5 })
	capped_existing = FormsChoice.merge_tokens({ existing: ["a", "b", "c"], incoming: ["d"], max_tokens: 2 })
	merged == ["Alpha", "beta", "gamma"]
		and deleted == ["beta"]
		and capped_existing == ["a", "b"]
		and FormsChoice.merge_tokens({ existing: ["a"], incoming: ["b"], max_tokens: 0 }) == []
}
