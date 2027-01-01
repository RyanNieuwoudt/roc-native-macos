import FileInternal
import Files
import Layout
import ListWords
import Look
import RowSet
import TeaRuntime
import UiWords
import time.ClockTime
import time.GregorianDate

## Native macOS controls for The Elm Architecture (`Tea`).
##
## Every builder returns a pure `View(msg)` value describing the native AppKit
## element tree. `TeaUi` shares every look type, default value and wire encoder
## with `SignalsUi` through `Look`, `UiWords` and `ListWords`, so both frontends
## emit the exact same Protocol 28 host protocol.
##
## ```roc
## Ui.vstack({ spacing: 12, align: Fill }, [
##     Ui.text("Saved", { style: Caption1, color: SecondaryLabel }),
##     Ui.button("Save", { on_press: SaveClicked, role: Default }),
## ])
## ```
TeaUi := [].{

	## A pure view tree whose events produce messages of type `msg`.
	View(msg) : TeaRuntime.VNode(msg)

	## A stable identity for diffing dynamic siblings (rows, windows, tabs, sheets).
	NodeKey : [NoKey, Key(Str)]

	## A name for focus, blur and text selection commands.
	## Nonempty names must be unique among mounted elements.
	FocusName : TeaRuntime.FocusName

	## Memoize a subtree behind `key` so unchanged inputs skip rebuilding it.
	lazy = TeaRuntime.lazy

	## An empty view node that takes no layout space.
	empty : () -> View(msg)
	empty = TeaRuntime.empty

	# --- Shared input & list types ---

	## Facts captured for one click: modifiers and optional link details.
	Click : Look.Click

	## A pointer's state when dispatched.
	Pointer : Look.Pointer

	## A gesture on a selectable list or table.
	Gesture : Look.Gesture

	## A list gesture paired with its sequence number and view order.
	AskedGesture : Look.AskedGesture

	## The visible row range of a windowed list or tile grid.
	Window : Look.Window

	## A native key and the chord the rendered keymap heard.
	Key : Look.Key

	## A key with exact modifiers, shared by TEA and Signals.
	Chord : Look.Chord

	## The chord of Command and `key` (a lower-case letter, or a key name
	## such as `"Enter"`).
	command_key = Look.command_key

	## The chord of `key` with no modifiers, such as `"Escape"`.
	plain_key = Look.plain_key

	## The chord of Control and `key`.
	control = Look.control

	## Add Shift to a chord.
	with_shift = Look.with_shift

	## Add Option (Alt) to a chord.
	with_alt = Look.with_alt

	## A command can have a native menu key equivalent.
	KeyEquivalent : Look.KeyEquivalent

	# --- Windows ---

	## The app's display name or the title text the app supplies.
	WindowTitle : Look.WindowTitle

	## An open dimension or a limit in points of content.
	BoundDim : Look.BoundDim

	## A size limit's width and height. Either side may remain open.
	WindowBoundAxes : Look.WindowBoundAxes

	## An unbounded or axis-specific size limit.
	WindowBounds : Look.WindowBounds

	## Whether the user can drag the edges to resize the window.
	WindowResizing : Look.WindowResizing

	## The semantic role of an AppKit visual effect.
	Material : Look.Material

	## The preferred color scheme.
	WindowScheme : Look.WindowScheme

	## The window fill or semantic material.
	WindowBackground : Look.WindowBackground

	## The title bar style.
	WindowTitleBar : Look.WindowTitleBar

	## The look of the entire window. The defaults follow the system.
	WindowAppearance : Look.WindowAppearance

	## Remember a window's position and size under a name unique among open windows.
	WindowFrame : Look.WindowFrame

	## The window's presentation, including full-screen or minimized.
	WindowState : Look.WindowState

	## Receive the initial presentation and subsequent changes, or leave them unobserved.
	WindowStateChange(msg) : [IgnoreState, Handle(WindowState -> msg)]

	## The opening position, content size and presentation, read once on mount.
	WindowStartup : Look.WindowStartup

	## Whether the page shows the window.
	WindowVisibility : Look.WindowVisibility

	## Why a window hears a request to close: the person closes it, or quits the app.
	CloseReason : Look.CloseReason

	## How the app responds to the close button and Command-W, or a held quit.
	WindowClose(msg) : [UseDefaultClose, Handle(CloseReason -> msg)]

	## Action when a window becomes the app's main window.
	WindowActivate(msg) : [IgnoreActivate, Handle(msg)]

	## Optional bar pinned at the bottom of a window.
	WindowStatusBar(msg) : [NoStatusBar, StatusBar(View(msg))]

	## An element behind the title bar, the toolbar, the page and the status bar.
	WindowBackdrop(msg) : [NoBackdrop, Backdrop(View(msg))]

	## What a window answers while it is in front.
	WindowCommand(msg) : [
		PasteFiles(PasteFilesProps(msg)),
		PasteText(PasteTextProps(msg)),
		Edit(EditCommand, EditCommandProps(msg)),
		Shortcut(List(Chord), ShortcutProps(msg)),
		ShortcutKey(List(Chord), ShortcutKeyProps(msg)),
	]

	## Window properties, with defaults following macOS conventions.
	WindowProps(msg) := {
		title : WindowTitle ?? AppTitle,
		subtitle : Str ?? "",
		startup : WindowStartup ?? {},
		frame : WindowFrame ?? Forget,
		appearance : WindowAppearance ?? {},
		min_size : WindowBounds ?? Unbounded,
		max_size : WindowBounds ?? Unbounded,
		resizing : WindowResizing ?? Resizable,
		visibility : WindowVisibility ?? Visible,
		close : WindowClose(msg) ?? UseDefaultClose,
		on_state_change : WindowStateChange(msg) ?? IgnoreState,
		on_activate : WindowActivate(msg) ?? IgnoreActivate,
		focus_name : FocusName ?? Unnamed,
		edited : Bool ?? Bool.False,
		status_bar : WindowStatusBar(msg) ?? NoStatusBar,
		backdrop : WindowBackdrop(msg) ?? NoBackdrop,
		commands : List(WindowCommand(msg)) ?? [],
		key : NodeKey ?? NoKey,
	}

	## Encode the app name or a literal title for the native host.
	encode_window_title = Look.encode_window_title

	## Parse an encoded title.
	decode_window_title = Look.decode_window_title

	## Encode the two axes of a size limit.
	encode_window_bounds = Look.encode_window_bounds

	## Parse an encoded size limit.
	decode_window_bounds = Look.decode_window_bounds

	## Encode the opening position.
	encode_window_startup_pos = Look.encode_window_startup_pos

	## Parse an encoded opening position.
	decode_window_startup_pos = Look.decode_window_startup_pos

	## Encode the opening content size.
	encode_window_startup_size = Look.encode_window_startup_size

	## Parse an encoded opening content size.
	decode_window_startup_size = Look.decode_window_startup_size

	## Encode the preferred color scheme.
	encode_window_scheme = Look.encode_window_scheme

	## Parse the preferred color scheme.
	decode_window_scheme = Look.decode_window_scheme

	## Encode the window fill or semantic material.
	encode_window_background = Look.encode_window_background

	## Parse the window fill or semantic material.
	decode_window_background = Look.decode_window_background

	## Encode the title bar style.
	encode_window_title_bar = Look.encode_window_title_bar

	## Parse the title bar style.
	decode_window_title_bar = Look.decode_window_title_bar

	## Check a frame name before passing it to AppKit.
	encode_frame_name = Look.encode_frame_name

	## Encode the initial window presentation for the native host.
	encode_window_state = Look.encode_window_state

	## Parse the current presentation of a window.
	decode_window_state = Look.decode_window_state

	## Configure one native window. Use it as the sole root or as a child of `windows`.
	window : WindowProps(msg), View(msg) -> View(msg)
	window = |props, content| {
		var $attrs = [
			attr("window-title", UiWords.encode_window_title(props.title)),
			attr("subtitle", props.subtitle),
			attr("scheme", UiWords.encode_window_scheme(props.appearance.scheme)),
			attr("background", UiWords.encode_window_background(props.appearance.background)),
			attr("title-bar", UiWords.encode_window_title_bar(props.appearance.title_bar)),
			attr("min-size", UiWords.encode_window_bounds(props.min_size)),
			attr("max-size", UiWords.encode_window_bounds(props.max_size)),
			attr("startup-position", UiWords.encode_window_startup_pos(props.startup.position)),
			attr("startup-size", UiWords.encode_window_startup_size(props.startup.size)),
			attr("startup-state", UiWords.encode_window_state(props.startup.state)),
			attr("resizing", UiWords.encode_window_resizing(props.resizing)),
			attr("visibility", UiWords.encode_window_visibility(props.visibility)),
			attr("edited", Look.bool_word(props.edited)),
		]
			|> add_frame_name(props.frame)
			|> add_focus_attr(props.focus_name)
		match props.backdrop {
			NoBackdrop => {}
			Backdrop(_) => {
				$attrs = $attrs.append(attr("backdrop", "true"))
			}
		}
		var $listeners = []
		match props.close {
			UseDefaultClose => {}
			Handle(on_close) => {
				$listeners = $listeners.append(on_text("close-request", |word| on_close(UiWords.decode_close_reason(word) ?? crash "TeaUi.window: unknown reason to close ${Str.inspect(word)}")))
			}
		}
		match props.on_state_change {
			IgnoreState => {}
			Handle(on_state) => {
				$listeners = $listeners.append(on_text("window-state", |word| on_state(Look.decode_window_state(word) ?? crash "TeaUi.window: unknown window state ${Str.inspect(word)}")))
			}
		}
		match props.on_activate {
			IgnoreActivate => {}
			Handle(on_act) => {
				$listeners = $listeners.append(on_tap("activate", on_act))
			}
		}
		children = (
			match props.status_bar {
				NoStatusBar => [content]
				StatusBar(bar) => [content, elem("ui-status-bar", NoKey, [], [], [], Unnamed, [bar])]
			}
		)
			.concat(
				match props.backdrop {
					NoBackdrop => []
					Backdrop(behind) => [elem("ui-backdrop", NoKey, [], [], [], Unnamed, [behind])]
				},
			)
			.concat(props.commands.map(window_command))
		elem("ui-window", props.key, $attrs, [], $listeners, props.focus_name, children)
	}

	## Mount independent native windows over one model.
	windows : List(View(msg)) -> View(msg)
	windows = |children| elem("ui-windows", NoKey, [], [], [], Unnamed, children)

	# --- Shared looks ---

	Length : Look.Length
	Squeeze : Look.Squeeze
	Edges : Look.Edges
	Insets : Look.Insets
	HorizontalAlign : Look.HorizontalAlign
	VerticalAlign : Look.VerticalAlign
	Distribution : Look.Distribution
	TextStyle : Look.TextStyle
	FontSize : Look.FontSize
	Weight : Look.Weight
	Design : Look.Design
	Digits : Look.Digits
	FontFace : Look.FontFace
	PackagedFontProps : Look.PackagedFontProps
	TextFont : Look.TextFont
	TextOverflow : Look.TextOverflow
	TextAlign : Look.TextAlign
	Color : Look.Color
	ControlSize : Look.ControlSize
	Bezel : Look.Bezel
	ButtonFace : Look.ButtonFace
	FaceFill : Look.FaceFill
	PressedFace : Look.PressedFace
	Tint : Look.Tint
	Substitutions : Look.Substitutions
	ButtonRole : Look.ButtonRole
	Icon : Look.Icon
	TitleDisplay : Look.TitleDisplay
	Border : Look.Border
	SideColors : Look.SideColors
	SymbolScale : Look.SymbolScale
	SymbolRendering : Look.SymbolRendering

	# --- Containers ---

	## A vertical stack leaves 8 points between children by default.
	VStackProps := {
		spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		align : HorizontalAlign ?? Leading,
		distribution : Distribution ?? Gravity,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Children laid out top to bottom.
	vstack : VStackProps, List(View(msg)) -> View(msg)
	vstack = |props, kids|
		elem(
			"ui-vstack",
			props.key,
			add_stack([], props.spacing, props.padding, props.distribution)
				|> add_set("align", Look.horizontal_align_word(props.align), Look.usual.align_down)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			kids,
		)

	## A horizontal stack leaves 8 points between children by default.
	HStackProps := {
		spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		align : VerticalAlign ?? Center,
		distribution : Distribution ?? Gravity,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Children laid out leading to trailing.
	hstack : HStackProps, List(View(msg)) -> View(msg)
	hstack = |props, kids|
		elem(
			"ui-hstack",
			props.key,
			horizontal_attrs(props, []),
			[],
			[],
			Unnamed,
			kids,
		)

	WrapAlign : Look.WrapAlign
	LineAlign : Look.LineAlign

	WrapProps := {
		spacing_x : U32 ?? 8,
		spacing_y : U32 ?? 8,
		padding : Insets ?? Zero,
		align : WrapAlign ?? Leading,
		line_align : LineAlign ?? Top,
		width : Length ?? Fill,
		key : NodeKey ?? NoKey,
	}

	## Place children leading to trailing, wrapping onto new lines.
	wrap : WrapProps, List(View(msg)) -> View(msg)
	wrap = |props, kids|
		elem(
			"ui-wrap",
			props.key,
			add_set([], "spacing-x", props.spacing_x.to_str(), Look.usual.spacing)
				|> add_set("spacing-y", props.spacing_y.to_str(), Look.usual.spacing)
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.padding)
				|> add_set("align", ListWords.wrap_align_word(props.align), Look.usual.align_down)
				|> add_set("line-align", ListWords.line_align_word(props.line_align), Look.usual.line_align)
				|> add_set("width", Look.length_word(props.width), Look.usual.length),
			[],
			[],
			Unnamed,
			kids,
		)

	GridColumns : Look.GridColumns

	GridProps := {
		columns : GridColumns ?? AutoFill({ min_width: 220 }),
		spacing_x : U32 ?? 8,
		spacing_y : U32 ?? 8,
		padding : Insets ?? Zero,
		width : Length ?? Fill,
		key : NodeKey ?? NoKey,
	}

	## Place children in equal-width columns.
	grid : GridProps, List(View(msg)) -> View(msg)
	grid = |props, kids| {
		columns = match ListWords.grid_columns_word(props.columns) {
			Ok(word) => word
			Err(ZeroColumnCount) => crash "TeaUi.grid: the column count must be positive."
			Err(ZeroMinWidth) => crash "TeaUi.grid: the minimum column width must be positive."
		}
		elem(
			"ui-grid",
			props.key,
			add_set([], "columns", columns, Look.usual.grid_columns)
				|> add_set("spacing-x", props.spacing_x.to_str(), Look.usual.spacing)
				|> add_set("spacing-y", props.spacing_y.to_str(), Look.usual.spacing)
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.padding)
				|> add_set("width", Look.length_word(props.width), Look.usual.length),
			[],
			[],
			Unnamed,
			kids,
		)
	}

	## A form: a vertical stack whose `on_submit` runs on Return or `submit_button`.
	FormProps(msg) := {
		on_submit : [Ignored, Handled(msg)] ?? Ignored,
		spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		align : HorizontalAlign ?? Leading,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Lays fields out top to bottom. Pressing Return in a text field or clicking
	## the form's `submit_button` runs `on_submit`.
	form : FormProps(msg), List(View(msg)) -> View(msg)
	form = |props, kids|
		elem(
			"ui-form",
			props.key,
			add_stack([], props.spacing, props.padding, Gravity)
				|> add_set("align", Look.horizontal_align_word(props.align), Look.usual.align_down)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			add_tap_listener([], "submit", props.on_submit),
			Unnamed,
			kids,
		)

	ColumnPlacement : Look.ColumnPlacement
	GridBaseline : Look.GridBaseline

	FormGridProps := {
		columns : List(ColumnPlacement) ?? [Trailing, Leading],
		row_spacing : U32 ?? 8,
		column_spacing : U32 ?? 8,
		baseline : GridBaseline ?? FirstBaseline,
		width : Length ?? Auto,
		key : NodeKey ?? NoKey,
	}

	## Aligns form rows in columns.
	form_grid : FormGridProps, List(View(msg)) -> View(msg)
	form_grid = |props, rows| {
		columns = ListWords.columns_placement_word(props.columns) ?? crash "TeaUi.form_grid: columns must not be empty"
		elem(
			"ui-form-grid",
			props.key,
			add_set([], "columns", columns, Look.usual.form_columns)
				|> add_set("row-spacing", props.row_spacing.to_str(), Look.usual.spacing)
				|> add_set("column-spacing", props.column_spacing.to_str(), Look.usual.spacing)
				|> add_set("baseline", ListWords.baseline_word(props.baseline), Look.usual.baseline)
				|> add_set("width", Look.length_word(props.width), Look.usual.length),
			[],
			[],
			Unnamed,
			rows,
		)
	}

	## One row of a `form_grid`.
	form_row : List(View(msg)) -> View(msg)
	form_row = |cells| elem("ui-form-row", NoKey, [], [], [], Unnamed, cells)

	BoxFill : Look.BoxFill
	GradientDirection : Look.GradientDirection
	LinearGradient : Look.LinearGradient
	Shadow : Look.Shadow
	ShadowProps : Look.ShadowProps

	BoxProps := {
		fill : BoxFill ?? ControlBackground,
		border : Border ?? NoBorder,
		shadow : Shadow ?? NoShadow,
		opacity : F64 ?? 1,
		radius : U32 ?? 8,
		padding : Insets ?? All(12),
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Frames one child with a fill, border, shadow and rounded corners.
	box : BoxProps, View(msg) -> View(msg)
	box = |props, content|
		elem(
			"ui-box",
			props.key,
			add_set([], "fill", Look.fill_word(props.fill), Look.usual.box_fill)
				|> add_set("border", Look.border_word(props.border), Look.usual.border)
				|> add_set("shadow", Look.shadow_word(props.shadow), Look.usual.shadow)
				|> add_set("opacity", Look.num(props.opacity), Look.usual.opacity)
				|> add_set("radius", props.radius.to_str(), Look.usual.box_radius)
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.box_padding)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			[content],
		)

	GroupBoxProps := {
		title : Str,
		padding : Insets ?? All(12),
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Frames one child in a native group box.
	group_box : GroupBoxProps, View(msg) -> View(msg)
	group_box = |props, content|
		elem(
			"ui-group-box",
			props.key,
			[attr("title", props.title)]
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.box_padding)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			[content],
		)

	SplitAxis : Look.SplitAxis
	SplitDivider : Look.SplitDivider
	SplitCollapse : Look.SplitCollapse
	SplitPanes(msg) : { primary : View(msg), secondary : View(msg) }
	PaneState : Look.PaneState
	PaneWidth : Look.PaneWidth
	PaneBackground : Look.PaneBackground

	SidePaneProps := {
		opening : PaneState ?? Shown,
		width : PaneWidth ?? Standard,
		background : PaneBackground ?? Standard,
	}

	SidePane(msg) : [NoPane, Pane(SidePaneProps, View(msg))]

	PanesProps(msg) := {
		sidebar : SidePane(msg) ?? NoPane,
		inspector : SidePane(msg) ?? NoPane,
		remember : [Forget, Remember(Str)] ?? Forget,
		key : NodeKey ?? NoKey,
	}

	## Put a sidebar before the window's content and an inspector after it.
	panes : PanesProps(msg), View(msg) -> View(msg)
	panes = |props, content| {
		attrs = match props.remember {
			Forget => []
			Remember("") => crash "TeaUi.panes: remember name must not be empty"
			Remember(name) => [attr("remember", name)]
		}
		children = side_pane("sidebar", props.sidebar)
			.append(elem("ui-pane", NoKey, [], [], [], Unnamed, [content]))
			.concat(side_pane("inspector", props.inspector))
		elem("ui-panes", props.key, attrs, [], [], Unnamed, children)
	}

	SplitProps(msg) := {
		label : Str ?? "",
		focus_name : FocusName ?? Unnamed,
		axis : SplitAxis ?? SideBySide,
		opening_primary : U32 ?? 260,
		min_primary : U32 ?? 140,
		min_secondary : U32 ?? 180,
		divider : SplitDivider ?? Thin,
		divider_tint : Tint ?? Standard,
		remember : [Forget, Remember(Str)] ?? Forget,
		collapsed : SplitCollapse ?? Expanded,
		on_collapse : [Ignored, Handled(SplitCollapse -> msg)] ?? Ignored,
		width : Length ?? Fill,
		height : Length ?? Fill,
		key : NodeKey ?? NoKey,
	}

	## Put two panes on either side of a draggable divider.
	split : SplitProps(msg), SplitPanes(msg) -> View(msg)
	split = |props, sides| {
		var $attrs = add_set([], "label", props.label, "")
			|> add_set("axis", ListWords.split_axis_word(props.axis), Look.usual.split_axis)
			|> add_set("divider", ListWords.split_divider_word(props.divider), Look.usual.divider)
			|> add_set("divider-tint", Look.tint_word(props.divider_tint), Look.usual.tint)
			|> add_set("opening-primary", props.opening_primary.to_str(), Look.usual.opening_primary)
			|> add_set("min-primary", props.min_primary.to_str(), Look.usual.min_primary)
			|> add_set("min-secondary", props.min_secondary.to_str(), Look.usual.min_secondary)
			|> add_set("collapsed", ListWords.split_collapse_word(props.collapsed), Look.usual.collapse)
			|> add_frame({ width: props.width, height: props.height, squeeze: Standard })
		match props.remember {
			Forget => {}
			Remember("") => crash "TeaUi.split: remember name must not be empty"
			Remember(name) => {
				$attrs = $attrs.append(attr("remember", name))
			}
		}
		attrs = add_focus_attr($attrs, props.focus_name)
		listeners = match props.on_collapse {
			Ignored => []
			Handled(handler) => [on_text("collapse", |word| handler(ListWords.parse_split_collapse(word) ?? crash "TeaUi.split: unknown collapse state ${Str.inspect(word)}"))]
		}
		elem("ui-split", props.key, attrs, [], listeners, props.focus_name, [sides.primary, sides.secondary])
	}

	ScrollAxis : Look.ScrollAxis

	ScrollProps := {
		label : Str ?? "",
		axis : ScrollAxis ?? Vertical,
		opening_width : U32 ?? 320,
		opening_height : U32 ?? 240,
		height : Length ?? AtLeast(80),
		width : Length ?? Fill,
		spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		key : NodeKey ?? NoKey,
	}

	## A scroll area holding `content`.
	scroll : ScrollProps, View(msg) -> View(msg)
	scroll = |props, content|
		elem(
			"ui-scroll",
			props.key,
			add_stack([], props.spacing, props.padding, Gravity)
				|> add_set("label", props.label, "")
				|> add_set("axis", ListWords.scroll_axis_word(props.axis), Look.usual.scroll_axis)
				|> add_set("opening-width", props.opening_width.to_str(), Look.usual.scroll_width)
				|> add_set("opening-height", props.opening_height.to_str(), Look.usual.scroll_height)
				|> add_frame({ width: props.width, height: props.height, squeeze: Standard }),
			[],
			[],
			Unnamed,
			[content],
		)

	# --- Lists, outlines & tiles ---

	ColumnWidth : Look.ColumnWidth
	Column : Look.Column
	Columns : Look.Columns
	GridLines : Look.GridLines
	AreaBorder : Look.AreaBorder
	ListStyle : Look.ListStyle
	SelectionShape : Look.SelectionShape
	ColumnSort : Look.ColumnSort
	SectionHeaders : Look.SectionHeaders
	RowKind : Look.RowKind
	RowSelection : Look.RowSelection

	## Drag-reordering, multi-selection gestures, and row context menu support for `list`.
	ListGestures(msg) := {
		selection : [One, Many] ?? One,
		moves : [Fixed, Movable(Str)] ?? Fixed,
		order : U64 ?? 0,
		answer : Str ?? "",
		on_gesture : Look.AskedGesture -> msg,
		asked : U64 ?? 0,
		menu : List(View(msg)) ?? [],
	}

	ListProps(msg) := {
		label : Str,
		columns : Columns ?? OneColumn,
		column_order : [Fixed, Reorderable] ?? Fixed,
		remember : [Forget, Remember(Str)] ?? Forget,
		style : ListStyle ?? Inset,
		stripes : [Plain, Striped] ?? Plain,
		grid : GridLines ?? {},
		min_row_height : U32 ?? 16,
		tint : Tint ?? Standard,
		selection_shape : SelectionShape ?? Automatic,
		border : AreaBorder ?? Bezel,
		background : Color ?? ControlBackground,
		section_headers : SectionHeaders ?? Auto,
		sort : ColumnSort ?? Unsorted,
		on_sort : [Ignored, Handled(ColumnSort -> msg)] ?? Ignored,
		filter : Str ?? "",
		on_deselect : [Ignored, Handled(msg)] ?? Ignored,
		gestures : [StandardSelection, Gestures(ListGestures(msg))] ?? StandardSelection,
		focus_name : FocusName ?? Unnamed,
		opening_height : U32 ?? 320,
		height : Length ?? AtLeast(120),
		width : Length ?? FillAtLeast(240),
		key : NodeKey ?? NoKey,
	}

	## A scrolling table whose rows are `row` elements.
	list : ListProps(msg), List(View(msg)) -> View(msg)
	list = |props, rows|
		match props.gestures {
			StandardSelection =>
				elem(
					"ui-list",
					props.key,
					list_attrs(props, "one"),
					[],
					list_listeners(props),
					props.focus_name,
					rows,
				)
			Gestures(g) => {
				mode = match g.selection {
					One => "one"
					Many => "many"
				}
				base = list_attrs(props, mode)
					.append(attr("view-order", g.order.to_str()))
				with_moves = match g.moves {
					Fixed => base
					Movable(name) => base.append(attr("moves", name))
				}
				all_attrs = if g.answer.is_empty() {
					with_moves
				} else {
					with_moves.append(attr("gesture-answer", g.answer))
				}
				all_listeners = list_listeners(props)
					.append({ event: "gesture", kind: 0, policies: 0, handler: Gesture(g.on_gesture) })
				kids =
					if g.menu.is_empty() {
						rows
					} else {
						menu_node = elem("ui-menu", NoKey, [attr("asked", g.asked.to_str())], [], [], Unnamed, if (g.asked > 0) g.menu else [])
						[menu_node].concat(rows)
					}
				elem("ui-list", props.key, all_attrs, [], all_listeners, props.focus_name, kids)
			}
		}

	## One answer about a long list: the rows from position `start` among all `total` rows.
	ListPage(q, item) : { question : q, version : U64, total : U64, start : U64, rows : List(item) }

	## Selection state and handlers for a `paged_list`.
	PageSelecting(msg, q, item) := {
		chosen : RowSet(q),
		line : (item -> RowSet.Line),
		on_gesture : (RowSet.Gesture(q) -> msg),
		drag_out : [Fixed, DragOut(PageDragOut(msg, q))] ?? Fixed,
		asked : U64 ?? 0,
		on_menu : [Ignored, Handled(U64 -> msg)] ?? Ignored,
		menu : List(View(msg)) ?? [],
	}

	## Lets the user drag the selected rows out of the app as one file. Requires `Grants.files`.
	PageDragOut(msg, q) := {
		name : Str,
		on_drop : { dragged : Try(RowSet.Dragged(q), [Waiting, RowsChanged]), place : Files.DropPlace } -> msg,
	}

	## What a `paged_list` draws and how it asks for more.
	PageSource(msg, q, item) := {
		page : ListPage(q, item),
		key : (item -> Str),
		on_window : (Window -> msg),
		selection : [Unselectable, SelectOne(PageSelecting(msg, q, item)), SelectMany(PageSelecting(msg, q, item))] ?? Unselectable,
	}

	## A list whose rows live outside the page, such as in a database that a worker reads.
	paged_list : ListProps(msg), PageSource(msg, q, item), (item -> View(msg)) -> View(msg)
	paged_list = |props, { page, key, on_window, selection }, template| {
		match props.on_deselect {
			Ignored => {}
			Handled(_) => crash "TeaUi.paged_list: a click beside the rows is a gesture like any other, so use on_gesture in place of on_deselect"
		}
		(mode, extra_attrs, extra_listeners, menus) = match selection {
			Unselectable => ("none", [], [], [])
			SelectOne(selecting) => page_selection("one", selecting, page)
			SelectMany(selecting) => page_selection("many", selecting, page)
		}
		marker_key = Key("${page.version.to_str()}\n${ListWords.sort_word(props.sort)}\n${props.filter}")
		marker = elem("ui-list-question", marker_key, [], [], [], Unnamed, [])
		row_views = page.rows.map(
			|item| {
				item_key = Key(key(item))
				base = template(item)
				match selection {
					Unselectable => TeaRuntime.elem({ tag: "ui-row", key: item_key, attrs: [], props: [], listeners: [], focus_name: Unnamed, children: [base] })
					SelectOne(selecting) | SelectMany(selecting) => {
						line_fn = selecting.line
						line_kind = line_fn(item)
						row_num = match line_kind {
							Row(number) => number.to_str()
							Heading => ""
						}
						selected = match line_kind {
							Row(number) if selecting.chosen.contains(number) => Selected
							_ => Unselected
						}
						TeaRuntime.elem({
							tag: "ui-row",
							key: item_key,
							attrs: [
								attr("row-number", row_num),
								attr("selected", ListWords.selected_word(selected)),
							],
							props: [],
							listeners: [],
							focus_name: Unnamed,
							children: [base],
						})
					}
				}
			},
		)
		attrs = list_attrs(props, mode)
			.append(attr("window-start", page.start.to_str()))
			.append(attr("view-rows", page.total.to_str()))
			.concat(extra_attrs)
		listeners = list_listeners(props)
			.append(on_text("window", |asked| on_window(ListWords.window_of(asked) ?? crash "TeaUi.paged_list: invalid window \"${asked}\"")))
			.concat(extra_listeners)
		elem("ui-list", props.key, attrs, [], listeners, props.focus_name, menus.append(marker).concat(row_views))
	}

	## One row of a `list`, with app-owned selection.
	RowProps(msg) := {
		kind : RowKind ?? Item,
		selected : RowSelection ?? Unselected,
		on_select : [Ignored, Handled(msg)] ?? Ignored,
		on_activate : [Ignored, Handled(msg)] ?? Ignored,
		focus_name : FocusName ?? Unnamed,
		spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		align : VerticalAlign ?? Center,
		key : NodeKey ?? NoKey,
	}

	## Lays out the children side by side in a headerless list or across named columns.
	row : RowProps(msg), List(View(msg)) -> View(msg)
	row = |props, kids|
		elem(
			"ui-row",
			props.key,
			horizontal_attrs(
				{ spacing: props.spacing, padding: props.padding, align: props.align, distribution: Gravity, width: Fill, height: Auto, squeeze: Standard, key: NoKey },
				[attr("selected", ListWords.selected_word(props.selected))],
			)
				|> add_set("kind", ListWords.row_kind_word(props.kind), Look.usual.row_kind),
			[],
			[]
				|> add_tap_listener("select", props.on_select)
				|> add_tap_listener("activate", props.on_activate),
			props.focus_name,
			kids,
		)

	Disclosure : Look.Disclosure
	DiscloseRequest : Look.DiscloseRequest

	OutlineRowProps(msg) := {
		depth : U32,
		disclosure : Disclosure,
		on_disclose : DiscloseRequest -> msg,
		selected : RowSelection ?? Unselected,
		on_select : [Ignored, Handled(msg)] ?? Ignored,
		on_activate : [Ignored, Handled(msg)] ?? Ignored,
		key : NodeKey ?? NoKey,
	}

	## One visible row of an `outline`.
	outline_row : OutlineRowProps(msg), List(View(msg)) -> View(msg)
	outline_row = |props, kids|
		elem(
			"ui-outline-row",
			props.key,
			horizontal_attrs(
				{ spacing: 8, padding: Zero, align: Center, distribution: Gravity, width: Fill, height: Auto, squeeze: Standard, key: NoKey },
				[
					attr("depth", props.depth.to_str()),
					attr("disclosure", ListWords.disclosure_word(props.disclosure)),
					attr("selected", ListWords.selected_word(props.selected)),
				],
			),
			[],
			[
				on_text(
					"disclose",
					|word| {
						on_disclose = props.on_disclose
						on_disclose(ListWords.parse_disclose(word) ?? crash "TeaUi.outline_row: unknown disclosure request ${Str.inspect(word)}")
					},
				),
			]
				|> add_tap_listener("select", props.on_select)
				|> add_tap_listener("activate", props.on_activate),
			Unnamed,
			kids,
		)

	OutlineProps(msg) := {
		label : Str,
		columns : Columns ?? OneColumn,
		style : ListStyle ?? Automatic,
		stripes : [Plain, Striped] ?? Plain,
		grid : GridLines ?? {},
		min_row_height : U32 ?? 16,
		tint : Tint ?? Standard,
		selection_shape : SelectionShape ?? Automatic,
		border : AreaBorder ?? Bezel,
		background : Color ?? ControlBackground,
		on_deselect : [Ignored, Handled(msg)] ?? Ignored,
		opening_height : U32 ?? 320,
		height : Length ?? AtLeast(120),
		width : Length ?? FillAtLeast(240),
		key : NodeKey ?? NoKey,
	}

	## A tree or tree table holding visible `outline_row` elements in pre-order.
	outline : OutlineProps(msg), List(View(msg)) -> View(msg)
	outline = |props, rows|
		elem(
			"ui-outline",
			props.key,
			[attr("label", Look.label_attr_word(props.label))]
				|> add_opening(props.opening_height, props.width, props.height)
				|> add_area(props.border, props.background, Look.usual.list_background)
				|> add_list_appearance(props.columns, Fixed, Forget, props.style, props.stripes, Auto)
				|> add_rows(props.grid, props.min_row_height, props.tint, props.selection_shape),
			[],
			add_tap_listener([], "deselect", props.on_deselect),
			Unnamed,
			rows,
		)

	TileSize : Look.TileSize

	TileProps(msg) := {
		selected : RowSelection ?? Unselected,
		on_select : [Ignored, Handled(msg)] ?? Ignored,
		on_activate : [Ignored, Handled(msg)] ?? Ignored,
		focus_name : FocusName ?? Unnamed,
		key : NodeKey ?? NoKey,
	}

	## Stack children vertically in a fixed-size grid cell.
	tile : TileProps(msg), List(View(msg)) -> View(msg)
	tile = |props, children|
		elem(
			"ui-tile",
			props.key,
			[attr("selected", ListWords.selected_word(props.selected))],
			[],
			[]
				|> add_tap_listener("select", props.on_select)
				|> add_tap_listener("activate", props.on_activate),
			props.focus_name,
			children,
		)

	TilesProps(msg) := {
		label : Str,
		tile_size : TileSize,
		spacing : U32 ?? 8,
		line_spacing : U32 ?? 8,
		padding : Insets ?? Zero,
		border : AreaBorder ?? Bezel,
		background : Color ?? ControlBackground,
		tint : Tint ?? Standard,
		selection_shape : SelectionShape ?? Automatic,
		on_deselect : [Ignored, Handled(msg)] ?? Ignored,
		opening_height : U32 ?? 320,
		height : Length ?? AtLeast(120),
		width : Length ?? FillAtLeast(240),
		key : NodeKey ?? NoKey,
	}

	## A scrolling grid holding `tile` elements.
	tiles : TilesProps(msg), List(View(msg)) -> View(msg)
	tiles = |props, items|
		elem(
			"ui-tiles",
			props.key,
			[attr("label", Look.label_attr_word(props.label))]
				|> add_tile_layout(props.tile_size, props.spacing, props.line_spacing, props.padding, props.opening_height, props.width, props.height)
				|> add_area(props.border, props.background, Look.usual.list_background)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_set("selection-shape", ListWords.selection_shape_word(props.selection_shape), Look.usual.selection_shape),
			[],
			add_tap_listener([], "deselect", props.on_deselect),
			Unnamed,
			items,
		)

	# --- Text & feedback ---

	FontProps := { design : Design ?? Inherited }

	## Set the system font design for `content`.
	font : FontProps, View(msg) -> View(msg)
	font = |props, content|
		elem("ui-font", NoKey, add_set([], "design", Look.design_word(props.design, Standard), Look.usual.design), [], [], Unnamed, [content])

	TextProps : Look.TextProps

	## Native label text.
	text : Str, TextProps -> View(msg)
	text = |content, props|
		elem("ui-text", NoKey, add_text_look([], props), [], [], Unnamed, [TeaRuntime.text(content)])

	EditingMode : Look.EditingMode

	EditableTextProps(msg) := {
		on_commit : Str -> msg,
		label : Str ?? "",
		editing : EditingMode ?? Editable,
		style : TextStyle ?? Body,
		color : Color ?? Label,
		background : Color ?? TextBackground,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		design : Design ?? Inherited,
		digits : Digits ?? Standard,
		overflow : TextOverflow ?? TruncateTail,
		align : TextAlign ?? Natural,
		width : Length ?? Fill,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Inline editable label.
	editable_text : Str, EditableTextProps(msg) -> View(msg)
	editable_text = |value, props| {
		appearance = TextProps.{
			label: props.label,
			style: props.style,
			design: props.design,
			digits: props.digits,
			overflow: props.overflow,
			align: props.align,
			width: props.width,
			squeeze: props.squeeze,
		}
		elem(
			"ui-editable-text",
			props.key,
			[attr("value", value)]
				|> add_set("editing", ListWords.editing_mode_word(props.editing), Look.usual.editing)
				|> add_set("color", Look.color_word(props.color), Look.usual.color)
				|> add_set("background", Look.color_word(props.background), Look.usual.text_background)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_set("substitutions", Look.substitutions_word(props.substitutions, props.design), Look.usual.substitutions)
				|> add_text_look(appearance),
			[],
			[on_text("commit", props.on_commit)],
			Unnamed,
			[],
		)
	}

	Announcement : Look.Announcement
	Politeness : Look.Politeness
	StatusTextProps : Look.StatusTextProps
	AnnouncementEvent : Look.AnnouncementEvent

	## A visible label that announces text changes without moving focus.
	status_text : Str, StatusTextProps -> View(msg)
	status_text = |content, props| {
		label = if (props.label.is_empty()) props.text.label else props.label
		elem(
			"ui-status-text",
			NoKey,
			[attr("text", content)]
				|> add_set("announcement", Look.announcement_word(props.announcement), Look.usual.announcement)
				|> add_text_look({ ..props.text, label }),
			[],
			[],
			Unnamed,
			[],
		)
	}

	## Announces each new event with non-blank text.
	announce : AnnouncementEvent -> View(msg)
	announce = |event|
		elem(
			"ui-announce",
			NoKey,
			[
				attr("seq", event.seq.to_str()),
				attr("text", event.text),
				attr("politeness", Look.politeness_word(event.politeness)),
			],
			[],
			[],
			Unnamed,
			[],
		)

	encode_packaged_font = Look.encode_packaged_font
	decode_packaged_font = Look.decode_packaged_font

	# --- Alerts & sheets ---

	AlertStyle : Look.AlertStyle
	AlertButtonRole : Look.AlertButtonRole
	AlertPresentation : Look.AlertPresentation

	AlertButton(msg) := {
		title : Str,
		on_press : msg,
		role : AlertButtonRole ?? Normal,
	}

	AlertProps(msg) := {
		presentation : AlertPresentation,
		buttons : List(AlertButton(msg)),
		detail : Str ?? "",
		style : AlertStyle ?? Informational,
		key : NodeKey ?? NoKey,
	}

	## Check a list of alert buttons before passing it to `alert`.
	validate_alert_buttons : List(AlertButton(msg)) -> Try(List(AlertButton(msg)), [EmptyButtons, TooManyButtons(U64), MultipleCancelButtons])
	validate_alert_buttons = |buttons| {
		UiWords.validate_alert_roles(buttons.map(|answer| answer.role))?
		Ok(buttons)
	}

	## Ask a question in a native sheet while `presentation` is `Presented`.
	alert : Str, AlertProps(msg) -> View(msg)
	alert = |message, props| {
		buttons = match validate_alert_buttons(props.buttons) {
			Ok(checked) => checked
			Err(EmptyButtons) => crash "TeaUi.alert: give the alert at least one button."
			Err(TooManyButtons(count)) => crash "TeaUi.alert: give the alert at most three buttons (received ${count.to_str()})."
			Err(MultipleCancelButtons) => crash "TeaUi.alert: choose at most one Cancel button."
		}
		if props.presentation == Presented {
			elem(
				"ui-alert",
				props.key,
				add_set([], "style", UiWords.alert_style_word(props.style), Look.usual.alert_style)
					|> add_set("detail", props.detail, Look.usual.detail),
				[],
				[],
				Unnamed,
				[TeaRuntime.text(message)].concat(
					buttons.map(
						|answer| elem(
							"ui-alert-button",
							NoKey,
							add_set([], "role", UiWords.alert_role_word(answer.role), Look.usual.role),
							[],
							[on_tap("click", answer.on_press)],
							Unnamed,
							[TeaRuntime.text(answer.title)],
						),
					),
				),
			)
		} else {
			empty()
		}
	}

	SheetPresentation : Look.SheetPresentation

	SheetProps(msg) := {
		presentation : SheetPresentation,
		on_cancel : [Ignored, Handled(msg)] ?? Ignored,
		label : Str ?? "",
		key : NodeKey ?? NoKey,
	}

	## Present content as a window-attached sheet while `presentation` is `Presented`.
	sheet : SheetProps(msg), View(msg) -> View(msg)
	sheet = |props, content|
		if props.presentation == Presented {
			elem(
				"ui-sheet",
				props.key,
				[attr("label", props.label)],
				[],
				add_tap_listener([], "cancel", props.on_cancel),
				Unnamed,
				[content],
			)
		} else {
			empty()
		}

	# --- Buttons & inputs ---

	ButtonProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		on_press : msg,
		enabled : Bool ?? Bool.True,
		bezel : Bezel ?? Push,
		role : ButtonRole ?? Normal,
		tint : Tint ?? Standard,
		icon : Icon ?? NoIcon,
		title_display : TitleDisplay ?? Visible,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Runs `on_press` when the user activates the button.
	button : Str, ButtonProps(msg) -> View(msg)
	button = |title, props|
		elem(
			"ui-button",
			props.key,
			button_attrs(Look.role_word(props.role), [], props),
			[],
			[on_click_tap(props.on_press)],
			props.focus_name,
			[TeaRuntime.text(title)],
		)

	LinkProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		on_press : msg,
		enabled : Bool ?? Bool.True,
		tint : Tint ?? Standard,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## A clickable link in the system link colour, or in its `tint`.
	link : Str, LinkProps(msg) -> View(msg)
	link = |title, props|
		elem(
			"ui-link",
			props.key,
			add_control([], props.enabled, props.size)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_frame({ width: props.width, height: Auto, squeeze: props.squeeze })
				|> add_focus_attr(props.focus_name),
			[],
			[on_click_tap(props.on_press)],
			props.focus_name,
			[TeaRuntime.text(title)],
		)

	SubmitProps := {
		focus_name : FocusName ?? Unnamed,
		enabled : Bool ?? Bool.True,
		bezel : Bezel ?? Push,
		tint : Tint ?? Standard,
		icon : Icon ?? NoIcon,
		title_display : TitleDisplay ?? Visible,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## The window's default button, which submits its enclosing `form`.
	submit_button : Str, SubmitProps -> View(msg)
	submit_button = |title, props|
		elem(
			"ui-button",
			props.key,
			button_attrs("default", [attr("submit", "")], props),
			[],
			[],
			props.focus_name,
			[TeaRuntime.text(title)],
		)

	AccessibleLabel : Look.AccessibleLabel
	accessible_label = Look.accessible_label
	label_attr_word = Look.label_attr_word
	LabelPlacement : Look.LabelPlacement
	FieldBorder : Look.FieldBorder
	FieldColors : Look.FieldColors

	TextFieldProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_input : Str -> msg,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		bezel : [Square, Rounded] ?? Square,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		size : ControlSize ?? Regular,
		width : Length ?? AtLeast(220),
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Single-line text field. Sends the whole text to `on_input` on every edit.
	text_field : Str, TextFieldProps(msg) -> View(msg)
	text_field = |value, props| {
		labeled = { tag: "ui-text-field", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: props.height, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("value", value))
			|> add_set("placeholder", props.placeholder, Look.usual.placeholder)
			|> add_set("bezel", field_bezel_word(props.bezel), Look.usual.field_bezel)
			|> add_field_border(props.border)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_set("substitutions", Look.substitutions_word(props.substitutions, Inherited), Look.usual.substitutions)
			|> add_control(props.enabled, props.size)
		wrap_labeled(labeled, attrs, [on_text("input", props.on_input)])
	}

	TokenCompletions(msg) := {
		matches : List(Str),
		on_typing : Str -> msg,
	}

	TokenStyle : Look.TokenStyle

	TokenFieldProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_change : List(Str) -> msg,
		completions : [NoCompletions, Completing(TokenCompletions(msg))] ?? NoCompletions,
		style : TokenStyle ?? Standard,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		size : ControlSize ?? Regular,
		width : Length ?? FillAtLeast(220),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Native token field.
	token_field : List(Str), TokenFieldProps(msg) -> View(msg)
	token_field = |tokens, props| {
		labeled = { tag: "ui-token-field", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		base_attrs = control_attrs(labeled, 1)
			.append(attr("tokens", UiWords.token_lines(tokens)))
			|> add_set("style", Look.token_style_word(props.style), Look.usual.token_style)
			|> add_set("placeholder", props.placeholder, Look.usual.placeholder)
			|> add_field_border(props.border)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_set("substitutions", Look.substitutions_word(props.substitutions, Inherited), Look.usual.substitutions)
			|> add_control(props.enabled, props.size)
		on_change = props.on_change
		base_listeners = [on_text("change", |word| on_change(UiWords.parse_token_lines(word)))]
		(attrs, listeners) = match props.completions {
			NoCompletions => (base_attrs, base_listeners)
			Completing(completions) => (
				base_attrs.append(attr("completions", UiWords.token_lines(completions.matches))),
				base_listeners.append(on_text("typing", completions.on_typing)),
			)
		}
		wrap_labeled(labeled, attrs, listeners)
	}

	TextRange : Look.TextRange
	caret_at = Look.caret_at
	TextState : Look.TextState

	CaretFieldProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		on_edit : TextState -> msg,
		on_select : TextRange -> msg,
		focus_name : FocusName ?? Unnamed,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		bezel : [Square, Rounded] ?? Square,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		size : ControlSize ?? Regular,
		width : Length ?? AtLeast(220),
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Single-line field with explicit text and selection state.
	caret_field : TextState, CaretFieldProps(msg) -> View(msg)
	caret_field = |state, props| {
		labeled = { tag: "ui-text-field", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: props.height, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 2)
			.append(attr("value", state.text))
			.append(attr("selection", UiWords.text_range_word(state.selection)))
			|> add_set("placeholder", props.placeholder, Look.usual.placeholder)
			|> add_set("bezel", field_bezel_word(props.bezel), Look.usual.field_bezel)
			|> add_field_border(props.border)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_set("substitutions", Look.substitutions_word(props.substitutions, Inherited), Look.usual.substitutions)
			|> add_control(props.enabled, props.size)
		on_edit = props.on_edit
		on_select = props.on_select
		listeners = [
			on_text("edit", |payload| on_edit(UiWords.parse_text_state(payload) ?? crash "TeaUi.caret_field received a malformed edit from the host.")),
			on_text("select", |word| on_select(UiWords.parse_text_range(word) ?? crash "TeaUi.caret_field received a malformed selection from the host.")),
		]
		wrap_labeled(labeled, attrs, listeners)
	}

	SecureFieldProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		on_input : Str -> msg,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		size : ControlSize ?? Regular,
		width : Length ?? AtLeast(220),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Password entry field showing bullets.
	secure_field : Str, SecureFieldProps(msg) -> View(msg)
	secure_field = |value, props|
		labelled_field(
			"ui-secure-field",
			value,
			{ label: props.label, label_placement: props.label_placement, on_input: props.on_input, placeholder: props.placeholder, border: props.border, tint: props.tint, substitutions: Automatic, enabled: props.enabled, size: props.size, width: props.width, squeeze: props.squeeze, focus_name: props.focus_name, key: props.key },
			NoSuggestions,
		)

	SearchFieldProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		on_input : Str -> msg,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		size : ControlSize ?? Regular,
		width : Length ?? AtLeast(220),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Native search field. Its clear button sends `""`.
	search_field : Str, SearchFieldProps(msg) -> View(msg)
	search_field = |value, props|
		labelled_field(
			"ui-search-field",
			value,
			{ label: props.label, label_placement: props.label_placement, on_input: props.on_input, placeholder: props.placeholder, border: props.border, tint: props.tint, substitutions: props.substitutions, enabled: props.enabled, size: props.size, width: props.width, squeeze: props.squeeze, focus_name: props.focus_name, key: props.key },
			NoSuggestions,
		)

	ComboBoxProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		suggestions : List(Str),
		on_input : Str -> msg,
		placeholder : Str ?? "",
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		size : ControlSize ?? Regular,
		width : Length ?? AtLeast(220),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Offer suggestions and accept free text.
	combo_box : Str, ComboBoxProps(msg) -> View(msg)
	combo_box = |value, props|
		labelled_field(
			"ui-combo-box",
			value,
			{ label: props.label, label_placement: props.label_placement, on_input: props.on_input, placeholder: props.placeholder, border: props.border, tint: props.tint, substitutions: props.substitutions, enabled: props.enabled, size: props.size, width: props.width, squeeze: props.squeeze, focus_name: props.focus_name, key: props.key },
			Suggesting(props.suggestions),
		)

	TextAreaProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_input : Str -> msg,
		enabled : Bool ?? Bool.True,
		design : Design ?? Inherited,
		digits : Digits ?? Standard,
		color : Color ?? Label,
		size : ControlSize ?? Regular,
		border : AreaBorder ?? Bezel,
		background : Color ?? TextBackground,
		tint : Tint ?? Standard,
		substitutions : Substitutions ?? Automatic,
		width : Length ?? FillAtLeast(220),
		height : Length ?? AtLeast(96),
		key : NodeKey ?? NoKey,
	}

	## Editable multiline text area.
	text_area : Str, TextAreaProps(msg) -> View(msg)
	text_area = |value, props| {
		labeled = { tag: "ui-text-area", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: props.height, squeeze: Standard }), focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("value", value))
			|> add_set("design", Look.design_word(props.design, props.digits), Look.usual.design)
			|> add_set("color", Look.color_word(props.color), Look.usual.color)
			|> add_set("size", Look.control_size_word(props.size), Look.usual.size)
			|> add_area(props.border, props.background, Look.usual.text_background)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_set("substitutions", Look.substitutions_word(props.substitutions, props.design), Look.usual.substitutions)
			|> add_set("enabled", Look.bool_word(props.enabled), Look.usual.enabled)
		wrap_labeled(labeled, attrs, [on_text("input", props.on_input)])
	}

	CheckboxProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		checked : Bool,
		on_change : Bool -> msg,
		enabled : Bool ?? Bool.True,
		title_display : TitleDisplay ?? Visible,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Native checkbox.
	checkbox : Str, CheckboxProps(msg) -> View(msg)
	checkbox = |title, props|
		elem(
			"ui-checkbox",
			props.key,
			[attr("title", title), attr("checked", Look.bool_word(props.checked))]
				|> add_control(props.enabled, props.size)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_set("title-display", Look.title_display_word(props.title_display), Look.usual.title_display)
				|> add_frame({ width: props.width, height: Auto, squeeze: props.squeeze })
				|> add_focus_attr(props.focus_name),
			[],
			[on_checked(props.on_change)],
			props.focus_name,
			[],
		)

	ToggleSwitchProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		checked : Bool,
		label_placement : LabelPlacement ?? Hidden,
		on_change : Bool -> msg,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Native toggle switch.
	toggle_switch : Str, ToggleSwitchProps(msg) -> View(msg)
	toggle_switch = |label, props| {
		labeled = { tag: "ui-switch", label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: NaturalFrame, focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("checked", Look.bool_word(props.checked)))
			|> add_control(props.enabled, props.size)
		wrap_labeled(labeled, attrs, [on_checked(props.on_change)])
	}

	CheckState : Look.CheckState
	check_state = Look.check_state

	AggregateCheckboxProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		state : CheckState,
		on_change : Bool -> msg,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## A checkbox that can show an indeterminate dash.
	aggregate_checkbox : Str, AggregateCheckboxProps(msg) -> View(msg)
	aggregate_checkbox = |title, props|
		elem(
			"ui-checkbox",
			props.key,
			[attr("title", title), attr("checked", UiWords.check_state_word(props.state))]
				|> add_control(props.enabled, props.size)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_focus_attr(props.focus_name),
			[],
			[on_checked(props.on_change)],
			props.focus_name,
			[],
		)

	DisclosureProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		title : Str,
		expanded : Bool,
		on_toggle : Bool -> msg,
		enabled : Bool ?? Bool.True,
		spacing : U32 ?? 8,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? Auto,
		key : NodeKey ?? NoKey,
	}

	## Disclosure triangle beside its title. Builds `content()` only while expanded.
	disclosure : DisclosureProps(msg), (() -> View(msg)) -> View(msg)
	disclosure = |props, content| {
		triangle = elem(
			"ui-disclosure",
			NoKey,
			[attr("label", props.title), attr("checked", Look.bool_word(props.expanded))]
				|> add_control(props.enabled, props.size)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
				|> add_focus_attr(props.focus_name),
			[],
			[on_checked(props.on_toggle)],
			props.focus_name,
			[],
		)
		vstack(
			{ width: props.width, spacing: props.spacing, key: props.key },
			[
				hstack({ spacing: props.spacing }, [triangle, control_title(props.title, props.enabled, props.size)]),
				if (props.expanded) content() else empty(),
			],
		)
	}

	SliderTicks : Look.SliderTicks

	SliderProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		range : { min : I64, max : I64 },
		value_of : Str ?? "",
		spoken : Str ?? "",
		ticks : SliderTicks ?? NoTicks,
		on_input : I64 -> msg,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? AtLeast(220),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Native slider over a whole-number range.
	slider : I64, SliderProps(msg) -> View(msg)
	slider = |value, props| {
		labeled = { tag: "ui-slider", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 2)
			.append(attr("range", UiWords.range_word(props.range)))
			.append(attr("value", value.to_str()))
			|> add_set("value-of", props.value_of, Look.usual.value_of)
			|> add_set("spoken", props.spoken, Look.usual.spoken)
			|> add_set("ticks", UiWords.slider_ticks_word(props.ticks), Look.usual.ticks)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_control(props.enabled, props.size)
		on_input = props.on_input
		wrap_labeled(
			labeled,
			attrs,
			[on_text("input", |word| on_input(UiWords.parse_whole_number(word) ?? crash "TeaUi.slider: host sent invalid whole number ${Str.inspect(word)}"))],
		)
	}

	StepperEnds : Look.StepperEnds

	StepperProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		range : { min : I64, max : I64 },
		on_change : I64 -> msg,
		step : I64 ?? 1,
		ends : StepperEnds ?? Stops,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Two arrows that step a whole value.
	stepper : I64, StepperProps(msg) -> View(msg)
	stepper = |value, props| {
		labeled = { tag: "ui-stepper", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: NaturalFrame, focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 2)
			.append(attr("range", UiWords.range_word(props.range)))
			.append(attr("value", value.to_str()))
			|> add_set("step", UiWords.positive_step(props.step).to_str(), Look.usual.step)
			|> add_set("ends", UiWords.stepper_ends_word(props.ends), Look.usual.stepper_ends)
			|> add_control(props.enabled, props.size)
		on_change = props.on_change
		wrap_labeled(
			labeled,
			attrs,
			[on_text("change", |word| on_change(UiWords.parse_whole_number(word) ?? crash "TeaUi.stepper: host sent invalid whole number ${Str.inspect(word)}"))],
		)
	}

	LevelStyle : Look.LevelStyle
	LevelThreshold : Look.LevelThreshold

	LevelIndicatorProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		range : { min : I64, max : I64 },
		style : LevelStyle ?? ContinuousCapacity,
		warning : LevelThreshold ?? NoThreshold,
		critical : LevelThreshold ?? NoThreshold,
		on_change : [Ignored, Handled(I64 -> msg)] ?? Ignored,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? Auto,
		key : NodeKey ?? NoKey,
	}

	## Show a whole value as a capacity, rating or relevancy level.
	level_indicator : I64, LevelIndicatorProps(msg) -> View(msg)
	level_indicator = |value, props| {
		labeled = { tag: "ui-level", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: Standard }), focus_name: props.focus_name, key: props.key }
		base_attrs = control_attrs(labeled, 2)
			.append(attr("range", UiWords.range_word(props.range)))
			.append(attr("value", value.to_str()))
			|> add_set("style", UiWords.level_style_word(props.style), Look.usual.level_style)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
			|> add_set("warning", UiWords.level_threshold_word(props.warning), Look.usual.limit)
			|> add_set("critical", UiWords.level_threshold_word(props.critical), Look.usual.limit)
			|> add_control(props.enabled, props.size)
		(attrs, listeners) = match props.on_change {
			Ignored => (base_attrs, [])
			Handled(change) => (
				base_attrs.append(attr("editable", "true")),
				[on_text("change", |word| change(UiWords.parse_whole_number(word) ?? crash "TeaUi.level_indicator: host sent invalid whole number ${Str.inspect(word)}"))],
			)
		}
		wrap_labeled(labeled, attrs, listeners)
	}

	ColorWellStyle : Look.ColorWellStyle

	ColorWellProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_change : U32 -> msg,
		style : ColorWellStyle ?? Standard,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Show a colour as `0xRRGGBB`.
	color_well : U32, ColorWellProps(msg) -> View(msg)
	color_well = |value, props| {
		style = match props.style {
			Standard => "standard"
			Minimal => "minimal"
			Expanded => "expanded"
		}
		labeled = { tag: "ui-color-well", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: NaturalFrame, focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("value", UiWords.hex6(value)))
			|> add_set("style", style, Look.usual.well_style)
			|> add_control(props.enabled, props.size)
		on_change = props.on_change
		wrap_labeled(
			labeled,
			attrs,
			[on_text("change", |word| on_change(UiWords.parse_hex6(word) ?? crash "TeaUi.color_well: host sent invalid sRGB colour ${Str.inspect(word)}"))],
		)
	}

	DateLimit : Look.DateLimit
	DatePickerStyle : Look.DatePickerStyle

	DatePickerProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_change : GregorianDate -> msg,
		min : DateLimit ?? NoLimit,
		max : DateLimit ?? NoLimit,
		style : DatePickerStyle ?? FieldAndStepper,
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Display a Gregorian civil date using the user's calendar and locale.
	date_picker : GregorianDate, DatePickerProps(msg) -> View(msg)
	date_picker = |value, props| {
		style = match props.style {
			FieldAndStepper => "field-and-stepper"
			Field => "field"
			Calendar => "calendar"
		}
		labeled = { tag: "ui-date-picker", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: NaturalFrame, focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("value", GregorianDate.to_text(value)))
			|> add_set("min", Look.date_limit_word(props.min), Look.usual.limit)
			|> add_set("max", Look.date_limit_word(props.max), Look.usual.limit)
			|> add_set("style", style, Look.usual.picker_style)
			|> add_field_border(props.border)
			|> add_control(props.enabled, props.size)
		on_change = props.on_change
		wrap_labeled(
			labeled,
			attrs,
			[on_text("change", |word| on_change(GregorianDate.parse(word) ?? crash "TeaUi.date_picker: host sent invalid date ${Str.inspect(word)}"))],
		)
	}

	TimePickerProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		on_change : ClockTime -> msg,
		precision : [Minutes, Seconds] ?? Minutes,
		style : [FieldAndStepper, Field, Clock] ?? FieldAndStepper,
		enabled : Bool ?? Bool.True,
		border : FieldBorder ?? Bezel,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Display a time of day using the user's 12- or 24-hour setting.
	time_picker : ClockTime, TimePickerProps(msg) -> View(msg)
	time_picker = |value, props| {
		style = match props.style {
			FieldAndStepper => "field-and-stepper"
			Field => "field"
			Clock => "clock"
		}
		precision = match props.precision {
			Minutes => "minutes"
			Seconds => "seconds"
		}
		labeled = { tag: "ui-time-picker", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: NaturalFrame, focus_name: props.focus_name, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("value", ClockTime.to_text(value)))
			|> add_set("style", style, Look.usual.picker_style)
			|> add_set("precision", precision, Look.usual.precision)
			|> add_field_border(props.border)
			|> add_control(props.enabled, props.size)
		on_change = props.on_change
		wrap_labeled(
			labeled,
			attrs,
			[on_text("change", |word| on_change(ClockTime.parse(word) ?? crash "TeaUi.time_picker: host sent invalid time ${Str.inspect(word)}"))],
		)
	}

	Choice : Look.Choice
	choices = Look.choices

	ChoiceProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		choices : List(Choice),
		on_change : Str -> msg,
		enabled : Bool ?? Bool.True,
		bezel : Bezel ?? Push,
		tint : Tint ?? Standard,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Show the label for the selected key in a pop-up menu.
	dropdown : Str, ChoiceProps(msg) -> View(msg)
	dropdown = |selected, props| {
		labeled = { tag: "ui-dropdown", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		(attrs, listeners) = choice_parts(labeled, selected, { choices: props.choices, on_change: props.on_change, enabled: props.enabled, size: props.size })
		wrap_labeled(
			labeled,
			attrs
				|> add_set("bezel", Look.bezel_word(props.bezel), Look.usual.button_bezel)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint),
			listeners,
		)
	}

	SegmentedProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		choices : List(Choice),
		on_change : Str -> msg,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Show one segment per choice and select the first matching key.
	segmented : Str, SegmentedProps(msg) -> View(msg)
	segmented = |selected, props| {
		labeled = { tag: "ui-segmented", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
		(attrs, listeners) = choice_parts(labeled, selected, { choices: props.choices, on_change: props.on_change, enabled: props.enabled, size: props.size })
		wrap_labeled(labeled, attrs |> add_set("tint", Look.tint_word(props.tint), Look.usual.tint), listeners)
	}

	RadioGroupProps(msg) := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		focus_name : FocusName ?? Unnamed,
		choices : List(Choice),
		on_change : Str -> msg,
		direction : [Vertical, Horizontal] ?? Vertical,
		enabled : Bool ?? Bool.True,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Native radio button group.
	radio_group : Str, RadioGroupProps(msg) -> View(msg)
	radio_group = |selected, props| {
		direction = match props.direction {
			Vertical => "vertical"
			Horizontal => "horizontal"
		}
		labeled = { tag: "ui-radio-group", label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: Auto, height: Auto, squeeze: Standard }), focus_name: props.focus_name, key: props.key }
		(attrs, listeners) = choice_parts(labeled, selected, { choices: props.choices, on_change: props.on_change, enabled: props.enabled, size: props.size })
		wrap_labeled(
			labeled,
			attrs
				|> add_set("direction", direction, Look.usual.direction)
				|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint),
			listeners,
		)
	}

	TabsProps(msg) := {
		label : Str,
		focus_name : FocusName ?? Unnamed,
		choices : List(Choice),
		on_change : Str -> msg,
		page : Str -> View(msg),
		spacing : U32 ?? 16,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Shows the page for `selected` under a centred tab bar.
	tabs : Str, TabsProps(msg) -> View(msg)
	tabs = |selected, props| {
		labeled = { tag: "ui-segmented", label: props.label, size: props.size, placement: Hidden, enabled: Bool.True, frame: Framed({ width: Auto, height: Auto, squeeze: Standard }), focus_name: props.focus_name, key: NoKey }
		(attrs, listeners) = choice_parts(labeled, selected, { choices: props.choices, on_change: props.on_change, enabled: Bool.True, size: props.size })
		bar = wrap_labeled(labeled, attrs.append(attr("tabs", "true")) |> add_set("tint", Look.tint_word(props.tint), Look.usual.tint), listeners)
		page_fn = props.page
		vstack(
			{ spacing: props.spacing, align: Fill, key: props.key },
			[
				hstack({ width: Fill }, [spacer(), bar, spacer()]),
				page_fn(selected),
			],
		)
	}

	# --- Images & progress ---

	Description : Look.Description
	ImageProps : Look.ImageProps

	## An SF Symbol by name.
	image : Str, ImageProps -> View(msg)
	image = |symbol, props|
		elem(
			"ui-image",
			NoKey,
			[attr("symbol", symbol)]
				|> add_set("label", Look.image_description_word(props.description), Look.usual.description)
				|> add_set("color", Look.symbol_color_word(props.color, props.rendering), Look.usual.color)
				|> add_set("text-style", Look.text_style_word(props.style), Look.usual.text_style)
				|> add_set("scale", Look.symbol_scale_word(props.scale, props.weight), Look.usual.symbol_scale)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			[],
		)

	ImageScaling : Look.ImageScaling
	AssetImageProps : Look.AssetImageProps

	## An image from the app's `assets/` directory.
	asset_image : Str, AssetImageProps -> View(msg)
	asset_image = |name, props|
		elem(
			"ui-asset-image",
			NoKey,
			[attr("asset", name)]
				|> add_set("label", Look.image_description_word(props.description), Look.usual.description)
				|> add_set("scaling", Look.image_scaling_word(props.scaling), Look.usual.scaling)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			[],
		)

	PictureFailure : Look.PictureFailure

	FileImageProps(msg) := {
		description : Description,
		scaling : ImageScaling ?? Fit,
		width : Length ?? Auto,
		height : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		on_fail : [Ignored, Handled(PictureFailure -> msg)] ?? Ignored,
		key : NodeKey ?? NoKey,
	}

	## The picture in a file handle. In TEA, the model already retains the `Files.File`.
	file_image : [NoFile, Show(Files.File)], FileImageProps(msg) -> View(msg)
	file_image = |file, props| {
		attrs = [attr("file", picture_file_word(file))]
			|> add_set("label", Look.image_description_word(props.description), Look.usual.description)
			|> add_set("scaling", Look.image_scaling_word(props.scaling), Look.usual.scaling)
			|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze })
		listeners = match props.on_fail {
			Ignored => []
			Handled(handler) => [on_text("picture-failed", |word| handler(Look.picture_failure(word)))]
		}
		elem("ui-file-image", props.key, attrs, [], listeners, Unnamed, [])
	}

	Progress : Look.Progress
	DockBadge : Look.DockBadge

	DockTileProps := {
		badge : DockBadge ?? NoBadge,
		progress : Progress ?? Idle,
	}

	## Show a badge and progress on the app's Dock icon.
	dock_tile : DockTileProps -> View(msg)
	dock_tile = |props| {
		badge = match UiWords.dock_badge_word(props.badge) {
			Absent => "none"
			Word(word) => word
		}
		elem(
			"ui-dock-tile",
			NoKey,
			[attr("badge", badge), attr("progress", UiWords.dock_progress_word(props.progress))],
			[],
			[],
			Unnamed,
			[],
		)
	}

	ProgressBarProps := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		size : ControlSize ?? Regular,
		tint : Tint ?? Standard,
		width : Length ?? FillAtLeast(160),
		key : NodeKey ?? NoKey,
	}

	## Horizontal native progress bar.
	progress_bar : Progress, ProgressBarProps -> View(msg)
	progress_bar = |progress, props| {
		labeled = { tag: "ui-progress", label: props.label, size: props.size, placement: props.label_placement, enabled: Bool.True, frame: Framed({ width: props.width, height: Auto, squeeze: Standard }), focus_name: Unnamed, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("progress", UiWords.progress_word(progress)))
			|> add_set("size", Look.control_size_word(props.size), Look.usual.size)
			|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
		wrap_labeled(labeled, attrs, [])
	}

	ProgressSpinnerProps := {
		label : Str,
		label_placement : LabelPlacement ?? Hidden,
		size : ControlSize ?? Regular,
		key : NodeKey ?? NoKey,
	}

	## Native spinning or determinate progress ring.
	progress_spinner : Progress, ProgressSpinnerProps -> View(msg)
	progress_spinner = |progress, props| {
		labeled = { tag: "ui-spinner", label: props.label, size: props.size, placement: props.label_placement, enabled: Bool.True, frame: NaturalFrame, focus_name: Unnamed, key: props.key }
		attrs = control_attrs(labeled, 1)
			.append(attr("progress", UiWords.progress_word(progress)))
			|> add_set("size", Look.control_size_word(props.size), Look.usual.size)
		wrap_labeled(labeled, attrs, [])
	}

	# --- Shortcuts, Edit menu, paste, menus & toolbars ---

	ShortcutProps(msg) := { on_key : msg }
	ShortcutKeyProps(msg) := { on_key : Key -> msg }

	## A window-wide keyboard shortcut that sends `props.on_key`.
	shortcut : List(Chord), ShortcutProps(msg) -> View(msg)
	shortcut = |chords, props| window_command(Shortcut(chords, props))

	## A window-wide keyboard shortcut that passes the pressed `Look.Key`.
	shortcut_key : List(Chord), ShortcutKeyProps(msg) -> View(msg)
	shortcut_key = |chords, props| window_command(ShortcutKey(chords, props))

	EditCommand : Look.EditCommand
	EditTitle : [StandardTitle, Titled(Str)]

	EditCommandProps(msg) := {
		on_run : msg,
		enabled : Bool ?? Bool.True,
		title : EditTitle ?? StandardTitle,
	}

	## Answer a command of the standard Edit menu in this window.
	edit_command : EditCommand, EditCommandProps(msg) -> View(msg)
	edit_command = |command, props| window_command(Edit(command, props))

	PasteFilesProps(msg) := {
		on_files : Files.Received -> msg,
		folders : [Refuse, Take] ?? Refuse,
		pictures : [Skip, Take] ?? Skip,
	}

	## Take files that the user pastes with Edit > Paste or Command-V.
	paste_files : PasteFilesProps(msg) -> View(msg)
	paste_files = |props| window_command(PasteFiles(props))

	PasteTextProps(msg) := { on_text : Try(Str, [TooLarge, Unavailable]) -> msg }

	## Take plain text pasted while no editable text has focus.
	paste_text : PasteTextProps(msg) -> View(msg)
	paste_text = |props| window_command(PasteText(props))

	Command(msg) := {
		title : Str,
		on_run : msg,
		key : KeyEquivalent ?? NoKey,
		icon : Icon ?? NoIcon,
		enabled : Bool ?? Bool.True,
		key_id : NodeKey ?? NoKey,
	}

	## A menu item that runs `command.on_run` when selected.
	menu_action : Command(msg) -> View(msg)
	menu_action = |command|
		elem(
			"ui-menu-item",
			command.key_id,
			command_attrs(command),
			add_menu_key([], command.key),
			[on_tap("select", command.on_run)],
			Unnamed,
			[],
		)

	MenuToggleProps(msg) := {
		checked : Bool,
		on_toggle : Bool -> msg,
		key : KeyEquivalent ?? NoKey,
		enabled : Bool ?? Bool.True,
		key_id : NodeKey ?? NoKey,
	}

	## A checkable menu item.
	menu_toggle : Str, MenuToggleProps(msg) -> View(msg)
	menu_toggle = |title, props| {
		on_toggle = props.on_toggle
		elem(
			"ui-menu-item",
			props.key_id,
			[attr("title", title), attr("checked", Look.bool_word(props.checked))]
				|> add_set("enabled", Look.bool_word(props.enabled), Look.usual.enabled),
			add_menu_key([], props.key),
			# Host.swift:149,819 sends UTF-8 "true"/"false" for checked menu items (empty payload).
			[on_text("change", |word| on_toggle(word == "true"))],
			Unnamed,
			[],
		)
	}

	## A custom menu in the menu bar, or a submenu within another menu.
	menu : Str, List(View(msg)) -> View(msg)
	menu = |title, items| elem("ui-menu", NoKey, [attr("title", title)], [], [], Unnamed, items)

	## A separator between groups of items.
	menu_separator : () -> View(msg)
	menu_separator = || elem("ui-menu-separator", NoKey, [], [], [], Unnamed, [])

	MenuBarProps(msg) := {
		application : List(View(msg)) ?? [],
		file : List(View(msg)) ?? [],
		edit : List(View(msg)) ?? [],
		view : List(View(msg)) ?? [],
		window : List(View(msg)) ?? [],
		help : List(View(msg)) ?? [],
	}

	## Declare the app's viewless menu bar.
	menu_bar : MenuBarProps(msg), List(View(msg)) -> View(msg)
	menu_bar = |props, menus|
		elem(
			"ui-menu-bar",
			NoKey,
			[],
			[],
			[],
			Unnamed,
			[
				menu_slot("app", props.application),
				menu_slot("file", props.file),
				menu_slot("edit", props.edit),
				menu_slot("view", props.view),
				menu_slot("window", props.window),
				menu_slot("help", props.help),
			].concat(menus),
		)

	## Attach `items` as the context menu on `content`.
	context_menu : List(View(msg)), View(msg) -> View(msg)
	context_menu = |items, content|
		elem("ui-context-menu", NoKey, [], [], [], Unnamed, [content, elem("ui-menu", NoKey, [], [], [], Unnamed, items)])

	MenuButtonProps(msg) := {
		items : List(View(msg)),
		focus_name : FocusName ?? Unnamed,
		enabled : Bool ?? Bool.True,
		bezel : Bezel ?? Push,
		tint : Tint ?? Standard,
		icon : Icon ?? NoIcon,
		title_display : TitleDisplay ?? Visible,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Pull down a menu of actions, toggles, submenus and separators.
	menu_button : Str, MenuButtonProps(msg) -> View(msg)
	menu_button = |title, props|
		elem(
			"ui-menu-button",
			props.key,
			button_attrs("normal", [attr("title", title)], { enabled: props.enabled, bezel: props.bezel, tint: props.tint, icon: props.icon, title_display: props.title_display, size: props.size, width: props.width, height: Auto, squeeze: props.squeeze, focus_name: props.focus_name }),
			[],
			[],
			props.focus_name,
			[elem("ui-menu", NoKey, [], [], [], Unnamed, props.items)],
		)

	StatusIcon : Look.StatusIcon

	StatusItemProps := {
		icon : StatusIcon,
		title : Str ?? "",
		key : Str ?? "main",
	}

	StatusItemContent(msg) : [Menu(List(View(msg))), Press(msg)]

	## An item on the right of the menu bar.
	status_item : Str, StatusItemProps, StatusItemContent(msg) -> View(msg)
	status_item = |name, props, content| {
		icon = match props.icon {
			Symbol(symbol) => "symbol:${symbol}"
			Asset(path) => "asset:${path}"
		}
		attrs = |opens| [
			attr("key", props.key),
			attr("opens", opens),
			attr("label", name),
			attr("icon", icon),
			attr("title", props.title),
		]
		match content {
			Menu(items) => elem("ui-status-item", Key(props.key), attrs("menu"), [], [], Unnamed, [elem("ui-menu", NoKey, [], [], [], Unnamed, items)])
			Press(msg) => elem("ui-status-item", Key(props.key), attrs("press"), [], [on_click_tap(msg)], Unnamed, [])
		}
	}

	ToolbarStyle : Look.ToolbarStyle
	encode_toolbar_style = Look.encode_toolbar_style
	decode_toolbar_style = Look.decode_toolbar_style

	ToolbarDisplay : Look.ToolbarDisplay
	encode_toolbar_display = Look.encode_toolbar_display
	decode_toolbar_display = Look.decode_toolbar_display

	ToolbarProps : Look.ToolbarProps

	## Declare one viewless toolbar in the window.
	toolbar : ToolbarProps, List(View(msg)) -> View(msg)
	toolbar = |props, items|
		elem(
			"ui-toolbar",
			NoKey,
			add_set([], "style", UiWords.encode_toolbar_style(props.style), Look.usual.toolbar_style)
				|> add_set("display", UiWords.encode_toolbar_display(props.display), Look.usual.toolbar_display),
			[],
			[],
			Unnamed,
			items,
		)

	ToolbarButtonProps : Look.ToolbarButtonProps

	## Run a command from the toolbar. Its shortcut belongs to the menu bar.
	toolbar_button : Command(msg), ToolbarButtonProps -> View(msg)
	toolbar_button = |command, props|
		elem(
			"ui-toolbar-item",
			Key(props.key),
			command_attrs(command).append(attr("key", props.key)),
			[],
			[on_tap("select", command.on_run)],
			Unnamed,
			[],
		)

	ToolbarMenuProps(msg) := {
		key : Str,
		items : List(View(msg)),
		icon : Icon ?? NoIcon,
		enabled : Bool ?? Bool.True,
	}

	## Pull down a menu from the toolbar.
	toolbar_menu : Str, ToolbarMenuProps(msg) -> View(msg)
	toolbar_menu = |title, props|
		elem(
			"ui-toolbar-menu",
			Key(props.key),
			[attr("key", props.key), attr("title", title)]
				|> add_set("icon", Look.icon_word(props.icon), Look.usual.icon)
				|> add_set("enabled", Look.bool_word(props.enabled), Look.usual.enabled),
			[],
			[],
			Unnamed,
			[menu(title, props.items)],
		)

	ToolbarSearchProps(msg) := {
		label : Str,
		on_input : Str -> msg,
		on_submit : [Ignored, Handled(msg)] ?? Ignored,
		placeholder : Str ?? "Search",
	}

	## A search field in the toolbar.
	toolbar_search : Str, ToolbarSearchProps(msg) -> View(msg)
	toolbar_search = |value, props|
		elem(
			"ui-toolbar-search",
			NoKey,
			[attr("label", props.label), attr("value", value)]
				|> add_set("placeholder", props.placeholder, Look.usual.placeholder),
			[],
			[on_text("input", props.on_input)]
				|> add_tap_listener("submit", props.on_submit),
			Unnamed,
			[],
		)

	toolbar_space : () -> View(msg)
	toolbar_space = || elem("ui-toolbar-space", NoKey, [], [], [], Unnamed, [])

	toolbar_flexible_space : () -> View(msg)
	toolbar_flexible_space = || elem("ui-toolbar-flexible-space", NoKey, [], [], [], Unnamed, [])

	toolbar_toggle_sidebar : () -> View(msg)
	toolbar_toggle_sidebar = || elem("ui-toolbar-toggle-sidebar", NoKey, [], [], [], Unnamed, [])

	toolbar_sidebar_separator : () -> View(msg)
	toolbar_sidebar_separator = || elem("ui-toolbar-sidebar-separator", NoKey, [], [], [], Unnamed, [])

	toolbar_toggle_inspector : () -> View(msg)
	toolbar_toggle_inspector = || elem("ui-toolbar-toggle-inspector", NoKey, [], [], [], Unnamed, [])

	toolbar_inspector_separator : () -> View(msg)
	toolbar_inspector_separator = || elem("ui-toolbar-inspector-separator", NoKey, [], [], [], Unnamed, [])

	# --- Files, drag/drop, hover, tooltip & popover ---

	FileButtonProps(msg) := {
		focus_name : FocusName ?? Unnamed,
		on_files : Files.Received -> msg,
		selection : [SingleFile, MultipleFiles] ?? SingleFile,
		filters : List(Files.FileFilter) ?? [],
		folders : [Refuse, Take] ?? Refuse,
		bezel : Bezel ?? Push,
		tint : Tint ?? Standard,
		icon : Icon ?? NoIcon,
		title_display : TitleDisplay ?? Visible,
		size : ControlSize ?? Regular,
		width : Length ?? Auto,
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## A button that opens an open panel. With `folders: Take` it accepts folders
	## as well as files; filters apply only to files. Requires `Grants.files`.
	file_button : Str, FileButtonProps(msg) -> View(msg)
	file_button = |title, props|
		elem(
			"ui-file-button",
			props.key,
			button_attrs("normal", [], { enabled: Bool.True, bezel: props.bezel, tint: props.tint, icon: props.icon, title_display: props.title_display, size: props.size, width: props.width, height: Auto, squeeze: props.squeeze, focus_name: props.focus_name })
				|> add_set("multiple", Look.bool_word(props.selection == MultipleFiles), "false")
				|> add_set("filters", FileInternal.filter_words(props.filters), "")
				|> add_set("folders", Look.folders_word(props.folders), "refuse"),
			[],
			[on_files("change", props.on_files)],
			props.focus_name,
			[TeaRuntime.text(title)],
		)

	DropOutline : Look.DropOutline

	DropZoneProps(msg) := {
		label : Str ?? "",
		on_drop : Files.Received -> msg,
		folders : [Refuse, Take] ?? Refuse,
		padding : Insets ?? All(16),
		radius : U32 ?? 10,
		outline : DropOutline ?? Always,
		width : Length ?? Fill,
		height : Length ?? Auto,
		key : NodeKey ?? NoKey,
	}

	## A drop target around `content`. Requires `Grants.files`.
	drop_zone : DropZoneProps(msg), View(msg) -> View(msg)
	drop_zone = |props, content|
		elem(
			"ui-drop-zone",
			props.key,
			[]
				|> add_set("label", props.label, "")
				|> add_set("folders", Look.folders_word(props.folders), "refuse")
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.drop_padding)
				|> add_set("radius", props.radius.to_str(), Look.usual.drop_radius)
				|> add_set("outline", Look.drop_outline_word(props.outline), Look.usual.drop_outline)
				|> add_frame({ width: props.width, height: props.height, squeeze: Standard }),
			[],
			[on_files("drop", props.on_drop)],
			Unnamed,
			[content],
		)

	DragSourceProps(msg) := {
		name : Str,
		on_drop : Files.DropPlace -> msg,
		width : Length ?? Auto,
		height : Length ?? Auto,
		key : NodeKey ?? NoKey,
	}

	## Lets the user drag `content` out of the app as a file. Requires `Grants.files`.
	drag_source : DragSourceProps(msg), View(msg) -> View(msg)
	drag_source = |props, content| {
		on_drop = props.on_drop
		elem(
			"ui-drag-source",
			props.key,
			[attr("drag-out", FileInternal.drag_name(props.name))]
				|> add_frame({ width: props.width, height: props.height, squeeze: Standard }),
			[],
			[on_drag_out(|{ place, .. }| on_drop(place))],
			Unnamed,
			[content],
		)
	}

	HoverProps(msg) := { on_hover : Bool -> msg }

	## Hear when the pointer enters (`True`) or leaves (`False`) `content`.
	hover : HoverProps(msg), View(msg) -> View(msg)
	hover = |props, content| {
		on_hover = props.on_hover
		elem(
			"ui-hover",
			NoKey,
			[],
			[],
			[on_text("hover", |word| on_hover(word == "enter"))],
			Unnamed,
			[content],
		)
	}

	## Add supplemental help text to `content`.
	tooltip : Str, View(msg) -> View(msg)
	tooltip = |help, content|
		elem("ui-tooltip", NoKey, [attr("text", help)], [], [], Unnamed, [content])

	PopoverEdge : Look.PopoverEdge
	PopoverPresentation : Look.PopoverPresentation

	PopoverProps(msg) := {
		presentation : PopoverPresentation,
		on_dismiss : [Ignored, Handled(msg)] ?? Ignored,
		label : Str,
		content : () -> View(msg),
		edge : PopoverEdge ?? Below,
		background : PaneBackground ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## Wrap an anchor with a controlled popover.
	popover : PopoverProps(msg), View(msg) -> View(msg)
	popover = |props, anchor| {
		content_fn = props.content
		body = if (props.presentation == Presented) content_fn() else empty()
		elem(
			"ui-popover",
			props.key,
			[
				attr("presentation", Look.popover_presentation_word(props.presentation)),
				attr("label", props.label),
			]
				|> add_set("edge", Look.popover_edge_word(props.edge), Look.usual.popover_edge)
				|> add_set("background", Look.pane_background_word(props.background), Look.usual.pane_background),
			[],
			add_tap_listener([], "dismiss", props.on_dismiss),
			Unnamed,
			[elem("ui-popover-anchor", NoKey, [], [], [], Unnamed, [anchor]), body],
		)
	}

	# --- Drawing ---

	Point : Look.Point
	Area : Look.Area
	Number : Look.Number
	Segment : Look.Segment
	Shape : Look.Shape
	Pen : Look.Pen
	TextAnchor : Look.TextAnchor
	SceneDesign : Look.SceneDesign
	SceneText : Look.SceneText
	Mark : Look.Mark
	Space : Look.Space
	Pacing : Look.Pacing
	Trail : Look.Trail
	Shader : Look.Shader
	Stage : Look.Stage
	ShaderProps : Look.ShaderProps
	ShaderStage : Look.ShaderStage
	ShaderError : Look.ShaderError
	ShaderStatus : Look.ShaderStatus
	SurfacePointer : Look.SurfacePointer
	SurfaceScroll : Look.SurfaceScroll
	SurfaceZoom : Look.SurfaceZoom
	SurfaceHover : Look.SurfaceHover
	Region : Look.Region
	regions_text = Look.regions_text

	GraphicDescriptionProps := {
		label : Str,
		details : [NoDetails, Details(Str)] ?? NoDetails,
	}

	GraphicDescription : [Decorative, Described(GraphicDescriptionProps)]

	SurfaceProps(msg) := {
		description : GraphicDescription,
		regions : List(Region) ?? [],
		space : Space ?? Points,
		background : Color ?? Clear,
		pacing : Pacing ?? OnDemand,
		trail : Trail ?? NoTrail,
		reset : U64 ?? 0,
		shader : Shader ?? NoShader,
		on_shader : [Ignored, Handled(ShaderStatus -> msg)] ?? Ignored,
		on_pointer : [Ignored, Handled(SurfacePointer -> msg)] ?? Ignored,
		on_scroll : [Ignored, Handled(SurfaceScroll -> msg)] ?? Ignored,
		on_zoom : [Ignored, Handled(SurfaceZoom -> msg)] ?? Ignored,
		on_hover : [Ignored, Handled(SurfaceHover -> msg)] ?? Ignored,
		on_size : [Ignored, Handled(Layout.Size -> msg)] ?? Ignored,
		width : Length ?? Fill,
		height : Length ?? Fixed(160),
		squeeze : Squeeze ?? Standard,
		key : NodeKey ?? NoKey,
	}

	## A drawing surface rendering `marks` with Metal or Core Graphics.
	surface : List(Mark), SurfaceProps(msg) -> View(msg)
	surface = |marks, props| TeaUi.surface_scene(Look.scene(marks), props)

	## A pre-encoded drawing scene, created once when marks change so viewport
	## (`space`) updates do not re-serialize unchanged marks.
	Scene : Look.Scene

	## Encode marks into a reusable [Scene].
	scene = Look.scene

	## A drawing surface rendering a pre-encoded [Scene].
	surface_scene : Scene, SurfaceProps(msg) -> View(msg)
	surface_scene = |encoded, props| {
		base_attrs = [attr("scene", Look.encoded_scene(encoded))]
			|> add_set("regions", Look.regions_text(props.regions), Look.usual.regions)
			|> add_set("space", Look.space_word(props.space), Look.usual.space)
			|> add_set("background", Look.color_word(props.background), Look.usual.background)
			|> add_set("pacing", Look.pacing_word(props.pacing), Look.usual.pacing)
			|> add_set("trail", Look.trail_word(props.trail), Look.usual.trail)
			|> add_set("reset", props.reset.to_str(), Look.usual.reset)
			|> add_set("shader-params", Look.shader_params_text(props.shader), Look.usual.shader)
			|> add_set("shader-colors", Look.shader_colors_text(props.shader), Look.usual.shader)
			|> add_set("shader-warp", Look.shader_source(props.shader, Warp), Look.usual.shader)
			|> add_set("shader-composite", Look.shader_source(props.shader, Composite), Look.usual.shader)
			|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze })
		attrs = match props.description {
			Decorative => base_attrs.append(attr("label", ""))
			Described(info) =>
				base_attrs
					.append(attr("label", Look.label_attr_word(info.label)))
					.append(
						attr(
							"details",
							match info.details {
								NoDetails => ""
								Details(description) => description
							},
						),
					)
		}
		var $listeners = []
		match props.on_shader {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_text("shader", |word| handler(Look.shader_status(word))))
			}
		}
		match props.on_pointer {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_text("surface-pointer", |words| handler(Look.surface_pointer(words))))
			}
		}
		match props.on_scroll {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_text("surface-scroll", |words| handler(Look.surface_scroll(words))))
			}
		}
		match props.on_zoom {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_text("surface-zoom", |words| handler(Look.surface_zoom(words))))
			}
		}
		match props.on_hover {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_text("surface-hover", |words| handler(Look.surface_hover(words))))
			}
		}
		match props.on_size {
			Ignored => {}
			Handled(handler) => {
				$listeners = $listeners.append(on_size(handler))
			}
		}
		elem("ui-surface", props.key, attrs, [], $listeners, Unnamed, [])
	}

	OverlayProps : Look.OverlayProps

	## Draw `foreground` over `background`.
	overlay : OverlayProps, View(msg), View(msg) -> View(msg)
	overlay = |props, background, foreground|
		elem(
			"ui-overlay",
			NoKey,
			add_set([], "horizontal", Look.horizontal_align_word(props.horizontal), Look.usual.overlay_across)
				|> add_set("sized-by", if (props.sized_by == Foreground) "foreground" else "background", Look.usual.overlay_size)
				|> add_set(
					"vertical",
					match props.vertical {
						Top => "top"
						Center => "center"
						Bottom => "bottom"
						Fill => "fill"
					},
					Look.usual.overlay_down,
				)
				|> add_set("padding", Look.insets_word(props.padding), Look.usual.overlay_padding)
				|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze }),
			[],
			[],
			Unnamed,
			[background, foreground],
		)

	## Draws a horizontal separator across the available width.
	divider : () -> View(msg)
	divider = || elem("ui-divider", NoKey, [], [], [], Unnamed, [])

	## Takes up extra space along its stack's axis.
	spacer : () -> View(msg)
	spacer = || elem("ui-spacer", NoKey, [], [], [], Unnamed, [])
}

