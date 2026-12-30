app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
}

import pf.App
import pf.Signals
import pf.SignalsUi as Ui
import star.Bench
import star.Star

sizes = [64, 128, 256, 512, 1024, 2048]

# TODO(omitted-signals)
target = Star.suite([
	Bench.workload({
		name: "toolbar mount",
		cases: [16, 32, 64, 128, 256, 512],
		setup: |size| List.repeat("Item", size).map_with_index(|title, index| { title, key: index.to_str() }),
		run: |items| App.mounts(
			Signals.program(
				|| Ui.toolbar(
					{ style: Unified },
					items.map(|item| Ui.toolbar_button({ title: Signals.const(item.title), enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| []) }, { key: item.key })),
				),
			),
		),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "static menu mount",
		cases: sizes,
		setup: |size| List.repeat("Item", size),
		run: |titles| App.mounts(Signals.program(|| Ui.menu_bar({}, [Ui.menu("Tools", titles.map(|title| action(Signals.const(title))))]))),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "dynamic menu mount",
		cases: sizes,
		setup: |size| List.repeat("Item", size).map_with_index(|title, id| { title, id: id.to_str() }),
		run: |items| App.mounts(
			Signals.program(
				|| Ui.menu_bar(
					{},
					[
						Ui.menu(
							"Tools",
							[
								Signals.each(Signals.const(Signals.Rows.distinct(items, |item| item.id)), |row| action(row.item().map(|item| item.title))),
							],
						),
					],
				),
			),
		),
		max_growth: Linear,
	}),
])

action : Signals.Signal(ctx, Str) -> Signals.Elem(ctx)
	where [ctx.store : () -> Signals.Reach(ctx, st)]
action = |title| Ui.menu_action({ title, enabled: Signals.const(Bool.True), on_run: Signals.handle(|_| []) })
