app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Charts
import pf.Grants
import pf.Layout
import pf.Tea
import pf.TeaUi as Ui

grants = Grants.none

## Charts that the examples don't show: two series with numbers below zero, one without
## numbers, one with as many bars as there can be, one that is refused, lines with titles,
## a line with too many samples to step through with VoiceOver, and two whose size depends
## on their place.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view })

Model : {
	shown : Str,
	main_size : Layout.Size,
	main_hover : Ui.SurfaceHover,
	small_size : Layout.Size,
	small_hover : Ui.SurfaceHover,
	fill_size : Layout.Size,
	fill_hover : Ui.SurfaceHover,
}

Msg : [
	Choose(Str),
	MainSize(Layout.Size),
	MainHover(Ui.SurfaceHover),
	SmallSize(Layout.Size),
	SmallHover(Ui.SurfaceHover),
	FillSize(Layout.Size),
	FillHover(Ui.SurfaceHover),
]

no_size : Layout.Size
no_size = { width: 0, height: 0 }

init : () -> (Model, Tea.Cmd(Msg))
init = || (
	{
		shown: "Two years",
		main_size: no_size,
		main_hover: Outside,
		small_size: no_size,
		small_hover: Outside,
		fill_size: no_size,
		fill_hover: Outside,
	},
	Tea.none(),
)

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	Choose(chosen) => ({ ..model, shown: chosen, main_hover: Outside, small_hover: Outside, fill_hover: Outside }, Tea.none())
	MainSize(size) => ({ ..model, main_size: size }, Tea.none())
	MainHover(hover) => ({ ..model, main_hover: hover }, Tea.none())
	SmallSize(size) => ({ ..model, small_size: size }, Tea.none())
	SmallHover(hover) => ({ ..model, small_hover: hover }, Tea.none())
	FillSize(size) => ({ ..model, fill_size: size }, Tea.none())
	FillHover(hover) => ({ ..model, fill_hover: hover }, Tea.none())
}

view : Model -> Tea.View(Msg)
view = |model| Ui.vstack(
	{ spacing: 12, align: Fill, width: Fill, height: Fill },
	[
		Ui.segmented(
			model.shown,
			{ label: "Data", choices: Ui.choices(["Two years", "Nothing", "Many", "Refused", "Lines", "Long", "Sizes"]), on_change: |c| Choose(c) },
		),
		Ui.text(Str.inspect(chart(model.shown).map_ok(|_| "a chart")), {}),
		if model.shown == "Sizes" {
			sizes(model)
		} else {
			Charts.tea_view(
				chart(model.shown) ?? nothing,
				{ size: model.main_size, hover: model.main_hover, on_size: |s| MainSize(s), on_hover: |h| MainHover(h), height: Fixed(220) },
			)
		},
	],
)

## One chart leaves the row to its neighbour, and the other takes the height that is left.
sizes : Model -> Tea.View(Msg)
sizes = |model| Ui.vstack(
	{ spacing: 12, align: Fill, width: Fill, height: Fill },
	[
		Ui.hstack(
			{ spacing: 12 },
			[
				Charts.tea_view(nothing, { size: model.small_size, hover: model.small_hover, on_size: |s| SmallSize(s), on_hover: |h| SmallHover(h), width: Fixed(200), height: Fixed(100) }),
				Ui.text("Beside the chart", {}),
			],
		),
		Charts.tea_view(nothing, { size: model.fill_size, hover: model.fill_hover, on_size: |s| FillSize(s), on_hover: |h| FillHover(h), height: Fill }),
	],
)

nothing : Charts.Chart
nothing = Charts.bars({ label: "Nothing", categories: [], series: [] }) ?? crash "A chart can be empty."

chart : Str -> Try(Charts.Chart, Charts.ChartError)
chart = |name| match name {
	"Two years" => Charts.bars({
		label: "Balance",
		categories: ["First quarter", "Second quarter", "Third quarter", "Fourth quarter"],
		series: [{ name: "2025", values: [120, -45.5, 80, 0] }, { name: "2026", values: [150, 30, -20, 210] }],
	})
	"Many" => {
		days : List(U64)
		days = (0.U64).until(1024).collect()
		Charts.bars({ label: "Days", categories: days.map(|day| "Day ${(day + 1).to_str()}"), series: [{ name: "Visits", values: days.map(|day| (day * 37 % 101).to_f64()) }] })
	}
	"Refused" => Charts.bars({ label: "Refused", categories: ["a", "b"], series: [{ name: "Visits", values: [1] }] })
	"Lines" => Charts.lines({
		label: "Water",
		series: [
			{ name: "Inside", samples: [{ x: 0, y: 21 }, { x: 6, y: 20.5 }, { x: 12, y: 23 }, { x: 18, y: 24 }, { x: 24, y: 21.5 }] },
			{ name: "Outside", samples: [{ x: 0, y: 12 }, { x: 12, y: 19 }, { x: 24, y: 11 }] },
			{ name: "Tank", samples: [{ x: 15, y: 15 }] },
		],
		x_title: "Hour of the day",
		y_title: "Temperature (°C)",
	})
	"Long" => Charts.lines({
		label: "Load",
		series: [{ name: "Requests", samples: (0.U64).until(400).map(|n| { x: n.to_f64(), y: (n * 7919 % 1009 // 4 + n).to_f64() }).collect() }],
	})
	_ => Ok(nothing)
}