# --- Private VNode & listener helpers ---

elem : Str, TeaUi.NodeKey, List(TeaRuntime.Attr), List(TeaRuntime.Prop), List(TeaRuntime.Listener(msg)), TeaRuntime.FocusName, List(TeaRuntime.VNode(msg)) -> TeaRuntime.VNode(msg)
elem = |tag, key, attrs, props, listeners, focus_name, children|
	TeaRuntime.elem({ tag, key, attrs, props, listeners, focus_name, children })

attr : Str, Str -> TeaRuntime.Attr
attr = |name, value| { name, value }

on_tap : Str, msg -> TeaRuntime.Listener(msg)
on_tap = |event, msg| { event, kind: 0, policies: 0, handler: Tap(msg) }

on_click_tap : msg -> TeaRuntime.Listener(msg)
on_click_tap = |msg| { event: "click", kind: 10, policies: 0, handler: Tap(msg) }

on_click : (Look.Click -> msg) -> TeaRuntime.Listener(msg)
on_click = |handler| { event: "click", kind: 10, policies: 0, handler: Click(handler) }

on_text : Str, (Str -> msg) -> TeaRuntime.Listener(msg)
on_text = |event, handler| { event, kind: 1, policies: 0, handler: Text(handler) }

on_checked : (Bool -> msg) -> TeaRuntime.Listener(msg)
on_checked = |handler| { event: "change", kind: 5, policies: 0, handler: Bool(handler) }

