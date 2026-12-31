## Declarative control catalog, code generator, and declaration-parity checker
## for `SignalsUi` (`platform/SignalsUi.roc`) and `TeaUi` (`platform/TeaUi.roc`).
##
## Both frontends share `Look`, `UiWords` and `ListWords` and speak the exact
## same Protocol 28 wire grammar. The catalog emits mechanical controls for both
## paradigms from one `ControlSpec` per control, and the parity checker verifies
## that every exported builder and type in `SignalsUi` is accounted for in `TeaUi`.
UiCatalog := [].{

	## Which UI paradigm code is being emitted for.
	Target : [Signals, Tea]

	## What the control's first argument (its subject) is.
	SubjectSpec : { name : Str, kind : [Text, BoolState, StrList] }

	## One field in the control's props record.
	FieldSpec : {
		name : Str,
		kind : FieldKind,
		default : [Required, Default(Str)],
	}

	## Field kinds that map mechanically between Signals and TEA types.
	FieldKind : [
		FocusName,
		Dynamic(Str),
		Look(Str),
		HandlerTap,
		HandlerText,
		HandlerBool,
		HandlerClick,
		HandlerChoices,
	]

	## A length slot in `FrameAttrs`: either read from a props field or fixed.
	LengthSource : [FromField(Str), Fixed(Str)]

	## One attribute or listener rule emitted for a control.
	AttrSpec : [
		SubjectAttr(Str),
		OnTap(Str),
		OnClick(Str),
		OnChecked(Str),
		OnChoiceChange(Str),
		EditedText({ attr : Str, event : Str, subject : Str, handler : Str }),
		DynamicBoolAlways({ name : Str, field : Str }),
		DynamicBool({ name : Str, field : Str, usual : Str }),
		DynamicStr({ name : Str, field : Str, usual : Str }),
		LookAttr({ name : Str, field : Str, encoder : Str, usual : Str }),
		ControlAttrs({ enabled : Str, size : Str }),
		FieldBorderAttrs(Str),
		FrameAttrs({ width : LengthSource, height : LengthSource, squeeze : Str }),
		FocusAttr(Str),
		ChoicesAttr(Str),
	]

	## Whether the control wraps a native element with `wrap_labeled`.
	Labeling : [
		Plain,
		Labeled({ label : Str, placement : Str, enabled : Str, size : Str, focus : Str, width : LengthSource, height : LengthSource, squeeze : Str, extra_cap : U64 }),
	]

	## What children the native element carries.
	ChildSpec : [NoChildren, SubjectTextChild]

	## Complete declarative specification for one mechanical control.
	ControlSpec : {
		name : Str,
		props_name : Str,
		doc : Str,
		tag : Str,
		subject : SubjectSpec,
		labeling : Labeling,
		fields : List(FieldSpec),
		attrs : List(AttrSpec),
		child : ChildSpec,
	}

	## Representative mechanical controls generated from one shared catalog.
	catalog : List(ControlSpec)
	catalog = [
		{
			name: "button",
			props_name: "ButtonProps",
			doc: "Runs `on_press` when the user activates the button.",
			tag: "ui-button",
			subject: { name: "title", kind: Text },
			labeling: Plain,
			fields: [
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "on_press", kind: HandlerTap, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "bezel", kind: Look("Look.Bezel"), default: Default("Push") },
				{ name: "role", kind: Look("Look.ButtonRole"), default: Default("Normal") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "icon", kind: Look("Look.Icon"), default: Default("NoIcon") },
				{ name: "title_display", kind: Look("Look.TitleDisplay"), default: Default("Visible") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "width", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "height", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				OnTap("on_press"),
				LookAttr({ name: "role", field: "role", encoder: "Look.role_word", usual: "Look.usual.role" }),
				DynamicBool({ name: "enabled", field: "enabled", usual: "Look.usual.enabled" }),
				LookAttr({ name: "bezel", field: "bezel", encoder: "Look.bezel_word", usual: "Look.usual.button_bezel" }),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
				LookAttr({ name: "icon", field: "icon", encoder: "Look.icon_word", usual: "Look.usual.icon" }),
				LookAttr({ name: "title-display", field: "title_display", encoder: "Look.title_display_word", usual: "Look.usual.title_display" }),
				LookAttr({ name: "size", field: "size", encoder: "Look.control_size_word", usual: "Look.usual.size" }),
				FrameAttrs({ width: FromField("width"), height: FromField("height"), squeeze: "squeeze" }),
				FocusAttr("focus_name"),
			],
			child: SubjectTextChild,
		},
		{
			name: "link",
			props_name: "LinkProps",
			doc: "A clickable link in the system link colour, or in its `tint`.",
			tag: "ui-link",
			subject: { name: "title", kind: Text },
			labeling: Plain,
			fields: [
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "on_press", kind: HandlerTap, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "width", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				OnTap("on_press"),
				ControlAttrs({ enabled: "enabled", size: "size" }),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
				FrameAttrs({ width: FromField("width"), height: Fixed("Auto"), squeeze: "squeeze" }),
				FocusAttr("focus_name"),
			],
			child: SubjectTextChild,
		},
		{
			name: "text_field",
			props_name: "TextFieldProps",
			doc: "Shows `value` and sends the whole text to `on_input` on every edit.",
			tag: "ui-text-field",
			subject: { name: "value", kind: Text },
			labeling: Labeled({
				label: "label",
				placement: "label_placement",
				enabled: "enabled",
				size: "size",
				focus: "focus_name",
				width: FromField("width"),
				height: FromField("height"),
				squeeze: "squeeze",
				extra_cap: 1,
			}),
			fields: [
				{ name: "label", kind: Dynamic("Str"), default: Required },
				{ name: "label_placement", kind: Look("Look.LabelPlacement"), default: Default("Hidden") },
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "on_input", kind: HandlerText, default: Required },
				{ name: "placeholder", kind: Dynamic("Str"), default: Default("\"\"") },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "bezel", kind: Look("Look.FieldBezel"), default: Default("Square") },
				{ name: "border", kind: Look("Look.FieldBorder"), default: Default("Bezel") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "substitutions", kind: Look("Look.Substitutions"), default: Default("Automatic") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "width", kind: Look("Look.Length"), default: Default("AtLeast(220)") },
				{ name: "height", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				EditedText({ attr: "value", event: "input", subject: "value", handler: "on_input" }),
				DynamicStr({ name: "placeholder", field: "placeholder", usual: "Look.usual.placeholder" }),
				LookAttr({ name: "bezel", field: "bezel", encoder: "field_bezel_word", usual: "Look.usual.field_bezel" }),
				FieldBorderAttrs("border"),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
				LookAttr({ name: "substitutions", field: "substitutions", encoder: "Look.substitutions_word_inherited", usual: "Look.usual.substitutions" }),
				ControlAttrs({ enabled: "enabled", size: "size" }),
			],
			child: NoChildren,
		},
		{
			name: "checkbox",
			props_name: "CheckboxProps",
			doc: "The `checked` state controls the checkbox; `on_change` receives toggles.",
			tag: "ui-checkbox",
			subject: { name: "title", kind: Text },
			labeling: Plain,
			fields: [
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "checked", kind: Dynamic("Bool"), default: Required },
				{ name: "on_change", kind: HandlerBool, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "title_display", kind: Look("Look.TitleDisplay"), default: Default("Visible") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "width", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				SubjectAttr("title"),
				DynamicBoolAlways({ name: "checked", field: "checked" }),
				OnChecked("on_change"),
				ControlAttrs({ enabled: "enabled", size: "size" }),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
				LookAttr({ name: "title-display", field: "title_display", encoder: "Look.title_display_word", usual: "Look.usual.title_display" }),
				FrameAttrs({ width: FromField("width"), height: Fixed("Auto"), squeeze: "squeeze" }),
				FocusAttr("focus_name"),
			],
			child: NoChildren,
		},
		{
			name: "toggle_switch",
			props_name: "ToggleSwitchProps",
			doc: "A native toggle switch named by `label`.",
			tag: "ui-switch",
			subject: { name: "label", kind: Text },
			labeling: Labeled({
				label: "label",
				placement: "label_placement",
				enabled: "enabled",
				size: "size",
				focus: "Unnamed",
				width: Fixed("Auto"),
				height: Fixed("Auto"),
				squeeze: "Standard",
				extra_cap: 2,
			}),
			fields: [
				{ name: "checked", kind: Dynamic("Bool"), default: Required },
				{ name: "label_placement", kind: Look("Look.LabelPlacement"), default: Default("Hidden") },
				{ name: "on_change", kind: HandlerBool, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
			],
			attrs: [
				DynamicBoolAlways({ name: "checked", field: "checked" }),
				OnChecked("on_change"),
				ControlAttrs({ enabled: "enabled", size: "size" }),
			],
			child: NoChildren,
		},
		{
			name: "dropdown",
			props_name: "ChoiceProps",
			doc: "Show the label for the selected key in a pop-up menu.",
			tag: "ui-dropdown",
			subject: { name: "selected", kind: Text },
			labeling: Labeled({
				label: "label",
				placement: "label_placement",
				enabled: "enabled",
				size: "size",
				focus: "focus_name",
				width: FromField("width"),
				height: Fixed("Auto"),
				squeeze: "squeeze",
				extra_cap: 3,
			}),
			fields: [
				{ name: "label", kind: Dynamic("Str"), default: Required },
				{ name: "label_placement", kind: Look("Look.LabelPlacement"), default: Default("Hidden") },
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "choices", kind: HandlerChoices, default: Required },
				{ name: "on_change", kind: HandlerText, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "bezel", kind: Look("Look.Bezel"), default: Default("Push") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "width", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				ChoicesAttr("choices"),
				OnChoiceChange("on_change"),
				ControlAttrs({ enabled: "enabled", size: "size" }),
				LookAttr({ name: "bezel", field: "bezel", encoder: "Look.bezel_word", usual: "Look.usual.button_bezel" }),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
			],
			child: NoChildren,
		},
		{
			name: "segmented",
			props_name: "SegmentedProps",
			doc: "Show one segment per choice and select the first matching key.",
			tag: "ui-segmented",
			subject: { name: "selected", kind: Text },
			labeling: Labeled({
				label: "label",
				placement: "label_placement",
				enabled: "enabled",
				size: "size",
				focus: "focus_name",
				width: FromField("width"),
				height: Fixed("Auto"),
				squeeze: "squeeze",
				extra_cap: 3,
			}),
			fields: [
				{ name: "label", kind: Dynamic("Str"), default: Required },
				{ name: "label_placement", kind: Look("Look.LabelPlacement"), default: Default("Hidden") },
				{ name: "focus_name", kind: FocusName, default: Default("Unnamed") },
				{ name: "choices", kind: HandlerChoices, default: Required },
				{ name: "on_change", kind: HandlerText, default: Required },
				{ name: "enabled", kind: Dynamic("Bool"), default: Default("Bool.True") },
				{ name: "size", kind: Look("Look.ControlSize"), default: Default("Regular") },
				{ name: "tint", kind: Look("Look.Tint"), default: Default("Standard") },
				{ name: "width", kind: Look("Look.Length"), default: Default("Auto") },
				{ name: "squeeze", kind: Look("Look.Squeeze"), default: Default("Standard") },
			],
			attrs: [
				ChoicesAttr("choices"),
				OnChoiceChange("on_change"),
				ControlAttrs({ enabled: "enabled", size: "size" }),
				LookAttr({ name: "tint", field: "tint", encoder: "Look.tint_word", usual: "Look.usual.tint" }),
			],
			child: NoChildren,
		},
	]

	## Emit mechanical control definitions for `SignalsUi`.
	emit_signals : List(ControlSpec) -> Str
	emit_signals = |specs| emit_module(Signals, specs)

	## Emit mechanical control definitions for `TeaUi`.
	emit_tea : List(ControlSpec) -> Str
	emit_tea = |specs| emit_module(Tea, specs)

	# --- Declaration parity checker ---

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

# --- Code emitter ---

emit_module : UiCatalog.Target, List(UiCatalog.ControlSpec) -> Str
emit_module = |target, specs| {
	header = match target {
		Signals => Str.join_with(
			[
				"## Generated mechanical controls for SignalsUi from scripts/src/UiCatalog.roc.",
				"# Requires Signals, EngineHost, Look, and UiWords in scope.",
			],
			"\n",
		)
		Tea => Str.join_with(
			[
				"## Generated mechanical controls for TeaUi from scripts/src/UiCatalog.roc.",
				"# Requires TeaRuntime, Look, and UiWords in scope.",
			],
			"\n",
		)
	}
	controls = Str.join_with(specs.map(|spec| emit_control(target, spec)), "\n\n")
	"${header}\n\n${controls}\n"
}

emit_control : UiCatalog.Target, UiCatalog.ControlSpec -> Str
emit_control = |target, spec| {
	param = match target {
		Signals => "ctx"
		Tea => "msg"
	}
	elem_ty = match target {
		Signals => "Elem(ctx)"
		Tea => "View(msg)"
	}
	props_decl = emit_props_record(target, spec)
	sig_subject = match (target, spec.subject.kind) {
		(Signals, Text) => "Signal(ctx, Str)"
		(Tea, Text) => "Str"
		(Signals, BoolState) => "Signal(ctx, Bool)"
		(Tea, BoolState) => "Bool"
		(Signals, StrList) => "Signal(ctx, List(Str))"
		(Tea, StrList) => "List(Str)"
	}
	sig = "\t## ${spec.doc}\n\t${spec.name} : ${sig_subject}, ${spec.props_name}(${param}) -> ${elem_ty}"
	body = emit_body(target, spec)
	"${props_decl}\n\n${sig}\n${body}"
}

emit_props_record : UiCatalog.Target, UiCatalog.ControlSpec -> Str
emit_props_record = |target, spec| {
	param = match target {
		Signals => "ctx"
		Tea => "msg"
	}
	field_lines = spec.fields.map(
		|f| {
			ty = field_type(target, f.kind)
			rhs = match f.default {
				Required => ty
				Default(expr) => "${ty} ?? ${default_expr(target, f.kind, expr)}"
			}
			"\t\t${f.name} : ${rhs},"
		},
	)
	"\t${spec.props_name}(${param}) := {\n${Str.join_with(field_lines, "\n")}\n\t}"
}

field_type : UiCatalog.Target, UiCatalog.FieldKind -> Str
field_type = |target, kind| match (target, kind) {
	(Signals, FocusName) => "FocusName(ctx)"
	(Tea, FocusName) => "FocusName"
	(Signals, Dynamic(ty)) => "Signal(ctx, ${ty})"
	(Tea, Dynamic(ty)) => ty
	(_, Look(ty)) => ty
	(Signals, HandlerTap) => "Handler(ctx)"
	(Tea, HandlerTap) => "msg"
	(Signals, HandlerText) => "Handler(ctx)"
	(Tea, HandlerText) => "(Str -> msg)"
	(Signals, HandlerBool) => "HandlerOf(ctx, Bool)"
	(Tea, HandlerBool) => "(Bool -> msg)"
	(Signals, HandlerClick) => "HandlerOf(ctx, Look.Click)"
	(Tea, HandlerClick) => "(Look.Click -> msg)"
	(Signals, HandlerChoices) => "Signal(ctx, List(Look.Choice))"
	(Tea, HandlerChoices) => "List(Look.Choice)"
}

default_expr : UiCatalog.Target, UiCatalog.FieldKind, Str -> Str
default_expr = |target, kind, expr| match (target, kind) {
	(Signals, Dynamic("Str")) if expr.starts_with("\"") => expr
	(Signals, Dynamic(_)) => "Signals.const(${expr})"
	_ => expr
}

emit_body : UiCatalog.Target, UiCatalog.ControlSpec -> Str
emit_body = |target, spec| {
	steps = spec.attrs.map(|a| attr_step(target, a))
	listener_steps = spec.attrs.fold(
		[],
		|acc, a| match tea_listener_step(a) {
			Ok(step) => acc.append(step)
			Err({}) => acc
		},
	)
	attr_only_steps = spec.attrs.fold(
		[],
		|acc, a| match tea_attr_step(a) {
			Ok(step) => acc.append(step)
			Err({}) => acc
		},
	)
	match (target, spec.labeling) {
		(Signals, Plain) => {
			chain = Str.join_with(["[]"].concat(steps), "\n\t\t\t\t|> ")
			children = match spec.child {
				NoChildren => "[]"
				SubjectTextChild => "[Signals.text_s(${spec.subject.name})]"
			}
			"\t${spec.name} = |${spec.subject.name}, props|\n\t\tSignals.element(\n\t\t\t\"${spec.tag}\",\n\t\t\t${chain},\n\t\t\t${children},\n\t\t)"
		}
		(Tea, Plain) => {
			attr_chain = Str.join_with(["[]"].concat(attr_only_steps), "\n\t\t\t\t|> ")
			listener_list = if (listener_steps.is_empty()) "[]" else "[${Str.join_with(listener_steps, ", ")}]"
			children = match spec.child {
				NoChildren => "[]"
				SubjectTextChild => "[TeaRuntime.text(${spec.subject.name})]"
			}
			"\t${spec.name} = |${spec.subject.name}, props|\n\t\telem(\n\t\t\t\"${spec.tag}\",\n\t\t\tNoKey,\n\t\t\t${attr_chain},\n\t\t\t[],\n\t\t\t${listener_list},\n\t\t\tprops.focus_name,\n\t\t\t${children},\n\t\t)"
		}
		(Signals, Labeled(cfg)) => {
			w = length_expr(cfg.width)
			h = length_expr(cfg.height)
			chain = Str.join_with(["control_attrs(labeled, ${cfg.extra_cap.to_str()})"].concat(steps), "\n\t\t\t\t|> ")
			Str.join_with(
				[
					"\t${spec.name} = |${spec.subject.name}, props| {",
					"\t\tlabeled = { tag: \"${spec.tag}\", label: props.${cfg.label}, size: props.${cfg.size}, placement: props.${cfg.placement}, enabled: props.${cfg.enabled}, frame: Framed({ width: ${w}, height: ${h}, squeeze: props.${cfg.squeeze} }), focus_name: props.${cfg.focus} }",
					"\t\twrap_labeled(",
					"\t\t\tlabeled,",
					"\t\t\t${chain},",
					"\t\t)",
					"\t}",
				],
				"\n",
			)
		}
		(Tea, Labeled(cfg)) => {
			w = length_expr(cfg.width)
			h = length_expr(cfg.height)
			attr_chain = Str.join_with(["control_attrs(labeled, ${cfg.extra_cap.to_str()})"].concat(attr_only_steps), "\n\t\t\t\t|> ")
			listener_list = if (listener_steps.is_empty()) "[]" else "[${Str.join_with(listener_steps, ", ")}]"
			Str.join_with(
				[
					"\t${spec.name} = |${spec.subject.name}, props| {",
					"\t\tlabeled = { tag: \"${spec.tag}\", label: props.${cfg.label}, size: props.${cfg.size}, placement: props.${cfg.placement}, enabled: props.${cfg.enabled}, frame: Framed({ width: ${w}, height: ${h}, squeeze: props.${cfg.squeeze} }), focus_name: props.${cfg.focus}, key: NoKey }",
					"\t\twrap_labeled(",
					"\t\t\tlabeled,",
					"\t\t\t${attr_chain},",
					"\t\t\t${listener_list},",
					"\t\t)",
					"\t}",
				],
				"\n",
			)
		}
	}
}

length_expr : UiCatalog.LengthSource -> Str
length_expr = |src| match src {
	FromField(name) => "props.${name}"
	Fixed(expr) => expr
}

tea_listener_step : UiCatalog.AttrSpec -> Try(Str, {})
tea_listener_step = |spec| match spec {
	OnTap(field) => Ok("on_click_tap(props.${field})")
	OnClick(field) => Ok("on_click(props.${field})")
	OnChecked(field) => Ok("on_checked(props.${field})")
	OnChoiceChange(field) => Ok("on_text(\"change\", props.${field})")
	EditedText({ event, handler, .. }) => Ok("on_text(\"${event}\", props.${handler})")
	_ => Err({})
}

tea_attr_step : UiCatalog.AttrSpec -> Try(Str, {})
tea_attr_step = |spec| match spec {
	OnTap(_) | OnClick(_) | OnChecked(_) | OnChoiceChange(_) => Err({})
	EditedText({ attr, subject, .. }) => Ok("append_attr(attr(\"${attr}\", ${subject}))")
	other => Ok(attr_step(Tea, other))
}

attr_step : UiCatalog.Target, UiCatalog.AttrSpec -> Str
attr_step = |target, spec| match (target, spec) {
	(Signals, SubjectAttr(name)) => "append_attr(Signals.attr_s(\"${name}\", ${name}))"
	(Tea, SubjectAttr(name)) => "append_attr(attr(\"${name}\", ${name}))"
	(Signals, OnTap(field)) => "append_attr(Signals.on(\"click\", props.${field}))"
	(Tea, OnTap(field)) => "append_listener(on_click_tap(props.${field}))"
	(Signals, OnClick(field)) => "append_attr(Signals.on_click(props.${field}))"
	(Tea, OnClick(field)) => "append_listener(on_click(props.${field}))"
	(Signals, OnChecked(field)) => "append_attr(Signals.on_checked(props.${field}))"
	(Tea, OnChecked(field)) => "append_listener(on_checked(props.${field}))"
	(Signals, OnChoiceChange(field)) => "append_attr(Signals.on(\"change\", props.${field}))"
	(Tea, OnChoiceChange(field)) => "append_listener(on_text(\"change\", props.${field}))"
	(Signals, EditedText({ attr, event, subject, handler })) => "append_attr(Signals.attr_edited({ name: \"${attr}\", value: ${subject}, event: \"${event}\", shown: |sent| sent, on_edit: props.${handler} }))"
	(Tea, EditedText({ attr, event, subject, handler })) => "append_attr(attr(\"${attr}\", ${subject})) |> append_listener(on_text(\"${event}\", props.${handler}))"
	(Signals, DynamicBoolAlways({ name, field })) => "append_attr(Signals.attr_s(\"${name}\", props.${field}.map(Look.bool_word)))"
	(Tea, DynamicBoolAlways({ name, field })) => "append_attr(attr(\"${name}\", Look.bool_word(props.${field})))"
	(Signals, DynamicBool({ name, field, usual })) => "add_set_s(\"${name}\", props.${field}.map(Look.bool_word), ${usual})"
	(Tea, DynamicBool({ name, field, usual })) => "add_set(\"${name}\", Look.bool_word(props.${field}), ${usual})"
	(Signals, DynamicStr({ name, field, usual })) => "add_set_s(\"${name}\", props.${field}, ${usual})"
	(Tea, DynamicStr({ name, field, usual })) => "add_set(\"${name}\", props.${field}, ${usual})"
	(_, LookAttr({ name, field, encoder, usual })) => "add_set(\"${name}\", ${encoder}(props.${field}), ${usual})"
	(_, ControlAttrs({ enabled, size })) => "add_control(props.${enabled}, props.${size})"
	(_, FieldBorderAttrs(field)) => "add_field_border(props.${field})"
	(_, FrameAttrs({ width, height, squeeze })) => "add_frame({ width: ${length_expr(width)}, height: ${length_expr(height)}, squeeze: props.${squeeze} })"
	(Signals, FocusAttr(field)) => "add_focus(props.${field})"
	(Tea, FocusAttr(field)) => "add_focus_attr(props.${field})"
	(Signals, ChoicesAttr(field)) => "append_attr(Signals.attr_s(\"choices\", props.${field}.map(UiWords.choice_lines)))"
	(Tea, ChoicesAttr(field)) => "append_attr(attr(\"choices\", UiWords.choice_lines(props.${field})))"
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

## Catalog emits both Signals and TEA control definitions without leaking Signal into TEA.
expect {
	sig = UiCatalog.emit_signals(UiCatalog.catalog)
	tea = UiCatalog.emit_tea(UiCatalog.catalog)
	controls = ["button", "link", "text_field", "checkbox", "toggle_switch", "dropdown", "segmented"]
	controls.all(|name| sig.contains("\t${name} :") and tea.contains("\t${name} :"))
		and sig.contains("Signals.on_checked(props.on_change)")
		and sig.contains("Signals.const(Bool.True)")
		and tea.contains("on_click_tap(props.on_press)")
		and tea.contains("on_checked(props.on_change)")
		and tea.contains("enabled : Bool ?? Bool.True")
		and !tea.contains("Signal(")
		and !tea.contains("Signals.const")
}
