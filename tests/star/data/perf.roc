app [target] {
	pf: "../../../build/star/platform/test.roc",
	star: platform "https://github.com/lukewilliamboswell/roc-star/releases/download/0.10.0/HvZo5etN2kJru2755g1baLos2sRtLGWk4YAsX8k6Lokp.tar.zst",
}

import pf.Geometry
import pf.MarkIds
import pf.Radix
import pf.Reports
import star.Bench
import star.Star

sizes : List(U64)
sizes = [64, 256, 1024, 4096, 16384, 65536]

target = Star.suite([
	Bench.workload({
		name: "radix order",
		cases: sizes,
		setup: |size|
			List.repeat({}, size).map_with_index(
				|_, i| {
					key: i.times_wrap(2654435761).bitwise_xor(i.shr_zf_wrap(3)),
					row: i,
				},
			),
		run: |items| Radix.order(items, |item| item.key),
		measure: Bench.input(|items| { rows: items.len() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "reports freeze",
		cases: sizes,
		setup: report_props,
		run: |props| match Reports.freeze(props) {
			Ok(snapshot) => snapshot
			Err(_) => crash "data/perf.reports_freeze: setup produced invalid report props"
		},
		measure: Bench.input(|props| { rows: props.rows.len() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "reports table",
		cases: sizes,
		setup: |size| {
			snapshot = match Reports.freeze(report_props(size)) {
				Ok(s) => s
				Err(_) => crash "data/perf.reports_table: setup produced invalid report snapshot"
			}
			{ snapshot, row_count: size }
		},
		run: |{ snapshot, .. }| Reports.table(snapshot),
		measure: Bench.input(|{ row_count, .. }| { rows: row_count }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "geometry build",
		cases: sizes,
		setup: |size| [make_polyline(size)],
		run: |features| match Geometry.build(features) {
			Ok(g) => g
			Err(_) => crash "data/perf.geometry_build: setup produced invalid geometry"
		},
		measure: Bench.input(|features| { vertices: count_vertices(features) }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "geometry from_svg",
		cases: sizes,
		setup: make_svg_path,
		run: |svgs| match Geometry.from_svg(svgs) {
			Ok(g) => g
			Err(_) => crash "data/perf.geometry_from_svg: setup produced invalid SVG path"
		},
		measure: Bench.input(|svgs| { bytes: svgs.fold(0, |sum, s| sum + s.path.count_utf8_bytes()) }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "geometry to_bytes",
		cases: sizes,
		setup: |size| match Geometry.build([make_polyline(size)]) {
			Ok(g) => g
			Err(_) => crash "data/perf.geometry_to_bytes: setup produced invalid geometry"
		},
		run: Geometry.to_bytes,
		measure: Bench.input(|g| { vertices: g.vertex_count() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "geometry from_bytes",
		cases: sizes,
		setup: |size| match Geometry.build([make_polyline(size)]) {
			Ok(g) => g.to_bytes()
			Err(_) => crash "data/perf.geometry_from_bytes: setup produced invalid geometry"
		},
		run: |bytes| match Geometry.from_bytes(bytes) {
			Ok(g) => g
			Err(_) => crash "data/perf.geometry_from_bytes: setup produced corrupt geometry bytes"
		},
		measure: Bench.input(|bytes| { bytes: bytes.len() }),
		max_growth: Linear,
	}),
	Bench.workload({
		name: "mark ids assign",
		cases: sizes,
		setup: |size|
			List.repeat({}, size).map_with_index(
				|_, i| {
					bucket: (i % 16).to_u32_wrap(),
					id: "m${i.to_str()}",
				},
			),
		run: |marks|
			MarkIds.assign(
				marks,
				{
					bucket: |m| m.bucket,
					is_same: |a, b| a.id == b.id,
					identity: |m| m.id,
				},
			),
		measure: Bench.input(|marks| { marks: marks.len() }),
		max_growth: Linear,
	}),
])

report_props : U64 -> Reports.FreezeProps
report_props = |size| {
	columns = [
		{ key: "note", heading: "Note", unit: "" },
		{ key: "net", heading: "Net", unit: "USD" },
	]
	rows = List.repeat({}, size).map_with_index(
		|_, i| {
			key: "r${i.to_str()}",
			label: "Row ${i.to_str()}",
			cells: [
				Text(if (i % 5 == 0) "=sum" else "ok"),
				Amount(i.to_dec() * 1.25),
			],
		},
	)
	{ title: "Bench", columns, rows, sources: ["bench"] }
}

make_polyline : U64 -> Geometry.Feature
make_polyline = |vertex_count| {
	pts = List.repeat({}, vertex_count).map_with_index(
		|_, i| { x: i.to_f64(), y: (i % 97).to_f64() },
	)
	{ id: "line", shape: Polyline(pts) }
}

count_vertices : List(Geometry.Feature) -> U64
count_vertices = |features|
	features.fold(
		0,
		|sum, f| match f.shape {
			Points(pts) | Polyline(pts) | Polygon(pts) => sum + pts.len()
		},
	)

make_svg_path : U64 -> List(Geometry.SvgFeature)
make_svg_path = |target_bytes| {
	# Each " L 1 2" segment adds 6 bytes; cap count proportionally to keep growth linear.
	segments = (target_bytes // 6).max(1)
	var $parts = List.with_capacity(segments + 1)
	$parts = $parts.append("M 0 0")
	var $i = 1.U64
	while $i < segments {
		$parts = $parts.append("L ${($i % 97).to_str()} ${(($i * 3) % 89).to_str()}")
		$i = $i + 1
	}
	[{ id: "svg", path: Str.join_with($parts, " ") }]
}