on_size : (Layout.Size -> msg) -> TeaRuntime.Listener(msg)
on_size = |handler| { event: "size", kind: 7, policies: 0, handler: Size(handler) }

on_files : Str, (Files.Received -> msg) -> TeaRuntime.Listener(msg)
on_files = |event, handler| { event, kind: FileInternal.event_kind, policies: 0, handler: Files(handler) }

on_drag_out : ({ place : Files.DropPlace, lift : U64 } -> msg) -> TeaRuntime.Listener(msg)
on_drag_out = |handler| { event: "drag-out", kind: FileInternal.event_kind, policies: 0, handler: DragOut(handler) }

on_page_gesture : ({ asked : Look.AskedGesture, row : [Row(U64), NoRow] } -> msg) -> TeaRuntime.Listener(msg)
on_page_gesture = |handler| { event: "gesture", kind: 1, policies: 0, handler: PageGesture(handler) }

add_tap_listener : List(TeaRuntime.Listener(msg)), Str, [Ignored, Handled(msg)] -> List(TeaRuntime.Listener(msg))
add_tap_listener = |listeners, event, handled| match handled {
	Ignored => listeners
	Handled(msg) => listeners.append(on_tap(event, msg))
}

# --- Private attribute helpers ---

add_set : List(TeaRuntime.Attr), Str, Str, Str -> List(TeaRuntime.Attr)
add_set = |attrs, name, word, usual_word|
	if (word == usual_word) attrs else attrs.append(attr(name, word))

