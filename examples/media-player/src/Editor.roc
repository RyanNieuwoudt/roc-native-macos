import pf.Files exposing [File]
import pf.Format
import pf.Tea
import pf.TeaUi as Ui
import pf.Worker
import logic.Library
import logic.Preset
import Store
import Widgets

## Edit the preset drawn while the Editor panel is open. Controls go
## through `Store.edited`, and JSON text through `Store.edited_text`.
## Both validate before replacing the draft, so invalid text leaves the
## last valid picture visible.
##
## Extend layer kinds and mapping targets in `logic/Preset.roc`. The
## editor uses `Preset.kinds`, `Preset.features` and `Preset.properties`.
Editor := [].{

	## Attach the question to the window so it works with the editor panel hidden.
	# tag::preset-close-alert[]
	leave_alert : Store.Model -> Ui.View(Store.Msg)
	leave_alert = |model| {
		state = model.window.leave
		editor = model.presets.editor
		Ui.alert(
			"Save changes to “${editor.name}”?",
			{
				presentation: match state {
					Asking | Replacing(_) => Presented
					Open | Closed => Dismissed
				},
				style: Warning,
				buttons: [
					{ title: "Save", role: Normal, on_press: CloseSaved },
					{ title: "Don’t Save", role: Destructive, on_press: CloseDiscarded },
					{ title: "Cancel", role: Cancel, on_press: CloseCancelled },
				],
			},
		)
	}
	# end::preset-close-alert[]

	panel : Store.Model -> Ui.View(Store.Msg)
	panel = |model| {
		editor = model.presets.editor
		chosen = model.presets.chosen
		to_delete = model.window.deleting
		Ui.vstack(
			{ spacing: 10, align: Fill },
			[
				Ui.hstack(
					{ spacing: 8 },
					[
						Ui.text("Preset", { style: Headline }),
						Ui.text_field(editor.name, { label: "Preset name", placeholder: "Name", on_input: |v| NamedAs(v), bezel: Rounded, width: Fill }),
						Ui.button("Save As…", { on_press: Saved }),
						Ui.button(
							"Delete…",
							{
								enabled: !Library.is_builtin(chosen),
								size: Small,
								on_press: DeletePromptAsked,
							},
						),
						Ui.alert(
							match to_delete {
								Keeping => ""
								Removing(preset) => "Delete “${preset.name}”?"
							},
							{
								presentation: if (to_delete == Keeping) Dismissed else Presented,
								detail: "You can’t undo this.",
								style: Warning,
								buttons: [
									{ title: "Cancel", role: Cancel, on_press: DeletePromptCancelled },
									{ title: "Delete", role: Destructive, on_press: DeletePromptConfirmed },
								],
							},
						),
					],
				),
				if (!editor.problems.is_empty())
					Ui.text(Editor.problems_text(editor), { style: Callout, color: Red, overflow: Wrap, width: Fill })
				else
					Ui.empty(),
			]
				# A layer is edited by its position in the draft.
				.concat(editor.draft.layers.map_with_index(|l, i| Ui.vstack({ align: Fill }, [Editor.layer(model, i, l)])))
				.concat([
					Ui.hstack(
						{ spacing: 8 },
						[
							Editor.add_layer_menu(),
							Ui.spacer(),
							Ui.file_button("Import…", { on_files: |received| ImportChosen(received.files), filters: ["json"], icon: Symbol("square.and.arrow.down"), size: Small }),
							Ui.button("Export…", { on_press: ExportAsked, icon: Symbol("square.and.arrow.up"), size: Small }),
						],
					),
					Editor.feedback(model),
					Editor.shaders(model),
					Widgets.section(
						{ title: "File", expanded: Store.section_open(model, "editor-file"), on_toggle: |open| SectionToggled("editor-file", open) },
						|| Ui.text_area(editor.text, { label: "Preset JSON", on_input: |v| EditedText(v), design: Monospaced, height: AtLeast(140) }),
					),
				]),
		)
	}

	## The problems, a line each: `layers[0].size must be between 0 and 1000`.
	problems_text : Store.Editor -> Str
	problems_text = |e| Str.join_with(e.problems.map(|p| "${p.field} ${p.problem}"), "\n")

	## The preset file keeps the same layer key after a label changes.
	layer_kinds : List(Ui.Choice)
	layer_kinds = Preset.kinds.map(|kind| { key: Preset.kind_key(kind), label: Preset.kind_name(kind) })

	# tag::add-layer-menu[]
	## Each choice adds a fresh layer, so the button keeps its title.
	add_layer_menu : () -> Ui.View(Store.Msg)
	add_layer_menu = ||
		Ui.menu_button(
			"Add Layer",
			{
				items: Preset.kinds.map(
					|kind| Ui.menu_action({
						title: Preset.kind_name(kind),
						on_run: LayerAdded(kind),
					}),
				),
			},
		)
	# end::add-layer-menu[]

	## One layer: its kind, palette, size, thickness and opacity, and its
	## mappings, in a section of its own that can be folded away.
	layer : Store.Model, U64, Preset.Layer -> Ui.View(Store.Msg)
	layer = |model, index, l| {
		key = "editor-layer-${index.to_str()}"
		Widgets.section(
			{ title: "Layer ${(index + 1).to_str()}", expanded: Store.section_open(model, key), on_toggle: |open| SectionToggled(key, open) },
			|| Tea.keyed(
				key,
				Ui.vstack(
					{ spacing: 4, align: Fill, width: Fill },
					[
						Ui.hstack(
							{ spacing: 8 },
							[
								Ui.dropdown(Preset.kind_key(l.kind), { label: "Layer kind", choices: Editor.layer_kinds, on_change: |k| LayerKindSet(index, k) }),
								Ui.dropdown(Library.palette_name(l.colors), { label: "Layer palette", choices: Ui.choices(Library.palettes.map(|p| p.name).append("Custom")), on_change: |name| LayerPaletteSet(index, name) }),
								Ui.spacer(),
								{
									remove_title = "Remove Layer ${(index + 1).to_str()}"
									Ui.tooltip(
										remove_title,
										Ui.button(remove_title, { on_press: LayerRemoved(index), icon: Symbol("trash"), title_display: Hidden, bezel: Borderless }),
									)
								},
							],
						),
						Editor.layer_colors(index, l),
						Editor.property_slider("Size", l.size, Size, |value| LayerSizeSet(index, value)),
						Widgets.labelled_slider("Thickness", l.thickness, Preset.thickness_range, |value| LayerThicknessSet(index, value), l.thickness.to_str()),
						Editor.property_slider("Opacity", l.opacity, Opacity, |value| LayerOpacitySet(index, value)),
						Editor.mappings(index, l),
					],
				),
			),
		)
	}

	layer_colors : U64, Preset.Layer -> Ui.View(Store.Msg)
	layer_colors = |layer_index, l|
		Ui.hstack(
			{ spacing: 6 },
			[Ui.text("Colors", { color: SecondaryLabel })].concat(
				l.colors.map_with_index(
					|c, index| {
						rgb = c.r.to_u32() * 0x10000 + c.g.to_u32() * 0x100 + c.b.to_u32()
						Editor.layer_color(layer_index, index, rgb)
					},
				),
			),
		)

	layer_color : U64, U64, U32 -> Ui.View(Store.Msg)
	layer_color = |layer_index, index, rgb| {
		# tag::layer-color-well[]
		Ui.color_well(
			rgb,
			{
				label: "Layer ${(layer_index + 1).to_str()} color ${(index + 1).to_str()}",
				on_change: |next_rgb| LayerColorSet(layer_index, index, next_rgb),
			},
		)
		# end::layer-color-well[]
	}

	property_slider : Str, I64, Preset.Property, (I64 -> Store.Msg) -> Ui.View(Store.Msg)
	property_slider = |label, value, property, on_input|
		Widgets.labelled_slider(label, value, Preset.property_range(property), on_input, value.to_str())

	## A layer's mappings, each with its range, and a way to add one.
	mappings : U64, Preset.Layer -> Ui.View(Store.Msg)
	mappings = |layer_index, l|
		Ui.vstack(
			{ spacing: 4, align: Fill },
			l.mappings.map_with_index(|m, i| Editor.mapping(layer_index, i, m)).append(
				Ui.menu_button(
					"Add Mapping",
					{
						items: Editor.mapping_choices.map(
							|choice| Ui.menu_action({
								title: choice,
								on_run: LayerMappingAdded(layer_index, choice),
							}),
						),
					},
				),
			),
		)

	## One mapping: what it maps, its range as two sliders, and Remove.
	mapping : U64, U64, Preset.Mapping -> Ui.View(Store.Msg)
	mapping = |layer_index, at, mp|
		Tea.keyed(
			"map-${layer_index.to_str()}-${at.to_str()}",
			Ui.vstack(
				{ spacing: 2, align: Fill },
				[
					Ui.hstack(
						{},
						[
							Ui.text("${Preset.feature_name(mp.feature)} → ${Preset.property_name(mp.property)}, ${mp.from.to_str()} to ${mp.to.to_str()}", { style: Caption1 }),
							Ui.spacer(),
							{
								remove_title = "Remove Mapping ${(layer_index + 1).to_str()}.${(at + 1).to_str()}"
								Ui.tooltip(
									remove_title,
									Ui.button(remove_title, { on_press: MappingRemoved(layer_index, at), icon: Symbol("minus.circle"), title_display: Hidden, bezel: Borderless }),
								)
							},
						],
					),
					Widgets.labelled_slider("From", mp.from, Editor.mapping_range, |value| MappingFromSet(layer_index, at, value), mp.from.to_str()),
					Widgets.labelled_slider("To", mp.to, Editor.mapping_range, |value| MappingToSet(layer_index, at, value), mp.to.to_str()),
				],
			),
		)

	## The range a mapping's sliders cover: every property's, end to end. A
	## value is kept within its own property's range when it is set.
	mapping_range : { min : I64, max : I64 }
	mapping_range = { min: -180, max: 1000 }

	## The mappings Add Mapping offers: each of the level, bass, mids and
	## treble onto each property.
	mapping_choices : List(Str)
	mapping_choices = Store.mapping_pairs.map(|(f, p)| Store.pair_name(f, p))

	## The draft's shaders: each param as a slider over its range, with what
	## it follows, then the warp's and the composite's source to edit. An
	## edit draws at once; a source that does not compile is named, with its
	## line, under the sources, and the surface keeps its last good one.
	shaders : Store.Model -> Ui.View(Store.Msg)
	shaders = |model| {
		editor = model.presets.editor
		if editor.draft.shaders == NoShaders {
			Ui.empty()
		} else {
			err_text = Editor.failing(model.picture.shader_status)
			Ui.vstack(
				{ spacing: 6, align: Fill },
				[Ui.text("Shader params", { style: Subheadline, weight: Semibold })]
					.concat(Editor.params_of(editor.draft.shaders).map_with_index(|p, i| Editor.param(model.region, i, p)))
					.concat([
						Ui.vstack({ align: Fill }, [Widgets.section({ title: "Warp", expanded: Store.section_open(model, "editor-warp"), on_toggle: |open| SectionToggled("editor-warp", open) }, || Editor.source_area(editor, Warp))]),
						Ui.vstack({ align: Fill }, [Widgets.section({ title: "Composite", expanded: Store.section_open(model, "editor-composite"), on_toggle: |open| SectionToggled("editor-composite", open) }, || Editor.source_area(editor, Composite))]),
						if (err_text != "") Ui.text(err_text, { style: Callout, color: Red, overflow: Wrap, width: Fill }) else Ui.empty(),
					]),
			)
		}
	}

	## The params of a preset's shaders.
	params_of : Preset.Shaders -> List(Preset.Param)
	params_of = |s|
		match s {
			Shaders(stages) => stages.params
			NoShaders => []
		}

	## The shaders' compile errors, a line each, or nothing.
	failing : Ui.ShaderStatus -> Str
	failing = |status|
		match status {
			Failed(errors) => Str.join_with(errors.map(|e| "${Store.shader_place(e)}: ${e.message}"), "\n")
			_ => ""
		}

	## What a param may follow, as the editor offers it.
	follow_choices : List(Str)
	follow_choices = ["Fixed"].concat(Preset.features.map(Preset.feature_name))

	follow_name : [Fixed, Feature(Preset.Feature)] -> Str
	follow_name = |f|
		match f {
			Fixed => "Fixed"
			Feature(feature) => Preset.feature_name(feature)
		}

	## A param: its name and value, a slider over its range (in thousandths
	## of it), and what it follows; a param that follows the sound sweeps
	## its whole range, so its slider is off.
	param : Format.Region, U64, Preset.Param -> Ui.View(Store.Msg)
	param = |region, index, p| {
		shown = Editor.value_text(p, region)
		Tea.keyed(
			"param-${index.to_str()}",
			Ui.vstack(
				{ spacing: 2, align: Fill },
				[
					Ui.hstack(
						{ spacing: 8 },
						[
							Ui.text(p.name, { style: Caption1, weight: Semibold, design: Monospaced }),
							Ui.text(p.about, { style: Caption1, color: SecondaryLabel, squeeze: Yield, overflow: TruncateTail }),
							Ui.spacer(),
							Ui.dropdown(Editor.follow_name(p.follows), { label: "${p.name} source", choices: Ui.choices(Editor.follow_choices), on_change: |chosen| ParamFollowSet(index, chosen), size: Small }),
						],
					),
					Ui.hstack(
						{ spacing: 8 },
						[
							Ui.slider(Editor.thousandths(p), { label: "${p.name} value", range: { min: 0, max: 1000 }, spoken: shown, on_input: |value| ParamValueSet(index, value), enabled: p.follows == Fixed, width: Fill }),
							Ui.text(shown, { style: Caption1, digits: Monospaced, width: Fixed(110) }),
						],
					),
				],
			),
		)
	}

	## Where a param's value stands in its range, in thousandths.
	thousandths : Preset.Param -> I64
	thousandths = |p| {
		span = p.high - p.low
		if (span <= 0) 0 else ((p.value - p.low) / span * 1000).round().to_i64_wrap()
	}

	## A param's value as text, or what it follows over its range.
	value_text : Preset.Param, Format.Region -> Str
	value_text = |p, region| {
		number = |value| Format.decimal(value, UpTo(4), region)
		match p.follows {
			Fixed => number(p.value)
			Feature(_) => "${number(p.low)}–${number(p.high)}"
		}
	}

	## A stage's source, edited in place: an empty source is no stage.
	source_area : Store.Editor, [Warp, Composite] -> Ui.View(Store.Msg)
	source_area = |editor, stage| {
		read = |stages|
			match (stage, stages) {
				(Warp, { warp: Stage(text), .. }) => text
				(Composite, { composite: Stage(text), .. }) => text
				_ => ""
			}
		value = match editor.draft.shaders {
			Shaders(stages) => read(stages)
			NoShaders => ""
		}
		Ui.text_area(
			value,
			{
				label: if (stage == Warp) "Warp shader" else "Composite shader",
				on_input: |typed| ShaderSourceEdited(stage, typed),
				design: Monospaced,
				height: AtLeast(160),
			},
		)
	}

	feedback : Store.Model -> Ui.View(Store.Msg)
	feedback = |model| {
		held = model.presets.editor.draft.feedback
		Ui.vstack(
			{ spacing: 4, align: Fill },
			[
				Ui.checkbox("Feedback", { checked: held.enabled, on_change: |on| FeedbackToggled(on) }),
				if held.enabled {
					Ui.vstack(
						{ spacing: 4, align: Fill },
						[
							Widgets.labelled_slider("Zoom ‰", held.zoom, Preset.zoom_range, |value| FeedbackZoomSet(value), held.zoom.to_str()),
							Widgets.labelled_slider("Half-life", held.half_life_ms, Preset.half_life_range, |value| FeedbackHalfLifeSet(value), "${held.half_life_ms.to_str()} ms"),
						],
					)
				} else {
					Ui.empty()
				},
			],
		)
	}

	## Read and check a preset file on a worker.
	load : Worker.Task(File, Preset.Doc, Store.ImportError)
	load = Worker.task({
		name: "app.example/import-preset",
		run!: |file| {
			text = file.contents_utf8!({ max_bytes: Store.most_preset_bytes }).map_err(|why| CannotRead(why))?
			Preset.decode(text).map_err(|problems| NeedsWork({ text, problems }))
		},
	})
}

## A new bass-to-size mapping uses the full size range.
expect Store.mapping_added(Preset.layer(Ring), "Bass → Size").mappings == [{ feature: Bass, property: Size, from: 0, to: 1000 }]

## An unknown mapping label leaves the layer alone.
expect Store.mapping_added(Preset.layer(Ring), "Nonsense").mappings == []

## Clamp a numeric edit at either end of the property range.
expect Store.ranged(5000, Opacity) == 100 and Store.ranged(-5000, Rotation) == -180
