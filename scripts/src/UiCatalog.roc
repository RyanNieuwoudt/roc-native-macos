## Declaration-parity checker for `SignalsUi` (`platform/SignalsUi.roc`) and
## `TeaUi` (`platform/TeaUi.roc`).
##
## Both frontends share `Look`, `UiWords`, `ListWords`, and `UiAttrs`, and speak
## the exact same Protocol 28 wire grammar. This checker verifies that every
## exported builder and type in `SignalsUi` is accounted for in `TeaUi`.
## Protocol 28 mount parity is verified by `tests/star/tea/UiParity.roc`.
UiCatalog := [].{

	## One top-level declaration parsed from a module block (`Name := [].{ ... }`).
	Decl : [Type(Str), Value(Str)]

	## An explicit Signals-only declaration that intentionally has no TEA twin.
	AllowEntry : { name : Str, reason : Str }

	## Signals-only value builders (reactive `_s` twins and Signals cell-table views).
	paradigm_only_values : List(AllowEntry)
	paradigm_only_values = [
		{ name: "vstack_s", reason: "Signals reactive-props twin; TEA passes plain VStackProps." },
		{ name: "hstack_s", reason: "Signals reactive-props twin; TEA passes plain HStackProps." },
		{ name: "box_s", reason: "Signals reactive-props twin; TEA passes plain BoxProps." },
		{ name: "text_s", reason: "Signals reactive-props twin; TEA passes plain TextProps." },
		{ name: "image_s", reason: "Signals reactive-props twin; TEA passes plain ImageProps." },
		{ name: "asset_image_s", reason: "Signals reactive-props twin; TEA passes plain AssetImageProps." },
		{ name: "table_list", reason: "Signals Cell/SelectableTable windowed view; TEA uses list or paged_list." },
		{ name: "ordered_list", reason: "Signals Cell/SelectableOrderedTable windowed view; TEA uses list or paged_list." },
		{ name: "table_row", reason: "Row builder for Signals table_list/ordered_list; TEA uses row or paged_list template." },
		{ name: "table_tiles", reason: "Signals Cell/Table windowed tiles view; TEA uses tiles." },
	]

	## Signals-only types (types belonging solely to Signals cell-table views).
	paradigm_only_types : List(AllowEntry)
	paradigm_only_types = [
		{ name: "TableRows", reason: "Signals table_list rows union." },
		{ name: "Selecting", reason: "Signals table_list selection record." },
		{ name: "OrderedRows", reason: "Signals ordered_list rows union." },
		{ name: "SelectingOrdered", reason: "Signals ordered_list selection record." },
		{ name: "ListState", reason: "Internal Signals state for table_list/ordered_list." },
		{ name: "PageMenu", reason: "Internal Signals state for paged_list menu." },
		{ name: "OrderedListProps", reason: "Props for Signals ordered_list." },
		{ name: "ListView", reason: "Query plan for Signals table_list." },
		{ name: "OrderedListView", reason: "Query filter for Signals ordered_list." },
		{ name: "TableRowProps", reason: "Props for Signals table_row." },
		{ name: "TableRow", reason: "Return type of Signals table_row." },
		{ name: "TileSource", reason: "Source record for Signals table_tiles." },
	]

	## Result of checking declaration parity between `SignalsUi` and `TeaUi`.
	ParityReport : {
		shared_values : U64,
		shared_types : U64,
		missing_values : List(Str),
		missing_types : List(Str),
		stale_allowlist_values : List(Str),
		stale_allowlist_types : List(Str),
		tea_only_values : List(Str),
		tea_only_types : List(Str),
	}

	## True when every SignalsUi declaration is either present in TeaUi or
	## explicitly allowlisted, and no allowlist entry is stale.
	is_ok : ParityReport -> Bool
	is_ok = |report|
		report.missing_values.is_empty()
			and report.missing_types.is_empty()
			and report.stale_allowlist_values.is_empty()
			and report.stale_allowlist_types.is_empty()

	## Parse top-level type and value declarations inside `<module_name> := [].{ ... }`.
	## Follows the same grammar as `scripts/src/Facade.roc`.
	parse_declarations : Str, Str -> Try(List(Decl), [NoBlock(Str)])
	parse_declarations = |module_name, source| {
		lines = source.split_on("\n")
		opening = "${module_name} := [].{"
		block = match lines.find_first_index(|line| line == opening) {
			Ok(index) => lines.drop_first(index + 1)
			Err(_) => return Err(NoBlock(module_name))
		}
		var $decls = []
		var $seen_types = []
		var $seen_values = []
		for line in block {
			if line == "}" {
				break
			}
			match parse_member_line(line) {
				Ok(Type(name)) if !$seen_types.contains(name) => {
					$seen_types = $seen_types.append(name)
					$decls = $decls.append(Type(name))
				}
				Ok(Value(name)) if !$seen_values.contains(name) => {
					$seen_values = $seen_values.append(name)
					$decls = $decls.append(Value(name))
				}
				_ => {}
			}
		}
		Ok($decls)
	}

	## Compare `SignalsUi.roc` and `TeaUi.roc` sources for declaration parity.
	check_parity : Str, Str -> Try(ParityReport, [NoBlock(Str)])
	check_parity = |signals_source, tea_source| {
		signals_decls = parse_declarations("SignalsUi", signals_source)?
		tea_decls = parse_declarations("TeaUi", tea_source)?
		Ok(compare_decls(signals_decls, tea_decls, paradigm_only_values, paradigm_only_types))
	}

	## Human-readable summary of a `ParityReport`.
	format_report : ParityReport -> Str
	format_report = |report| {
		var $lines = [
			"Ui parity: ${report.shared_values.to_str()} shared values, ${report.shared_types.to_str()} shared types.",
		]
		if !report.missing_values.is_empty() {
			$lines = $lines.append("Missing values in TeaUi (${report.missing_values.len().to_str()}): ${Str.join_with(report.missing_values, ", ")}")
		}
		if !report.missing_types.is_empty() {
			$lines = $lines.append("Missing types in TeaUi (${report.missing_types.len().to_str()}): ${Str.join_with(report.missing_types, ", ")}")
		}
		if !report.stale_allowlist_values.is_empty() {
			$lines = $lines.append("Stale allowlist values (${report.stale_allowlist_values.len().to_str()}): ${Str.join_with(report.stale_allowlist_values, ", ")}")
		}
		if !report.stale_allowlist_types.is_empty() {
			$lines = $lines.append("Stale allowlist types (${report.stale_allowlist_types.len().to_str()}): ${Str.join_with(report.stale_allowlist_types, ", ")}")
		}
		if !report.tea_only_values.is_empty() {
			$lines = $lines.append("TEA-only values (${report.tea_only_values.len().to_str()}): ${Str.join_with(report.tea_only_values, ", ")}")
		}
		if !report.tea_only_types.is_empty() {
			$lines = $lines.append("TEA-only types (${report.tea_only_types.len().to_str()}): ${Str.join_with(report.tea_only_types, ", ")}")
		}
		Str.join_with($lines, "\n")
	}
}