add_stack : List(TeaRuntime.Attr), U32, Look.Insets, Look.Distribution -> List(TeaRuntime.Attr)
add_stack = |attrs, spacing, padding, distribution|
	add_set(attrs, "spacing", spacing.to_str(), Look.usual.spacing)
		|> add_set("padding", Look.insets_word(padding), Look.usual.padding)
		|> add_set("distribution", Look.distribution_word(distribution), Look.usual.distribution)

add_control : List(TeaRuntime.Attr), Bool, Look.ControlSize -> List(TeaRuntime.Attr)
add_control = |attrs, enabled, size|
	add_set(attrs, "enabled", Look.bool_word(enabled), Look.usual.enabled)
		|> add_set("size", Look.control_size_word(size), Look.usual.size)

add_frame : List(TeaRuntime.Attr), Look.Frame -> List(TeaRuntime.Attr)
add_frame = |attrs, frame|
	add_set(attrs, "width", Look.length_word(frame.width), Look.usual.length)
		|> add_set("height", Look.length_word(frame.height), Look.usual.length)
		|> add_set("squeeze", Look.squeeze_word(frame.squeeze), Look.usual.squeeze)

add_focus_attr : List(TeaRuntime.Attr), TeaRuntime.FocusName -> List(TeaRuntime.Attr)
add_focus_attr = |attrs, focus_name| match focus_name {
	Unnamed => attrs
	Named(name) => attrs.append(attr("focus-name", name))
}

