import logic.Catalog
import pf.TeaUi as Ui
import Banner
import State
import Theme

## The page that a category of samples stands on.
Samples := [].{

	## A text in one of the looks of the theme, which changes where it stands.
	text : State.Model, Str, (Theme -> Ui.TextProps) -> Ui.View(State.Msg)
	text = |model, words, look| Ui.text(words, look(Theme.named(model.theme)))

	## The colour of the divider in a split view that stays while the theme changes.
	divider : State.Model -> Ui.Tint
	divider = |model| Theme.named(model.theme).divider

	## A page that is a tool of its own. `Whole` fills the window.
	tool_page : State.Model, [Flowing, Whole], Ui.View(State.Msg) -> Ui.View(State.Msg)
	tool_page = |model, part, content| {
		theme = Theme.named(model.theme)
		sheet = Ui.box(
			if (part == Whole) theme.sheet else { ..theme.sheet, height: Auto },
			content,
		)
		match part {
			Whole => Ui.vstack({ ..inset(theme), height: Fill }, [page_title(model, theme), sheet])
			Flowing => flowing(theme, [page_title(model, theme), sheet])
		}
	}

	## The title and the groups below each other. They scroll when the window is low, and
	## the title with them, so that nothing is ever cut off below it.
	page : State.Model, List((Theme -> Ui.View(State.Msg))) -> Ui.View(State.Msg)
	page = |model, groups| {
		theme = Theme.named(model.theme)
		flowing(theme, [page_title(model, theme)].concat(groups.map(|build| build(theme))))
	}

	## Samples under a title. The place among the groups of the page chooses the colour,
	## in a theme that has several, and what is in the group gets the theme in that colour.
	group : Theme, U64, Str, (Theme -> List(Ui.View(State.Msg))) -> Ui.View(State.Msg)
	group = |whole, place, title, content| {
		theme = whole.at(place)
		heading = Ui.text(title, theme.type.heading)
		parts = Ui.vstack({ spacing: theme.space.parts, align: Fill, width: Fill }, content(theme))
		match theme.group {
			GroupBox => Ui.group_box({ title, width: Fill }, parts)
			Titled(box) => Ui.vstack({ spacing: theme.space.title, align: Fill, width: Fill }, [heading, Ui.box(box, parts)])
			Card(box) => Ui.box(box, Ui.vstack({ spacing: theme.space.parts, align: Fill, width: Fill }, [heading, parts]))
			Barred({ box, bar, inside }) => Ui.box(box, Ui.vstack({ spacing: 0, align: Fill, width: Fill }, [Ui.box(bar, heading), Ui.box(inside, parts)]))
		}
	}

	## Groups side by side, below each other in each column, for controls that need little
	## width. A narrow window has the columns below each other.
	columns : Theme, List(List(Ui.View(State.Msg))) -> Ui.View(State.Msg)
	columns = |theme, sides| Ui.grid(
		{ columns: AutoFill({ min_width: 320 }), spacing_x: theme.space.groups, spacing_y: theme.space.groups, width: Fill },
		sides.map(|groups| Ui.vstack({ spacing: theme.space.groups, align: Fill, width: Fill }, groups)),
	)

	## A field in the look of the theme. Without a bezel it stands in the theme’s box.
	field : Theme, (Ui.FieldBorder -> Ui.View(State.Msg)) -> Ui.View(State.Msg)
	field = |theme, draw| if (theme.field.every) Samples.plain_field(theme, draw) else draw(Bezel)

	plain_field : Theme, (Ui.FieldBorder -> Ui.View(State.Msg)) -> Ui.View(State.Msg)
	plain_field = |theme, draw| Ui.box(theme.field.box, draw(theme.field.border))

	## A field that stands on the ground of the window. In a theme with cards it is one of them.
	field_on_ground : Theme, (Ui.FieldBorder -> Ui.View(State.Msg)) -> Ui.View(State.Msg)
	field_on_ground = |theme, draw| match theme.group {
		Card({ fill, .. }) => Samples.field({ ..theme, field: { ..theme.field, box: { ..theme.field.box, fill } } }, draw)
		_ => Samples.field(theme, draw)
	}

	## Longer text in the look of the fields of the theme.
	writing : Theme, Bool, Str, { label : Str, on_input : Str -> State.Msg } -> Ui.View(State.Msg)
	writing = |theme, enabled, words, { label: name, on_input }| {
		area = |border, background| Ui.text_area(words, { label: name, size: theme.control.size, color: theme.type.body.color, border, background, tint: theme.control.tint, on_input, enabled })
		if (theme.field.every) Ui.box(theme.field.box, area(NoBorder, Clear)) else area(Bezel, TextBackground)
	}

	## A list, an outline or tiles, in the frame that the theme has for them.
	framed : Theme, Ui.View(State.Msg) -> Ui.View(State.Msg)
	framed = |theme, content| match theme.rows.frame {
		Native => content
		Framed(box) => Ui.box(box, content)
	}

	## A frame stands clear of the divider of a split view, which is a line of its own.
	beside_divider : Ui.View(State.Msg) -> Ui.View(State.Msg)
	beside_divider = |content| Ui.vstack({ align: Fill, width: Fill, height: Fill, padding: Each({ trailing: 16 }) }, [content])

	## A setting that applies at once, in the way of the theme.
	setting : Theme, Str, { checked : Bool, enabled : Bool, on_change : Bool -> State.Msg } -> Ui.View(State.Msg)
	setting = |theme, title, { checked, enabled: usable, on_change }| match theme.control.setting {
		Switch => Ui.toggle_switch(title, { checked, enabled: usable, size: theme.control.size, label_placement: Leading, on_change })
		Checkbox => Ui.checkbox(title, { checked, enabled: usable, size: theme.control.size, tint: theme.control.bezel, on_change })
	}

	## A sample of a colour. Between the colour and its edge is a ring, so that it stands out on
	## the page, on a selection in the same colour, and if it is as light or dark as the page.
	swatch : Theme, Ui.Color, { width : U32, height : U32 } -> Ui.View(State.Msg)
	swatch = |theme, fill, { width, height }| Ui.box(
		{ fill: Solid(TextBackground), border: Line({ color: Separator, width: 1 }), radius: theme.corner(5), padding: All(2), width: Fixed(width), height: Fixed(height) },
		Ui.box({ fill: Solid(fill), radius: theme.corner(3), padding: Zero, width: Fill, height: Fill }, Ui.empty()),
	)

	## The name of a sample beside it, and a text that belongs to one. They fade with the sample.
	control_label : Theme, Bool, Str -> Ui.View(State.Msg)
	control_label = |theme, enabled, words| Samples.beside(enabled, words, theme.type.body)

	beside : Bool, Str, Ui.TextProps -> Ui.View(State.Msg)
	beside = |enabled, words, look| Ui.text(words, if (enabled) look else { ..look, color: SecondaryLabel })

	## A sample that has no look of its own for when it can't be used. It fades with the others.
	fading : Bool, Ui.BoxProps, Ui.View(State.Msg) -> Ui.View(State.Msg)
	fading = |enabled, look, content| Ui.box(if (enabled) look else { ..look, opacity: 0.5 }, content)

	## The name of a part that is always there.
	label : Theme, Str -> Ui.View(State.Msg)
	label = |theme, title| Ui.text(title, theme.type.body)
}