# --- Parity checker helpers ---

compare_decls : List(UiCatalog.Decl), List(UiCatalog.Decl), List(UiCatalog.AllowEntry), List(UiCatalog.AllowEntry) -> UiCatalog.ParityReport
compare_decls = |signals_decls, tea_decls, allow_values, allow_types| {
	type_names = |decls| decls.fold(
		[],
		|acc, d| match d {
			Type(n) => acc.append(n)
			Value(_) => acc
		},
	)
	value_names = |decls| decls.fold(
		[],
		|acc, d| match d {
			Value(n) => acc.append(n)
			Type(_) => acc
		},
	)
	sig_types = type_names(signals_decls)
	sig_values = value_names(signals_decls)
	tea_types = type_names(tea_decls)
	tea_values = value_names(tea_decls)
	allowed_v = allow_values.map(|entry| entry.name)
	allowed_t = allow_types.map(|entry| entry.name)
	{
		shared_values: sig_values.keep_if(|n| tea_values.contains(n)).len(),
		shared_types: sig_types.keep_if(|n| tea_types.contains(n)).len(),
		missing_values: sig_values.drop_if(|n| tea_values.contains(n) or allowed_v.contains(n)),
		missing_types: sig_types.drop_if(|n| tea_types.contains(n) or allowed_t.contains(n)),
		stale_allowlist_values: allowed_v.drop_if(|n| sig_values.contains(n) and !tea_values.contains(n)),
		stale_allowlist_types: allowed_t.drop_if(|n| sig_types.contains(n) and !tea_types.contains(n)),
		tea_only_values: tea_values.drop_if(|n| sig_values.contains(n)),
		tea_only_types: tea_types.drop_if(|n| sig_types.contains(n)),
	}
}