add_frame_name : List(TeaRuntime.Attr), Look.WindowFrame -> List(TeaRuntime.Attr)
add_frame_name = |attrs, frame| match Look.encode_frame_name(frame) {
	Ok(Absent) => attrs
	Ok(Name(name)) => attrs.append(attr("frame-name", name))
	Err(EmptyFrameName) => crash "TeaUi.window: frame name must not be empty"
	Err(InvalidFrameNameCharacter) => crash "TeaUi.window: frame name must not contain NUL"
}

add_opening : List(TeaRuntime.Attr), U32, Look.Length, Look.Length -> List(TeaRuntime.Attr)
add_opening = |attrs, opening_height, width, height|
	add_set(attrs, "opening-height", opening_height.to_str(), Look.usual.list_height)
		|> add_frame({ width, height, squeeze: Standard })

add_area : List(TeaRuntime.Attr), Look.AreaBorder, Look.Color, Str -> List(TeaRuntime.Attr)
add_area = |attrs, border, background, usual_background|
	add_set(attrs, "border", ListWords.area_border_word(border), Look.usual.area_border)
		|> add_set("background", Look.color_word(background), usual_background)

add_text_look : List(TeaRuntime.Attr), Look.TextProps -> List(TeaRuntime.Attr)
add_text_look = |attrs, p|
	(
		match Look.font_presence(p.font) {
			Absent => attrs
			Present(word) => attrs.append(attr("font", word))
		}
	)
		|> add_set("text-style", Look.text_style_word(p.style), Look.usual.text_style)
		|> add_set("font-size", Look.font_size_word(p.size), Look.usual.font_size)
		|> add_set("weight", Look.weight_word(p.weight), Look.usual.weight)
		|> add_set("design", Look.design_word(p.design, p.digits), Look.usual.design)
		|> add_set("color", Look.color_word(p.color), Look.usual.color)
		|> add_set("overflow", Look.overflow_word(p.overflow), Look.usual.overflow)
		|> add_set("text-align", Look.text_align_word(p.align), Look.usual.text_align)
		|> add_frame({ width: p.width, height: p.height, squeeze: p.squeeze })
		|> add_set("label", p.label, "")