## The room at the edges of the page and between its groups. It is inside of what scrolls,
## so that the shadow of a control at the edge is not cut off.
inset : Theme -> Ui.VStackProps
inset = |theme| {
	{ page: { top, sides, bottom }, groups, .. } = theme.space
	{ spacing: groups, align: Fill, width: Fill, padding: Each({ top, leading: sides, trailing: sides, bottom }) }
}

## A wide window has the page in its middle, no wider than two columns of groups need.
flowing : Theme, List(Ui.View(State.Msg)) -> Ui.View(State.Msg)
flowing = |theme, content| Ui.scroll(
	{ width: Fill, height: Fill },
	Ui.vstack({ align: Center, width: Fill }, [Ui.vstack({ ..inset(theme), width: FillAtMost(960) }, content)]),
)

## The name of the category, and what it is for.
page_title : State.Model, Theme -> Ui.View(State.Msg)
page_title = |model, theme| {
	about = Catalog.about(model.category)
	words = Ui.box(
		theme.header,
		Ui.vstack(
			{ spacing: 4, align: Fill, width: Fill },
			[
				Ui.text(about.title, theme.type.title),
				Ui.text(about.summary, theme.type.summary),
			],
		),
	)
	match theme.banner {
		NoBanner => words
		Banner(props) => Ui.overlay({ sized_by: Foreground, vertical: Fill, padding: Zero, width: Fill }, Banner.view(props), words)
	}
}