parse_member_line : Str -> Try(UiCatalog.Decl, [NotAMember])
parse_member_line = |line| {
	if !line.starts_with("\t") or line.starts_with("\t\t") or line.starts_with("\t ") {
		return Err(NotAMember)
	}
	text = line.drop_prefix("\t")
	if text.starts_with("#") {
		return Err(NotAMember)
	}
	head = earliest_before(text, [" :: ", " := ", " : ", " = "])
	if head == text {
		return Err(NotAMember)
	}
	name = head.split_on("(").first() ?? head
	if is_type_name(name) {
		Ok(Type(name))
	} else if is_value_name(name) {
		Ok(Value(name))
	} else {
		Err(NotAMember)
	}
}

earliest_before : Str, List(Str) -> Str
earliest_before = |text, seps|
	seps.fold(
		text,
		|best, sep| {
			candidate = text.split_on(sep).first() ?? text
			if (candidate.count_utf8_bytes() < best.count_utf8_bytes()) candidate else best
		},
	)

is_type_name : Str -> Bool
is_type_name = |text|
	match text.to_utf8() {
		[first, ..] if first >= 'A' and first <= 'Z' =>
			text.to_utf8().all(|c| (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_')
		_ => Bool.False
	}

is_value_name : Str -> Bool
is_value_name = |text|
	match text.to_utf8() {
		[first, ..] if first >= 'a' and first <= 'z' =>
			text.to_utf8().all(|c| (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_' or c == '!')
		_ => Bool.False
	}

# --- Tests ---

## Declaration parser handles types, opaque types, nominal records, signatures,
## definitions, deduplication, doc comments, and nested lines.
expect {
	sample =
		\\SignalsUi := [].{
		\\	## A doc comment.
		\\	Color : Look.Color
		\\	WindowProps(ctx) := {
		\\		title : Str,
		\\	}
		\\	PageMenu :: { meant : Str }
		\\	button : Str, ButtonProps(ctx) -> Elem(ctx)
		\\	button = |title, props| title
		\\	# ignored comment
		\\	ignored = 1
		\\}
	UiCatalog.parse_declarations("SignalsUi", sample)
		== Ok([Type("Color"), Type("WindowProps"), Type("PageMenu"), Value("button"), Value("ignored")])
}

## Parity checker detects missing declarations and stale allowlist entries.
expect {
	sig =
		\\SignalsUi := [].{
		\\	Color : Look.Color
		\\	MissingType : Str
		\\	button : Str -> View
		\\	button_s : Str -> View
		\\	orphan : Str -> View
		\\}
	tea =
		\\TeaUi := [].{
		\\	Color : Look.Color
		\\	View(msg) : Str
		\\	button : Str -> View(msg)
		\\	lazy : Str -> View(msg)
		\\}
	decls_s = UiCatalog.parse_declarations("SignalsUi", sig)?
	decls_t = UiCatalog.parse_declarations("TeaUi", tea)?
	bad = compare_decls(decls_s, decls_t, [{ name: "button_s", reason: "twin" }, { name: "button", reason: "stale" }], [])
	!UiCatalog.is_ok(bad)
		and bad.shared_values == 1
		and bad.shared_types == 1
		and bad.missing_values == ["orphan"]
		and bad.missing_types == ["MissingType"]
		and bad.stale_allowlist_values == ["button"]
		and bad.tea_only_values == ["lazy"]
		and bad.tea_only_types == ["View"]
}