horizontal_attrs : { spacing : U32, padding : Look.Insets, align : Look.VerticalAlign, distribution : Look.Distribution, width : Look.Length, height : Look.Length, squeeze : Look.Squeeze, ..others }, List(TeaRuntime.Attr) -> List(TeaRuntime.Attr)
horizontal_attrs = |props, attrs|
	add_stack(attrs, props.spacing, props.padding, props.distribution)
		|> add_set("align", Look.vertical_align_word(props.align), Look.usual.align_across)
		|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze })

button_attrs : Str, List(TeaRuntime.Attr), { enabled : Bool, bezel : Look.Bezel, tint : Look.Tint, icon : Look.Icon, title_display : Look.TitleDisplay, size : Look.ControlSize, width : Look.Length, height : Look.Length, squeeze : Look.Squeeze, focus_name : TeaRuntime.FocusName, ..others } -> List(TeaRuntime.Attr)
button_attrs = |role, own, props|
	own
		|> add_set("role", role, Look.usual.role)
		|> add_set("enabled", Look.bool_word(props.enabled), Look.usual.enabled)
		|> add_set("bezel", Look.bezel_word(props.bezel), Look.usual.button_bezel)
		|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
		|> add_set("icon", Look.icon_word(props.icon), Look.usual.icon)
		|> add_set("title-display", Look.title_display_word(props.title_display), Look.usual.title_display)
		|> add_set("size", Look.control_size_word(props.size), Look.usual.size)
		|> add_frame({ width: props.width, height: props.height, squeeze: props.squeeze })
		|> add_focus_attr(props.focus_name)

add_field_border : List(TeaRuntime.Attr), Look.FieldBorder -> List(TeaRuntime.Attr)
add_field_border = |attrs, border| match border {
	Bezel => attrs
	NoBorder({ color, background }) =>
		attrs
			|> add_set("border", "none", Look.usual.field_border)
			|> add_set("color", Look.color_word(color), Look.usual.color)
			|> add_set("background", Look.color_word(background), Look.usual.field_background)
}

field_bezel_word : [Square, Rounded] -> Str
field_bezel_word = |bezel| match bezel {
	Square => "square"
	Rounded => "rounded"
}

LabelFrame : [NaturalFrame, Framed(Look.Frame)]

Labeled : {
	tag : Str,
	label : Str,
	size : Look.ControlSize,
	placement : Look.LabelPlacement,
	enabled : Bool,
	frame : LabelFrame,
	focus_name : TeaRuntime.FocusName,
	key : TeaUi.NodeKey,
}

control_attrs : Labeled, U64 -> List(TeaRuntime.Attr)
control_attrs = |labeled, more| {
	named = add_focus_attr(List.with_capacity(more + 3), labeled.focus_name)
	match labeled.placement {
		Hidden => {
			with_label = named.append(attr("label", Look.label_attr_word(labeled.label)))
			match labeled.frame {
				NaturalFrame => with_label
				Framed(frame) => add_frame(with_label, frame)
			}
		}
		_ => {
			height = match labeled.frame {
				Framed(frame) if labeled.tag == "ui-text-area" and frame.height != Auto => Fill
				_ => Auto
			}
			add_frame(named, { width: Fill, height, squeeze: Standard })
		}
	}
}

control_title : Str, Bool, Look.ControlSize -> TeaRuntime.VNode(msg)
control_title = |title, enabled, size|
	elem("ui-text", NoKey, add_control([], enabled, size), [], [], Unnamed, [TeaRuntime.text(title)])

wrap_labeled : Labeled, List(TeaRuntime.Attr), List(TeaRuntime.Listener(msg)) -> TeaRuntime.VNode(msg)
wrap_labeled = |labeled, attrs, listeners| {
	drawn = elem(
		labeled.tag,
		match labeled.placement {
			Hidden => labeled.key
			_ => NoKey
		},
		attrs,
		[],
		listeners,
		labeled.focus_name,
		[],
	)
	match labeled.placement {
		Hidden => drawn
		placement => {
			frame = match labeled.frame {
				NaturalFrame => { width: Auto, height: Auto, squeeze: Standard }
				Framed(given) => given
			}
			elem(
				"ui-labeled",
				labeled.key,
				add_set([], "placement", if (placement == Above) "above" else "leading", Look.usual.placement) |> add_frame(frame),
				[],
				[],
				Unnamed,
				[control_title(Look.label_attr_word(labeled.label), labeled.enabled, labeled.size), drawn],
			)
		}
	}
}

labelled_field : Str, Str, { focus_name : TeaRuntime.FocusName, label : Str, label_placement : Look.LabelPlacement, on_input : Str -> msg, placeholder : Str, border : Look.FieldBorder, tint : Look.Tint, substitutions : Look.Substitutions, enabled : Bool, size : Look.ControlSize, width : Look.Length, squeeze : Look.Squeeze, key : TeaUi.NodeKey }, [NoSuggestions, Suggesting(List(Str))] -> TeaRuntime.VNode(msg)
labelled_field = |name, value, props, suggestions| {
	labeled = { tag: name, label: props.label, size: props.size, placement: props.label_placement, enabled: props.enabled, frame: Framed({ width: props.width, height: Auto, squeeze: props.squeeze }), focus_name: props.focus_name, key: props.key }
	base_attrs = control_attrs(labeled, 1)
		.append(attr("value", value))
		|> add_set("placeholder", props.placeholder, Look.usual.placeholder)
		|> add_field_border(props.border)
		|> add_set("tint", Look.tint_word(props.tint), Look.usual.tint)
		|> add_set("substitutions", Look.substitutions_word(props.substitutions, Inherited), Look.usual.substitutions)
		|> add_control(props.enabled, props.size)
	attrs = match suggestions {
		NoSuggestions => base_attrs
		Suggesting(words) => base_attrs.append(attr("suggestions", UiWords.lines(words)))
	}
	wrap_labeled(labeled, attrs, [on_text("input", props.on_input)])
}

choice_parts : Labeled, Str, { choices : List(Look.Choice), on_change : Str -> msg, enabled : Bool, size : Look.ControlSize } -> (List(TeaRuntime.Attr), List(TeaRuntime.Listener(msg)))
choice_parts = |labeled, selected, props| (
	control_attrs(labeled, 2)
		.append(attr("choices", UiWords.choice_lines(props.choices)))
		.append(attr("value", selected))
		|> add_control(props.enabled, props.size),
	[on_text("change", props.on_change)],
)

side_pane : Str, TeaUi.SidePane(msg) -> List(TeaRuntime.VNode(msg))
side_pane = |role, pane| match pane {
	NoPane => []
	Pane({ opening, width, background }, content) => {
		attrs = [attr("role", role)]
			|> add_set("opening", ListWords.pane_state_word(opening), Look.usual.pane_opening)
			|> add_set("background", Look.pane_background_word(background), Look.usual.pane_background)
		limits = match ListWords.pane_widths(width) {
			Ok(Unset) => []
			Ok(Limits({ min, max })) => [attr("min-width", min), attr("max-width", max)]
			Err(MinAboveMax) => crash "TeaUi.panes: the min width of the ${role} is above its max width"
		}
		[elem("ui-pane", NoKey, attrs.concat(limits), [], [], Unnamed, [content])]
	}
}

add_rows : List(TeaRuntime.Attr), Look.GridLines, U32, Look.Tint, Look.SelectionShape -> List(TeaRuntime.Attr)
add_rows = |attrs, grid, min_row_height, tint, selection_shape|
	add_set(attrs, "grid", ListWords.grid_word(grid.rows, grid.columns), Look.usual.grid)
		|> add_set("grid-tint", Look.tint_word(grid.tint), Look.usual.tint)
		|> add_set("min-row-height", min_row_height.to_str(), Look.usual.min_row_height)
		|> add_set("tint", Look.tint_word(tint), Look.usual.tint)
		|> add_set("selection-shape", ListWords.selection_shape_word(selection_shape), Look.usual.selection_shape)

add_list_appearance : List(TeaRuntime.Attr), Look.Columns, [Fixed, Reorderable], [Forget, Remember(Str)], Look.ListStyle, [Plain, Striped], Look.SectionHeaders -> List(TeaRuntime.Attr)
add_list_appearance = |attrs, columns, order, remember, style, stripes, section_headers| {
	wire_columns = match columns {
		OneColumn => OneColumn
		Columns(items) => Columns(
			items.map(
				|item| {
					key: item.key,
					heading: item.heading,
					width: item.width,
					min_width: item.min_width,
					max_width: item.max_width,
					align: item.align,
					resize: item.resize,
					sort: item.sort,
				},
			),
		)
	}
	word = match ListWords.columns_word(wire_columns) {
		Ok(encoded) => encoded
		Err(EmptyColumns) => crash "TeaUi.list: expected at least one named column"
		Err(InvalidColumnKey(_)) => crash "TeaUi.list: column keys must be nonempty and contain no control characters"
		Err(DuplicateColumnKey(key)) => crash "TeaUi.list: column key \"${key}\" appears more than once"
	}
	saved = ListWords.remember_word(remember) ?? crash "TeaUi.list: remember needs a nonempty name"
	var $attrs = attrs
	if word != "one" {
		$attrs = $attrs.append(attr("columns", word))
	}
	if order != Fixed {
		$attrs = $attrs.append(attr("column-order", ListWords.column_order_word(order)))
	}
	if saved != "forget" {
		$attrs = $attrs.append(attr("remember", saved))
	}
	if style != Inset {
		$attrs = $attrs.append(attr("style", ListWords.style_word(style)))
	}
	if stripes != Plain {
		$attrs = $attrs.append(attr("stripes", ListWords.stripes_word(stripes)))
	}
	if section_headers != Auto {
		$attrs = $attrs.append(attr("section-headers", ListWords.section_headers_word(section_headers)))
	}
	$attrs
}

list_attrs : TeaUi.ListProps(msg), Str -> List(TeaRuntime.Attr)
list_attrs = |props, selection|
	[attr("label", Look.label_attr_word(props.label)), attr("selection", selection)]
		|> add_set("filter", props.filter, Look.usual.filter)
		|> add_set("sort", ListWords.sort_word(props.sort), Look.usual.sort)
		|> add_opening(props.opening_height, props.width, props.height)
		|> add_area(props.border, props.background, Look.usual.list_background)
		|> add_list_appearance(props.columns, props.column_order, props.remember, props.style, props.stripes, props.section_headers)
		|> add_rows(props.grid, props.min_row_height, props.tint, props.selection_shape)
		|> add_focus_attr(props.focus_name)

list_listeners : TeaUi.ListProps(msg) -> List(TeaRuntime.Listener(msg))
list_listeners = |props| {
	base = match props.on_sort {
		Ignored => []
		Handled(handler) => [on_text("sort", |word| handler(ListWords.parse_sort_event(word) ?? crash "TeaUi.list: unknown sort request ${Str.inspect(word)}"))]
	}
	add_tap_listener(base, "deselect", props.on_deselect)
}

page_selection : Str, TeaUi.PageSelecting(msg, q, item), TeaUi.ListPage(q, item) -> (Str, List(TeaRuntime.Attr), List(TeaRuntime.Listener(msg)), List(TeaRuntime.VNode(msg)))
page_selection = |mode, selecting, { question, version, total, start, rows }| {
	(drag_attrs, drag_listeners) = match selecting.drag_out {
		Fixed => ([], [])
		DragOut({ name, on_drop }) => (
			[attr("drag-out", FileInternal.drag_name(name))],
			[on_drag_out(|{ place, lift }| on_drop({ dragged: selecting.chosen.dragged(lift), place }))],
		)
	}
	attrs = [attr("gesture-answer", RowSet.answer_word(selecting.chosen))].concat(drag_attrs)
	on_gesture = selecting.on_gesture
	listeners = [
		on_page_gesture(
			|g| on_gesture(
				RowSet.gesture(
					g,
					{ question, version, total, start, lines: rows.map(selecting.line) },
				),
			),
		),
	].concat(drag_listeners)
	menus = match selecting.on_menu {
		Ignored => []
		Handled(_on_menu) if selecting.menu.is_empty() => []
		Handled(on_menu) => [
			elem(
				"ui-menu",
				NoKey,
				[attr("asked", selecting.asked.to_str())],
				[],
				[on_text("menu", |word| on_menu(U64.from_str(word) ?? crash "TeaUi.paged_list: a menu for the row ${Str.inspect(word)}"))],
				Unnamed,
				if (selecting.asked > 0) selecting.menu else [],
			),
		]
	}
	(mode, attrs, listeners, menus)
}

add_tile_layout : List(TeaRuntime.Attr), Look.TileSize, U32, U32, Look.Insets, U32, Look.Length, Look.Length -> List(TeaRuntime.Attr)
add_tile_layout = |attrs, size, spacing, line_spacing, padding, opening_height, width, height| {
	word = ListWords.tile_size_word(size) ?? crash "TeaUi.tiles: tile_size width and height must be at least 1"
	attrs
		.append(attr("tile-size", word))
		|> add_set("spacing", spacing.to_str(), Look.usual.spacing)
		|> add_set("line-spacing", line_spacing.to_str(), Look.usual.spacing)
		|> add_set("padding", Look.insets_word(padding), Look.usual.padding)
		|> add_opening(opening_height, width, height)
}

picture_file_word : [NoFile, Show(Files.File)] -> Str
picture_file_word = |file| match file {
	NoFile => ""
	Show(shown) => {
		{ token, start, len } = FileInternal.file_ref(shown)
		"${token.to_str()} ${start.to_str()} ${len.to_str()}"
	}
}

menu_slot : Str, List(TeaRuntime.VNode(msg)) -> TeaRuntime.VNode(msg)
menu_slot = |slot, items| elem("ui-menu", NoKey, [attr("slot", slot)], [], [], Unnamed, items)

command_attrs : TeaUi.Command(msg) -> List(TeaRuntime.Attr)
command_attrs = |command|
	[attr("title", command.title)]
		|> add_set("enabled", Look.bool_word(command.enabled), Look.usual.enabled)
		|> add_set("icon", Look.icon_word(command.icon), Look.usual.icon)

add_menu_key : List(TeaRuntime.Prop), Look.KeyEquivalent -> List(TeaRuntime.Prop)
add_menu_key = |props, key| match key {
	NoKey => props
	Key(chord) => props.append({ id: 4, value: Look.Chord.menu_keymap_word(chord) })
}

window_command : TeaUi.WindowCommand(msg) -> TeaRuntime.VNode(msg)
window_command = |command| match command {
	PasteFiles(props) =>
		elem(
			"ui-paste-files",
			NoKey,
			[]
				|> add_set("folders", Look.folders_word(props.folders), "refuse")
				|> add_set("pictures", Look.pictures_word(props.pictures), "skip"),
			[],
			[on_files("paste", props.on_files)],
			Unnamed,
			[],
		)
	PasteText(props) => {
		on_text_cb = props.on_text
		elem(
			"ui-paste-text",
			NoKey,
			[],
			[],
			[
				on_text("paste", |words| on_text_cb(Ok(words))),
				on_text("paste-failed", |why| on_text_cb(Err(if (why == "too-large") TooLarge else Unavailable))),
			],
			Unnamed,
			[],
		)
	}
	Edit(answered, props) => {
		base_attrs = [attr("command", Look.edit_command_word(answered))]
			|> add_set("enabled", Look.bool_word(props.enabled), Look.usual.enabled)
		attrs = match props.title {
			StandardTitle => base_attrs
			Titled(title) => base_attrs.append(attr("title", title))
		}
		elem("ui-edit-command", NoKey, attrs, [], [on_tap("select", props.on_run)], Unnamed, [])
	}
	Shortcut(chords, props) =>
		elem(
			"ui-shortcut",
			NoKey,
			[],
			[{ id: 4, value: Look.Chord.keymap_word(chords) }],
			[{ event: "keydown", kind: 4, policies: 16, handler: Tap(props.on_key) }],
			Unnamed,
			[],
		)
	ShortcutKey(chords, props) =>
		elem(
			"ui-shortcut",
			NoKey,
			[],
			[{ id: 4, value: Look.Chord.keymap_word(chords) }],
			[{ event: "keydown", kind: 4, policies: 16, handler: Key(props.on_key) }],
			Unnamed,
			[],
		)
}
